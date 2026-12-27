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
    final level = summary.collection.isCefr ? summary.cefrLevel : null;
    if (level == null) return (topic: topic, deck: null);
    if (topic['id'] != level) {
      throw const FormatException('CEFR deck belongs to another level');
    }
    if (!mounted ||
        ModalRoute.of(context)?.isCurrent != true ||
        !identical(summary, widget.summary) ||
        (topic['words'] as List).isEmpty ||
        isVocabularyTopicPreview(topic)) {
      return (topic: topic, deck: null);
    }
    final deck = await prepareTopicFlashcardEntry(topic,
        lease: _lease.owner == null ? null : _lease);
    _lease.validate();
    if (!mounted || version != _requestVersion) {
      throw const FormatException('Vocabulary topic request changed');
    }
    return (topic: topic, deck: {...deck, 'cefrPractice': true});
  }

  Future<Map<String, dynamic>> _refreshIeltsForStudy(
    VocabularyTopicSummary summary,
    Map<String, dynamic> openedTopic,
  ) async {
    final version = _requestVersion;
    _lease.validate();
    if (!mounted ||
        !identical(summary, widget.summary) ||
        ModalRoute.isCurrentOf(context) != true) {
      throw StateError('IELTS topic is no longer current');
    }
    final topic = await (widget.catalog ?? CloudLearningCatalog())
        .vocabularyTopic(summary)
        .timeout(const Duration(seconds: 12));
    _lease.validate();
    if (!mounted ||
        version != _requestVersion ||
        !identical(summary, widget.summary) ||
        ModalRoute.isCurrentOf(context) != true ||
        topic['id'] != openedTopic['id']) {
      throw StateError('IELTS topic changed before study');
    }
    if (summary.previewOnly && topic['catalog_owner_approved'] != true) {
      return {...topic, 'catalog_preview': true};
    }
    return topic;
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
      // Swap out the loader so Back goes straight to the level list.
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
            } else {
              final summary = widget.summary;
              return IeltsTopicScreen(
                topic: result.topic,
                refreshStudyTopic: summary.collection.isCefr
                    ? null
                    : () => _refreshIeltsForStudy(summary, result.topic),
                showReviewStatus: widget.summary.cefrLevel != null
                    ? isVocabularyTopicPreview(result.topic)
                    : false,
              );
            }
          }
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
                      : LearningStateKind.loading,
                  message: !_lease.isCurrent
                      ? 'Phiên đăng nhập đã thay đổi. Quay lại danh sách để mở lại chủ đề.'
                      : failed
                          ? 'Chưa mở được chủ đề. Thử lại hoặc về danh sách để tải nội dung mới.'
                          : null,
                  onRetry: failed && _lease.isCurrent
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
