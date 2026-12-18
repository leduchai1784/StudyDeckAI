import '../../../core/widgets/custom_loading.dart';
import '../../../shared/responsive/responsive_builder.dart';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../shared/widgets/app_back_button.dart';
import '../../../shared/widgets/learn_hub.dart';
import '../../../models/edu_word.dart';
import '../../../services/flashcard_progress_service.dart';

class IeltsTopicScreen extends StatefulWidget {
  const IeltsTopicScreen({
    super.key,
    required this.topic,
    this.showReviewStatus,
  });

  final Map<String, dynamic> topic;
  final bool? showReviewStatus;
  @override
  State<IeltsTopicScreen> createState() => _IeltsTopicScreenState();
}

class _IeltsTopicScreenState extends State<IeltsTopicScreen> {
  bool _opening = false;
  Map<String, dynamic> get topic => widget.topic;
  bool get _showReviewStatus =>
      widget.showReviewStatus ?? topic['catalog_show_review_status'] == true;
  bool get _isPreview =>
      topic['catalog_preview'] == true ||
      (topic['words'] as List).any(
        (word) => const [
          'pending',
          'pending_review',
          'rejected',
        ].contains(word['review_status']),
      );

  Future<void> _study() async {
    if (_opening || _isPreview) return;
    setState(() => _opening = true);
    try {
      final id = topic['id'] as String;
      final progress = await FlashcardProgressService().getDeckProgress(id);
      final words = (topic['words'] as List).cast<Map<String, dynamic>>();
      var start = progress?.lastStudiedIndex ?? 0;
      if (progress?.lastViewedWordId case final wordId?) {
        final matched = words.indexWhere((word) => word['id'] == wordId);
        start = matched < 0 ? 0 : matched;
      }
      start = start.clamp(0, words.length - 1);
      await FlashcardProgressService().saveDeckCheckpoint(
        id,
        wordIds: words.map((word) => word['id'] as int).toList(),
        index: start,
        title: topic['title'] as String?,
        catalogLessonId: topic['catalog_lesson_id'] as String?,
        catalogCollection: topic['catalog_collection'] as String? ??
            (const ['A1', 'A2', 'B1', 'B2', 'C1', 'C2'].contains(id)
                ? 'cefr'
                : null),
      );
      if (!mounted) return;
      await context.push(
        '/flashcard-review',
        extra: {
          'level': id,
          'levelTitle': topic['title'],
          'mode': 'study',
          'customWords': (topic['words'] as List<dynamic>)
              .map((raw) => EduWord.fromJson(raw as Map<String, dynamic>))
              .toList(),
          'startIndex': start,
        },
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Chưa mở được bộ thẻ. Vui lòng thử lại.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final words = topic['words'] as List<dynamic>;
    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(),
        title: Text(topic['title'] as String),
      ),
      body: ResponsiveContent(
        child: ListView.builder(
          padding: EdgeInsets.all(
            AppSpace.pagePadding(MediaQuery.sizeOf(context).width),
          ),
          itemCount: words.length + 1,
          itemBuilder: (context, index) {
            if (index == 0) {
              return Padding(
                padding: const EdgeInsets.only(bottom: AppSpace.s16, right: 3),
                child: DecoratedBox(
                  decoration: LearnHub.surface(context),
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpace.s16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          topic['subtitle'] as String? ??
                              topic['title'] as String,
                          style: Theme.of(context)
                              .textTheme
                              .titleLarge!
                              .copyWith(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: AppSpace.s8),
                        Text('${words.length} từ vựng'),
                        const SizedBox(height: AppSpace.s16),
                        if (_isPreview && _showReviewStatus)
                          const Text(
                            'Chờ duyệt nội dung · Bạn có thể xem toàn bộ từ vựng. '
                            'Chế độ học sẽ mở sau khi nội dung được duyệt.',
                          )
                        else if (words.isEmpty)
                          const Text('Bộ thẻ chưa có từ vựng.')
                        else if (!_isPreview) ...[
                          const Text(
                            'Tự ôn · Tiến độ lưu trên thiết bị, không phải điểm đánh giá.',
                          ),
                          const SizedBox(height: AppSpace.s12),
                          FilledButton.icon(
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(0, 48),
                            ),
                            onPressed: _opening ? null : _study,
                            icon: _opening
                                ? const CustomLoading()
                                : const Icon(Icons.play_arrow),
                            label: _opening
                                ? const SizedBox.shrink()
                                : const Text('Học bộ thẻ'),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              );
            }
            final word = words[index - 1] as Map<String, dynamic>;
            return Padding(
              padding: const EdgeInsets.only(bottom: AppSpace.s12, right: 3),
              child: DecoratedBox(
                decoration: LearnHub.surface(context, depth: 0),
                child: Material(
                  type: MaterialType.transparency,
                  child: Theme(
                    data: Theme.of(context)
                        .copyWith(dividerColor: Colors.transparent),
                    child: ExpansionTile(
                      key: PageStorageKey('${topic['id']}:${word['id']}'),
                      tilePadding: const EdgeInsets.symmetric(
                        horizontal: AppSpace.s16,
                      ),
                      title: Text(
                        '${word['title']}${word['part_of_speech'] == null ? '' : ' · ${word['part_of_speech']}'}',
                      ),
                      subtitle: Text(
                        (word['viword'] as String?)?.isNotEmpty == true
                            ? word['viword'] as String
                            : word['description'] as String? ?? '',
                      ),
                      childrenPadding: const EdgeInsets.fromLTRB(
                        AppSpace.s16,
                        0,
                        AppSpace.s16,
                        AppSpace.s16,
                      ),
                      expandedCrossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (word['transcription'] is String)
                          Text(word['transcription'] as String),
                        if (word['description'] is String)
                          Text(word['description'] as String),
                        if ((word['videscription'] as String?)?.isNotEmpty ==
                            true)
                          Text(word['videscription'] as String),
                        const SizedBox(height: AppSpace.s8),
                        if (word['example'] is String)
                          Text(word['example'] as String),
                        if ((word['example_vi'] as String?)?.isNotEmpty == true)
                          Text(word['example_vi'] as String),
                        const SizedBox(height: AppSpace.s8),
                        if (word['collocations'] is List &&
                            (word['collocations'] as List).isNotEmpty)
                          Text(
                            'Collocations: ${(word['collocations'] as List<dynamic>).join(' · ')}',
                          ),
                        if (word['collocations_vi'] is List &&
                            (word['collocations_vi'] as List).isNotEmpty)
                          Text(
                            'Nghĩa cụm từ: ${(word['collocations_vi'] as List<dynamic>).join(' · ')}',
                          ),
                        if (word['synonyms'] is List &&
                            (word['synonyms'] as List).isNotEmpty)
                          Text(
                            'Từ gần nghĩa: ${(word['synonyms'] as List<dynamic>).join(' · ')}',
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
