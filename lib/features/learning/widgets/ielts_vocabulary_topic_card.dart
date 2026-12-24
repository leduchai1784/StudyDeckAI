import 'dart:async';
import 'dart:collection';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/storage/user_scope.dart';
import '../../../models/vocabulary_catalog.dart';
import '../../../services/cloud_learning_catalog.dart';
import '../../../services/flashcard_progress_service.dart';
import '../../../shared/widgets/learn_hub.dart';
import '../topic_flashcard_entry.dart';
import 'vocabulary_progress_indicator.dart';

typedef _TopicState = ({
  String progress,
  bool playable,
  int generation,
  ({int reviewed, int total})? counts,
});

/// Keeps background card hydration bounded across one catalog screen. A direct
/// tap does not wait behind background previews.
class IeltsTopicReadQueue {
  final _pending = Queue<Future<void> Function()>();
  int _active = 0;

  Future<T> run<T>(Future<T> Function() load) {
    final result = Completer<T>();
    _pending.add(() async {
      try {
        result.complete(await load());
      } catch (error, stack) {
        result.completeError(error, stack);
      }
    });
    _drain();
    return result.future;
  }

  void _drain() {
    while (_active < 2 && _pending.isNotEmpty) {
      _active++;
      unawaited(_pending.removeFirst()().whenComplete(() {
        _active--;
        _drain();
      }));
    }
  }
}

/// Hydrate only mounted IELTS cards, independently of catalog paging.
class IeltsVocabularyTopicCard extends StatefulWidget {
  const IeltsVocabularyTopicCard({
    super.key,
    required this.summary,
    required this.catalog,
    required this.reads,
  });

  final VocabularyTopicSummary summary;
  final CloudLearningCatalog catalog;
  final IeltsTopicReadQueue reads;

  @override
  State<IeltsVocabularyTopicCard> createState() =>
      _IeltsVocabularyTopicCardState();
}

class _IeltsVocabularyTopicCardState extends State<IeltsVocabularyTopicCard> {
  static const _unknown = 'Chưa xác định tiến độ';
  final _scope = UserScope.instance;
  late Future<_TopicState> _state;
  bool _opening = false;

  @override
  void initState() {
    super.initState();
    _scope.addListener(_refresh);
    _state = _load();
  }

  @override
  void didUpdateWidget(covariant IeltsVocabularyTopicCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.summary, widget.summary) ||
        oldWidget.catalog != widget.catalog) {
      _state = _load();
    }
  }

  @override
  void dispose() {
    _scope.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (!mounted) return;
    final future = _load();
    setState(() {
      _state = future;
    });
  }

  bool _playable(VocabularyTopicSummary summary, Map<String, dynamic> topic) =>
      (!summary.previewOnly || topic['catalog_owner_approved'] == true) &&
      !isVocabularyTopicPreview(topic) &&
      (topic['words'] as List).isNotEmpty;

  Future<_TopicState> _load() async {
    final lease = _scope.capture();
    _TopicState result(String progress,
            {bool playable = false, ({int reviewed, int total})? counts}) =>
        (progress: progress, playable: playable, generation: lease.generation,
        counts: counts);
    if (lease.owner == null) return result(_unknown);
    final summary = widget.summary;
    final catalog = widget.catalog;
    var playable = false;
    try {
      final topic = await widget.reads.run(() {
        lease.validate();
        if (!mounted ||
            !identical(summary, widget.summary) ||
            catalog != widget.catalog) {
          throw StateError('Catalog card changed while waiting');
        }
        return catalog
            .vocabularyTopic(summary)
            .timeout(const Duration(seconds: 12));
      });
      lease.validate();
      if ((summary.previewOnly && topic['catalog_owner_approved'] != true) ||
          isVocabularyTopicPreview(topic)) {
        return result('Chỉ xem trước');
      }
      playable = _playable(summary, topic);
      if (!playable) return result('Chưa có từ vựng');
      final words = (topic['words'] as List).cast<Map<String, dynamic>>();
      final ids = words.map((word) => word['id'] as int).toSet();
      final stats = await FlashcardProgressService()
          .getCardStats(topic['id'] as String, strict: true);
      lease.validate();
      final reviewed =
          ids.where((id) => stats[id]?.lastReviewedAt != null).length;
      return result('$reviewed/${ids.length} từ đã học',
          playable: true, counts: (reviewed: reviewed, total: ids.length));
    } catch (_) {
      return result(_unknown, playable: lease.isCurrent && playable);
    }
  }

  Future<void> _details() async {
    await context.push('/ielts-topic', extra: widget.summary);
    _refresh();
  }

  Future<void> _study() async {
    if (_opening) return;
    final lease = _scope.capture();
    if (lease.owner == null) return;
    final summary = widget.summary;
    final catalog = widget.catalog;
    setState(() => _opening = true);
    try {
      // Re-read current review status on tap; the displayed CTA is not authority.
      final topic = await catalog
          .vocabularyTopic(summary)
          .timeout(const Duration(seconds: 12));
      lease.validate(writing: true);
      if (!mounted ||
          !identical(summary, widget.summary) ||
          catalog != widget.catalog ||
          ModalRoute.isCurrentOf(context) != true) {
        return;
      }
      if (!_playable(summary, topic)) {
        throw StateError('IELTS study has not been approved for this topic');
      }
      final arguments = await prepareTopicFlashcardRoute(topic, lease: lease);
      if (!mounted ||
          !lease.isCurrent ||
          !identical(summary, widget.summary) ||
          catalog != widget.catalog ||
          ModalRoute.isCurrentOf(context) != true) {
        return;
      }
      await context.push('/flashcard-review', extra: arguments);
    } catch (_) {
      if (mounted &&
          lease.isCurrent &&
          ModalRoute.isCurrentOf(context) == true) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Chưa mở được bộ thẻ. Vui lòng thử lại.'),
          ),
        );
      }
    } finally {
      if (mounted) {
        final future = _load();
        setState(() {
          _opening = false;
          _state = future;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<_TopicState>(
        future: _state,
        builder: (context, snapshot) {
          final state =
              snapshot.connectionState == ConnectionState.done &&
                      _scope.owner != null &&
                      snapshot.data?.generation == _scope.generation
                  ? snapshot.data
                  : null;
          final counts = state?.counts;
          return HubTile(
            icon: Icons.menu_book_rounded,
            title: widget.summary.title,
            description: state?.progress ??
                (_scope.owner == null ? _unknown : 'Đang tải tiến độ…'),
            tint: LearnHub.sky,
            onTap: _details,
            footer: state?.playable == true
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (counts != null) ...[
                        VocabularyProgressIndicator(
                          reviewed: counts.reviewed,
                          total: counts.total,
                          label: widget.summary.title,
                        ),
                        const SizedBox(height: 8),
                      ],
                      Align(
                        alignment: Alignment.centerRight,
                        child: FilledButton(
                          onPressed: _opening ? null : _study,
                          child: Text(_opening ? 'Đang mở…' : 'Học bộ thẻ'),
                        ),
                      ),
                    ],
                  )
                : null,
          );
        },
      );
}
