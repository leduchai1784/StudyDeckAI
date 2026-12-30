import '../../../core/widgets/custom_loading.dart';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/storage/user_scope.dart';
import '../../../core/storage/user_scoped_storage.dart';
import '../../../models/edu_word.dart';
import '../../learning/topic_flashcard_entry.dart';
import '../../../models/material_progress.dart';
import '../../../models/roadmap_section_progress.dart';
import '../../../services/cloud_learning_catalog.dart';
import '../../../services/grammar_study_checkpoint_repository.dart';
import '../../../services/entry_check_recommendation.dart';
import '../../../services/practice_review_deadline.dart';
import '../../../services/reading_review_recommendation.dart';
import '../../../services/reference_practice_timebox_service.dart';
import '../../../services/hybrid_next_action_recommendation.dart';
import '../../../services/learning_choice_service.dart';
import '../../../shared/widgets/learning_choice_consent_control.dart';
import '../../../services/grammar_timebox_service.dart';
import '../../../services/grammar_nouns_path_service.dart';
import '../../../services/grammar_nouns_assessment_service.dart';
import '../../../services/agent_grammar_review_service.dart';
import '../../../services/material_progress_repository.dart';
import '../../../services/study_plan_service.dart';
import '../../../services/study_time_service.dart';
import '../../../services/vocabulary_practice_timebox_service.dart';
import '../../../services/roadmap_preferences_service.dart';
import '../../../services/roadmap_progress_service.dart';
import '../../../shared/widgets/learning_ui.dart';
import '../../../shared/widgets/material_progress_widgets.dart';
import '../../../shared/widgets/study_time_goal_progress.dart';
import '../../../shared/widgets/preferred_skills_picker.dart';
import '../widgets/agent_nouns_path_timeline.dart';

/// Profile's progress center. Learning remains the content discovery surface.
class MaterialRoadmapScreen extends StatefulWidget {
  const MaterialRoadmapScreen({
    super.key,
    this.module,
    this.activityId,
    this.repository,
    this.planGrammarLoader,
    this.grammarCheckpointLoader,
    this.nounsPathService,
    this.agentFocused = false,
    this.launchLease,
  }) : assert(!agentFocused || (module == null && activityId == null));
  final bool agentFocused;
  final UserLease? launchLease;
  final MaterialModule? module;
  final String? activityId;
  final MaterialProgressRepository? repository;
  final Future<List<StudyPlanLesson>> Function()? planGrammarLoader;
  final Future<GrammarStudyCheckpoint?> Function()? grammarCheckpointLoader;
  final GrammarNounsPathService? nounsPathService;
  @override
  State<MaterialRoadmapScreen> createState() => _MaterialRoadmapScreenState();
}

class _MaterialRoadmapScreenState extends State<MaterialRoadmapScreen> {
  late final _repo = widget.repository ?? MaterialProgressRepository(
      currentCatalogOnly: true,
      // Only the explicit Roadmap overview requests the same bounded, fresh
      // Forecast source verification as Profile. Agent and details do not.
      freshSpeakingCoverage: !widget.agentFocused && widget.module == null,
      );
  late final _lease = widget.launchLease ?? UserScope.instance.capture();
  late final _choice = LearningChoiceService(_lease);
  bool _modelConsent = false;
  Future<bool> Function()? _referenceModelValidator;
  MaterialProgressSnapshot? _data;
  MaterialActivity? _detailActivity;
  Set<int> _detailAnsweredIds = {};
  Map<String, dynamic>? _topic;
  String? _error, _topicError;
  bool _loading = true, _opening = false, _showAll = false, _materials = false;
  bool _focusedRouteOpening = false;
  bool _catalogRouteOpening = false;
  late final _preferences = RoadmapPreferencesService();
  late final GrammarNounsPathService? _nounsPath = !widget.agentFocused
      ? null
      : widget.nounsPathService ??
          ((kReleaseMode || (widget.repository == null &&
              widget.planGrammarLoader == null &&
              widget.grammarCheckpointLoader == null))
            ? GrammarNounsPathService(storage: UserScopedStorage(scope: _lease.scope))
            : null);
  GrammarNounsPath? _heldPath;
  String? _pathPreferenceKey;
  bool _heldUnavailable = false, _heldNominationPending = false;
  static const _labels = RoadmapPreferencesService.skillLabels;
  static const _goals = RoadmapPreferencesService.goals;
  static const _minutes = RoadmapPreferencesService.durations;
  RoadmapProgressSnapshot? _counts;
  String? _goal;
  int _duration = 10;
  bool _durationSelected = false;
  Set<String> _skills = {};
  // An explicitly saved empty set clears priority restrictions. It is not
  // the same as an unset field that can still use a historical goal fallback.
  bool _skillsExplicitlySaved = false;
  StudyPlan? _studyPlan;
  DailyStudyTime? _agentMeasuredTime;
  String? _agentMeasuredDay;
  int _agentTimeRequest = 0;
  bool _extraPlan = false;
  ({GrammarStudyCheckpoint checkpoint, int minutes})? _grammarSession;
  ({GrammarTimeboxTarget target, int minutes})? _grammarTimebox;
  ({AgentGrammarReviewLaunch target, int minutes})? _grammarReview;
  ({VocabularyTimeboxTarget target, int minutes})? _vocabularySession;
  ({EntryCheckRecommendation recommendation, int minutes})? _readingSession;
  ({ReferencePracticeTimeboxTarget target, int minutes})? _referenceSession;
  bool _planning = false;
  bool _readingDue = false;
  bool _planCatalogUnavailable = false;
  int _planVersion = 0;
  String _query = '';
  int _request = 0, _filter = 0;

  @override
  void initState() {
    super.initState();
    UserScope.instance.addListener(_scopeChanged);
    if (widget.agentFocused) StudyTimeLedger.changes.addListener(_onAgentTimeChanged);
    if (widget.agentFocused && _lease.owner == null) {
      _loading = false;
    } else {
      _load();
    }
  }

  void _scopeChanged() {
    if (mounted && !_lease.isCurrent) {
      setState(() {
        ++_request;
        _clearStudyPlan();
        _data = null;
        _heldPath = null;
        _heldUnavailable = false;
        _pathPreferenceKey = null;
        ++_agentTimeRequest;
        _agentMeasuredTime = null;
        _agentMeasuredDay = null;
        _counts = null;
        _detailActivity = null;
        _detailAnsweredIds = {};
        _topic = null;
        _loading = false;
      });
    }
  }

  Future<void> _onAgentTimeChanged() async {
    if (!mounted || !_lease.isCurrent || _lease.owner == null ||
        _loading || ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    final request = ++_agentTimeRequest;
    final ledger = StudyTimeLedger(scope: _lease.scope);
    final day = ledger.currentDateKey;
    final measured = await _readAgentTime();
    if (!mounted || !_lease.isCurrent || request != _agentTimeRequest ||
        _loading || ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    if (day == _agentMeasuredDay &&
        measured?.milliseconds == _agentMeasuredTime?.milliseconds) {
      return;
    }
    // Actual committed time or civil-date changed. A repeated display
    // refresh with identical evidence must not interrupt an in-flight plan.
    setState(() {
      _agentMeasuredDay = day;
      _agentMeasuredTime = measured;
      // Time changes only the daily bar while a path is held, even if a
      // recheck or nomination is pending. It never changes the lesson cursor.
      if (_heldPath == null && !_heldUnavailable && !_heldNominationPending) {
        _clearStudyPlan();
      }
    });
  }

  DailyStudyTime? get _agentDailyTime {
    final measured = _agentMeasuredTime;
    return measured == null ? null : DailyStudyTime(
      milliseconds: measured.milliseconds,
      goalMinutes: _durationSelected ? _duration : null,
    );
  }

  void _openAgentCatalog() {
    if (!mounted || !_lease.isCurrent || _opening || _focusedRouteOpening ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    // Học tập is an existing sibling tab, not a second shell route. Release
    // the AI detail reservation; this action carries no old plan parameters.
    _focusedRouteOpening = true;
    final router = GoRouter.of(context);
    if (router.canPop()) router.pop();
    router.go('/learning');
  }

  Future<DailyStudyTime?> _readAgentTime() async {
    try {
      final time = await StudyTimeLedger(scope: _lease.scope).today()
          .timeout(const Duration(seconds: 3));
      return time.milliseconds >= 0 ? time : null;
    } catch (_) {
      // An unavailable/corrupt read is not zero minutes of study.
      return null;
    }
  }

  @override
  void dispose() {
    ++_request;
    ++_agentTimeRequest;
    if (widget.agentFocused) StudyTimeLedger.changes.removeListener(_onAgentTimeChanged);
    UserScope.instance.removeListener(_scopeChanged);
    super.dispose();
  }

  MaterialActivity? get _activity =>
      _detailActivity ??
      _data?.modules
          .where((m) => m.module == widget.module)
          .firstOrNull
          ?.activities
          .where((a) => a.id == widget.activityId)
          .firstOrNull;

  Future<void> _load() async {
    if (!_lease.isCurrent || (widget.agentFocused && _lease.owner == null)) {
      return;
    }
    final request = ++_request;
    setState(() {
      _loading = true;
      if (widget.agentFocused) {
        ++_agentTimeRequest;
        _agentMeasuredTime = null;
        _agentMeasuredDay = null;
      }
      _readingDue = false;
      _clearStudyPlan();
      _error = null;
      _topicError = null;
      _topic = null;
      _detailActivity = null;
      _detailAnsweredIds = {};
    });
    try {
      final data = await _repo.load();
      if (!mounted || !_lease.isCurrent || request != _request) return;
      if (widget.module == null) {
        RoadmapProgressSnapshot? counts;
        if (!widget.agentFocused) {
          try {
            counts = await _repo.loadRoadmapProgress();
          } on UserScopeException {
            rethrow;
          } catch (_) {
            // Keep lessons accessible and offer a retry for the failed read.
            counts = null;
          }
        }
        if (!mounted || !_lease.isCurrent || request != _request) return;
        final plan = await _preferences.load();
        if (!mounted || !_lease.isCurrent || request != _request) return;
        _goal = plan.profileGoal;
        _duration = plan.minutes ?? 10;
        _durationSelected = plan.minutes != null;
        _skills = plan.skills;
        _skillsExplicitlySaved = plan.savedSkills != null;
        _pathPreferenceKey = plan.pathPreferenceKey(targetBand: data.targetBand);
        _counts = counts;
        if (widget.agentFocused) {
          final day = StudyTimeLedger(scope: _lease.scope).currentDateKey;
          final measured = await _readAgentTime();
          if (!mounted || !_lease.isCurrent || request != _request) return;
          _agentMeasuredDay = day;
          _agentMeasuredTime = measured;
        }
      }
      setState(() => _data = data);
      if (widget.agentFocused) {
        await _refreshHeldPath(request: request);
        if (!mounted || !_lease.isCurrent || request != _request) return;
      }
      final activity = _activity;
      if (activity?.deck != null) {
        try {
          final topic = await _repo.vocabularyTopic(activity!);
          final stats = await _repo.flashcards.getCardStats(activity.id);
          final ids =
              (topic['words'] as List).map((w) => w['id'] as int).toSet();
          final done = stats.values
              .where((s) => ids.contains(s.wordId) && s.lastReviewedAt != null)
              .length;
          if (mounted && _lease.isCurrent && request == _request) {
            setState(() {
              _topic = topic;
              _detailAnsweredIds = stats.values
                  .where(
                      (s) => ids.contains(s.wordId) && s.lastReviewedAt != null)
                  .map((s) => s.wordId)
                  .toSet();
              _detailActivity = MaterialActivity(
                  id: activity.id,
                  module: activity.module,
                  title: topic['title'] as String,
                  done: done,
                  total: ids.length,
                  status: done == ids.length && ids.isNotEmpty
                      ? MaterialProgressStatus.completed
                      : done > 0
                          ? MaterialProgressStatus.inProgress
                          : MaterialProgressStatus.notStarted,
                  position: activity.position,
                  deck: activity.deck,
                  updatedAt: activity.updatedAt);
            });
          }
        } catch (_) {
          if (mounted && _lease.isCurrent && request == _request) {
            setState(() => _topicError =
                'Chưa xác nhận được học liệu hiện tại. Có thể kết nối bị gián đoạn, bài đã thay đổi hoặc liên kết cũ chưa được lưu. Mở đúng bài trong Học tập để liên kết lại.');
          }
        }
      }
    } catch (_) {
      if (mounted && _lease.isCurrent && request == _request) {
        setState(() => _error =
            'Chưa đọc được tiến độ. Dữ liệu của bạn vẫn được giữ nguyên.');
      }
    } finally {
      if (mounted && _lease.isCurrent && request == _request) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _open(String path, {Object? extra}) async {
    if (!mounted || !_lease.isCurrent) return;
    // These catalog pages normally belong to the indexed-stack Learning
    // shell. Pushing that shell from a root roadmap overlay reuses its
    // navigator keys when the Home/Profile shell is already underneath.
    // Open the same catalog widgets on a standalone root route instead.
    final catalogPath = switch (path) {
      '/learning/vocabulary' => '/roadmap-catalog/vocabulary',
      '/learning/ielts' => '/roadmap-catalog/ielts',
      '/learning/grammar' => '/roadmap-catalog/grammar',
      _ => null,
    };
    if (catalogPath != null) {
      if (_catalogRouteOpening || ModalRoute.of(context)?.isCurrent != true) {
        return;
      }
      extra = <String, dynamic>{'launchLease': _lease};
    } else if (path == '/flashcard-review') {
      if (!mounted || !_lease.isCurrent || extra is! Map<String, dynamic>) {
        return;
      }
      // All roadmap vocabulary actions (resume, timebox, due in either
      // overview) share this dispatch. The source owner must survive the
      // asynchronous router mount, even when no raw words are passed.
      extra = {...extra, 'sourceLease': _lease};
    } else if (path == '/grammar/lesson') {
      if (!mounted || !_lease.isCurrent || extra is! Map<String, dynamic>) {
        return;
      }
      extra = {...extra, 'launchLease': _lease};
    } else if (path == '/profile/roadmap' ||
        path.startsWith('/profile/roadmap/') || path == '/personal-decks') {
      final prior = extra;
      if (prior != null && prior is! Map<String, dynamic>) {
        return;
      }
      extra = <String, dynamic>{
        if (prior is Map<String, dynamic>) ...prior,
        'launchLease': _lease,
      };
    }
    if (widget.agentFocused &&
        (!mounted || !_lease.isCurrent || _focusedRouteOpening)) {
      return;
    }
    // Only refresh a proposal the learner already requested. Returning from
    // ordinary catalog navigation must not automatically start planning.
    final refreshProposal = widget.agentFocused && _studyPlan != null;
    if (widget.agentFocused) _focusedRouteOpening = true;
    if (catalogPath != null) _catalogRouteOpening = true;
    try {
      await context.push(catalogPath ?? path, extra: extra);
      if (mounted && _lease.isCurrent) {
        final request = _request + 1;
        await _load();
        final fresh = _data;
        if (refreshProposal &&
            mounted &&
            _lease.isCurrent &&
            request == _request &&
            !_loading &&
            _error == null &&
            fresh != null && _heldPath == null && !_heldUnavailable &&
            ModalRoute.of(context)?.isCurrent == true &&
            (_agentDailyTime?.remainingMinutes ?? 0) > 0) {
          // Recompute only with actual remaining allowance. Missing time or
          // a reached/unset goal requires an explicit retry/new suggestion.
          await _proposeStudyPlan(fresh, automaticRefresh: true);
        }
      }
    } finally {
      if (catalogPath != null) _catalogRouteOpening = false;
      if (widget.agentFocused) _focusedRouteOpening = false;
    }
  }

  String _activityPath(MaterialActivity a) =>
      '/profile/roadmap/${a.module.name}/${Uri.encodeComponent(a.id)}';
  String _catalogPath(MaterialModule module) => switch (module) {
        MaterialModule.cefr => '/learning/vocabulary',
        MaterialModule.ielts => '/learning/ielts',
        MaterialModule.grammar => '/learning/grammar',
        MaterialModule.reading => '/reading',
        MaterialModule.listening => '/listening',
        MaterialModule.writing => '/writing',
        MaterialModule.speaking => '/speaking',
      };
  Future<void> _resume(MaterialActivity a) async {
    if (_opening || !_lease.isCurrent) return;
    setState(() => _opening = true);
    try {
      if (a.deck != null) {
        // Recheck eligibility on every resume, including after returning from a
        // different route. Stored checkpoint metadata never grants access.
        final topic = await _repo.vocabularyTopic(a);
        final words = (topic['words'] as List).cast<Map<String, dynamic>>();
        if (words.isEmpty) throw const FormatException('Empty topic');
        final launch = bindReviewedVocabularyTopic(topic, _lease);
        final progress = await _repo.flashcards.getDeckProgress(a.id);
        final stable = progress?.lastViewedWordId;
        final found =
            stable == null ? -1 : words.indexWhere((w) => w['id'] == stable);
        final index = found >= 0
            ? found
            : stable != null
                ? 0
                : (progress?.lastStudiedIndex ?? 0).clamp(0, words.length - 1);
        await _repo.flashcards.saveDeckCheckpoint(a.id,
            wordIds: words.map((w) => w['id'] as int).toList(),
            index: index,
            title: topic['title'] as String?,
            catalogLessonId: topic['catalog_lesson_id'] as String?,
            catalogCollection: topic['catalog_collection'] as String? ??
                a.deck!.catalogCollection);
        if (!mounted || !_lease.isCurrent) return;
        if (stable != null && found < 0) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text(
                  'Từ tại checkpoint cũ không còn trong bài. Đã mở từ đầu nội dung hiện tại.')));
        }
        await _open('/flashcard-review', extra: {
          'level': topic['id'],
          'levelTitle': topic['title'],
          'mode': 'study',
          'customWords': words.map(EduWord.fromJson).toList(),
          'reviewedVocabularyLaunch': launch,
          'sourceLease': _lease,
          'startIndex': index,
        });
      } else if (a.ipaCategoryId != null) {
        await _open(Uri(
                path: '/listening/ipa',
                queryParameters: {'pair': a.ipaCategoryId!, 'attempt': a.id})
            .toString());
      } else if (a.module == MaterialModule.grammar) {
        await _open('/grammar/lesson', extra: {'lessonId': a.id});
      }
    } catch (_) {
      if (mounted && _lease.isCurrent) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text(
                'Chưa mở được bài đã lưu. Kiểm tra kết nối và quyền truy cập rồi thử lại.')));
      }
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.agentFocused
        ? 'Lộ trình học'
        : widget.activityId != null
            ? 'Tiến độ bài học'
            : widget.module?.label ?? 'Lộ trình & học liệu';
    final page = LearningPage(
        title: title,
        showBackButton: true,
        onRefresh: _load,
        children: [
          if (widget.launchLease != null && !_lease.isCurrent)
            const LearningStatePanel(kind: LearningStateKind.sessionExpired,
                title: 'Phiên đăng nhập đã thay đổi')
          else if (!_lease.isCurrent)
            const LearningStatePanel(kind: LearningStateKind.unauthorized)
          else if (widget.agentFocused && _lease.owner == null)
            const LearningStatePanel(
                kind: LearningStateKind.unauthorized,
                message: 'Đăng nhập để xem mục tiêu và gợi ý học của bạn.')
          else if (_loading)
            const LearningStatePanel(kind: LearningStateKind.loading)
          else if (_error != null)
            LearningStatePanel(
                kind: LearningStateKind.error, message: _error, onRetry: _load)
          else if (_data != null) ...[
            if (widget.activityId != null)
              ..._lesson()
            else if (widget.module != null)
              ..._module()
            else if (widget.agentFocused)
              ..._agentOverview()
            else
              ..._overview(),
          ],
          const SizedBox(height: 24),
        ]);
    if (!widget.agentFocused) return page;
    // User-approved Agent header has no decorative horizontal divider.
    final theme = Theme.of(context);
    return Theme(data: theme.copyWith(appBarTheme:
        theme.appBarTheme.copyWith(shape: const Border())), child: page);
  }

  Widget _section(String title, {String? description}) => Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 12),
      child: LearningSection(title, description: description));
  Widget _panel(List<Widget> children, {bool purple = false}) => Card(
      color: purple
          ? AppColors.of(context).primaryContainer
          : AppColors.of(context).surface,
      margin: EdgeInsets.zero,
      child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children)));
  Widget _text(String text) => Text(text,
      style: Theme.of(context)
          .textTheme
          .bodySmall
          ?.copyWith(color: AppColors.of(context).onSurfaceVariant));

  void _clearStudyPlan() {
    ++_planVersion;
    _studyPlan = null;
    _extraPlan = false;
    _grammarSession = null;
    _grammarTimebox = null;
    _grammarReview = null;
    _vocabularySession = null;
    _readingSession = null;
    _referenceSession = null;
    _referenceModelValidator = null;
    _planning = false;
    _planCatalogUnavailable = false;
  }

  Future<List<StudyPlanLesson>> _loadPlanGrammar({
    List<Map<String, dynamic>>? currentRows,
  }) async {
    // The repository-only grammar export contains answer keys and is not
    // bundled. In offline mode there is no verified duration catalog yet.
    if (!CloudLearningCatalog.enabled) return const [];
    final rows = currentRows ?? await CloudLearningCatalog.instance.load('grammar');
    final lessons = <StudyPlanLesson>[];
    for (final (index, value) in rows.indexed) {
      if (value['category'] != 'reference' ||
          value['catalog_preview'] == true ||
          const [
            'pending',
            'pending_review',
            'rejected',
          ].contains(value['review_status'])) {
        continue;
      }
      final id = value['id'];
      final title = value['title'];
      final minutes = value['durationMinutes'];
      if (id is String && title is String && minutes is int) {
        lessons.add(
          StudyPlanLesson(
            id: id,
            title: title,
            skill: 'grammar',
            minutes: minutes,
            order: index,
          ),
        );
      }
    }
    return lessons;
  }

  MaterialModuleProgress? _trustedGrammarProgress(
      MaterialProgressSnapshot data) {
    final matches = data.modules
        .where((entry) => entry.module == MaterialModule.grammar)
        .toList();
    if (matches.length != 1 || matches.single.error != null) return null;
    return matches.single;
  }

  Future<void> _retrySavedDue() async {
    if (_readingDue || _loading || !_lease.isCurrent || _data == null) return;
    final request = _request;
    setState(() {
      _readingDue = true;
      // Review reservation may change; discard the previous proposal.
      _clearStudyPlan();
    });
    try {
      final count = await _repo.readSavedDueCount();
      if (!mounted || !_lease.isCurrent || request != _request) return;
      setState(() => _data = _data!.withDueCards(count));
    } on UserScopeException {
      // A changed owner invalidates this screen and its pending result.
    } finally {
      if (mounted && _lease.isCurrent && request == _request) {
        setState(() => _readingDue = false);
      }
    }
  }

  Future<bool> _refreshHeldPath({required int request}) async {
    final service = _nounsPath;
    final key = _pathPreferenceKey;
    if (service == null || key == null) return false;
    bool current() => mounted && _lease.isCurrent && request == _request &&
        key == _pathPreferenceKey;
    try {
      if (!await service.hasStoredPath()) {
        if (current()) {
          setState(() {
            _heldPath = null;
            _heldUnavailable = false;
          });
        }
        return false;
      }
      final path = await service.resolve(preferenceKey: key);
      if (current()) {
        setState(() {
          _heldPath = path;
          _heldUnavailable = false;
        });
      }
      return true;
    } catch (_) {
      // Existing or uncertain path remains persisted. Never silently choose
      // another lesson when ownership/source/metadata cannot be confirmed.
      if (current()) {
        setState(() {
          _heldPath = null;
          _heldUnavailable = true;
        });
      }
      return true;
    }
  }

  Future<bool> _nominateNouns(String sectionId, int version) async {
    final service = _nounsPath;
    final key = _pathPreferenceKey;
    if (service == null || key == null) return false;
    final request = _request;
    bool current() => mounted && _lease.isCurrent && request == _request &&
        version == _planVersion && key == _pathPreferenceKey;
    _heldNominationPending = true;
    try {
      final path = await service.nominate(
          initialSectionId: sectionId, preferenceKey: key);
      if (current()) {
        setState(() {
          _heldPath = path;
          _heldUnavailable = false;
          _planning = false;
        });
      }
      return true;
    } catch (_) {
      // A missing new capability must not hide existing ordinary practice.
      // But a previously nominated cursor is held, never replaced.
      var stored = true;
      try {
        stored = await service.hasStoredPath();
      } catch (_) {
        // Uncertain storage is not absence.
      }
      if (stored && current()) {
        setState(() {
          _heldPath = null;
          _heldUnavailable = true;
          _planning = false;
        });
      }
      return stored;
    } finally {
      _heldNominationPending = false;
    }
  }

  Future<void> _startHeldPath(GrammarNounsPath displayed) async {
    final service = _nounsPath;
    final key = _pathPreferenceKey;
    if (service == null || key == null || _opening || !_lease.isCurrent ||
        !identical(_heldPath, displayed)) {
      return;
    }
    final request = _request;
    setState(() => _opening = true);
    try {
      final fresh = await service.resolve(preferenceKey: key);
      if (!mounted || !_lease.isCurrent || request != _request ||
          key != _pathPreferenceKey || ModalRoute.of(context)?.isCurrent != true) {
        return;
      }
      setState(() => _heldPath = fresh);
      if (fresh.current == null || fresh.current?.id != displayed.current?.id ||
          fresh.serverReleaseSha != displayed.serverReleaseSha) {
        return;
      }
      final launch = service.launchFor(fresh, key);
      await _open('/grammar/lesson', extra: {
        'lessonId': launch.lessonId, 'agentNounsPathLaunch': launch,
      });
    } catch (_) {
      if (mounted && _lease.isCurrent && request == _request) {
        setState(() {
          _heldPath = null;
          _heldUnavailable = true;
        });
      }
    } finally {
      if (mounted && _lease.isCurrent) setState(() => _opening = false);
    }
  }

  Future<void> _nextHeldPath() async {
    final service = _nounsPath;
    final key = _pathPreferenceKey;
    if (service == null || key == null || _opening || !_lease.isCurrent ||
        _heldPath?.finished != true) {
      return;
    }
    setState(() => _opening = true);
    try {
      await service.clearFinishedPath(preferenceKey: key);
      if (!mounted || !_lease.isCurrent) return;
      await _load();
      final fresh = _data;
      if (!mounted || !_lease.isCurrent || fresh == null || _error != null) return;
      await _proposeStudyPlan(fresh,
          extraPractice: _agentDailyTime?.remainingMinutes == 0);
    } catch (_) {
      if (mounted && _lease.isCurrent) {
        setState(() {
          _heldPath = null;
          _heldUnavailable = true;
        });
      }
    } finally {
      if (mounted && _lease.isCurrent) setState(() => _opening = false);
    }
  }

  Future<void> _refreshStudyPlan(MaterialProgressSnapshot data, {bool extraPractice = false}) async {
    // A retry after a failed/missing completion ledger must read fresh
    // evidence, not keep proposing against the same unavailable snapshot.
    if (_planCatalogUnavailable && _trustedGrammarProgress(data) == null) {
      final request = _request + 1;
      await _load();
      if (!mounted ||
          !_lease.isCurrent ||
          request != _request ||
          _loading ||
          _error != null ||
          _data == null) {
        return;
      }
      await _proposeStudyPlan(_data!, extraPractice: extraPractice);
      return;
    }
    await _proposeStudyPlan(data, extraPractice: extraPractice);
  }

  Future<void> _proposeStudyPlan(MaterialProgressSnapshot data, {
    bool extraPractice = false,
    bool automaticRefresh = false,
  }) async {
    if (_planning || _readingDue || !_lease.isCurrent) return;
    if (widget.agentFocused && await _refreshHeldPath(request: _request)) return;
    if (!mounted || !_lease.isCurrent || _planning) return;
    final version = ++_planVersion;
    final dailyBudget = _duration;
    var minutes = dailyBudget;
    final skills = _skillsExplicitlySaved || _skills.isNotEmpty
        ? {..._skills}
        : switch (_goal) {
            'Luyện thi IELTS' => {'ielts'},
            'Giao tiếp' => {'speaking'},
            _ => <String>{},
          };
    setState(() {
      _planning = true;
      _planCatalogUnavailable = false;
      _studyPlan = null;
      _extraPlan = false;
      _grammarSession = null;
      _grammarTimebox = null;
      _grammarReview = null;
      _vocabularySession = null;
      _readingSession = null;
      _referenceSession = null;
      _referenceModelValidator = null;
    });
    if (widget.agentFocused) {
      // A fresh explicit planning read supersedes prior display reads.
      ++_agentTimeRequest;
      final day = StudyTimeLedger(scope: _lease.scope).currentDateKey;
      final measured = await _readAgentTime();
      if (!mounted || !_lease.isCurrent || version != _planVersion) return;
      setState(() {
        _agentMeasuredDay = day;
        _agentMeasuredTime = measured;
      });
      final allowance = _agentDailyTime?.remainingMinutes;
      if (automaticRefresh && (allowance == null || allowance <= 0)) {
        // Time can become unreadable between the return snapshot and this
        // planning read. Never silently propose the full budget on Back.
        setState(() => _planning = false);
        return;
      }
      if (allowance == 0 && !extraPractice) {
        // The target may have been reached since the button was displayed.
        // Ask explicitly for optional extra practice instead of auto-adding it.
        setState(() => _planning = false);
        return;
      }
      if (allowance != null) {
        minutes = allowance == 0 ? 5 : allowance;
        _extraPlan = allowance == 0;
      }
    }
    var catalog = <StudyPlanLesson>[];
    var unavailable = false;
    final grammarProgress = _trustedGrammarProgress(data);
    final completedIds = grammarProgress?.activities
            .where((activity) => activity.finished)
            .map((activity) => activity.id)
            .toSet() ??
        <String>{};
    const planner = StudyPlanService();
    final reviewOnly = planner.propose(
      budgetMinutes: dailyBudget,
      effectiveBudgetMinutes: minutes,
      catalog: const [],
      dueCards: data.dueCards ?? 0,
    );
    final remaining = minutes - reviewOnly.reviewMinutes;
    GrammarStudyCheckpoint? checkpoint;
    AgentGrammarReviewLaunch? grammarReview;
    var checkedCheckpoint = false;
    Future<List<Map<String, dynamic>>>? currentGrammarRows;
    Future<List<Map<String, dynamic>>> freshGrammar() =>
        currentGrammarRows ??= CloudLearningCatalog().load('grammar');
    if (remaining > 0 && (skills.isEmpty || skills.contains('grammar'))) {
      if (grammarProgress == null) {
        // A local draft does not prove that the lesson is still unfinished.
        // Missing/failed completion evidence is unknown, not an empty ledger.
        unavailable = true;
      } else {
        try {
          final load = widget.grammarCheckpointLoader ??
              GrammarStudyCheckpointRepository().load;
          final saved = await load().timeout(const Duration(seconds: 3));
          if (saved != null && !completedIds.contains(saved.lessonId)) {
            if (!_lease.isCurrent || version != _planVersion) return;
            checkedCheckpoint = true;
            checkpoint = await _validateGrammarCheckpoint(saved,
                loadCatalog: freshGrammar).timeout(const Duration(seconds: 5));
          }
        } catch (_) {
          // A private checkpoint read never blocks the published catalog fallback.
        }
        if (!mounted || !_lease.isCurrent || version != _planVersion) return;
        if (checkpoint == null && widget.agentFocused &&
            data.dueCards != null) {
          // A recent exact missed section is independent of whole-course
          // completion. Preserve due cards and a valid unfinished draft.
          grammarReview = await suggestAgentGrammarReview(_lease);
          if (!mounted || !_lease.isCurrent || version != _planVersion) return;
        }
        if (checkpoint == null && grammarReview == null) {
          try {
            final load = widget.planGrammarLoader ?? () async =>
                _loadPlanGrammar(currentRows:
                    checkedCheckpoint ? await freshGrammar() : null);
            catalog = await load().timeout(const Duration(seconds: 8));
          } catch (_) {
            unavailable = true;
          }
        }
      }
    }
    if (!mounted || !_lease.isCurrent || version != _planVersion) return;
    final plan = checkpoint != null || grammarReview != null
        ? reviewOnly
        : planner.propose(
            budgetMinutes: dailyBudget,
            effectiveBudgetMinutes: minutes,
            catalog: catalog,
            preferredSkills: skills,
            dueCards: data.dueCards ?? 0,
            completedIds: completedIds,
          );
    GrammarTimeboxTarget? timebox;
    // Optional timer only: do not change the whole-lesson planner or claim
    // that the section/lesson can be finished within this time.
    if (checkpoint == null && grammarReview == null &&
        !unavailable && remaining > 0 &&
        plan.lessons.isEmpty && widget.planGrammarLoader == null) {
      final longIds = <String>{};
      for (final lesson in catalog) {
        if (lesson.minutes > remaining &&
            catalog.where((item) => item.id == lesson.id).length == 1) {
          longIds.add(lesson.id);
        }
      }
      try {
        timebox = await GrammarTimeboxService(
              loadCatalog: checkedCheckpoint ? freshGrammar : null).choose(
            eligibleLongLessonIds: longIds,
            completedLessonIds: completedIds).timeout(const Duration(seconds: 3));
      } catch (_) {
        // The existing no-fit explanation remains available without a timer.
      }
    }
    if (!mounted || !_lease.isCurrent || version != _planVersion) return;
    // The held route is nominated only from an actual exact eligible Nouns
    // checkpoint/review/practice, never from a guessed title or theory-only
    // suggestion. All non-Nouns recommendations retain their existing flow.
    if (widget.agentFocused && _nounsPath != null) {
      const nouns = GrammarNounsAssessmentService.lessonId;
      final section = checkpoint?.lessonId == nouns
          ? checkpoint!.subtopicId
          : grammarReview?.lessonId == nouns
              ? grammarReview!.subtopicId
              : timebox?.lessonId == nouns && timebox?.isTheory == false
                  ? timebox!.subtopicId
                  : plan.lessons.firstOrNull?.id == nouns
                      ? GrammarNounsAssessmentService.sectionCounts.keys.first
                      : null;
      if (section != null && await _nominateNouns(section, version)) return;
      if (!mounted || !_lease.isCurrent || version != _planVersion) return;
    }
    VocabularyTimeboxTarget? vocabulary;
    // Fill only otherwise unused suggested minutes. Keep due review,
    // Grammar drafts, complete lessons and Grammar practice priority intact.
    if (checkpoint == null && grammarReview == null && timebox == null &&
        plan.remainingMinutes > 0) {
      try {
        vocabulary = await VocabularyPracticeTimeboxService(
                _repo.flashcards, _lease)
            .choose(data, skills)
            .timeout(const Duration(seconds: 4));
      } catch (_) {
        // Optional practice does not block the rest of the plan.
      }
    }
    if (!mounted || !_lease.isCurrent || version != _planVersion) return;
    EntryCheckRecommendation? reading;
    // Only a currently revalidated Supabase Reading review can occupy
    // this allocation. Retired app-authored receipts remain historical data,
    // never a new study route or a fabricated completion estimate.
    if (skills.contains('reading') && checkpoint == null &&
        grammarReview == null && timebox == null &&
        vocabulary == null && plan.remainingMinutes > 0) {
      try {
        final deadline = PracticeReviewDeadline(const Duration(seconds: 3));
        final resolver = ReadingReviewRecommendation(scope: _lease.scope);
        final receipt = await resolver.readCandidate(deadline, DateTime.now().toUtc());
        if (!mounted || !_lease.isCurrent || version != _planVersion) return;
        if (receipt != null && !deadline.expired) {
          final candidate = await resolver.resolve(receipt, deadline);
          final launch = candidate?.lesson.extra;
          if (!deadline.expired && launch is ReadingReviewLaunch && launch.isCurrent) {
            reading = candidate;
          }
        }
      } catch (_) {
        // Optional exact review cannot block the existing proposal.
      }
    }
    if (!mounted || !_lease.isCurrent || version != _planVersion) return;
    ReferencePracticeTimeboxTarget? reference;
    Future<bool> Function()? modelValidator;
    // Only actual explicit Speaking/Writing preferences (not a goal-derived
    // fallback) may allocate otherwise unused Agent minutes. A suggestion is
    // optional, never an estimate to finish a topic or a graded essay.
    if (widget.agentFocused && data.dueCards != null &&
        checkpoint == null && grammarReview == null && timebox == null &&
        vocabulary == null &&
        reading == null && plan.remainingMinutes > 0 &&
        (_skills.contains('speaking') || _skills.contains('writing'))) {
      reference = await ReferencePracticeTimeboxService(_lease)
          .choose({..._skills});
      if (!mounted || !_lease.isCurrent || version != _planVersion) return;
      // Existing rule target is already available. Only an authorized
      // optional selector may replace it, using verified equal-best choices.
      if (reference != null && _choice.enabled && _modelConsent &&
          data.dueCards == 0 && _agentDailyTime?.remainingMinutes != null) {
        final originalSkills = {..._skills};
        final originalGoal = _goal;
        final candidate = await HybridNextActionRecommendation(_lease,
            validateContext: () async {
              bool current() => mounted && _lease.isCurrent &&
                  version == _planVersion && _modelConsent &&
                  originalGoal == _goal &&
                  originalSkills.length == _skills.length &&
                  originalSkills.containsAll(_skills);
              if (!current()) return false;
              final fresh = await _preferences.load();
              if (!current() || fresh.profileGoal != originalGoal ||
                  fresh.minutes != dailyBudget ||
                  fresh.skills.length != originalSkills.length ||
                  !fresh.skills.containsAll(originalSkills)) {
                return false;
              }
              final due = await _repo.flashcards.getGlobalDueFlashcardsSummary(
                  strict: true, excludeRetiredSampleDeck: true);
              if (!current() || due.totalDueCount != 0) return false;
              final ledger = StudyTimeLedger(scope: _lease.scope);
              if (ledger.currentDateKey != _agentMeasuredDay) return false;
              final measured = await ledger.today(goalMinutes: dailyBudget);
              return current() && measured.remainingMinutes == minutes &&
                  ledger.currentDateKey == _agentMeasuredDay;
            })
            .suggestAgentReference(explicitSkills: originalSkills,
                goal: originalGoal, remainingMinutes: plan.remainingMinutes,
                selector: _choice, modelConsent: _modelConsent);
        if (!mounted || !_lease.isCurrent || version != _planVersion) return;
        if (candidate != null) {
          reference = candidate.target;
          modelValidator = candidate.revalidate;
        }
      }
    }
    if (!mounted || !_lease.isCurrent || version != _planVersion) return;
    final resumed = checkpoint;
    setState(() {
      _studyPlan = plan;
      _grammarSession =
          resumed == null ? null : (checkpoint: resumed, minutes: remaining);
      _grammarReview = grammarReview == null
          ? null : (target: grammarReview, minutes: remaining);
      _grammarTimebox = timebox == null
          ? null
          : (target: timebox, minutes: remaining);
      _vocabularySession = vocabulary == null
          ? null
          : (target: vocabulary, minutes: plan.remainingMinutes);
      _readingSession = reading == null
          ? null
          : (recommendation: reading, minutes: plan.remainingMinutes);
      _referenceModelValidator = modelValidator;
      _referenceSession = reference == null
          ? null
          : (target: reference, minutes: plan.remainingMinutes);
      _planCatalogUnavailable = unavailable;
      _planning = false;
    });
  }


  // Both existing explicit adapters are used only by isolated planner tests.
  // Production has neither and must recheck the actual scoped draft/source.
  bool get _injectedGrammarPlan => !kReleaseMode &&
      widget.grammarCheckpointLoader != null && widget.planGrammarLoader != null;

  Future<GrammarStudyCheckpoint?> _validateGrammarCheckpoint(
      GrammarStudyCheckpoint checkpoint, {
      Future<List<Map<String, dynamic>>> Function()? loadCatalog,
  }) async {
    if (!_lease.isCurrent) return null;
    if (_injectedGrammarPlan) return checkpoint;
    return GrammarTimeboxService(
        storage: UserScopedStorage(scope: _lease.scope),
        loadCatalog: loadCatalog).revalidateResume(checkpoint);
  }

  Future<void> _startGrammarResume(
      GrammarStudyCheckpoint checkpoint, int minutes) async {
    if (_opening || !_lease.isCurrent ||
        !identical(_grammarSession?.checkpoint, checkpoint)) {
      return;
    }
    final version = _planVersion;
    setState(() => _opening = true);
    GrammarStudyCheckpoint? fresh;
    try {
      if (_injectedGrammarPlan ||
          !(await RoadmapProgressService().getAllCompletedLessonIds())
              .contains(checkpoint.lessonId)) {
        fresh = await _validateGrammarCheckpoint(checkpoint)
            .timeout(const Duration(seconds: 5));
      }
      if (!_injectedGrammarPlan && fresh != null &&
          (await RoadmapProgressService().getAllCompletedLessonIds())
              .contains(checkpoint.lessonId)) {
        fresh = null;
      }
    } catch (_) {
      // A failed capability read is not an available practice or completion.
      fresh = null;
    }
    try {
      if (!mounted || !_lease.isCurrent || version != _planVersion ||
          ModalRoute.of(context)?.isCurrent != true ||
          !identical(_grammarSession?.checkpoint, checkpoint)) {
        return;
      }
      if (fresh == null) {
        setState(_clearStudyPlan);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Bài học tiếp hiện không khả dụng. Làm mới gợi ý.'),
        ));
        return;
      }
      await _open('/grammar/lesson', extra: {
        'lessonId': fresh.lessonId,
        'resumeSubtopicId': fresh.subtopicId,
        'sessionMinutes': minutes,
      });
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  Future<void> _startGrammarReview(AgentGrammarReviewLaunch target) async {
    if (_opening || !_lease.isCurrent ||
        !identical(_grammarReview?.target, target)) {
      return;
    }
    final version = _planVersion;
    setState(() => _opening = true);
    try {
      final checked = await target.revalidate();
      if (!mounted || !_lease.isCurrent || version != _planVersion ||
          ModalRoute.of(context)?.isCurrent != true ||
          !identical(_grammarReview?.target, target)) {
        return;
      }
      if (checked == null || !target.matchesLease(_lease)) {
        setState(() => _grammarReview = null);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Phần ôn Ngữ pháp không còn khả dụng. Làm mới gợi ý.'),
        ));
        return;
      }
      // The destination revalidates the typed exact receipt/source once
      // more. No timer, assessment attempt or stale numeric index is passed.
      await _open('/grammar/lesson', extra: {
        'lessonId': target.lessonId,
        'agentReviewLaunch': target,
      });
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  Future<void> _startTimebox(GrammarTimeboxTarget target, int minutes) async {
    if (_opening || !_lease.isCurrent ||
        !identical(_grammarTimebox?.target, target)) {
      return;
    }
    setState(() => _opening = true);
    try {
      await _open('/grammar/lesson', extra: {
        'lessonId': target.lessonId,
        'startSubtopicId': target.subtopicId,
        if (target.isTheory) 'startWithTheory': true,
        'sessionMinutes': minutes,
      });
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  Future<void> _startVocabularyTimebox(VocabularyTimeboxTarget target) async {
    if (_opening || !_lease.isCurrent) return;
    final version = _planVersion;
    setState(() => _opening = true);
    try {
      final fresh = await VocabularyPracticeTimeboxService(
              _repo.flashcards, _lease)
          .revalidate(target)
          .timeout(const Duration(seconds: 4));
      if (!mounted || !_lease.isCurrent || version != _planVersion ||
          ModalRoute.of(context)?.isCurrent != true) {
        return;
      }
      if (fresh == null) {
        throw const FormatException('Vocabulary session changed');
      }
      // Destination rechecks current eligibility and stable saved position.
      // No raw words or fabricated score/time are passed to it.
      await _open('/flashcard-review', extra: {
        'level': fresh.deckId,
        'levelTitle': fresh.title,
        'mode': 'study',
        'startIndex': fresh.startIndex,
        'cefrPractice': fresh.module == MaterialModule.cefr,
        'ieltsPractice': fresh.module == MaterialModule.ielts,
      });
    } catch (_) {
      if (mounted && _lease.isCurrent && version == _planVersion) {
        setState(() => _vocabularySession = null);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text(
              'Chưa mở được bộ từ đã lưu. Làm mới gợi ý để kiểm tra bài hiện tại.'),
        ));
      }
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  Future<void> _startReadingTimebox(EntryCheckRecommendation recommendation) async {
    if (_opening || !_lease.isCurrent ||
        !identical(_readingSession?.recommendation, recommendation)) {
      return;
    }
    final launch = recommendation.lesson.extra;
    bool current() => switch (launch) {
      ReadingReviewLaunch value => value.isCurrent,
      _ => false,
    };
    if (!current()) return;
    final version = _planVersion;
    setState(() => _opening = true);
    try {
      final ready = await (switch (launch) {
        ReadingReviewLaunch value => value.revalidate(),
        _ => Future.value(false),
      });
      if (!mounted || !_lease.isCurrent || version != _planVersion ||
          ModalRoute.of(context)?.isCurrent != true ||
          !identical(_readingSession?.recommendation, recommendation)) {
        return;
      }
      if (!ready || !current()) {
        setState(() => _readingSession = null);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Chưa mở được đề Reading. Làm mới gợi ý để kiểm tra lại.'),
        ));
        return;
      }
      // No attempt, receipt or answers passed to the destination. It loads
      // its preview/detail and independently rechecks the explicit Start.
      await _open(recommendation.lesson.route);
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  Future<void> _startReferenceTimebox(ReferencePracticeTimeboxTarget shown) async {
    if (_opening || !_lease.isCurrent ||
        !identical(_referenceSession?.target, shown)) {
      return;
    }
    final version = _planVersion;
    setState(() => _opening = true);
    try {
      final validateModel = _referenceModelValidator;
      final modelReady = validateModel == null || await validateModel();
      if (!mounted || !_lease.isCurrent || version != _planVersion ||
          ModalRoute.of(context)?.isCurrent != true ||
          !identical(_referenceSession?.target, shown)) {
        return;
      }
      final fresh = modelReady
          ? await ReferencePracticeTimeboxService(_lease).revalidate(shown) : null;
      if (!mounted || !_lease.isCurrent || version != _planVersion ||
          ModalRoute.of(context)?.isCurrent != true ||
          !identical(_referenceSession?.target, shown)) {
        return;
      }
      if (fresh == null) {
        setState(() {
          _referenceSession = null;
          _referenceModelValidator = null;
        });
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Bài luyện hiện không khả dụng. Làm mới gợi ý để kiểm tra lại.'),
        ));
        return;
      }
      // The current route must receive the exact canonical source and the
      // same captured owner. No timer, score or completion state is passed.
      await _open(fresh.route, extra: fresh.routeExtra);
    } catch (_) {
      if (mounted && _lease.isCurrent && version == _planVersion) {
        setState(() {
          _referenceSession = null;
          _referenceModelValidator = null;
        });
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Chưa mở được bài luyện. Hãy làm mới gợi ý.'),
        ));
      }
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  // Plan tiles carry a rendered proposal. A minute/date refresh, new plan,
  // or changed preferences may invalidate that proposal before the callback
  // is invoked. Keep direct/self-selected learning navigation independent.
  VoidCallback _planAction(int version, VoidCallback action) => () {
        if (!mounted ||
            !_lease.isCurrent ||
            _opening ||
            version != _planVersion ||
            _studyPlan == null ||
            ModalRoute.of(context)?.isCurrent != true) {
          return;
        }
        action();
      };

  Widget _studyPlanPanel(MaterialProgressSnapshot data) {
    final planVersion = _planVersion;
    final plan = _studyPlan;
    final session = _grammarSession;
    final timebox = _grammarTimebox;
    final grammarReview = _grammarReview;
    final vocabulary = _vocabularySession;
    final reading = _readingSession;
    final reference = _referenceSession;
    final shortestLessonMinutes = plan?.shortestEligibleLessonMinutes;
    final allowance = widget.agentFocused ? _agentDailyTime?.remainingMinutes : null;
    final refreshPlan = _planning || _readingDue
        ? null
        : () => _refreshStudyPlan(data, extraPractice: allowance == 0);
    final refreshLabel = _planning
        ? 'Đang tìm bài…'
        : allowance == 0
            ? (plan == null ? 'Học thêm' : 'Làm mới gợi ý học thêm')
            : plan == null ? 'Xem gợi ý hôm nay' : 'Làm mới gợi ý';
    return _panel([
      _text(
        '${widget.agentFocused ? 'Gợi ý theo thời lượng và kỹ năng bạn chọn.' : 'Ưu tiên ôn thẻ đến hạn, học tiếp bài đang dở. Chưa lưu thành lịch.'}'
        '${_durationSelected ? '' : ' Thử với quỹ 10 phút; chưa đặt mục tiêu thời gian.'}',
      ),
      if (widget.agentFocused && _durationSelected && _agentMeasuredTime == null)
        _text('Chưa đọc được thời gian đã học. Gợi ý tạm tính theo mục tiêu ngày.'),
      if (allowance == 0)
        _text('Bạn đã đạt mục tiêu phút học hôm nay. Có thể học thêm nếu muốn.'),
      if (_extraPlan && plan != null)
        _text('Gợi ý học thêm tự chọn trong 5 phút, không phải thời gian bắt buộc.'),
      if (widget.agentFocused && _choice.enabled)
        LearningChoiceConsentControl(service: _choice, busy: _planning || _opening,
            onChanged: (allowed) {
              if (!mounted || !_lease.isCurrent || allowed == _modelConsent) return;
              setState(() {
                _modelConsent = allowed;
                if (!allowed && _referenceModelValidator != null) _clearStudyPlan();
              });
            }),
      const SizedBox(height: 8),
      if (data.dueCards == null) ...[
        _text('Chưa đọc được lịch ôn. Gợi ý chưa tính lượt ôn đến hạn.'),
        TextButton(
          onPressed: _readingDue ? null : _retrySavedDue,
          child: Text(_readingDue ? 'Đang đọc lịch ôn…' : 'Thử lại lịch ôn'),
        ),
      ],
      if (plan != null) ...[
        if (plan.usedMinutes > 0 ||
            session != null ||
            timebox != null ||
            grammarReview != null ||
            vocabulary != null ||
            reading != null ||
            reference != null)
          Text(
            '${plan.usedMinutes + (session?.minutes ?? 0) + (timebox?.minutes ?? 0) + (grammarReview?.minutes ?? 0) + (vocabulary?.minutes ?? 0) + (reading?.minutes ?? 0) + (reference?.minutes ?? 0)}/'
            '${plan.budgetMinutes} phút đề xuất',
          ),
        if ((data.dueCards ?? 0) > 0 && plan.reviewMinutes > 0)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.refresh_rounded),
            title: const Text('Ôn thẻ đến hạn'),
            subtitle: Text(
              'Dành ${plan.reviewMinutes} phút · ${data.dueCards} thẻ đến hạn đã lưu. Kiểm tra thẻ có thể ôn khi mở.',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: _planAction(
                planVersion,
                () => _open(
                      '/flashcard-review',
                      extra: {
                        'level': 'SM2_REVIEW',
                        'levelTitle': 'Ôn đến hạn',
                        'mode': 'smart_review',
                      },
                    )),
          ),
        if (session != null)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.timer_outlined),
            title: Text('Dành ${session.minutes} phút học tiếp'),
            subtitle: Text('Ngữ pháp · ${session.checkpoint.title}'),
            trailing: const Icon(Icons.chevron_right),
            onTap: _planAction(
                planVersion,
                () => _startGrammarResume(session.checkpoint, session.minutes)),
          ),
        for (final lesson in plan.lessons)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.menu_book_outlined),
            title: Text(lesson.title),
            subtitle: Text('Ngữ pháp · Khoảng ${lesson.minutes} phút'),
            trailing: const Icon(Icons.chevron_right),
            onTap: _planAction(
                planVersion,
                () => _open('/grammar/lesson',
                    extra: {'lessonId': lesson.id})),
          ),
        if (_planCatalogUnavailable)
          _text(
            'Chưa đọc được học liệu hoặc tiến độ Ngữ pháp. Thử lại để '
            'xem các bài có thể học.',
          ),
        if (plan.lessons.isEmpty &&
            session == null &&
            timebox == null &&
            grammarReview == null &&
            vocabulary == null &&
            reading == null &&
            reference == null &&
            !_planCatalogUnavailable)
          _text(
            plan.reviewMinutes == plan.budgetMinutes
                ? 'Toàn bộ quỹ thời gian được dành để kiểm tra và ôn thẻ đến hạn đã lưu.'
                : shortestLessonMinutes != null
                    ? 'Còn ${plan.remainingMinutes} phút. Bài Ngữ pháp mới '
                        'ngắn nhất cần khoảng $shortestLessonMinutes phút.'
                    : !CloudLearningCatalog.enabled &&
                            widget.planGrammarLoader == null
                        ? 'Ngoại tuyến chưa có học liệu đã xác thực thời lượng.'
                        : _skills.contains('reading')
                            ? 'Chưa xác minh được đề Reading có thể luyện lại từ kết quả gần đây. '
                                'Bạn vẫn có thể chọn bài trong Học tập.'
                            : widget.agentFocused &&
                                (_skills.contains('speaking') || _skills.contains('writing'))
                              ? 'Chưa xác minh được bài luyện nói hoặc viết phù hợp. '
                                  'Bạn vẫn có thể chọn bài trong Học tập.'
                              : 'Chưa có bài mới vừa thời lượng và kỹ năng đã chọn. '
                                  'Có thể học tiếp bộ từ vựng khi đã xác minh được bài đã lưu.',
          ),
        if (vocabulary != null) ...[
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.timer_outlined),
            title: Text('Gợi ý học trong ${vocabulary.minutes} phút'),
            subtitle: Text(
              '${vocabulary.target.module.label} · Bộ đã lưu: ${vocabulary.target.title}',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: _opening
                ? null
                : _planAction(planVersion,
                    () => _startVocabularyTimebox(vocabulary.target)),
          ),
          _text('Đây là quỹ phút gợi ý, không phải đồng hồ đếm ngược '
              'hay thời lượng hoàn thành bộ thẻ. Thời gian học thực được ghi riêng.'),
        ],
        if (reading != null) ...[
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.timer_outlined),
            title: Text('Dành ${reading.minutes} phút đọc/luyện lại'),
            subtitle: Text('Reading · ${reading.recommendation.lesson.title}'),
            trailing: const Icon(Icons.chevron_right),
            onTap: _opening
                ? null
                : _planAction(planVersion,
                    () => _startReadingTimebox(reading.recommendation)),
          ),
          _text(reading.recommendation.reason),
          _text('Đây là quỹ phút gợi ý, không phải ước tính làm xong đề. '
                'Bạn có thể đọc lại bản xem trước, không cần bắt đầu hay nộp đủ 40 câu trong thời gian này. '
                'Bản xem trước không chấm điểm hoặc lưu lựa chọn. Thời gian học thực được ghi riêng.'),
        ],
        if (reference != null) ...[
          ListTile(
            contentPadding: EdgeInsets.zero,
            key: const ValueKey('agent-reference-timebox'),
            leading: const Icon(Icons.timer_outlined),
            title: Text(reference.target.kind == ReferencePracticeKind.speaking
                ? 'Dành ${reference.minutes} phút luyện nói'
                : 'Dành ${reference.minutes} phút luyện viết'),
            subtitle: Text(reference.target.kind == ReferencePracticeKind.speaking
                ? 'Speaking · ${reference.target.title}'
                : 'Writing · Task 2 · ${reference.target.title}'),
            trailing: const Icon(Icons.chevron_right),
            onTap: _opening ? null : _planAction(
                planVersion, () => _startReferenceTimebox(reference.target)),
          ),
          if (_referenceModelValidator != null)
            _text('AI chọn trong các gợi ý cùng mức ưu tiên.'),
          _text('Quỹ phút gợi ý, không phải thời lượng làm xong bài. '
              'Thời gian học thực được ghi riêng.'),
        ],
        if (grammarReview != null) ...[
          ListTile(
            contentPadding: EdgeInsets.zero,
            key: const ValueKey('agent-exact-grammar-review'),
            leading: const Icon(Icons.refresh_rounded),
            title: Text('Dành ${grammarReview.minutes} phút ôn Ngữ pháp'),
            subtitle: Text(grammarReview.target.title),
            trailing: const Icon(Icons.chevron_right),
            onTap: _opening ? null : _planAction(
                planVersion, () => _startGrammarReview(grammarReview.target)),
          ),
          _text(grammarReview.target.reason),
          _text('Quỹ phút gợi ý, không phải thời lượng hoàn thành bài.'),
        ],
        if (timebox != null) ...[
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.timer_outlined),
            title: Text('Học trong ${timebox.minutes} phút'),
            subtitle: Text('Ngữ pháp · ${timebox.target.isTheory ? 'Lý thuyết' : 'Bài tập'} · ${timebox.target.title}'),
            trailing: const Icon(Icons.chevron_right),
            onTap: _opening
                ? null
                : _planAction(planVersion,
                    () => _startTimebox(timebox.target, timebox.minutes)),
          ),
          _text('Dùng quỹ phút còn lại để học phần này. Đây là đồng hồ phiên '
              'học, không phải ước tính hoàn thành bài. '
              'Thời gian học thực được ghi riêng.'),
        ],
      ],
      const SizedBox(height: AppSpace.s12),
      if (widget.agentFocused)
        FilledButton.icon(onPressed: refreshPlan,
            icon: const Icon(Icons.refresh_rounded),
            label: Text(refreshLabel, textAlign: TextAlign.center))
      else
        OutlinedButton(onPressed: refreshPlan, child: Text(refreshLabel)),
    ]);
  }

  Future<void> _editPlan() async {
    // A survey goal can be broader than any supported roadmap choice. Keep
    // it visible but never preselect or persist an unrelated default.
    var goal = _goals.contains(_goal) ? _goal : null;
    String? goalOverride;
    var minutes = _duration;
    final skills = {..._skills};
    var skillsEdited = false;
    var saving = false;
    var failed = false;
    var replanAfterSave = false;

    Future<void> save(BuildContext sheet, StateSetter update) async {
      if (saving || !_lease.isCurrent ||
          !RoadmapPreferencesService.validSkillSelection(skills)) {
        return;
      }
      update(() => saving = true);
      try {
        final previousKey = _pathPreferenceKey;
        await _preferences.save(
            goal: goalOverride, minutes: minutes, skills: skills,
            preserveSkills: !skillsEdited);
        final saved = await _preferences.load();
        final nextKey = saved.pathPreferenceKey(targetBand: _data?.targetBand);
        if (mounted && _lease.isCurrent) {
          setState(() {
            _goal = saved.profileGoal;
            _duration = saved.minutes ?? minutes;
            _durationSelected = saved.minutes != null;
            _skills = saved.skills;
            _skillsExplicitlySaved = saved.savedSkills != null;
            _pathPreferenceKey = nextKey;
            if (previousKey != nextKey) {
              replanAfterSave = widget.agentFocused &&
                  (_heldPath != null || _heldUnavailable);
              _heldPath = null;
              _heldUnavailable = false;
            }
            if (_heldPath == null && !_heldUnavailable) _clearStudyPlan();
          });
        }
        if (sheet.mounted && ModalRoute.of(sheet)?.isCurrent == true) {
          Navigator.pop(sheet);
        }
      } catch (_) {
        if (sheet.mounted && mounted && _lease.isCurrent) {
          update(() {
            saving = false;
            failed = true;
          });
        }
      }
    }

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => StatefulBuilder(
        builder: (context, update) {
          final type = Theme.of(context).textTheme;
          return SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Mục tiêu học tập', style: type.titleLarge),
                if (goal == null)
                  _text(_goal == null
                      ? 'Chưa chọn mục tiêu. Bạn có thể giữ nguyên.'
                      : 'Mục tiêu hiện tại: $_goal. Giữ nguyên nếu không chọn mục tiêu mới.'),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final g in _goals)
                      ChoiceChip(
                        label: Text(g),
                        selected: g == goal,
                        onSelected: saving
                            ? null
                            : (selected) {
                                if (selected) {
                                  update(() {
                                    goal = g;
                                    goalOverride = g;
                                  });
                                }
                              },
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                Text('Phút mỗi ngày', style: type.titleMedium),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final m in _minutes)
                      ChoiceChip(
                        label: Text('$m'),
                        selected: minutes == m,
                        onSelected:
                            saving ? null : (_) => update(() => minutes = m),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                Text('Kỹ năng ưu tiên', style: type.titleMedium),
                PreferredSkillsPicker(
                  skills: skills,
                  enabled: !saving,
                  onChanged: (next) => update(() {
                    skillsEdited = true;
                    skills
                      ..clear()
                      ..addAll(next);
                  }),
                ),
                const SizedBox(height: 12),
                _text(failed
                    ? 'Chưa lưu được kế hoạch. Lựa chọn của bạn vẫn còn ở đây.'
                    : 'Thay đổi kế hoạch không làm mất tiến độ đã học.'),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: saving || !RoadmapPreferencesService.validSkillSelection(skills)
                      ? null : () => save(context, update),
                  child: Text(saving
                      ? 'Đang lưu…'
                      : failed
                          ? 'Thử lại'
                          : 'Lưu kế hoạch'),
                ),
              ],
            ),
          );
        },
      ),
    );
    if (replanAfterSave && mounted && _lease.isCurrent && _data != null) {
      await _refreshStudyPlan(_data!);
    }
  }

  String _path(String key) => switch (key) {
        'ipa' => '/listening/ipa',
        'dictation' => '/dictation',
        _ => _catalogPath(MaterialModule.values.byName(key)),
      };

  Widget _progress(String key) {
    final translation = key == 'translation';
    final section = RoadmapSection.values.byName(translation ? 'writing' : key);
    final counts = _counts?[section] ??
        const RoadmapSectionProgress.readFailed();
    final completion = _counts?.completion;
    // Current-only snapshots use speaking for the verified Forecast cohort.
    // For a retained/legacy snapshot, only a separately identified Forecast
    // cohort is eligible; a combined archived Speaking count is not.
    final evidence = switch (key) {
      'speaking' => _counts == null
          ? const ProfileCoverageEvidence.readFailed()
          : completion?.forecast ??
              (_repo.currentCatalogOnly ? completion?.speaking : null) ??
              const ProfileCoverageEvidence.notTracked(),
      'writing' => _counts == null
          ? const ProfileCoverageEvidence.readFailed()
          : completion?.currentTask2 ??
              const ProfileCoverageEvidence.notTracked(),
      _ => null,
    };
    final done = evidence == null ? counts.completed : evidence.completed;
    final total = evidence == null ? counts.total : evidence.total;
    final value = evidence == null ? counts.fraction : evidence.fraction;
    final state = evidence?.state ?? counts.state;
    final unit = switch (key) {
      'speaking' => state == RoadmapProgressState.countOnly
          ? 'câu Forecast đã xác nhận trong lịch sử còn lưu'
          : 'câu Forecast hiện hành đã xác nhận',
      'writing' => 'đề Task 2 đã xác nhận hoàn thành',
      _ => switch (counts.unit) {
          RoadmapProgressUnit.deckCards => 'thẻ',
          RoadmapProgressUnit.lessons => key == 'dictation'
              ? 'bài đã kiểm đủ câu trong tối đa 20 lượt còn lưu'
              : 'bài',
          RoadmapProgressUnit.submittedTests => 'bài đã nộp',
          RoadmapProgressUnit.sentences => 'câu dịch',
          RoadmapProgressUnit.soundPairs => total == null
              ? 'cặp âm từng hoàn thành trong lượt còn lưu'
              : 'cặp âm',
          null => '',
        },
    };
    final module = key == 'ipa' || key == 'dictation'
        ? null
        : MaterialModule.values.byName(translation ? 'writing' : key);
    final title = switch (key) {
      'speaking' => 'Nói · Forecast',
      'writing' => 'Viết · Task 2',
      'translation' => 'Luyện dịch câu',
      'dictation' => 'Chép chính tả',
      _ => _labels[key]!,
    };
    final area = materialArea(module ?? MaterialModule.listening);
    final color = area.foregroundFor(context);
    return InkWell(
      key: ValueKey('progress-$key'),
      onTap: () => _open(translation ? '/writing/translation' : _path(key)),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: area.backgroundFor(context),
              child: Icon(
                translation
                    ? Icons.translate_outlined
                    : module == null
                        ? (key == 'dictation' ? Icons.edit_outlined : Icons.graphic_eq)
                        : materialIcon(module),
                size: 20,
                color: color,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    title,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 4),
                  if (done != null)
                    _text(
                      [
                        '$done${total == null ? '' : '/$total'}',
                        unit,
                        if (value != null)
                          value > 0 && value < .01
                              ? '· <1%'
                              : '· ${(value * 100).round()}%',
                      ].join(' '),
                    ),
                  if (value != null) ...[
                    const SizedBox(height: 6),
                    LearningProgressBar(value: value, color: color),
                  ] else if (state == RoadmapProgressState.readFailed) ...[
                    _text('Chưa đọc được tiến độ'),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: _load,
                        icon: const Icon(Icons.refresh, size: 18),
                        label: const Text('Thử lại'),
                      ),
                    ),
                  ] else
                    _text(state == RoadmapProgressState.notTracked
                        ? 'Chưa theo dõi'
                        : 'Chưa xác định tổng'),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, size: 18),
          ],
        ),
      ),
    );
  }

  List<Widget> _library() {
    bool matches(String title) =>
        title.toLowerCase().contains(_query.trim().toLowerCase());
    final keys = _labels.keys.where((key) => matches(_labels[key]!));
    final lessons = _data!.modules
        .expand((m) => m.activities)
        .where((a) => matches(a.title));
    return [
      TextFormField(
        initialValue: _query,
        onChanged: (v) => setState(() => _query = v),
        decoration: const InputDecoration(
          prefixIcon: Icon(Icons.search),
          hintText: 'Tìm học liệu',
        ),
      ),
      if (keys.isEmpty && lessons.isEmpty)
        const Padding(
          padding: EdgeInsets.all(20),
          child: Text('Không tìm thấy học liệu'),
        ),
      if (keys.isNotEmpty) _section('Danh mục học liệu'),
      for (final key in keys)
        Card(
          margin: const EdgeInsets.only(bottom: 12),
          child: ListTile(
            leading: Icon(key == 'ipa'
                ? Icons.graphic_eq
                : key == 'dictation'
                    ? Icons.edit_outlined
                    : materialIcon(MaterialModule.values.byName(key))),
            title: Text(_labels[key]!),
            trailing: const Icon(Icons.arrow_forward),
            onTap: () => _open(_path(key)),
          ),
        ),
      if (lessons.isNotEmpty) _section('Bài đã lưu'),
      for (final a in lessons)
        Card(
          margin: const EdgeInsets.only(bottom: 12),
          child: ListTile(
            title: Text(a.title),
            subtitle: Text(a.module.label),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _open(_activityPath(a)),
          ),
        ),
    ];
  }

  // The focused AI entry uses the same saved goal and planner, without
  // duplicating the Profile library, progress cards or circular AI link.
  List<Widget> _agentOverview() {
    final data = _data!;
    final held = _heldPath;
    if (held != null) {
      return [
      AgentNounsPathTimeline(path: held, time: _agentDailyTime,
          onEdit: _opening ? null : _editPlan,
          onStart: _opening ? null : () => _startHeldPath(held),
          onNext: _opening ? null : _nextHeldPath,
          onRetryTime: _opening ? null : _onAgentTimeChanged),
      ];
    }
    if (_heldUnavailable) {
      return [
      TextButton(onPressed: _editPlan, child: const Text('Chỉnh kế hoạch')),
      LearningStatePanel(kind: LearningStateKind.error,
          message: 'Chưa xác minh được lộ trình đang học.', onRetry: _load),
      ];
    }
    return [
      _agentGoalSummary(data),
      const LearningSection('Bài học cho hôm nay',
          description: 'Ưu tiên ôn đến hạn và học tiếp bài đang dở.'),
      _studyPlanPanel(data),
      const SizedBox(height: AppSpace.s8),
      _text('Quỹ phút chỉ là gợi ý. Bạn có thể chọn bài học dài hơn hoặc tiếp tục học sau khi đạt mục tiêu.'),
      OutlinedButton.icon(
        onPressed: _opening ? null : _openAgentCatalog,
        icon: const Icon(Icons.arrow_forward_rounded),
        label: const Text('Tự chọn học liệu', textAlign: TextAlign.center),
      ),
      const SizedBox(height: 12),
      _text('Gợi ý theo quy tắc, tự cập nhật sau khi học; chưa lưu thành lịch.'),
    ];
  }

  Widget _agentGoalSummary(MaterialProgressSnapshot data) {
    final type = Theme.of(context).textTheme;
    return _panel([
      Row(children: [
        Expanded(child: Text('Kế hoạch của bạn', style: type.labelLarge)),
        IconButton(tooltip: 'Chỉnh kế hoạch',
            onPressed: _opening ? null : _editPlan,
            icon: const Icon(Icons.tune_rounded)),
      ]),
      Text(_goal ?? 'Chưa thiết lập mục tiêu', style: type.titleLarge),
      const SizedBox(height: AppSpace.s4),
      _text('${_durationSelected ? '$_duration phút/ngày' : 'Chưa chọn thời lượng'} · '
          '${_skills.isEmpty ? 'Tất cả kỹ năng' : _skills.map((k) => _labels[k]).join(', ')}'),
      if (data.targetBand != null)
        _text('Mục tiêu IELTS ${data.targetBand!.toStringAsFixed(1)}'),
      const Divider(height: AppSpace.s24),
      if (_agentDailyTime case final measured?)
        StudyTimeGoalProgress(time: measured)
      else ...[
        _text('Chưa đọc được thời gian học hôm nay.'),
        TextButton(onPressed: _load, child: const Text('Thử lại thời gian học')),
      ],
    ]);
  }

  Widget _goalPanel(MaterialProgressSnapshot data) {
    final type = Theme.of(context).textTheme;
    return _panel([
          Row(
            children: [
              Expanded(child: Text('Mục tiêu học tập', style: type.labelLarge)),
              IconButton(
                tooltip: 'Chỉnh kế hoạch',
                onPressed: _editPlan,
                icon: const Icon(Icons.edit_outlined),
              ),
            ],
          ),
          Text(
            _goal ?? 'Chưa thiết lập lộ trình cá nhân',
            style: type.titleMedium,
          ),
          if (data.targetBand != null)
            Text('Mục tiêu IELTS ${data.targetBand!.toStringAsFixed(1)}'),
          const SizedBox(height: 8),
          Text(
            '${_durationSelected ? '$_duration phút/ngày' : 'Chưa chọn thời lượng'} · ${_skills.isEmpty ? 'Tất cả kỹ năng' : _skills.map((k) => _labels[k]).join(', ')}',
          ),
          if (_goal == null || _goal == _goals.first) ...[
            const Divider(height: 24),
            Text('Lộ trình học liệu A1 → B2', style: type.titleSmall),
            _text(
              'Nếu bỏ qua kiểm tra, bạn có thể bắt đầu từ A1. Đây là thứ tự học liệu, không phải kết quả xếp trình độ.',
            ),
          ],
        ], purple: true);
  }

  List<Widget> _overview() {
    final data = _data!;
    final active = data.continuing;
    final primary = _skills.firstOrNull ??
        switch (_goal) {
          'Luyện thi IELTS' => 'ielts',
          'Giao tiếp' => 'speaking',
          _ => 'cefr',
        };
    final current = active
            .where(
              (a) => _skills.contains(
                a.ipaCategoryId != null ? 'ipa' : a.module.name,
              ),
            )
            .firstOrNull ??
        active.firstOrNull;
    final type = Theme.of(context).textTheme;
    return [
      SegmentedButton<bool>(
        showSelectedIcon: false,
        segments: const [
          ButtonSegment(value: false, label: Text('Lộ trình')),
          ButtonSegment(value: true, label: Text('Học liệu')),
        ],
        selected: {_materials},
        onSelectionChanged: (v) => setState(() => _materials = v.single),
      ),
      const SizedBox(height: 16),
      if (_materials)
        ..._library()
      else ...[
        _goalPanel(data),
        _section(current == null ? 'Bắt đầu học' : 'Bài đang học'),
        _panel([
          Text(current?.title ?? _labels[primary]!, style: type.titleMedium),
          if (current != null) ...[
            const SizedBox(height: 8),
            if (current.fraction != null)
              _text(
                '${current.done}/${current.total} ${current.module.unit} đã làm',
              ),
            LearningProgressBar(value: current.fraction),
          ],
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _opening
                ? null
                : () =>
                    current == null ? _open(_path(primary)) : _resume(current),
            icon: const Icon(Icons.play_arrow_rounded),
            label: const Text('Tiếp tục học'),
          ),
        ]),
        _section('Đề xuất hôm nay'),
        _studyPlanPanel(data),
        _section(
          'Tiến độ từng phần',
          description: 'Theo học liệu đã ghi nhận, không đánh giá trình độ.',
        ),
        _panel([
          for (final key in _labels.keys) _progress(key),
          _progress('translation'),
        ]),
        _section('Lịch sử học liệu'),
        for (final module in data.modules)
          ModuleProgressCard(
            data: module,
            onTap: () => _open('/profile/roadmap/${module.module.name}'),
          ),
        _section('Flashcards & ôn tập'),
        _panel([
          _metric(
            'Thẻ đến hạn đã lưu',
            data.dueCards?.toString() ?? 'Chưa đọc được',
            Icons.schedule,
          ),
          _text('Lịch đã lưu trên thiết bị này; kiểm tra thẻ có thể ôn khi mở.'),
          _metric('Thẻ đã ôn hôm nay', 'Chưa xác định', Icons.today_outlined),
          _metric(
            'Thẻ có tương tác hôm nay',
            data.verifiedReviewedToday?.toString() ?? 'Chưa xác định',
            Icons.touch_app_outlined,
          ),
          if (data.verifiedReviewedToday == null && _lease.owner != null)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _load,
                icon: const Icon(Icons.refresh),
                label: const Text('Thử lại số thẻ tương tác'),
              ),
            ),
          _metric(
            'Bộ thẻ đã hoàn tất có đủ dữ liệu',
            data.verifiedCompletedDecks?.toString() ?? 'Chưa xác định',
            Icons.task_alt,
          ),
          if (data.verifiedCompletedDecks == null && _lease.owner != null)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _load,
                icon: const Icon(Icons.refresh),
                label: const Text('Thử lại số bộ thẻ'),
              ),
            ),
          const SizedBox(height: 8),
          _text(
            'Bản ghi trên thiết bị này chưa phân biệt học lần đầu và ôn SRS.',
          ),
          const SizedBox(height: 8),
          _text(
            'Mỗi ID thẻ đã lưu chỉ được tính một lần. Lượt ôn không làm tăng số bài học hoàn thành.',
          ),
          const SizedBox(height: 12),
          if ((data.dueCards ?? 0) > 0)
            FilledButton(
              onPressed: () => _open(
                '/flashcard-review',
                extra: {
                  'level': 'SM2_REVIEW',
                  'levelTitle': 'Ôn đến hạn',
                  'mode': 'smart_review',
                },
              ),
              child: const Text('Mở hàng đợi ôn tập'),
            ),
          TextButton(
            onPressed: () => _open('/personal-decks'),
            child: const Text('Mở thư viện bộ thẻ'),
          ),
        ]),
        _section('Lộ trình AI cá nhân hóa'),
        _panel([
          const ProgressStatusIndicator(MaterialProgressStatus.unavailable),
          const SizedBox(height: 10),
          _text(
            'Lộ trình AI cá nhân hóa chưa sẵn sàng. Khi có lộ trình được xác nhận, giai đoạn, bài tiếp theo và lý do đề xuất sẽ xuất hiện tại đây.',
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: () => _open('/ai/tools/agent'),
            child: const Text('Xem tính năng lộ trình AI'),
          ),
        ]),
      ],
    ];
  }

  Widget _metric(String title, String value, IconData icon) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(children: [
        Icon(icon, size: 20, color: AppColors.of(context).primary),
        const SizedBox(width: 10),
        Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 3),
          Text(value, style: Theme.of(context).textTheme.titleMedium),
        ])),
      ]));

  List<Widget> _module() {
    final module = _data!.modules.singleWhere((m) => m.module == widget.module);
    final all = List<MaterialActivity>.of(module.activities)
      ..sort((a, b) {
        final aActive = a.status == MaterialProgressStatus.inProgress ? 0 : 1;
        final bActive = b.status == MaterialProgressStatus.inProgress ? 0 : 1;
        return aActive != bActive
            ? aActive.compareTo(bActive)
            : (b.updatedAt ?? DateTime(1970))
                .compareTo(a.updatedAt ?? DateTime(1970));
      });
    final filtered = all
        .where((a) => switch (_filter) {
              1 => a.status == MaterialProgressStatus.inProgress,
              2 => a.finished,
              3 => a.status == MaterialProgressStatus.notStarted,
              _ => true,
            })
        .toList();
    return [
      _panel([
        Icon(materialIcon(module.module),
            color: materialArea(module.module).foregroundFor(context),
            size: 28),
        const SizedBox(height: 12),
        Text(module.module.label,
            style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 12),
        // The retry panel below owns read errors.
        if (module.error == null) ...[
          Text(module.completionSummary),
          if (module.unknownCount == 0) ...[
            const SizedBox(height: 12),
            LearningProgressBar(value: module.fraction),
          ],
        ],
        if (module.fraction != null) ...[
          const SizedBox(height: 8),
          Text('${(module.fraction! * 100).round()}%'),
        ],
        const SizedBox(height: 10),
        _text(
            'Chỉ tính học liệu đã theo dõi. Bạn có thể khám phá học liệu mới trong Học tập.'),
      ], purple: true),
      const SizedBox(height: 20),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final (i, label)
            in ['Tất cả', 'Đang học', 'Hoàn thành', 'Chưa học'].indexed)
          FilterChip(
              label: Text(label),
              selected: _filter == i,
              onSelected: (_) => setState(() => _filter = i)),
      ]),
      const SizedBox(height: 16),
      if (module.error != null)
        LearningStatePanel(
            kind: LearningStateKind.error,
            message: module.error,
            onRetry: _load)
      else if (filtered.isEmpty)
        _panel([
          Text(all.isEmpty
              ? 'Chưa có dữ liệu tiến độ cho mục học liệu này.'
              : 'Không có học liệu ở trạng thái đã chọn.'),
          const SizedBox(height: 10),
          _text(switch (module.module) {
            MaterialModule.writing ||
            MaterialModule.speaking =>
              'Phần luyện này chưa hỗ trợ lưu vị trí và tiến độ. Việc mở học liệu không được tính là hoàn thành.',
            MaterialModule.reading =>
              'Hiện chỉ đọc kết quả đã nộp. Bản nháp từng câu chưa được lưu.',
            _ =>
              'Mở học liệu để bắt đầu; dữ liệu sẽ được hiển thị sau khi có bản ghi được lưu.',
          }),
        ])
      else
        for (final a in filtered)
          LessonProgressTile(activity: a, onTap: () => _open(_activityPath(a))),
      const SizedBox(height: 16),
      OutlinedButton(
          onPressed: () => _open(_catalogPath(module.module)),
          child: const Text('Mở học liệu trong Học tập')),
    ];
  }

  List<Widget> _lesson() {
    final a = _activity;
    if (a == null) {
      return [
        const LearningStatePanel(
            kind: LearningStateKind.empty,
            title: 'Không tìm thấy tiến độ',
            message: 'Bản ghi không còn thuộc tài khoản này trên thiết bị.')
      ];
    }
    final words = (_topic?['words'] as List?)?.cast<Map<String, dynamic>>();
    return [
      _panel([
        Text(a.module.label, style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(height: 8),
        Text(_topic?['title'] as String? ?? a.title,
            style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 12),
        ProgressStatusIndicator(a.status),
        const SizedBox(height: 12),
        LearningProgressBar(value: a.fraction),
        if (a.fraction != null) ...[
          const SizedBox(height: 8),
          Text('${(a.fraction! * 100).round()}%'),
        ],
        if (a.done != null && a.total != null) ...[
          const SizedBox(height: 10),
          Text(
              '${a.done}/${a.total} ${a.module == MaterialModule.grammar ? 'bài ghi nhận' : '${a.module.unit} đã làm'}'),
        ],
        if (a.position != null) ...[
          const SizedBox(height: 8),
          Text('Vị trí đã lưu: ${a.position}')
        ],
        const SizedBox(height: 8),
        _text(a.syncLabel),
        if (a.note != null) ...[const SizedBox(height: 12), _text(a.note!)],
      ], purple: true),
      const SizedBox(height: 16),
      if (_topicError != null)
        LearningStatePanel(
            kind: LearningStateKind.error,
            message: _topicError,
            onRetry: _load),
      if (a.canOpen && (a.deck == null || words != null))
        FilledButton(
            onPressed: _opening ? null : () => _resume(a),
            child: _opening
                ? const CustomLoading()
                : Text(switch (a.status) {
                    MaterialProgressStatus.unavailable
                        when a.ipaCategoryId != null => 'Mở cặp âm',
                    MaterialProgressStatus.notStarted => 'Học ngay',
                    _ => a.finished ? 'Ôn lại' : 'Tiếp tục học',
                  })),
      if (!a.canOpen)
        _panel([
          const ProgressStatusIndicator(MaterialProgressStatus.unavailable),
          const SizedBox(height: 8),
          _text(
              'Chưa có checkpoint có thể khôi phục cho bản ghi này. Kết quả đã lưu không bị thay đổi.'),
        ]),
      if (words != null) ...[
        _section('Nội dung trong bài',
            description:
                '${words.length} từ · Thứ tự hiện tại của học liệu được phép học.'),
        // Only the selected lesson payload is loaded. Limit the initial list.
        for (final (i, word)
            in words.take(_showAll ? words.length : 20).indexed)
          Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                  leading: Text('${i + 1}'),
                  title: Text(word['title'] as String),
                  subtitle: Text(word['viword'] as String? ?? ''),
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    if (_detailAnsweredIds.contains(word['id']))
                      const Tooltip(
                          message: 'Đã học / tự đánh giá',
                          child: Icon(Icons.check_circle_outline, size: 20)),
                    if (a.deck?.lastViewedWordId == word['id'])
                      const Tooltip(
                          message: 'Vị trí đã lưu',
                          child: Icon(Icons.bookmark_outline, size: 20)),
                  ]))),
        if (words.length > 20)
          TextButton(
              onPressed: () => setState(() => _showAll = !_showAll),
              child:
                  Text(_showAll ? 'Thu gọn' : 'Xem tất cả ${words.length} từ')),
      ],
      const SizedBox(height: 16),
      OutlinedButton(
          onPressed: () => _open(_catalogPath(a.module)),
          child: const Text('Mở học liệu trong Học tập')),
    ];
  }
}
