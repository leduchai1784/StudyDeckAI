import '../../../app/routes/study_time_tracking.dart';
import '../../../core/storage/user_scope.dart';
import '../../../shared/responsive/responsive_builder.dart';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../shared/widgets/app_back_button.dart';
import '../../../shared/widgets/learn_hub.dart';
import '../topic_flashcard_entry.dart';

class IeltsTopicScreen extends StatefulWidget {
  const IeltsTopicScreen({
    super.key,
    required this.topic,
    this.showReviewStatus,
    this.refreshStudyTopic,
  });

  final Map<String, dynamic> topic;
  final bool? showReviewStatus;
  /// Cloud IELTS entries re-read the current catalog approval before study.
  /// Legacy/local topic routes retain their existing entry behavior.
  final Future<Map<String, dynamic>> Function()? refreshStudyTopic;
  @override
  State<IeltsTopicScreen> createState() => _IeltsTopicScreenState();
}

class _IeltsTopicScreenState extends State<IeltsTopicScreen> {
  bool _opening = false;
  Map<String, dynamic>? _updatedTopic;
  Map<String, dynamic> get topic => _updatedTopic ?? widget.topic;
  bool get _showReviewStatus =>
      widget.showReviewStatus ?? topic['catalog_show_review_status'] == true;
  bool get _isPreview => isVocabularyTopicPreview(topic);

  @override
  void didUpdateWidget(covariant IeltsTopicScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.topic, widget.topic)) _updatedTopic = null;
  }

  Future<void> _study() async {
    if (_opening || _isPreview) return;
    final lease = UserScope.instance.capture();
    final openedTopic = topic;
    final refresh = widget.refreshStudyTopic;
    bool current() => mounted &&
        lease.isCurrent &&
        identical(topic, openedTopic) &&
        ModalRoute.isCurrentOf(context) == true;
    setState(() => _opening = true);
    try {
      final fresh = refresh == null ? openedTopic : await refresh();
      if (!current()) return;
      if (isVocabularyTopicPreview(fresh) ||
          (fresh['words'] as List).isEmpty) {
        // Keep a verified preview visible, but remove the now-revoked study
        // action. Do not write a checkpoint or start a session.
        setState(() => _updatedTopic = fresh);
        throw StateError('IELTS study is no longer available');
      }
      final arguments = await prepareTopicFlashcardRoute(
        fresh,
        lease: lease.owner == null ? null : lease,
      );
      if (!mounted || !current()) return;
      await context.push('/flashcard-review', extra: arguments);
    } catch (_) {
      if (mounted && lease.isCurrent && ModalRoute.isCurrentOf(context) == true) {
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
    return StudyTimeRoutePhase(
      active: words.isNotEmpty,
      child: Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(),
        title: Text(topic['title'] as String),
      ),
      body: ResponsiveContent(
        child: ListView.builder(
          key: PageStorageKey('ielts-topic:${topic['id']}'),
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
                          style: Theme.of(context).textTheme.titleLarge!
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
                            icon: SizedBox.square(
                              dimension: 20,
                              child: _opening
                                  ? CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: AppColors.of(context).onSurfaceVariant,
                                      semanticsLabel: 'Đang mở bộ thẻ',
                                    )
                                  : const Icon(Icons.play_arrow, size: 20),
                            ),
                            label: const Text('Học bộ thẻ'),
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
    ));
  }
}
