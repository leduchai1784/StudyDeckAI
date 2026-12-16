import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../models/vocabulary_catalog.dart';
import '../../../services/cloud_learning_catalog.dart';
import '../../../shared/widgets/learning_ui.dart';
import '../../../shared/widgets/app_back_button.dart';
import 'ielts_topic_screen.dart';

class VocabularyTopicLoader extends StatefulWidget {
  const VocabularyTopicLoader({super.key, required this.summary, this.catalog});
  final VocabularyTopicSummary summary;
  final CloudLearningCatalog? catalog;
  @override
  State<VocabularyTopicLoader> createState() => _VocabularyTopicLoaderState();
}

class _VocabularyTopicLoaderState extends State<VocabularyTopicLoader> {
  late Future<Map<String, dynamic>> _topic;
  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() => _topic = (widget.catalog ?? CloudLearningCatalog.instance)
      .vocabularyTopic(widget.summary)
      .timeout(const Duration(seconds: 30));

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
  Widget build(BuildContext context) => FutureBuilder<Map<String, dynamic>>(
        future: _topic,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.done &&
              snapshot.hasData) {
            return IeltsTopicScreen(
                topic: snapshot.data!, showReviewStatus: false);
          }
          return Scaffold(
            appBar: AppBar(
                title: Text(widget.summary.title),
                leading: AppBackButton(
                    onPressed: () => context.canPop()
                        ? context.pop()
                        : context.go('/learning'))),
            body: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: LearningStatePanel(
                  kind: snapshot.hasError
                      ? LearningStateKind.error
                      : LearningStateKind.loading,
                  message: snapshot.hasError
                      ? 'Chưa mở được chủ đề. Thử lại hoặc về danh sách để tải nội dung mới.'
                      : null,
                  onRetry: snapshot.hasError
                      ? () => setState(() {
                            _load();
                          })
                      : null,
                )),
          );
        },
      );
}
