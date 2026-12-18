import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../shared/responsive/responsive_builder.dart';
import '../../../models/vocabulary_catalog.dart';
import '../../../services/cloud_learning_catalog.dart';
import '../../../shared/widgets/learning_ui.dart';
import '../../../shared/widgets/app_back_button.dart';
import '../topic_flashcard_entry.dart';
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
  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _queued = null;
    _topic = _fetch(widget.summary).timeout(const Duration(seconds: 30));
  }

  Future<({Map<String, dynamic> topic, Map<String, dynamic>? deck})> _fetch(
    VocabularyTopicSummary summary,
  ) async {
    final topic = await (widget.catalog ?? CloudLearningCatalog.instance)
        .vocabularyTopic(summary);
    final level = summary.collection.isCefr ? summary.cefrLevel : null;
    if (level == null) return (topic: topic, deck: null);
    if (topic['id'] != level) {
      throw const FormatException('CEFR deck belongs to another level');
    }
    if (!mounted ||
        !identical(summary, widget.summary) ||
        (topic['words'] as List).isEmpty ||
        isVocabularyTopicPreview(topic)) {
      return (topic: topic, deck: null);
    }
    final deck = await prepareTopicFlashcardEntry(topic);
    return (topic: topic, deck: {...deck, 'cefrPractice': true});
  }

  void _openDeck(Map<String, dynamic> arguments) {
    final request = _topic;
    if (identical(_queued, request)) return;
    _queued = request;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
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
          if (snapshot.connectionState == ConnectionState.done &&
              snapshot.hasData) {
            final result = snapshot.data!;
            if (result.deck case final deck?) {
              _openDeck(deck);
            } else {
              return IeltsTopicScreen(
                topic: result.topic,
                showReviewStatus: widget.summary.cefrLevel != null
                    ? isVocabularyTopicPreview(result.topic)
                    : false,
              );
            }
          }
          // Ignore a previous error while a retry is still in flight.
          final failed =
              snapshot.connectionState == ConnectionState.done &&
              snapshot.hasError;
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
                  message: failed
                      ? 'Chưa mở được chủ đề. Thử lại hoặc về danh sách để tải nội dung mới.'
                      : null,
                  onRetry: failed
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
