import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/storage/user_scope.dart';
import '../../../models/vocabulary_catalog.dart';
import '../../../services/entry_check_recommendation.dart';
import '../../../services/first_lesson_service.dart';
import '../../../services/reading_review_recommendation.dart';
import '../../../services/reference_practice_timebox_service.dart';
import '../../../services/learning_choice_service.dart';
import '../../../shared/widgets/learning_choice_consent_control.dart';
import '../../skills/speaking/models/speaking_model.dart';
import '../../skills/writing/models/writing_model.dart';
import '../../skills/writing/data/writing_task2_completion.dart';
import '../../../services/current_dictation_review_recommendation.dart';
import '../../../services/ipa_exact_review_recommendation.dart';
import '../../../shared/widgets/learning_ui.dart';
import '../../../shared/widgets/learn_hub.dart';
import '../../learning/vocabulary_topic_launch.dart';
import '../services/ai_rule_suggestion.dart';

/// Real ranked/rule suggestion with optional consent-bound model arbitration.
class AiRuleSuggestionPanel extends StatefulWidget {
  const AiRuleSuggestionPanel({
    super.key,
    required this.onCatalog,
    required this.onHome,
    this.loader,
    this.choiceService,
  });

  final VoidCallback onCatalog, onHome;
  final Future<AiRuleSuggestion> Function(UserLease)? loader;
  final LearningChoiceService? choiceService;

  // Allow the existing optional receipt (3 s) + fallback catalog (12 s)
  // budgets, with time for scoped preferences and ledger reads. A slow
  // private storage queue must not leave the learner permanently blocked.
  static const lookupTimeout = Duration(seconds: 20);

  @override
  State<AiRuleSuggestionPanel> createState() => _AiRuleSuggestionPanelState();
}

class _AiRuleSuggestionPanelState extends State<AiRuleSuggestionPanel> {
  final _scope = UserScope.instance;
  final _lease = UserScope.instance.capture();
  late final _choice = widget.choiceService ?? LearningChoiceService(_lease);
  bool _modelConsent = false;
  AiRuleSuggestion? _result;
  bool _busy = false;
  String? _message;
  int _request = 0;
  bool _returningToAi = false;
  int? _returnedRequest;
  bool _returnLookupScheduled = false;
  bool _navigationCovered = false;
  bool _navigationCompleted = false;
  Timer? _navigationWatchdog;

  @override
  void initState() {
    super.initState();
    _scope.addListener(_invalidate);
  }

  @override
  void dispose() {
    ++_request;
    _clearReturnRequest();
    _scope.removeListener(_invalidate);
    super.dispose();
  }

  void _invalidate() {
    if (!mounted || _lease.isCurrent) return;
    ++_request;
    _clearReturnRequest();
    setState(() {
      _busy = false;
      _result = null;
      _message = null;
    });
  }

  bool get _visible =>
      mounted && _lease.isCurrent && ModalRoute.of(context)?.isCurrent == true;

  bool _owns(int request) => _visible && request == _request;

  void _returnToAi() {
    if (!mounted || _lease.isCurrent || _returningToAi ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    // Release any original pushed route reservation before moving to the
    // AI tab. This action carries no data or parameters from the old owner.
    _returningToAi = true;
    final router = GoRouter.of(context);
    if (router.canPop()) router.pop();
    router.go('/ai');
  }

  Future<AiRuleSuggestion> _load({bool allowModel = true, String? pinnedModelChoice}) {
    _lease.validate();
    final loader = widget.loader;
    final lookup = loader == null ? loadAiRuleSuggestion(_lease,
        selector: allowModel && _modelConsent ? _choice : null,
        modelConsent: allowModel && _modelConsent,
        pinnedModelChoice: pinnedModelChoice) : loader(_lease);
    // Only read-only work is started. Future.timeout ignores late completion;
    // the next explicit retry obtains a fresh owner-scoped lookup.
    return lookup.timeout(AiRuleSuggestionPanel.lookupTimeout);
  }

  Future<void> _readSuggestion(int request) async {
    try {
      final result = await _load();
      if (_owns(request)) {
        final target = result.recommendation?.lesson.route;
        setState(() => _result = target != null && isBundledPracticeRoute(target)
            ? const AiRuleSuggestion()
            : result);
      }
    } on TimeoutException {
      if (_owns(request)) {
        setState(() => _message = 'Kiểm tra gợi ý quá lâu. Hãy thử lại.');
      }
    } catch (_) {
      if (_owns(request)) {
        setState(() => _message = 'Chưa đọc được dữ liệu gợi ý. Hãy thử lại.');
      }
    }
  }

  Future<void> _find() async {
    if (!_visible || _busy || _lease.owner == null) return;
    final request = ++_request;
    setState(() {
      _busy = true;
      _result = null;
      _message = null;
    });
    try {
      await _readSuggestion(request);
    } finally {
      if (mounted && _lease.isCurrent && request == _request) {
        setState(() => _busy = false);
      }
    }
  }

  bool _same(EntryCheckRecommendation shown, EntryCheckRecommendation fresh) {
    final a = shown.lesson, b = fresh.lesson;
    if (a.id != b.id || a.title != b.title || a.route != b.route ||
        shown.reason != fresh.reason || a.extra?.runtimeType != b.extra?.runtimeType) {
      return false;
    }
    final extraA = a.extra, extraB = b.extra;
    if (extraA is IpaExactReviewLaunch && extraB is IpaExactReviewLaunch) {
      return extraA.sameIdentity(extraB);
    }
    if (extraA is CurrentDictationReviewLaunch &&
        extraB is CurrentDictationReviewLaunch) {
      return extraA.sameIdentity(extraB);
    }
    if (extraA is Map && extraB is Map) {
      // Ranked reference targets are reconstructed from current catalogue.
      // Both callbacks still revalidate the original owner/source/receipt.
      if (shown.revalidateHybrid != null && fresh.revalidateHybrid != null &&
          extraA.length == 1 && extraB.length == 1) {
        if (a.route == '/writing/practice') {
          final first = extraA['prompt'], second = extraB['prompt'];
          if (first is WritingPrompt && second is WritingPrompt) {
            final fingerprint = writingTask2PromptFingerprint(first);
            return fingerprint != null &&
                fingerprint == writingTask2PromptFingerprint(second);
          }
        } else if (a.route == '/speaking/practice') {
          final first = extraA['topic'], second = extraB['topic'];
          if (first is SpeakingTopic && second is SpeakingTopic) {
            return ReferencePracticeTimeboxService.sameSpeakingTopic(first, second);
          }
        }
      }
      return mapEquals(extraA, extraB);
    }
    if (extraA is VocabularyTopicSummary && extraB is VocabularyTopicSummary) {
      return extraA.lessonId == extraB.lessonId &&
          extraA.collection == extraB.collection &&
          extraA.releaseDescription == extraB.releaseDescription &&
          extraA.cefrLevel == extraB.cefrLevel;
    }
    return true;
  }

  Future<void> _open(EntryCheckRecommendation shown) async {
    if (!_visible || _busy || _lease.owner == null ||
        !identical(_result?.recommendation, shown) ||
        isBundledPracticeRoute(shown.lesson.route)) {
      return;
    }
    final request = ++_request;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      // Re-run the exact rule and rights checks before accepting the tap.
      // Never route with data captured before an account or catalog change.
      final result = await _load(allowModel: false,
          pinnedModelChoice: shown.modelChoiceKey);
      if (!_owns(request) || !identical(_result?.recommendation, shown)) return;
      final fresh = result.recommendation;
      if (fresh != null && isBundledPracticeRoute(fresh.lesson.route)) {
        setState(() {
          _result = const AiRuleSuggestion();
          _message = 'Bài học hiện không khả dụng. Hãy kiểm tra lại.';
        });
        return;
      }
      if (fresh == null || !_same(shown, fresh)) {
        setState(() {
          _result = result;
          _message = 'Gợi ý đã thay đổi. Hãy xem lại trước khi mở bài.';
        });
        return;
      }
      final validateShown = shown.revalidateHybrid;
      final validateFresh = fresh.revalidateHybrid;
      if (validateShown != null || validateFresh != null) {
        // The old and new results may have the same public lesson ID but
        // different current source membership or latest receipt. Check both
        // ephemeral bindings; check the displayed result last, after reload.
        final freshReady =
            validateFresh != null && await validateFresh();
        if (!_owns(request) || !identical(_result?.recommendation, shown)) return;
        final shownReady = freshReady &&
            validateShown != null && await validateShown();
        if (!_owns(request) || !identical(_result?.recommendation, shown)) return;
        if (!shownReady) {
          setState(() {
            _result = null;
            _message = 'Gợi ý đã thay đổi. Hãy xem lại trước khi mở bài.';
          });
          return;
        }
      }
      setState(() => _result = result);
      final lesson = fresh.lesson;
      final launch = lesson.extra;
      if (launch is ReadingReviewLaunch) {
        // The fresh lookup can resolve the same Reading ID under a changed
        // public view. Revalidate the displayed view/receipt, not merely the
        // newly returned launch. The target receives no private route extra.
        final shownLaunch = shown.lesson.extra as ReadingReviewLaunch;
        final ready = await shownLaunch.revalidate();
        if (!_owns(request) || !shownLaunch.isCurrent || !launch.isCurrent ||
            !identical(_result?.recommendation, fresh)) {
          return;
        }
        if (!ready) {
          setState(() {
            _result = null;
            _message = 'Đề Reading hiện không khả dụng. Hãy thử lại.';
          });
          return;
        }
        // No private receipt or release/lease marker reaches the route.
        if (!mounted) return;
        _armReturnLookup(request);
        await context.push<void>(lesson.route);
      } else {
        if (!mounted) return;
        // Bind the original owner only to the transient route payload.
        // The recommendation itself retains its raw catalog identity so
        // eligibility/identity rechecks never compare or persist a lease.
        final extra = const {
                  '/grammar/lesson',
                  '/writing/practice',
                  '/writing/translation/practice',
                  '/listening/suggested',
                  '/speaking/practice',
                }.contains(lesson.route) &&
                launch is Map<String, dynamic>
            ? {...launch, 'launchLease': _lease}
            : lesson.route == '/ielts-topic' && launch is VocabularyTopicSummary
                ? VocabularyTopicLaunch(launch, _lease)
                : launch;
        _armReturnLookup(request);
        await context.push<void>(lesson.route, extra: extra);
      }
      if (mounted && _lease.isCurrent && request == _request &&
          _returnedRequest == request) {
        // An ordinary pop can complete before the parent route is current.
        // A loader replacement may instead retire or retain that Future.
        setState(() => _navigationCompleted = true);
      }
    } on TimeoutException {
      if (_owns(request)) {
        _clearReturnRequest();
        setState(() {
          _result = null;
          _message = 'Kiểm tra bài gợi ý quá lâu. Hãy kiểm tra lại.';
        });
      }
    } catch (_) {
      if (_owns(request)) {
        _clearReturnRequest();
        setState(() {
          _result = null;
          _message = 'Chưa mở được bài đã chọn. Hãy kiểm tra và thử lại.';
        });
      }
    } finally {
      if (mounted && _lease.isCurrent && request == _request &&
          _returnedRequest != request) {
        setState(() => _busy = false);
      }
    }
  }

  void _clearReturnRequest() {
    _navigationWatchdog?.cancel();
    _navigationWatchdog = null;
    _returnedRequest = null;
    _navigationCovered = false;
    _navigationCompleted = false;
  }

  void _armReturnLookup(int request) {
    // Arm before pushing, not when the original GoRouter Future resolves:
    // a vocabulary loader replaces its own page with the actual deck.
    _clearReturnRequest();
    setState(() {
      _returnedRequest = request;
      _result = null;
      _message = null;
    });
    _navigationWatchdog = Timer(AiRuleSuggestionPanel.lookupTimeout, () {
      // A one-shot fallback only for an unobserved visible return. It never
      // interrupts a covered lesson or starts a background lookup.
      if (!_owns(request) || _returnedRequest != request) return;
      _clearReturnRequest();
      ++_request;
      setState(() {
        _busy = false;
        _message = 'Chưa cập nhật được gợi ý. Hãy thử lại.';
      });
    });
  }

  void _scheduleReturnLookup(bool routeCurrent) {
    final request = _returnedRequest;
    if (request == null) return;
    if (!routeCurrent) {
      _navigationCovered = true;
      return;
    }
    if (_returnLookupScheduled ||
        (!_navigationCovered && !_navigationCompleted)) {
      return;
    }
    _returnLookupScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _returnLookupScheduled = false;
      if (!mounted || _returnedRequest != request || !_owns(request)) {
        return;
      }
      // Consume once and separate the fresh lookup from the original push
      // Future; a late completion can no longer clear/restart this request.
      _clearReturnRequest();
      final refresh = ++_request;
      setState(() {
        _busy = true;
        _result = null;
        _message = null;
      });
      unawaited(_finishReturnLookup(refresh));
    });
  }

  Future<void> _finishReturnLookup(int request) async {
    try {
      await _readSuggestion(request);
    } finally {
      if (mounted && _lease.isCurrent && request == _request) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // Register the route-current dependency even before a launch is armed.
    _scheduleReturnLookup(ModalRoute.isCurrentOf(context) == true);
    final type = Theme.of(context).textTheme;
    final result = _result;
    final suggestion = result?.recommendation;
    if (!_lease.isCurrent) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const LearningStatePanel(
            kind: LearningStateKind.sessionExpired,
            title: 'Phiên đăng nhập đã thay đổi',
            message: 'Quay lại không gian AI rồi mở lại gợi ý để dùng dữ liệu hiện tại.',
          ),
          const SizedBox(height: AppSpace.s8),
          FilledButton.icon(
            onPressed: _returnToAi,
            icon: const Icon(Icons.arrow_back_rounded),
            label: const Text('Về không gian AI', textAlign: TextAlign.center),
          ),
        ],
      );
    }
    final authorized = _lease.owner != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!authorized)
          const LearningStatePanel(
            kind: LearningStateKind.unauthorized,
            message: 'Đăng nhập để xem gợi ý theo thiết lập của bạn.',
          )
        else if (_busy)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: AppSpace.s12),
            child: Column(children: [
              LinearProgressIndicator(),
              SizedBox(height: AppSpace.s8),
              Text('Đang kiểm tra học liệu…', textAlign: TextAlign.center),
            ]),
          )
        else if (result?.priorityAction == true)
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(AppSpace.s16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Ưu tiên học tiếp hoặc ôn đến hạn',
                      style: type.titleMedium),
                  TextButton.icon(
                    onPressed: widget.onHome,
                    icon: const Icon(Icons.home_outlined),
                    label: const Text('Về Trang chủ'),
                  ),
                ],
              ),
            ),
          )
        else if (suggestion != null)
          _RecommendationCard(
            suggestion: suggestion,
            onOpen: () => _open(suggestion),
          )
        else if (result != null)
          const LearningStatePanel(
            kind: LearningStateKind.empty,
            message: 'Chưa tìm được bài phù hợp từ học liệu đang khả dụng.',
          )
        else if (_message == null)
          Text('Gợi ý theo mục tiêu và tiến độ học của bạn.',
              style: type.bodyLarge),
        if (authorized && _message != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpace.s8),
            child: Semantics(
              liveRegion: true,
              child: Text(_message!, style: type.bodyMedium),
            ),
          ),
        if (authorized && _choice.enabled)
          LearningChoiceConsentControl(service: _choice, busy: _busy,
              onChanged: (allowed) {
                if (!mounted || !_lease.isCurrent || allowed == _modelConsent) return;
                setState(() {
                  _modelConsent = allowed;
                  if (!allowed && _result?.recommendation?.modelChoiceKey != null) {
                    _result = null;
                  }
                });
              }),
        if (authorized && !_busy) ...[
          const SizedBox(height: AppSpace.s16),
          if (result == null && _message == null)
            FilledButton.icon(
              onPressed: _find,
              icon: const Icon(Icons.search_rounded),
              label: const Text('Tìm bài gợi ý', textAlign: TextAlign.center),
            )
          else
            OutlinedButton.icon(
              onPressed: _find,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Kiểm tra gợi ý lại',
                  textAlign: TextAlign.center),
            ),
        ],
        // Signed-in learners already have the Học tập tab. Keep a direct
        // public catalog exit only for guests, who cannot request a private
        // recommendation.
        if (!authorized) ...[
          const SizedBox(height: AppSpace.s8),
          FilledButton.icon(
            onPressed: widget.onCatalog,
            icon: const Icon(Icons.arrow_forward_rounded),
            label: const Text('Tự chọn học liệu', textAlign: TextAlign.center),
          ),
        ],
      ],
    );
  }
}


/// Presentation of the already resolved recommendation; the original title,
/// reason, and action callback remain the authoritative data. A reason can
/// include an observed score, but no score or remaining-question count is
/// derived from arbitrary display text.
class _RecommendationCard extends StatelessWidget {
  const _RecommendationCard({
    required this.suggestion,
    required this.onOpen,
  });

  final EntryCheckRecommendation suggestion;
  final VoidCallback onOpen;

  (String, IconData) _skill(FirstLessonSuggestion lesson) {
    final route = lesson.route;
    final extra = lesson.extra;
    if (route == '/ielts-topic' && extra is VocabularyTopicSummary) {
      return (extra.collection.isCefr ? 'Từ vựng CEFR' : 'Từ vựng IELTS',
          Icons.style_outlined);
    }
    if (route.startsWith('/grammar/')) {
      return ('Ngữ pháp', Icons.menu_book_outlined);
    }
    if (route.startsWith('/reading')) {
      return ('Đọc', Icons.article_outlined);
    }
    if (route == '/listening/ipa') {
      return ('Luyện âm IPA', Icons.record_voice_over_outlined);
    }
    if (route.startsWith('/dictation')) {
      return ('Chép chính tả', Icons.hearing_outlined);
    }
    if (route.startsWith('/listening')) {
      return ('Nghe', Icons.headphones_outlined);
    }
    if (route.startsWith('/speaking')) {
      return ('Nói', Icons.mic_none_rounded);
    }
    if (route.startsWith('/writing')) {
      return ('Viết', Icons.edit_note_outlined);
    }
    return ('Học liệu', Icons.menu_book_outlined);
  }

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final (label, icon) = _skill(suggestion.lesson);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text('Bài phù hợp nhất', style: type.titleLarge),
        ),
        const SizedBox(height: AppSpace.s12),
        DecoratedBox(
          decoration: LearnHub.surface(context, radius: AppRadius.card),
          child: Padding(
            padding: const EdgeInsets.all(AppSpace.s16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: LearnHub.surface(context,
                          color: LearnHub.sky, radius: 10, depth: 0),
                      child: Icon(icon, color: LearnHub.ink, size: 24),
                    ),
                    const SizedBox(width: AppSpace.s12),
                    Expanded(child: Text(label, style: type.titleMedium)),
                  ],
                ),
                const SizedBox(height: AppSpace.s12),
                Text(suggestion.lesson.title, style: type.titleLarge),
                const SizedBox(height: AppSpace.s8),
                Text(suggestion.reason, style: type.bodyMedium),
                const SizedBox(height: AppSpace.s16),
                FilledButton.icon(
                  onPressed: onOpen,
                  iconAlignment: IconAlignment.end,
                  icon: const Icon(Icons.arrow_forward_rounded),
                  label: const Text('Học ngay', textAlign: TextAlign.center),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
