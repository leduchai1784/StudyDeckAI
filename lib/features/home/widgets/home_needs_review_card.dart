import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/storage/user_scope.dart';
import '../../../models/vocabulary_catalog.dart';
import '../../learning/vocabulary_topic_launch.dart';
import '../../skills/speaking/models/speaking_model.dart';
import '../../skills/writing/models/writing_model.dart';
import '../../../services/entry_check_recommendation.dart';
import '../../../services/current_dictation_review_recommendation.dart';
import '../../../services/ipa_exact_review_recommendation.dart';
import '../../../services/first_lesson_service.dart';
import '../../../services/reading_review_recommendation.dart';
import '../../../shared/widgets/learn_hub.dart';

/// Home may recommend only the existing published-catalog destinations.
bool isHomeCloudLesson(FirstLessonSuggestion? lesson) {
  if (lesson == null || lesson.id.trim().isEmpty ||
      lesson.title.trim().isEmpty) {
    return false;
  }
  final route = lesson.route;
  final extra = lesson.extra;
  if (route == '/listening/ipa') {
    return extra is IpaExactReviewLaunch && extra.isCurrent &&
        extra.pairId == lesson.id;
  }
  if (route == '/dictation/practice') {
    return extra is CurrentDictationReviewLaunch && extra.isCurrent &&
        extra.exerciseId == lesson.id;
  }
  if (route == '/ielts-topic') {
    return extra is VocabularyTopicSummary && extra.lessonId.trim().isNotEmpty;
  }
  if (route == '/grammar/lesson') {
    return _grammarTarget(lesson.id, extra);
  }
  if (route == '/speaking/practice') {
    final topic = extra is Map && extra.length == 1 ? extra['topic'] : null;
    return topic is SpeakingTopic && topic.id == lesson.id;
  }
  if (route == '/writing/practice') {
    final prompt = extra is Map && extra.length == 1 ? extra['prompt'] : null;
    return prompt is WritingPrompt && prompt.id == lesson.id &&
        prompt.taskType == WritingTaskType.task2 && prompt.originalChart == null;
  }
  final uri = Uri.tryParse(route);
  return uri != null &&
      !uri.hasScheme && !uri.hasAuthority && !uri.hasFragment &&
      uri.path == '/reading' &&
      uri.queryParametersAll.length == 1 &&
      uri.queryParametersAll['test']?.length == 1 &&
      uri.queryParameters['test'] == lesson.id &&
      lesson.extra is ReadingReviewLaunch;
}

/// Stable subsection identity complements (not replaces) the legacy index.
/// The destination rechecks the source. Arbitrary/forged route extras are not
/// accepted here and the initiating owner lease is attached only at navigation.
bool _grammarTarget(String lessonId, Object? extra,
    {bool requireSubtopic = false}) {
  if (extra is! Map || extra['lessonId'] != lessonId) return false;
  if (extra.length == 1) return !requireSubtopic;
  final index = extra['initialSubtopicIndex'];
  if (index is! int || index < 0) return false;
  if (extra.length == 2) return true;
  final stableId = extra['initialSubtopicId'];
  return extra.length == 3 && stableId is String &&
      stableId.isNotEmpty && stableId == stableId.trim();
}

/// The Home loader must distinguish a known empty history from an intentional
/// deferral, failed or unavailable optional review read. Never infer specific wrong
/// items from an aggregate score or treat an unavailable read as zero.
enum HomeReviewState { loading, deferred, unavailable, noEvidence, available }

/// Renders a candidate already produced by the existing practice-review
/// resolver, not its generic starter/entry-check fallback. Does not read
/// history, catalog, model or persist data; shares the Home activity guard.
class HomeNeedsReviewCard extends StatefulWidget {
  const HomeNeedsReviewCard({
    super.key,
    required this.state,
    required this.ownerLease,
    this.recommendation,
    this.primaryLesson,
    this.onOpen,
    this.onReturned,
  });

  final HomeReviewState state;
  final UserLease? ownerLease;
  final EntryCheckRecommendation? recommendation;
  final FirstLessonSuggestion? primaryLesson;
  final Future<void> Function(Future<void> Function())? onOpen;
  final Future<void> Function()? onReturned;

  @override
  State<HomeNeedsReviewCard> createState() => _HomeNeedsReviewCardState();
}

class _HomeNeedsReviewCardState extends State<HomeNeedsReviewCard> {
  bool _opening = false;

  @override
  void initState() {
    super.initState();
    widget.ownerLease?.scope.addListener(_ownerChanged);
  }

  @override
  void didUpdateWidget(covariant HomeNeedsReviewCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.ownerLease?.scope, widget.ownerLease?.scope)) {
      oldWidget.ownerLease?.scope.removeListener(_ownerChanged);
      widget.ownerLease?.scope.addListener(_ownerChanged);
    }
  }

  @override
  void dispose() {
    widget.ownerLease?.scope.removeListener(_ownerChanged);
    super.dispose();
  }

  void _ownerChanged() {
    if (mounted) setState(() {});
  }

  bool get _owned =>
      widget.ownerLease?.owner != null && widget.ownerLease?.isCurrent == true;

  // Only the existing typed review destinations are accepted. In particular
  // a Reading receipt is not a route argument; the launch rechecks access.
  bool _usable(FirstLessonSuggestion lesson) {
    if (!isHomeCloudLesson(lesson)) return false;
    final route = lesson.route;
    final extra = lesson.extra;
    if (route == '/listening/ipa') {
      final owner = widget.ownerLease;
      return extra is IpaExactReviewLaunch && owner != null &&
          extra.belongsTo(owner);
    }
    if (route == '/dictation/practice') {
      final owner = widget.ownerLease;
      return extra is CurrentDictationReviewLaunch && owner != null &&
          extra.belongsTo(owner);
    }
    if (route == '/ielts-topic') return extra is VocabularyTopicSummary;
    if (route == '/grammar/lesson') {
      return _grammarTarget(lesson.id, extra, requireSubtopic: true);
    }
    final uri = Uri.tryParse(route);
    return uri != null &&
        !uri.hasScheme &&
        !uri.hasAuthority &&
        !uri.hasFragment &&
        uri.path == '/reading' &&
        uri.queryParametersAll.length == 1 &&
        uri.queryParametersAll['test']?.length == 1 &&
        uri.queryParameters['test'] == lesson.id &&
        extra is ReadingReviewLaunch &&
        extra.isCurrent;
  }

  bool _samePrimary(FirstLessonSuggestion lesson) =>
      widget.primaryLesson?.route == lesson.route &&
      widget.primaryLesson?.id == lesson.id;

  bool _stillSelected(
      UserLease lease, EntryCheckRecommendation suggestion) =>
      mounted &&
      identical(widget.ownerLease, lease) &&
      lease.owner != null &&
      lease.isCurrent &&
      widget.state == HomeReviewState.available &&
      identical(widget.recommendation, suggestion) &&
      !_samePrimary(suggestion.lesson) &&
      _usable(suggestion.lesson) &&
      GoRouter.of(context).routerDelegate.currentConfiguration.uri.path == '/';

  Future<void> _open(EntryCheckRecommendation suggestion) async {
    final lease = widget.ownerLease;
    if (lease == null ||
        _opening ||
        !_stillSelected(lease, suggestion)) {
      return;
    }
    setState(() => _opening = true);
    Future<void> launch() async {
      if (!_stillSelected(lease, suggestion)) return;
      final revalidate = suggestion.revalidateHybrid;
      if (revalidate != null) {
        final ready = await revalidate();
        if (!mounted || !_stillSelected(lease, suggestion)) return;
        if (!ready) {
          ScaffoldMessenger.maybeOf(context)?.showSnackBar(
            const SnackBar(content: Text('Gợi ý đã thay đổi. Vui lòng kiểm tra lại.')),
          );
          await widget.onReturned?.call();
          return;
        }
      }
      final lesson = suggestion.lesson;
      final extra = lesson.extra;
      if (extra is ReadingReviewLaunch) {
        final ready = await extra.revalidate();
        if (!mounted || !_stillSelected(lease, suggestion)) return;
        if (!ready) {
          ScaffoldMessenger.maybeOf(context)?.showSnackBar(
            const SnackBar(content: Text('Bài ôn chưa khả dụng. Vui lòng thử lại.')),
          );
          await widget.onReturned?.call();
          return;
        }
        await context.push(lesson.route);
      } else {
        // Destination uses its normal current catalog/exact-section checks.
        if (!mounted) return;
        await context.push(
          lesson.route,
          extra: lesson.route == '/grammar/lesson' && extra is Map
              ? {...extra, 'launchLease': lease}
              : lesson.route == '/ielts-topic' &&
                      extra is VocabularyTopicSummary
                  ? VocabularyTopicLaunch(extra, lease)
                  : extra,
        );
      }
      if (mounted && lease.isCurrent) await widget.onReturned?.call();
    }
    try {
      final guard = widget.onOpen;
      if (guard == null) {
        await launch();
      } else {
        await guard(launch);
      }
    } catch (_) {
      if (mounted && lease.isCurrent) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(const SnackBar(
          content: Text('Chưa mở được bài ôn. Vui lòng thử lại.'),
        ));
      }
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final review = widget.recommendation;
    final candidate = _owned &&
            widget.state == HomeReviewState.available &&
            review != null &&
            review.reason.trim().isNotEmpty &&
            _usable(review.lesson)
        ? review
        : null;
    final duplicate = candidate != null && _samePrimary(candidate.lesson);
    final String message;
    if (!_owned) {
      message = widget.ownerLease?.isCurrent == false
          ? 'Chưa kiểm tra được lịch sử ôn tập.'
          : 'Đăng nhập để xem gợi ý từ lịch sử luyện tập.';
    } else if (candidate != null) {
      message = '${candidate.lesson.title}\n${candidate.reason}'
          '${duplicate ? "\nBài này đã được gợi ý ở trên." : ""}';
    } else {
      message = switch (widget.state) {
        HomeReviewState.loading => 'Đang kiểm tra lịch sử luyện tập…',
        HomeReviewState.deferred =>
          'Ưu tiên học tiếp hoặc ôn thẻ đến hạn trước.',
        HomeReviewState.noEvidence =>
          'Chưa có bài cần ôn từ lịch sử đã kiểm tra.',
        _ => 'Chưa kiểm tra được bài cần ôn. Không có dữ liệu lỗi cụ thể.',
      };
    }
    return HubTile(
      icon: Icons.fact_check_outlined,
      title: 'Bài cần ôn lại',
      description: _opening && candidate != null
          ? 'Đang kiểm tra bài ôn…'
          : message,
      tint: LearnHub.peach,
      onTap: candidate != null && !duplicate && !_opening
          ? () => _open(candidate)
          : null,
    );
  }
}
