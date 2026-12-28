import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/storage/user_scope.dart';
import '../../../shared/responsive/responsive_builder.dart';
import '../../../models/vocabulary_catalog.dart';
import '../../../services/cloud_learning_catalog.dart';
import '../../../shared/widgets/learning_ui.dart';
import '../../../shared/widgets/app_back_button.dart';
import '../topic_flashcard_entry.dart';
import '../vocabulary_topic_launch.dart';
import 'ielts_topic_screen.dart';

class VocabularyTopicLoader extends StatefulWidget {
  const VocabularyTopicLoader({super.key, required this.summary, this.catalog});
  final VocabularyTopicSummary summary;
  final CloudLearningCatalog? catalog;
  @override
  State<VocabularyTopicLoader> createState() => _VocabularyTopicLoaderState();
}

class _VocabularyTopicLoaderState extends State<VocabularyTopicLoader> {
  late Future<({Map<String, dynamic> topic, Map<String, dynamic>? deck})>
      _topic;
  Future<({Map<String, dynamic> topic, Map<String, dynamic>? deck})>? _queued;
  late final UserLease _lease;
  UserLease _launchLease(VocabularyTopicSummary summary) =>
      summary is VocabularyTopicLaunch
          ? summary.lease
          : UserScope.instance.capture();
  int _requestVersion = 0;
  @override
  void initState() {
    super.initState();
    _lease = _launchLease(widget.summary);
    _lease.scope.addListener(_accountChanged);
    _load();
  }

  @override
  void dispose() {
    ++_requestVersion;
    _lease.scope.removeListener(_accountChanged);
    super.dispose();
  }

  void _accountChanged() {
    if (mounted && !_lease.isCurrent) {
      ++_requestVersion;
      setState(() => _queued = null);
    }
  }

  void _load() {
    final version = ++_requestVersion;
    _queued = null;
    _topic = _fetch(widget.summary, version).timeout(
      const Duration(seconds: 30),
      onTimeout: () {
        if (version == _requestVersion) ++_requestVersion;
        throw TimeoutException('Vocabulary topic unavailable');
      },
    );
  }

  Future<({Map<String, dynamic> topic, Map<String, dynamic>? deck})> _fetch(
    VocabularyTopicSummary summary,
    int version,
  ) async {
    _lease.validate();
    // A route summary is not access authorization. Resolve a fresh current
    // topic on each open/retry, without invalidating other catalog caches.
    final topic = await (widget.catalog ?? CloudLearningCatalog())
        .vocabularyTopic(summary);
    _lease.validate();
    if (!mounted || version != _requestVersion) {
      throw const FormatException('Vocabulary topic request changed');
    }
    final isCefr = summary.collection.isCefr;
    final level = isCefr ? summary.cefrLevel : null;
    if (isCefr && level == null) return (topic: topic, deck: null);
    if (level != null && topic['id'] != level) {
      throw const FormatException('CEFR deck belongs to another level');
    }
    // A pending release without current owner approval is only a verified
    // preview, not a playable deck. Never save progress for that state.
    final visibleTopic = !isCefr && summary.previewOnly &&
            topic['catalog_owner_approved'] != true
        ? {...topic, 'catalog_preview': true}
        : topic;
    if ((visibleTopic['words'] as List).isEmpty ||
        isVocabularyTopicPreview(visibleTopic)) {
      return (topic: visibleTopic, deck: null);
    }
    if (!mounted ||
        ModalRoute.of(context)?.isCurrent != true ||
        !identical(summary, widget.summary)) {
      throw const FormatException('Vocabulary topic request changed');
    }
    final deck = await prepareTopicFlashcardEntry(visibleTopic,
        lease: _lease.owner == null ? null : _lease);
    _lease.validate();
    if (!mounted || version != _requestVersion ||
        !identical(summary, widget.summary) ||
        ModalRoute.of(context)?.isCurrent != true) {
      throw const FormatException('Vocabulary topic request changed');
    }
    return (topic: visibleTopic, deck: {
      ...deck,
      if (isCefr) 'cefrPractice': true else 'ieltsPractice': true,
    });
  }

  void _openDeck(Map<String, dynamic> arguments) {
    final request = _topic;
    if (identical(_queued, request)) return;
    _queued = request;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          !_lease.isCurrent ||
          !identical(request, _topic) ||
          ModalRoute.of(context)?.isCurrent != true) {
        return;
      }
      // Swap out the loader so Back goes straight to the topic or level list.
      context.pushReplacement('/flashcard-review', extra: arguments);
    });
  }

  @override
  void didUpdateWidget(covariant VocabularyTopicLoader oldWidget) {
    super.didUpdateWidget(oldWidget);
    final before = oldWidget.summary;
    final after = widget.summary;
    if (oldWidget.catalog != widget.catalog ||
        before.collection != after.collection ||
        before.courseId != after.courseId ||
        before.lessonId != after.lessonId ||
        before.orderIndex != after.orderIndex ||
        before.title != after.title ||
        before.releaseDescription != after.releaseDescription ||
        before.cefrLevel != after.cefrLevel ||
        !identical(before.sources, after.sources)) {
      _load();
    }
  }

  @override
  Widget build(BuildContext context) =>
      FutureBuilder<({Map<String, dynamic> topic, Map<String, dynamic>? deck})>(
        future: _topic,
        builder: (context, snapshot) {
          if (_lease.isCurrent &&
              snapshot.connectionState == ConnectionState.done &&
              snapshot.hasData) {
            final result = snapshot.data!;
            if (result.deck case final deck?) {
              _openDeck(deck);
            } else if (widget.summary.collection.isCefr) {
              return IeltsTopicScreen(
                topic: result.topic,
                showReviewStatus: widget.summary.cefrLevel != null
                    ? isVocabularyTopicPreview(result.topic)
                    : false,
              );
            }
          }
          // A blocked IELTS topic stays here with one compact state. It
          // never goes through the old intermediary even as a preview.
          final unavailable = !widget.summary.collection.isCefr &&
              _lease.isCurrent &&
              snapshot.connectionState == ConnectionState.done &&
              snapshot.hasData &&
              snapshot.data!.deck == null;
          final empty = unavailable && (snapshot.data!.topic['words'] as List).isEmpty;
          // Ignore a previous error while a retry is still in flight.
          final failed = !_lease.isCurrent ||
              (snapshot.connectionState == ConnectionState.done &&
                  snapshot.hasError);
          return Scaffold(
            appBar: AppBar(
              title: Text(widget.summary.title),
              leading: AppBackButton(
                onPressed: () =>
                    context.canPop() ? context.pop() : context.go('/learning'),
              ),
            ),
            body: ResponsiveContent(
              child: SingleChildScrollView(
                padding: EdgeInsets.all(
                  AppSpace.pagePadding(MediaQuery.sizeOf(context).width),
                ),
                child: LearningStatePanel(
                  kind: failed
                      ? LearningStateKind.error
                      : unavailable ? LearningStateKind.empty : LearningStateKind.loading,
                  message: !_lease.isCurrent
                      ? 'Phiên đăng nhập đã thay đổi. Quay lại danh sách để mở lại chủ đề.'
                      : failed
                          ? 'Chưa mở được chủ đề. Thử lại hoặc về danh sách để tải nội dung mới.'
                          : unavailable
                              ? (empty ? 'Bộ thẻ chưa có từ vựng.' : 'Chủ đề chưa mở luyện tập.')
                              : null,
                  onRetry: (failed || unavailable) && _lease.isCurrent
                      ? () => setState(() {
                            _load();
                          })
                      : null,
                ),
              ),
            ),
          );
        },
      );
}
