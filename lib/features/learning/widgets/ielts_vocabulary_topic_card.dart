import 'dart:async';
import 'dart:collection';

import 'package:flutter/material.dart';

import '../../../core/storage/user_scope.dart';
import '../../../models/vocabulary_catalog.dart';
import '../../../services/cloud_learning_catalog.dart';
import '../../../services/flashcard_progress_service.dart';
import '../../../shared/widgets/learn_hub.dart';
import '../topic_flashcard_entry.dart';
import 'vocabulary_progress_indicator.dart';

typedef _TopicState = ({
  String progress,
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
    required this.onOpenDetails,
  });

  final VocabularyTopicSummary summary;
  final CloudLearningCatalog catalog;
  final IeltsTopicReadQueue reads;
  final Future<bool> Function(VocabularyTopicSummary) onOpenDetails;

  @override
  State<IeltsVocabularyTopicCard> createState() =>
      _IeltsVocabularyTopicCardState();
}

class _IeltsVocabularyTopicCardState extends State<IeltsVocabularyTopicCard> {
  static const _unknown = 'Chưa xác định tiến độ';
  static const _loading = 'Đang tải tiến độ…';
  // Reserve wrapping for every status plus a generous count width. These are
  // layout samples, not displayed data; actual progress still comes from stats.
  static const _statusLayout = [
    _unknown,
    _loading,
    'Chỉ xem trước',
    'Chưa có từ vựng',
    '999999/999999 từ đã học',
  ];
  final _scope = UserScope.instance;
  late Future<_TopicState> _state;
  bool _openingDetails = false;
  bool _needsReturnRefresh = false;
  bool? _routeCurrent;
  int _entryGeneration = 0;

  @override
  void initState() {
    super.initState();
    _scope.addListener(_refresh);
    _state = _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final current = ModalRoute.isCurrentOf(context);
    if (current == true && _routeCurrent == false && _needsReturnRefresh) {
      _needsReturnRefresh = false;
      _state = _load();
    }
    _routeCurrent = current;
  }

  @override
  void didUpdateWidget(covariant IeltsVocabularyTopicCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.summary, widget.summary) ||
        oldWidget.catalog != widget.catalog) {
      _needsReturnRefresh = false;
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
      // A route launched by a previous account cannot reserve this card
      // after the stale route is dismissed. This listener runs on account
      // generation changes; normal return still owns its refresh.
      ++_entryGeneration;
      _openingDetails = false;
      _needsReturnRefresh = false;
      _state = future;
    });
  }

  Future<_TopicState> _load() async {
    final lease = _scope.capture();
    _TopicState result(String progress,
            {({int reviewed, int total})? counts}) =>
        (progress: progress, generation: lease.generation, counts: counts);
    if (lease.owner == null) return result(_unknown);
    final summary = widget.summary;
    final catalog = widget.catalog;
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
      final words = (topic['words'] as List).cast<Map<String, dynamic>>();
      if (words.isEmpty) return result('Chưa có từ vựng');
      final ids = words.map((word) => word['id'] as int).toSet();
      final stats = await FlashcardProgressService()
          .getCardStats(topic['id'] as String, strict: true);
      lease.validate();
      final reviewed =
          ids.where((id) => stats[id]?.lastReviewedAt != null).length;
      return result('$reviewed/${ids.length} từ đã học',
          counts: (reviewed: reviewed, total: ids.length));
    } catch (_) {
      return result(_unknown);
    }
  }

  Future<void> _details() async {
    if (_openingDetails || _needsReturnRefresh) return;
    _openingDetails = true;
    _needsReturnRefresh = true;
    final entryGeneration = _entryGeneration;
    final summary = widget.summary;
    final catalog = widget.catalog;
    var opened = false;
    try {
      opened = await widget.onOpenDetails(summary);
    } finally {
      if (entryGeneration == _entryGeneration) {
        _openingDetails = false;
        if (!opened || !mounted || !identical(summary, widget.summary) || catalog != widget.catalog) {
          _needsReturnRefresh = false;
        }
      }
      // A successful launch refreshes only when this actual card route
      // becomes current again, not when pushReplacement completes.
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
                (_scope.owner == null ? _unknown : _loading),
            descriptionLayoutSamples: _statusLayout,
            tint: LearnHub.sky,
            onTap: _details,
            // Match CEFR's progress-only footer, and keep its height stable
            // while loading or unavailable. A spacer is not a zero-progress
            // indicator and exposes no fake percentage to accessibility.
            footer: counts == null
                ? const SizedBox(height: 6)
                : VocabularyProgressIndicator(
                    reviewed: counts.reviewed,
                    total: counts.total,
                    label: widget.summary.title,
                  ),
          );
        },
      );
}
