import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../app/theme.dart';
import '../../../shared/widgets/learn_hub.dart';
import '../../../core/network/supabase_service.dart';
import '../../../core/storage/user_scope.dart';
import '../../../services/flashcard_progress_service.dart';
import '../../../services/roadmap_progress_service.dart';
import '../../../services/study_time_service.dart';
import '../../../services/study_activity_days_service.dart';
import '../../../shared/widgets/study_time_goal_progress.dart';
import '../../../services/user_service.dart';
import '../../../services/roadmap_preferences_service.dart';
import '../../../services/first_lesson_service.dart';
import '../../../services/entry_check_service.dart';
import '../../../services/recommendation_service.dart';
import '../../../services/entry_check_recommendation.dart';
import '../../../services/vocabulary_review_recommendation.dart';
import '../../../services/grammar_review_recommendation.dart';
import '../../../services/reading_review_recommendation.dart';
import '../../../services/original_dictation_review_recommendation.dart';
import '../../../services/original_grammar_review_recommendation.dart';
import '../../../services/original_listening_review_recommendation.dart';
import '../../../services/original_reading_typed_review_recommendation.dart';
import '../../../shared/utils/avatar_helper.dart';
import '../../../models/user_deck_progress.dart';
import '../../../models/vocabulary_catalog.dart';
import '../../learning/vocabulary_topic_launch.dart';
import '../../../shared/widgets/learning_ui.dart';
import '../../../shared/widgets/entry_check_shortcut.dart';
import '../widgets/home_situation_card.dart';
import '../widgets/home_needs_review_card.dart';
import '../widgets/home_daily_challenge_card.dart';
import '../../release_pilot/screens/release_pilot_hub.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _users = UserService();
  final _progress = FlashcardProgressService();
  final _roadmap = RoadmapProgressService();
  final _activityDays = StudyActivityDaysService();
  final _preferences = RoadmapPreferencesService();
  final _lease = UserScope.instance.capture();
  StreamSubscription<AuthState>? _subscription;
  GoRouter? _router;
  bool _visitedOtherTab = false;
  HomeSnapshot? _data;
  bool _loading = true;
  bool _error = false;
  int _version = 0;
  @override
  void initState() {
    super.initState();
    RoadmapPreferencesService.changes.addListener(_onRoadmapChanged);
    StudyTimeLedger.changes.addListener(_onStudyTimeChanged);
    _load();
    _subscription = SupabaseService.instance.auth.onAuthStateChange.listen((
      state,
    ) {
      if (state.event == AuthChangeEvent.userUpdated && _lease.isCurrent) {
        _load();
      }
    }, onError: (Object _) {});
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final router = GoRouter.of(context);
    if (identical(_router, router)) return;
    _router?.routerDelegate.removeListener(_onRouteChanged);
    _router = router;
    router.routerDelegate.addListener(_onRouteChanged);
    _onRouteChanged();
  }

  // Home's branch is retained by StatefulShellRoute.indexedStack. Reload on
  // returning from another primary tab so learning there is not invisible.
  void _onRouteChanged() {
    final path = _router?.routerDelegate.currentConfiguration.uri.path;
    if (path == null) return;
    if (path == '/' && _visitedOtherTab) {
      _visitedOtherTab = false;
      scheduleMicrotask(() {
        if (mounted &&
            _lease.isCurrent &&
            _router?.routerDelegate.currentConfiguration.uri.path == '/') {
          _load();
        }
      });
    } else if (['/learning', '/profile', '/ai']
        .any((tab) => path == tab || path.startsWith('$tab/'))) {
      _visitedOtherTab = true;
    }
  }

  void _onRoadmapChanged() {
    if (mounted && _lease.isCurrent) _load();
  }

  void _onStudyTimeChanged() {
    if (mounted && _lease.isCurrent &&
        _router?.routerDelegate.currentConfiguration.uri.path == '/') {
      _load();
    }
  }

  @override
  void dispose() {
    StudyTimeLedger.changes.removeListener(_onStudyTimeChanged);
    RoadmapPreferencesService.changes.removeListener(_onRoadmapChanged);
    _router?.routerDelegate.removeListener(_onRouteChanged);
    _subscription?.cancel();
    ++_version;
    super.dispose();
  }

  Future<void> _load() async {
    if (!_lease.isCurrent) return;
    final version = ++_version;
    setState(() {
      _loading = true;
      _error = false;
    });
    try {
      // Home's greeting and local metrics must not wait for remote profile
      // or recommendation requests.
      final presentation = await _users.localPresentation();
      final name = presentation['user_name'];
      final avatar = presentation['user_avatar'];
      final streak = (await _activityDays.load()).streak;
      final preferences = await _preferences.load();
      final roadmap = await _roadmap.getDailyGoalSummary(
        preferences: preferences,
        includeNextLesson: false,
      );
      // This is the locally saved due schedule, not a currently playable
      // queue. Resolve catalog access only on opening SM2. A failed strict
      // read is unknown; do not turn a corrupt schedule into a zero count.
      int? dueCount;
      try {
        dueCount = (await _progress.getGlobalDueFlashcardsSummary(strict: true))
            .totalDueCount;
      } on UserScopeException {
        rethrow;
      } catch (_) {
        // The rest of Home remains usable and the schedule can be retried.
      }
      if (!mounted || !_lease.isCurrent || version != _version) return;
      final decks = await _progress.getAllDeckProgress();
      final active =
          decks.values
              .where((d) =>
                  !const {'PERSONAL', 'SM2_REVIEW'}
                      .contains(d.deckId.toUpperCase()) &&
                  d.status == DeckStatus.inProgress)
              .toList()
            ..sort(
              (a, b) => (b.lastStudiedAt ?? DateTime(1970)).compareTo(
                a.lastStudiedAt ?? DateTime(1970),
              ),
            );
      final regular = active.firstOrNull;
      final personal = await _progress.getPersonalHomeResume();
      final candidate = personal.latest;
      final usePersonal = candidate != null &&
          (regular == null ||
              (candidate.viewedAt?.isAfter(
                      regular.lastStudiedAt ?? DateTime(1970)) ??
                  false));
      final personalChoice = regular == null &&
          !usePersonal &&
          personal.needsSelection &&
          !(dueCount != null && dueCount > 0);
      final entryCheck = await EntryCheckService().load().catchError(
            (_) => null,
          );
      final priority = preferences.surveyPriority;
      final goal = preferences.goal;
      if (!mounted || !_lease.isCurrent || version != _version) return;
      final hasImmediateAction = regular != null ||
          usePersonal || personalChoice || (dueCount ?? 0) > 0;
      HomeSnapshot snapshot(
        EntryCheckRecommendation? suggestion, {
        bool findingSuggestion = false,
        EntryCheckRecommendation? reviewRecommendation,
        HomeReviewState reviewState = HomeReviewState.unavailable,
      }) =>
          HomeSnapshot(
            name: name,
            avatar: avatar,
            goal: goal,
            warmup: entryCheck?.isComplete != true &&
                (goal == null || goal.trim().isEmpty) &&
                preferences.skills.isEmpty &&
                preferences.minutes == null,
            streak: streak,
            roadmap: roadmap,
            suggestionLoading: findingSuggestion,
            reviewRecommendation: reviewRecommendation,
            reviewState: reviewState,
            firstLesson: suggestion?.lesson,
            entryCheckReason: suggestion?.reason,
            entryCheckAvailable: entryCheck != null && !entryCheck.isComplete,
            dueCount: dueCount,
            ownerLease: _lease,
            continuingDeck: usePersonal ? 'PERSONAL' : regular?.deckId,
            continuingIndex:
                candidate != null && usePersonal
                    ? candidate.index
                    : (regular?.lastStudiedIndex ?? 0),
            personalResume: usePersonal ? candidate : null,
            personalChoiceRequired: personalChoice,
          );

      // Render the learner's real local state immediately. Recommendation is
      // optional: the catalog remains usable while a remote read is pending.
      setState(() {
        _data = snapshot(
          null,
          findingSuggestion: !hasImmediateAction,
          reviewState: hasImmediateAction
              ? HomeReviewState.deferred
              : HomeReviewState.loading,
        );
        _loading = false;
      });
      if (hasImmediateAction) return;

      EntryCheckRecommendation? suggestion;
      EntryCheckRecommendation? practiceCandidate;
      try {
        suggestion = await RecommendationService(
          practiceReviewWithListening: (allowed, allowGrammar, allowReading, allowDictation, allowListening) async {
            final candidate = await VocabularyReviewRecommendation(decks: decks)
                .suggest(
              allowed,
              grammar: allowGrammar ? GrammarReviewRecommendation() : null,
              reading: allowReading ? ReadingReviewRecommendation() : null,
              dictation: allowDictation ? OriginalDictationReviewRecommendation() : null,
              listening: allowListening ? OriginalListeningReviewRecommendation() : null,
            );
            if (mounted && _lease.isCurrent && version == _version) {
              practiceCandidate = candidate;
            }
            return candidate;
          },
        ).suggest(
          entryCheck: entryCheck,
          priority: priority,
          goal: goal,
          studyMinutes: preferences.minutes,
          remainingMinutes: roadmap.studyTime.remainingMinutes,
          roadmapSkills: preferences.savedSkills,
          hasContinuing: regular != null || usePersonal || personalChoice,
          // Only a known positive saved schedule takes review priority.
          dueCount: dueCount ?? 0,
        );
      } catch (_) {
        // Missing optional evidence does not hide Home or its catalog CTA.
      }
      if (!mounted || !_lease.isCurrent || version != _version) return;
      // A practice lookup can complete after RecommendationService's total
      // deadline. Only publish the exact candidate the resolver accepted.
      // A null result can also mean timeout, drift or an unreadable history;
      // never turn it into a verified empty history.
      final review = identical(suggestion, practiceCandidate)
          ? practiceCandidate
          : null;
      setState(() => _data = snapshot(
            suggestion,
            reviewRecommendation: review,
            reviewState: review == null
                ? HomeReviewState.unavailable
                : HomeReviewState.available,
          ));
    } catch (_) {
      if (mounted && _lease.isCurrent && version == _version) {
        setState(() => _error = true);
      }
    } finally {
      if (mounted && _lease.isCurrent && version == _version) {
        setState(() => _loading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) => LearningPage(
        title: 'Trang chủ',
        showAppBar: false,
        onRefresh: _load,
        children: _loading
            ? [
                LearningStatePanel(
                  kind: _data == null
                      ? LearningStateKind.loading
                      : LearningStateKind.refreshing,
                ),
              ]
            : _error
                ? [
                    LearningStatePanel(
                        kind: LearningStateKind.error, onRetry: _load)
                  ]
                : _data == null
                    ? [const LearningStatePanel(kind: LearningStateKind.empty)]
                    : [HomeFoundation(data: _data!, onActivityReturned: _load)],
      );
}

class HomeSnapshot {
  const HomeSnapshot({
    this.name,
    this.avatar,
    this.goal,
    this.warmup = false,
    required this.streak,
    required this.roadmap,
    required this.dueCount,
    this.ownerLease,
    this.continuingDeck,
    this.personalResume,
    this.personalChoiceRequired = false,
    this.firstLesson,
    this.suggestionLoading = false,
    this.reviewRecommendation,
    this.reviewState = HomeReviewState.unavailable,
    this.entryCheckReason,
    this.entryCheckAvailable = false,
    this.continuingIndex = 0,
  });
  final String? name;
  final String? avatar, goal;
  final bool warmup;
  final int streak;
  final RoadmapDailyGoalSummary roadmap;
  /// Locally saved schedule count (null = unavailable), never a count of
  /// cards that are currently eligible to open.
  final int? dueCount;
  final UserLease? ownerLease;
  final String? continuingDeck;
  final PersonalDeckResume? personalResume;
  final bool personalChoiceRequired;
  final int continuingIndex;
  final FirstLessonSuggestion? firstLesson;
  final bool suggestionLoading;
  final EntryCheckRecommendation? reviewRecommendation;
  final HomeReviewState reviewState;
  final String? entryCheckReason;
  final bool entryCheckAvailable;
}

class HomeFoundation extends StatefulWidget {
  const HomeFoundation({
    super.key,
    required this.data,
    this.onActivityReturned,
  });
  final HomeSnapshot data;
  final Future<void> Function()? onActivityReturned;

  @override
  State<HomeFoundation> createState() => _HomeFoundationState();
}

class _HomeFoundationState extends State<HomeFoundation> {
  HomeSnapshot get data => widget.data;
  Future<void> Function()? get onActivityReturned => widget.onActivityReturned;
  // One learner activity per Home instance, including competing shortcuts.
  // A second tap can arrive before the pushed route has painted.
  bool _openingActivity = false;
  bool _openingPersonal = false;
  bool _openingReadingReview = false;
  bool _retryingDue = false;

  Future<void> _runActivity(Future<void> Function() open) async {
    if (!mounted || _openingActivity || data.ownerLease?.isCurrent == false) {
      return;
    }
    _openingActivity = true;
    try {
      await open();
    } finally {
      _openingActivity = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (data.ownerLease?.isCurrent == false) {
      return const LearningStatePanel(kind: LearningStateKind.loading);
    }
    final r = data.roadmap;
    final type = Theme.of(context).textTheme;
    final hour = DateTime.now().hour;
    final greeting = hour < 12
        ? 'Chào buổi sáng'
        : hour < 18
            ? 'Chào buổi chiều'
            : 'Chào buổi tối';
    final name = data.name?.trim();
    final image = AvatarHelper.imageProvider(data.avatar);
    final hasContinuing = data.continuingDeck != null;
    final savedDue = data.dueCount;
    final hasReview = savedDue != null && savedDue > 0;
    final dueUnknown = savedDue == null;
    final personalChoice =
        !hasContinuing && !hasReview && data.personalChoiceRequired;
    final firstLesson =
        !hasContinuing && !hasReview && !personalChoice ? data.firstLesson : null;
    final launch = firstLesson?.extra;
    // Bind a displayed lesson to the same owner generation as its Home data.
    final lessonOwner = data.ownerLease ?? UserScope.instance.capture();
    final readingReview = launch is ReadingReviewLaunch ? launch : null;
    final listeningReview = launch is OriginalListeningReviewLaunch ? launch : null;
    final typedReadingReview = launch is OriginalReadingTypedReviewLaunch ? launch : null;
    final dictationReview = launch is OriginalDictationReviewLaunch ? launch : null;
    final grammarReview = launch is OriginalGrammarReviewLaunch ? launch : null;
    final primaryAction = hasContinuing
        ? 'Học tiếp'
        : hasReview
            ? 'Ôn ngay'
            : personalChoice
                ? 'Chọn bộ thẻ'
                : readingReview != null
                    ? (_openingReadingReview ? 'Đang kiểm tra…' : 'Luyện lại đề')
                    : typedReadingReview != null
                        ? 'Luyện lại bài đọc'
                    : grammarReview != null
                        ? 'Luyện lại ngữ pháp'
                    : dictationReview != null
                        ? 'Chép chính tả lại'
                    : listeningReview != null
                        ? 'Luyện lại bài nghe'
                        : firstLesson != null
                            ? 'Học bài này'
                            : 'Chọn bài';
    final showReviewShortcut = hasContinuing || !hasReview;

    Future<void> openPersonal() async {
      if (_openingPersonal) return;
      final selected = data.personalResume;
      if (selected != null && !selected.lease.isCurrent) return;
      _openingPersonal = true;
      try {
        final current = selected == null
            ? null
            : await FlashcardProgressService()
                .resolvePersonalHomeResume(selected.deckId);
        if (!context.mounted ||
            selected?.lease.isCurrent == false ||
            GoRouter.of(context).routerDelegate.currentConfiguration.uri.path !=
                '/') {
          return;
        }
        if (current == null) {
          // The exact checkpoint may have expired or the deck was deleted.
          // Never fall through to a mixed PERSONAL session with a stale index.
          await context.push('/personal-decks');
        } else {
          await context.push('/flashcard-review', extra: {
            'level': 'PERSONAL',
            'personalDeckId': current.deckId,
            'personalLease': current.lease,
            'levelTitle': current.title,
            'customWords': current.words,
            'mode': 'study',
            'startIndex': current.index,
          });
        }
        if (context.mounted) await onActivityReturned?.call();
      } on UserScopeException {
        // The captured account is no longer current.
      } catch (_) {
        if (context.mounted && selected?.lease.isCurrent != false) {
          ScaffoldMessenger.maybeOf(context)?.showSnackBar(const SnackBar(
            content: Text('Chưa đọc được bộ thẻ. Vui lòng thử lại.'),
          ));
        }
      } finally {
        _openingPersonal = false;
      }
    }

    Future<void> openCards({required bool due}) async {
      // Carry the original owner generation, not the owner at route mount.
      // A pending push can outlive logout or a switch back to the same user.
      final sourceLease = data.ownerLease ?? UserScope.instance.capture();
      if (!sourceLease.isCurrent) return;
      if (!due && data.continuingDeck == 'PERSONAL') {
        await openPersonal();
        return;
      }
      await context.push(
        '/flashcard-review',
        extra: {
          'level': due ? 'SM2_REVIEW' : data.continuingDeck!,
          'levelTitle': due ? 'Ôn đến hạn' : 'Bộ ${data.continuingDeck}',
          'mode': due ? 'smart_review' : 'study',
          'startIndex': due ? 0 : data.continuingIndex,
          'sourceLease': sourceLease,
        },
      );
      if (context.mounted && sourceLease.isCurrent) {
        await onActivityReturned?.call();
      }
    }

    Future<void> retryDue() async {
      if (_retryingDue || data.ownerLease?.isCurrent == false ||
          onActivityReturned == null) {
        return;
      }
      setState(() => _retryingDue = true);
      try {
        await onActivityReturned?.call();
      } finally {
        if (mounted) setState(() => _retryingDue = false);
      }
    }

    Future<void> openReadingReview(ReadingReviewLaunch launch,
        FirstLessonSuggestion lesson) async {
      if (_openingReadingReview || !launch.isCurrent) return;
      setState(() => _openingReadingReview = true);
      try {
        final ready = await launch.revalidate();
        if (!context.mounted ||
            !launch.isCurrent ||
            !identical(data.firstLesson?.extra, launch) ||
            data.continuingDeck != null ||
            (data.dueCount ?? 0) > 0 ||
            data.personalChoiceRequired ||
            GoRouter.of(context).routerDelegate.currentConfiguration.uri.path !=
                '/') {
          return;
        }
        if (!ready) {
          ScaffoldMessenger.maybeOf(context)?.showSnackBar(const SnackBar(
            content: Text('Đề Reading hiện không khả dụng. Vui lòng thử lại.'),
          ));
          await onActivityReturned?.call();
          return;
        }
        // The existing Reading destination rechecks catalog and full exam
        // access before allowing a learner to explicitly begin. No receipt,
        // score or launch lease is sent as route data.
        await context.push(lesson.route);
        if (context.mounted) await onActivityReturned?.call();
      } finally {
        if (mounted) setState(() => _openingReadingReview = false);
      }
    }

    Future<void> startLearning() async {
      if (data.ownerLease?.isCurrent == false) return;
      if (hasContinuing) {
        await openCards(due: false);
      } else if (hasReview) {
        await openCards(due: true);
      } else if (personalChoice) {
        await openPersonal();
      } else if (firstLesson != null && readingReview != null) {
        await openReadingReview(readingReview, firstLesson);
      } else if (firstLesson != null && typedReadingReview != null) {
        if (!lessonOwner.isCurrent || !typedReadingReview.isCurrent ||
            !identical(lessonOwner.scope, typedReadingReview.lease.scope) ||
            lessonOwner.owner != typedReadingReview.lease.owner ||
            lessonOwner.generation != typedReadingReview.lease.generation ||
            firstLesson.id != OriginalReadingTypedReviewLaunch.resourceId ||
            firstLesson.route != '/reading/studydeck-typed-practice' ||
            !identical(data.firstLesson, firstLesson) ||
            data.continuingDeck != null || (data.dueCount ?? 0) > 0 ||
            data.personalChoiceRequired ||
            GoRouter.of(context).routerDelegate.currentConfiguration.uri.path != '/') {
          return;
        }
        await context.push(firstLesson.route, extra: typedReadingReview);
        if (context.mounted && lessonOwner.isCurrent) {
          await onActivityReturned?.call();
        }
      } else if (firstLesson != null && grammarReview != null) {
        if (!lessonOwner.isCurrent || !grammarReview.isCurrent ||
            !identical(lessonOwner.scope, grammarReview.lease.scope) ||
            lessonOwner.owner != grammarReview.lease.owner ||
            lessonOwner.generation != grammarReview.lease.generation ||
            firstLesson.id != grammarReview.sectionId ||
            firstLesson.route != '/grammar/studydeck-practice' ||
            !identical(data.firstLesson, firstLesson) ||
            data.continuingDeck != null || (data.dueCount ?? 0) > 0 ||
            data.personalChoiceRequired ||
            GoRouter.of(context).routerDelegate.currentConfiguration.uri.path != '/') {
          return;
        }
        await context.push(firstLesson.route, extra: grammarReview);
        if (context.mounted && lessonOwner.isCurrent) {
          await onActivityReturned?.call();
        }
      } else if (firstLesson != null && dictationReview != null) {
        if (!lessonOwner.isCurrent || !dictationReview.isCurrent ||
            !identical(lessonOwner.scope, dictationReview.lease.scope) ||
            lessonOwner.owner != dictationReview.lease.owner ||
            lessonOwner.generation != dictationReview.lease.generation ||
            firstLesson.id != dictationReview.exerciseId ||
            firstLesson.route != '/dictation/studydeck-practice' ||
            !identical(data.firstLesson, firstLesson) ||
            data.continuingDeck != null || (data.dueCount ?? 0) > 0 ||
            data.personalChoiceRequired ||
            GoRouter.of(context).routerDelegate.currentConfiguration.uri.path != '/') {
          return;
        }
        await context.push(firstLesson.route, extra: dictationReview);
        if (context.mounted && lessonOwner.isCurrent) {
          await onActivityReturned?.call();
        }
      } else if (firstLesson != null && listeningReview != null) {
        // Retained CTA callbacks may outlive a newer Home recommendation or
        // newly due/resumable cards. Revalidate the displayed owner and state;
        // the destination then rechecks the exact latest Listening receipt.
        if (!lessonOwner.isCurrent || !listeningReview.isCurrent ||
            !identical(lessonOwner.scope, listeningReview.lease.scope) ||
            lessonOwner.owner != listeningReview.lease.owner ||
            lessonOwner.generation != listeningReview.lease.generation ||
            firstLesson.id != listeningReview.sourceId ||
            firstLesson.route != '/listening/studydeck-practice' ||
            !identical(data.firstLesson, firstLesson) ||
            data.continuingDeck != null || (data.dueCount ?? 0) > 0 ||
            data.personalChoiceRequired ||
            GoRouter.of(context).routerDelegate.currentConfiguration.uri.path != '/') {
          return;
        }
        await context.push(firstLesson.route, extra: listeningReview);
        if (context.mounted && lessonOwner.isCurrent) {
          await onActivityReturned?.call();
        }
      } else if (firstLesson != null) {
        if (!lessonOwner.isCurrent ||
            !identical(data.firstLesson, firstLesson)) {
          return;
        }
        final extra = firstLesson.extra;
        await context.push(
          firstLesson.route,
          extra: firstLesson.route == '/grammar/lesson' && extra is Map
              ? {...extra, 'launchLease': lessonOwner}
              : firstLesson.route == '/ielts-topic' &&
                      extra is VocabularyTopicSummary
                  ? VocabularyTopicLaunch(extra, lessonOwner)
                  : extra,
        );
        if (context.mounted && lessonOwner.isCurrent) {
          await onActivityReturned?.call();
        }
      } else {
        context.go('/learning');
      }
    }

    final colors = AppColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LearningPageHeader(
          eyebrow: greeting,
          title: 'Xin chào, ${name?.isNotEmpty == true ? name : 'bạn'}!',
          action: IconButton(
            tooltip: 'Cài đặt',
            onPressed: () => context.push('/settings'),
            icon: CircleAvatar(
              radius: AppDimensions.avatarMedium / 2,
              backgroundColor: colors.surfaceContainerHighest,
              backgroundImage: image,
              child: image == null
                  ? Text(
                      name?.isNotEmpty == true
                          ? name!.characters.first.toUpperCase()
                          : 'S',
                      style: type.titleMedium!.copyWith(
                        color: colors.onSurface,
                      ),
                    )
                  : null,
            ),
          ),
        ),
        const ReleasePilotShortcut(),
        const SizedBox(height: AppSpace.s20),
        DecoratedBox(
          decoration: LearnHub.surface(context, depth: 5, radius: 20),
          child: Padding(
            padding: const EdgeInsets.all(AppSpace.s20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: AppSpace.s8,
                  runSpacing: AppSpace.s8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(AppSpace.s8),
                      decoration: BoxDecoration(
                        color: LearnHub.gold,
                        borderRadius: BorderRadius.circular(AppRadius.small),
                      ),
                      child: const Icon(
                        Icons.wb_sunny_outlined,
                        color: LearnHub.ink,
                        size: 20,
                      ),
                    ),
                    Text(
                      'Hôm nay học gì?',
                      style: type.labelLarge!.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpace.s16),
                Text(
                  hasContinuing
                      ? 'Tiếp tục bộ thẻ đang học'
                      : hasReview
                          ? 'Kiểm tra thẻ đến hạn'
                          : personalChoice
                              ? 'Tiếp tục một bộ thẻ cá nhân'
                              : firstLesson != null && data.warmup &&
                                      readingReview == null && typedReadingReview == null &&
                                      dictationReview == null && grammarReview == null
                                  ? 'Thử một bài khởi động'
                                  : firstLesson?.title ??
                                      'Tự chọn bài trong Học tập',
                  style: type.headlineSmall!.copyWith(color: colors.onSurface),
                ),
                const SizedBox(height: AppSpace.s8),
                Text(
                  hasContinuing
                      ? '${data.personalResume?.title ?? 'Bộ ${data.continuingDeck}'} · Tiếp nối từ vị trí đã lưu.'
                      : hasReview
                          ? '$savedDue thẻ đến hạn đã lưu. Ứng dụng kiểm tra thẻ nào có thể ôn khi bạn mở.'
                          : personalChoice
                              ? 'Chọn đúng bộ thẻ để tiếp tục.'
                              : data.suggestionLoading
                                  ? 'Đang tìm bài phù hợp. Bạn vẫn có thể tự chọn bài.'
                                  : data.entryCheckReason ??
                                  (firstLesson != null
                                      ? 'Bắt đầu với một bài học trong thư viện.'
                                      : 'Khám phá học liệu và chọn nội dung bạn muốn học.'),
                  style: type.bodyMedium!.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                if (data.goal?.trim().isNotEmpty == true ||
                    r.studyTime.goalMinutes != null) ...[
                  const SizedBox(height: AppSpace.s16),
                  Wrap(
                    spacing: AppSpace.s8,
                    runSpacing: AppSpace.s8,
                    children: [
                      if (data.goal?.trim().isNotEmpty == true)
                        _HomeLabel(
                          icon: Icons.track_changes_outlined,
                          text: data.goal!,
                        ),
                      if (r.studyTime.goalMinutes != null)
                        _HomeLabel(
                          icon: Icons.schedule_outlined,
                          text: '${r.timeGoalLabel}/ngày',
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: AppSpace.s20),
                HubAction(primaryAction,
                    onPressed: () => _runActivity(startLearning)),
                if (!hasContinuing && !hasReview && firstLesson != null) ...[
                  const SizedBox(height: 12),
                  HubAction(
                    'Tự chọn bài',
                    secondary: true,
                    onPressed: () => context.go('/learning'),
                  ),
                ],
              ],
            ),
          ),
        ),
        const LearningSection('Hôm nay của bạn'),
        DecoratedBox(
          decoration: LearnHub.surface(context),
          child: Padding(
            padding: const EdgeInsets.all(AppSpace.s16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                StudyTimeGoalProgress(time: r.studyTime),
                const SizedBox(height: AppSpace.s12),
                _HomeMetrics(
                  children: [
                    _HomeMetric(
                      icon: Icons.task_alt_rounded,
                      color: LearnHub.ink,
                      backgroundColor: LearnHub.mint,
                      value: '${r.completedLessons} bài',
                      label: 'Bài ngữ pháp hôm nay',
                    ),
                    _HomeMetric(
                      icon: Icons.local_fire_department_outlined,
                      color: LearnHub.ink,
                      backgroundColor: LearnHub.gold,
                      value: '${data.streak} ngày',
                      label: 'Chuỗi ngày học',
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const LearningSection('Tiếp nối việc học'),
        _HomeShortcutGroup(
          showReviewShortcut: showReviewShortcut,
          review: (stacked) => HubTile(
            icon: Icons.style_outlined,
            title: hasReview
                ? '$savedDue thẻ đến hạn đã lưu'
                : dueUnknown
                    ? 'Chưa đọc được lịch ôn'
                    : 'Chưa có thẻ đến hạn',
            description: hasReview
                ? 'Kiểm tra thẻ có thể ôn khi mở.'
                : dueUnknown
                    ? 'Chạm để thử lại.'
                    : 'Trên thiết bị này',
            tint: LearnHub.mint,
            stacked: stacked,
            onTap: hasReview
                ? () => _runActivity(() => openCards(due: true))
                : dueUnknown && !_retryingDue && onActivityReturned != null
                    ? retryDue
                    : null,
          ),
          entryCheck: (stacked) => EntryCheckShortcut(
            homeStyle: true,
            stacked: stacked,
            onReturned: onActivityReturned,
          ),
        ),
        const SizedBox(height: AppSpace.s16),
        HomeSituationCard(onOpen: _runActivity),
        const SizedBox(height: AppSpace.s16),
        HomeNeedsReviewCard(
          state: data.reviewState,
          ownerLease: data.ownerLease,
          recommendation: data.reviewRecommendation,
          primaryLesson: firstLesson,
          onOpen: _runActivity,
          onReturned: onActivityReturned,
        ),
        const SizedBox(height: AppSpace.s16),
        HomeDailyChallengeCard(
          ownerLease: lessonOwner,
          onOpen: _runActivity,
        ),
      ],
    );
  }
}

/// Equal-width, equal-height pairs. Long labels stay content-sized; switch to
/// a single column instead of squeezing accessibility-scaled text.
class _HomeShortcutGroup extends StatelessWidget {
  const _HomeShortcutGroup({
    required this.showReviewShortcut,
    required this.review,
    required this.entryCheck,
  });

  final bool showReviewShortcut;
  final Widget Function(bool stacked) review, entryCheck;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
          final paired = showReviewShortcut &&
              constraints.maxWidth >= 272 &&
              constraints.maxWidth / scale >= 272 &&
              scale <= 1.15;
          final children = [
            if (showReviewShortcut) review(paired),
            entryCheck(paired),
          ];
          if (!paired) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < children.length; i++) ...[
                  if (i > 0) const SizedBox(height: AppSpace.s12),
                  ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 84),
                    child: children[i],
                  ),
                ],
              ],
            );
          }
          return IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < children.length; i++) ...[
                  if (i > 0) const SizedBox(width: AppSpace.s12),
                  Expanded(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 144),
                      child: children[i],
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      );
}

/// Keep the two metrics in a balanced row at regular text size. Let content
/// expand vertically at higher accessibility scaling.
class _HomeMetrics extends StatelessWidget {
  const _HomeMetrics({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
          if (constraints.maxWidth / scale < 232) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                children.first,
                const SizedBox(height: AppSpace.s12),
                children.last,
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: children.first),
              const SizedBox(width: AppSpace.s12),
              Expanded(child: children.last),
            ],
          );
        },
      );
}

class _HomeLabel extends StatelessWidget {
  const _HomeLabel({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.s12,
        vertical: AppSpace.s8,
      ),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(AppRadius.small),
      ),
      child: Text.rich(
        TextSpan(
          children: [
            WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: Icon(icon, size: 16, color: colors.onSurfaceVariant),
            ),
            TextSpan(text: '  $text'),
          ],
        ),
        style: Theme.of(context)
            .textTheme
            .labelMedium!
            .copyWith(color: colors.onSurfaceVariant),
      ),
    );
  }
}

class _HomeMetric extends StatelessWidget {
  const _HomeMetric({
    required this.icon,
    required this.value,
    required this.label,
    required this.color,
    required this.backgroundColor,
  });
  final IconData icon;
  final String value;
  final String label;
  final Color color;
  final Color backgroundColor;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(AppSpace.s4),
              decoration: BoxDecoration(
                color: backgroundColor,
                borderRadius: BorderRadius.circular(AppRadius.small),
              ),
              child: Icon(icon, color: color, size: 20),
            ),
            const SizedBox(width: AppSpace.s8),
            Expanded(child: Text(value, style: type.titleMedium)),
          ],
        ),
        const SizedBox(height: AppSpace.s4),
        Text(label, style: type.bodySmall),
      ],
    );
  }
}
