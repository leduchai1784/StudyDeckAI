import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/storage/user_scope.dart';
import '../../../models/vocabulary_catalog.dart';
import '../../learning/vocabulary_topic_launch.dart';
import '../../../services/entry_check_recommendation.dart';
import '../../../services/first_lesson_service.dart';
import '../../../services/original_reading_review_recommendation.dart';
import '../../../services/original_reading_typed_review_recommendation.dart';
import '../../../services/original_grammar_review_recommendation.dart';
import '../../../services/original_dictation_review_recommendation.dart';
import '../../../services/original_listening_review_recommendation.dart';
import '../../../services/reading_review_recommendation.dart';
import '../../../shared/widgets/learn_hub.dart';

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
    if (lesson.id.trim().isEmpty || lesson.title.trim().isEmpty) return false;
    final route = lesson.route;
    final extra = lesson.extra;
    if (route == '/ielts-topic') return extra is VocabularyTopicSummary;
    if (route == '/reading/studydeck-practice') {
      final owner = widget.ownerLease;
      return extra is OriginalReadingReviewLaunch &&
          lesson.id == OriginalReadingReviewLaunch.resourceId &&
          extra.isCurrent && owner != null &&
          identical(extra.lease.scope, owner.scope) &&
          extra.lease.owner == owner.owner &&
          extra.lease.generation == owner.generation;
    }
    if (route == '/reading/studydeck-typed-practice') {
      final owner = widget.ownerLease;
      return extra is OriginalReadingTypedReviewLaunch &&
          lesson.id == OriginalReadingTypedReviewLaunch.resourceId &&
          extra.isCurrent && owner != null &&
          identical(extra.lease.scope, owner.scope) &&
          extra.lease.owner == owner.owner &&
          extra.lease.generation == owner.generation;
    }
    if (route == '/grammar/studydeck-practice') {
      final owner = widget.ownerLease;
      return extra is OriginalGrammarReviewLaunch &&
          lesson.id == extra.sectionId &&
          extra.isCurrent && owner != null &&
          identical(extra.lease.scope, owner.scope) &&
          extra.lease.owner == owner.owner &&
          extra.lease.generation == owner.generation;
    }
    if (route == '/dictation/studydeck-practice') {
      final owner = widget.ownerLease;
      return extra is OriginalDictationReviewLaunch &&
          lesson.id == extra.exerciseId &&
          extra.isCurrent && owner != null &&
          identical(extra.lease.scope, owner.scope) &&
          extra.lease.owner == owner.owner &&
          extra.lease.generation == owner.generation;
    }
    if (route == '/listening/studydeck-practice') {
      final owner = widget.ownerLease;
      return extra is OriginalListeningReviewLaunch &&
          lesson.id == extra.sourceId &&
          extra.isCurrent && owner != null &&
          identical(extra.lease.scope, owner.scope) &&
          extra.lease.owner == owner.owner &&
          extra.lease.generation == owner.generation;
    }
    if (route == '/grammar/lesson') {
      return extra is Map &&
          extra.length == 2 &&
          extra['lessonId'] == lesson.id &&
          extra['initialSubtopicIndex'] is int &&
          (extra['initialSubtopicIndex'] as int) >= 0;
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
