import '../../../core/widgets/custom_loading.dart';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/storage/user_scope.dart';
import '../../../models/edu_word.dart';
import '../../../models/material_progress.dart';
import '../../../models/roadmap_section_progress.dart';
import '../../../services/cloud_learning_catalog.dart';
import '../../../services/grammar_study_checkpoint_repository.dart';
import '../../../services/entry_check_recommendation.dart';
import '../../../services/practice_review_deadline.dart';
import '../../../services/reading_review_recommendation.dart';
import '../../../services/original_reading_review_recommendation.dart';
import '../../../services/original_reading_typed_review_recommendation.dart';
import '../../../services/original_listening_review_recommendation.dart';
import '../../../services/original_dictation_review_recommendation.dart';
import '../../../services/original_grammar_review_recommendation.dart';
import '../../../services/grammar_timebox_service.dart';
import '../../../services/material_progress_repository.dart';
import '../../../services/study_plan_service.dart';
import '../../../services/study_time_service.dart';
import '../../../services/vocabulary_practice_timebox_service.dart';
import '../../../services/roadmap_preferences_service.dart';
import '../../../shared/widgets/learning_ui.dart';
import '../../../shared/widgets/material_progress_widgets.dart';
import '../../../shared/widgets/study_time_goal_progress.dart';

/// Profile's progress center. Learning remains the content discovery surface.
class MaterialRoadmapScreen extends StatefulWidget {
  const MaterialRoadmapScreen({
    super.key,
    this.module,
    this.activityId,
    this.repository,
    this.planGrammarLoader,
    this.grammarCheckpointLoader,
    this.agentFocused = false,
  }) : assert(!agentFocused || (module == null && activityId == null));
  final bool agentFocused;
  final MaterialModule? module;
  final String? activityId;
  final MaterialProgressRepository? repository;
  final Future<List<StudyPlanLesson>> Function()? planGrammarLoader;
  final Future<GrammarStudyCheckpoint?> Function()? grammarCheckpointLoader;
  @override
  State<MaterialRoadmapScreen> createState() => _MaterialRoadmapScreenState();
}

class _MaterialRoadmapScreenState extends State<MaterialRoadmapScreen> {
  late final _repo = widget.repository ?? MaterialProgressRepository();
  final _lease = UserScope.instance.capture();
  MaterialProgressSnapshot? _data;
  MaterialActivity? _detailActivity;
  Set<int> _detailAnsweredIds = {};
  Map<String, dynamic>? _topic;
  String? _error, _topicError;
  bool _loading = true, _opening = false, _showAll = false, _materials = false;
  bool _focusedRouteOpening = false;
  final _preferences = RoadmapPreferencesService();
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
  ({VocabularyTimeboxTarget target, int minutes})? _vocabularySession;
  ({EntryCheckRecommendation recommendation, int minutes})? _readingSession;
  int? _originalReadingMinutes;
  int? _originalListeningMinutes;
  ({EntryCheckRecommendation recommendation, int minutes})? _listeningReviewSession;
  ({EntryCheckRecommendation recommendation, int minutes})? _dictationReviewSession;
  ({EntryCheckRecommendation recommendation, int minutes})? _grammarReviewSession;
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
      _clearStudyPlan();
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
    if (path == '/flashcard-review') {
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
    }
    if (widget.agentFocused &&
        (!mounted || !_lease.isCurrent || _focusedRouteOpening)) {
      return;
    }
    if (widget.agentFocused) _focusedRouteOpening = true;
    try {
      await context.push(path, extra: extra);
      if (mounted && _lease.isCurrent) await _load();
    } finally {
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
    return LearningPage(
        title: title,
        showBackButton: true,
        onRefresh: _load,
        children: [
          if (!_lease.isCurrent)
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
    _vocabularySession = null;
    _readingSession = null;
    _originalReadingMinutes = null;
    _originalListeningMinutes = null;
    _listeningReviewSession = null;
    _dictationReviewSession = null;
    _grammarReviewSession = null;
    _planning = false;
    _planCatalogUnavailable = false;
  }

  Future<List<StudyPlanLesson>> _loadPlanGrammar() async {
    // The repository-only grammar export contains answer keys and is not
    // bundled. In offline mode there is no verified duration catalog yet.
    if (!CloudLearningCatalog.enabled) return const [];
    final rows = await CloudLearningCatalog.instance.load('grammar');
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

  Future<void> _proposeStudyPlan(MaterialProgressSnapshot data, {bool extraPractice = false}) async {
    if (_planning || _readingDue || !_lease.isCurrent) return;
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
      _vocabularySession = null;
      _readingSession = null;
      _originalReadingMinutes = null;
      _originalListeningMinutes = null;
      _listeningReviewSession = null;
      _dictationReviewSession = null;
      _grammarReviewSession = null;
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
            checkpoint = saved;
          }
        } catch (_) {
          // A private checkpoint read never blocks the published catalog fallback.
        }
        if (!mounted || !_lease.isCurrent || version != _planVersion) return;
        if (checkpoint == null) {
          try {
            final load = widget.planGrammarLoader ?? _loadPlanGrammar;
            catalog = await load().timeout(const Duration(seconds: 8));
          } catch (_) {
            unavailable = true;
          }
        }
      }
    }
    if (!mounted || !_lease.isCurrent || version != _planVersion) return;
    final plan = checkpoint != null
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
    if (checkpoint == null && !unavailable && remaining > 0 &&
        plan.lessons.isEmpty && widget.planGrammarLoader == null) {
      final longIds = <String>{};
      for (final lesson in catalog) {
        if (lesson.minutes > remaining &&
            catalog.where((item) => item.id == lesson.id).length == 1) {
          longIds.add(lesson.id);
        }
      }
      try {
        timebox = await GrammarTimeboxService().choose(
            eligibleLongLessonIds: longIds,
            completedLessonIds: completedIds).timeout(const Duration(seconds: 3));
      } catch (_) {
        // The existing no-fit explanation remains available without a timer.
      }
    }
    if (!mounted || !_lease.isCurrent || version != _planVersion) return;
    VocabularyTimeboxTarget? vocabulary;
    // Fill only otherwise unused suggested minutes. Keep due review,
    // Grammar drafts, complete lessons and Grammar practice priority intact.
    if (checkpoint == null && timebox == null && plan.remainingMinutes > 0) {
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
    // This is a practice allocation only for an explicitly preferred skill.
    // Keep due review, Grammar and the existing playable vocabulary checkpoint
    // priority. Recent exact local practice is available without Cloud access.
    if (skills.contains('reading') && checkpoint == null && timebox == null &&
        vocabulary == null && plan.remainingMinutes > 0) {
      try {
        final deadline = PracticeReviewDeadline(const Duration(seconds: 3));
        DateTime? localTimestamp;
        try {
          final local = OriginalReadingReviewRecommendation(scope: _lease.scope);
          final localReceipt = await local.readCandidate(deadline, DateTime.now().toUtc());
          if (!mounted || !_lease.isCurrent || version != _planVersion) return;
          if (localReceipt != null && !deadline.expired) {
            final candidate = await local.resolve(localReceipt, deadline);
            final launch = candidate?.lesson.extra;
            if (!deadline.expired && launch is OriginalReadingReviewLaunch && launch.isCurrent) {
              reading = candidate;
              localTimestamp = localReceipt.receivedAt;
            }
          }
        } catch (_) {
          // Malformed local evidence does not suppress an independent Cloud review.
        }
        if (!mounted || !_lease.isCurrent || version != _planVersion) return;
        if (!deadline.expired) {
          try {
            final typed = OriginalReadingTypedReviewRecommendation(scope: _lease.scope);
            final receipt = await typed.readCandidate(deadline, DateTime.now().toUtc());
            if (!mounted || !_lease.isCurrent || version != _planVersion) return;
            if (receipt != null && !deadline.expired &&
                (localTimestamp == null || receipt.receivedAt.isAfter(localTimestamp))) {
              final candidate = await typed.resolve(receipt, deadline);
              final launch = candidate?.lesson.extra;
              if (!deadline.expired && launch is OriginalReadingTypedReviewLaunch && launch.isCurrent) {
                reading = candidate;
              }
            }
          } catch (_) {
            // A separate invalid typed practice does not replace a valid local review.
          }
        }
        if (!mounted || !_lease.isCurrent || version != _planVersion) return;
        if (reading == null && !deadline.expired) {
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
        }
      } catch (_) {
        // Optional exact review cannot block the existing proposal.
      }
    }
    if (!mounted || !_lease.isCurrent || version != _planVersion) return;
    EntryCheckRecommendation? listeningReview;
    // Keep due/Grammar/saved vocabulary and any exact Reading review first.
    // If Listening is explicitly selected, an exact current weak result may
    // fill the remaining practice allocation before an unrelated starter.
    if (reading == null && skills.contains('listening') && checkpoint == null &&
        timebox == null && vocabulary == null && plan.remainingMinutes > 0) {
      try {
        final deadline = PracticeReviewDeadline(const Duration(seconds: 3));
        final resolver = OriginalListeningReviewRecommendation(scope: _lease.scope);
        final receipt = await resolver.readCandidate(deadline, DateTime.now().toUtc());
        if (!mounted || !_lease.isCurrent || version != _planVersion) return;
        if (receipt != null && !deadline.expired) {
          final candidate = await resolver.resolve(receipt, deadline);
          final launch = candidate?.lesson.extra;
          if (!deadline.expired && launch is OriginalListeningReviewLaunch && launch.isCurrent) {
            listeningReview = candidate;
          }
        }
      } catch (_) {
        // Invalid or unavailable local evidence never blocks a new practice.
      }
    }
    if (!mounted || !_lease.isCurrent || version != _planVersion) return;
    EntryCheckRecommendation? dictationReview;
    // Dictation is its own explicit preference, not IELTS Listening. Preserve
    // existing exact Reading/Listening and due/Grammar/vocabulary allocation.
    if (reading == null && listeningReview == null && skills.contains('dictation') &&
        checkpoint == null && timebox == null && vocabulary == null &&
        plan.remainingMinutes > 0) {
      try {
        final deadline = PracticeReviewDeadline(const Duration(seconds: 3));
        final resolver = OriginalDictationReviewRecommendation(scope: _lease.scope);
        final receipt = await resolver.readCandidate(deadline, DateTime.now().toUtc());
        if (!mounted || !_lease.isCurrent || version != _planVersion) return;
        if (receipt != null && !deadline.expired) {
          final candidate = await resolver.resolve(receipt, deadline);
          final launch = candidate?.lesson.extra;
          if (!deadline.expired && launch is OriginalDictationReviewLaunch && launch.isCurrent) {
            dictationReview = candidate;
          }
        }
      } catch (_) {
        // Missing/wrong-source history is not a reason to invent weakness.
      }
    }
    if (!mounted || !_lease.isCurrent || version != _planVersion) return;
    EntryCheckRecommendation? grammarReview;
    // Preserve every existing plan allocation. An independently authored
    // section can fill only otherwise unused real study minutes, and only
    // when Grammar is explicitly selected. Source receipt failure does not
    // turn an unavailable catalog into an invented weakness.
    if (reading == null && listeningReview == null && dictationReview == null &&
        skills.contains('grammar') && checkpoint == null && timebox == null &&
        vocabulary == null && plan.remainingMinutes > 0) {
      try {
        final deadline = PracticeReviewDeadline(const Duration(seconds: 3));
        final resolver = OriginalGrammarReviewRecommendation(scope: _lease.scope);
        final receipt = await resolver.readCandidate(deadline, DateTime.now().toUtc());
        if (!mounted || !_lease.isCurrent || version != _planVersion) return;
        if (receipt != null && !deadline.expired) {
          final candidate = await resolver.resolve(receipt, deadline);
          final launch = candidate?.lesson.extra;
          if (!deadline.expired && launch is OriginalGrammarReviewLaunch && launch.isCurrent) {
            grammarReview = candidate;
          }
        }
      } catch (_) {
        // Missing or incompatible local receipt cannot justify a new review.
      }
    }
    if (!mounted || !_lease.isCurrent || version != _planVersion) return;
    // An exact recent review stays first. When none is currently usable,
    // the bundled StudyDeck original six-question route is a real alternative.
    // Allocate minutes to practice, never an estimated completion duration.
    final originalReadingMinutes = reading == null && listeningReview == null &&
            dictationReview == null && grammarReview == null &&
            skills.contains('reading') &&
            checkpoint == null &&
            timebox == null &&
            vocabulary == null &&
            plan.remainingMinutes > 0
        ? plan.remainingMinutes
        : null;
    final originalListeningMinutes = reading == null && listeningReview == null &&
            dictationReview == null && grammarReview == null &&
            originalReadingMinutes == null &&
            skills.contains('listening') &&
            checkpoint == null &&
            timebox == null &&
            vocabulary == null &&
            plan.remainingMinutes > 0
        ? plan.remainingMinutes
        : null;
    final resumed = checkpoint;
    setState(() {
      _studyPlan = plan;
      _grammarSession =
          resumed == null ? null : (checkpoint: resumed, minutes: remaining);
      _grammarTimebox = timebox == null
          ? null
          : (target: timebox, minutes: remaining);
      _vocabularySession = vocabulary == null
          ? null
          : (target: vocabulary, minutes: plan.remainingMinutes);
      _readingSession = reading == null
          ? null
          : (recommendation: reading, minutes: plan.remainingMinutes);
      _originalReadingMinutes = originalReadingMinutes;
      _originalListeningMinutes = originalListeningMinutes;
      _listeningReviewSession = listeningReview == null
          ? null
          : (recommendation: listeningReview, minutes: plan.remainingMinutes);
      _dictationReviewSession = dictationReview == null
          ? null
          : (recommendation: dictationReview, minutes: plan.remainingMinutes);
      _grammarReviewSession = grammarReview == null
          ? null
          : (recommendation: grammarReview, minutes: plan.remainingMinutes);
      _planCatalogUnavailable = unavailable;
      _planning = false;
    });
  }

  Future<void> _startTimebox(GrammarTimeboxTarget target, int minutes) async {
    if (_opening || !_lease.isCurrent) return;
    setState(() => _opening = true);
    try {
      await _open('/grammar/lesson', extra: {
        'lessonId': target.lessonId,
        'startSubtopicId': target.subtopicId,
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
      OriginalReadingReviewLaunch value => value.isCurrent,
      OriginalReadingTypedReviewLaunch value => value.isCurrent,
      _ => false,
    };
    if (!current()) return;
    final version = _planVersion;
    setState(() => _opening = true);
    try {
      final ready = await (switch (launch) {
        ReadingReviewLaunch value => value.revalidate(),
        OriginalReadingReviewLaunch value => value.revalidate(),
        OriginalReadingTypedReviewLaunch value => value.revalidate(),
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
      await _open(recommendation.lesson.route,
          extra: launch is OriginalReadingReviewLaunch ||
               launch is OriginalReadingTypedReviewLaunch ? launch : null);
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  Future<void> _startListeningReview(EntryCheckRecommendation recommendation) async {
    final launch = recommendation.lesson.extra;
    if (_opening || !_lease.isCurrent || launch is! OriginalListeningReviewLaunch ||
        !launch.isCurrent || recommendation.lesson.id != launch.sourceId ||
        recommendation.lesson.route != '/listening/studydeck-practice' ||
        !identical(_listeningReviewSession?.recommendation, recommendation)) {
      return;
    }
    final version = _planVersion;
    setState(() => _opening = true);
    try {
      final ready = await launch.revalidate();
      if (!mounted || !_lease.isCurrent || version != _planVersion ||
          ModalRoute.of(context)?.isCurrent != true ||
          !identical(_listeningReviewSession?.recommendation, recommendation)) {
        return;
      }
      if (!ready || !launch.isCurrent) {
        setState(() => _listeningReviewSession = null);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Chưa mở được bài Listening. Làm mới gợi ý để kiểm tra lại.'),
        ));
        return;
      }
      // The typed destination independently revalidates the same latest
      // submission and opens the exact source; no answers or score passed.
      await _open(recommendation.lesson.route, extra: launch);
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  Future<void> _startDictationReview(EntryCheckRecommendation recommendation) async {
    final launch = recommendation.lesson.extra;
    if (_opening || !_lease.isCurrent || launch is! OriginalDictationReviewLaunch ||
        !launch.isCurrent || !identical(_lease.scope, launch.lease.scope) ||
        _lease.owner != launch.lease.owner || _lease.generation != launch.lease.generation ||
        recommendation.lesson.id != launch.exerciseId ||
        recommendation.lesson.route != '/dictation/studydeck-practice' ||
        !identical(_dictationReviewSession?.recommendation, recommendation)) {
      return;
    }
    final version = _planVersion;
    setState(() => _opening = true);
    try {
      final ready = await launch.revalidate();
      if (!mounted || !_lease.isCurrent || version != _planVersion ||
          ModalRoute.of(context)?.isCurrent != true ||
          !identical(_dictationReviewSession?.recommendation, recommendation)) {
        return;
      }
      if (!ready || !launch.isCurrent) {
        setState(() => _dictationReviewSession = null);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Chưa mở được bài chép chính tả. Làm mới gợi ý để kiểm tra lại.'),
        ));
        return;
      }
      // The typed destination independently revalidates the same latest
      // submission and opens the exact source; no answers or score passed.
      await _open(recommendation.lesson.route, extra: launch);
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  Future<void> _startGrammarReview(EntryCheckRecommendation recommendation) async {
    final launch = recommendation.lesson.extra;
    if (_opening || !_lease.isCurrent || launch is! OriginalGrammarReviewLaunch ||
        !launch.isCurrent || !identical(_lease.scope, launch.lease.scope) ||
        _lease.owner != launch.lease.owner || _lease.generation != launch.lease.generation ||
        recommendation.lesson.id != launch.sectionId ||
        recommendation.lesson.route != '/grammar/studydeck-practice' ||
        !identical(_grammarReviewSession?.recommendation, recommendation)) {
      return;
    }
    final version = _planVersion;
    setState(() => _opening = true);
    try {
      final ready = await launch.revalidate();
      if (!mounted || !_lease.isCurrent || version != _planVersion ||
          ModalRoute.of(context)?.isCurrent != true ||
          !identical(_grammarReviewSession?.recommendation, recommendation)) {
        return;
      }
      if (!ready || !launch.isCurrent) {
        setState(() => _grammarReviewSession = null);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Chưa mở được bài ngữ pháp. Làm mới gợi ý để kiểm tra lại.'),
        ));
        return;
      }
      // The typed destination independently revalidates the same latest
      // submission and opens the exact source; no answers or score passed.
      await _open(recommendation.lesson.route, extra: launch);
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
    final vocabulary = _vocabularySession;
    final reading = _readingSession;
    final originalReading = _originalReadingMinutes;
    final originalListening = _originalListeningMinutes;
    final listeningReview = _listeningReviewSession;
    final dictationReview = _dictationReviewSession;
    final grammarReview = _grammarReviewSession;
    final shortestLessonMinutes = plan?.shortestEligibleLessonMinutes;
    final allowance = widget.agentFocused ? _agentDailyTime?.remainingMinutes : null;
    return _panel([
      _text(
        'Gợi ý ôn thẻ đến hạn, học tiếp bài đang dở hoặc mở bài có thời lượng. '
        'Chưa lưu thành lịch.'
        '${_durationSelected ? '' : ' Thử với quỹ 10 phút; chưa đặt mục tiêu thời gian.'}',
      ),
      if (widget.agentFocused && _durationSelected && _agentMeasuredTime == null)
        _text('Chưa đọc được thời gian đã học. Gợi ý tạm tính theo mục tiêu ngày.'),
      if (allowance == 0)
        _text('Bạn đã đạt mục tiêu phút học hôm nay. Có thể học thêm nếu muốn.'),
      if (_extraPlan && plan != null)
        _text('Gợi ý học thêm tự chọn trong 5 phút, không phải thời gian bắt buộc.'),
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
            vocabulary != null ||
            reading != null ||
            originalReading != null || originalListening != null || listeningReview != null || dictationReview != null || grammarReview != null)
          Text(
            '${plan.usedMinutes + (session?.minutes ?? 0) + (timebox?.minutes ?? 0) + (vocabulary?.minutes ?? 0) + (reading?.minutes ?? 0) + (originalReading ?? 0) + (originalListening ?? 0) + (listeningReview?.minutes ?? 0) + (dictationReview?.minutes ?? 0) + (grammarReview?.minutes ?? 0)}/'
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
                () => _open(
                      '/grammar/lesson',
                      extra: {
                        'lessonId': session.checkpoint.lessonId,
                        'resumeSubtopicId': session.checkpoint.subtopicId,
                        'sessionMinutes': session.minutes,
                      },
                    )),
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
            vocabulary == null &&
            reading == null &&
            originalReading == null &&
            originalListening == null &&
            listeningReview == null &&
            dictationReview == null &&
            grammarReview == null &&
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
          if (reading.recommendation.lesson.extra is OriginalReadingReviewLaunch ||
              reading.recommendation.lesson.extra is OriginalReadingTypedReviewLaunch)
            _text('Đây là quỹ phút gợi ý, không phải ước tính làm xong đề. '
                'Bạn có thể luyện theo nhịp của mình. Thời gian học thực được ghi riêng.')
          else
            _text('Đây là quỹ phút gợi ý, không phải ước tính làm xong đề. '
                'Bạn có thể đọc lại bản xem trước, không cần bắt đầu hay nộp đủ 40 câu trong thời gian này. '
                'Bản xem trước không chấm điểm hoặc lưu lựa chọn. Thời gian học thực được ghi riêng.'),
        ],
        if (originalReading != null) ...[
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.timer_outlined),
            title: Text('Dành $originalReading phút luyện đọc'),
            subtitle: const Text('Luyện đọc StudyDeck · 6 câu'),
            trailing: const Icon(Icons.chevron_right),
            onTap: _opening
                ? null
                : _planAction(planVersion, () => _open(
                      '/reading/studydeck-practice',
                      extra: _lease,
                    )),
          ),
          _text('Đây là quỹ phút gợi ý, không phải ước tính làm xong bài. '
              'Thời gian học thực được ghi riêng; bạn có thể luyện theo nhịp của mình.'),
        ],
        if (listeningReview != null) ...[
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.headphones_outlined),
            title: Text('Dành ${listeningReview.minutes} phút luyện nghe lại'),
            subtitle: Text('Listening · ${listeningReview.recommendation.lesson.title}'),
            trailing: const Icon(Icons.chevron_right),
            onTap: _opening
                ? null
                : _planAction(planVersion,
                    () => _startListeningReview(listeningReview.recommendation)),
          ),
          _text(listeningReview.recommendation.reason),
          _text('Đây là quỹ phút gợi ý, không phải ước tính làm xong đề. '
              'Thời gian học thực được ghi riêng; bạn có thể luyện theo nhịp của mình.'),
        ],
        if (grammarReview != null) ...[
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.menu_book_outlined),
            title: Text('Dành ${grammarReview.minutes} phút luyện lại ngữ pháp'),
            subtitle: Text(grammarReview.recommendation.lesson.title),
            trailing: const Icon(Icons.chevron_right),
            onTap: _opening
                ? null
                : _planAction(planVersion,
                    () => _startGrammarReview(grammarReview.recommendation)),
          ),
          _text(grammarReview.recommendation.reason),
          _text('Đây là quỹ phút gợi ý, không phải ước tính làm xong bài. '
              'Thời gian học thực được ghi riêng; bạn có thể luyện theo nhịp của mình.'),
        ],
        if (dictationReview != null) ...[
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.edit_outlined),
            title: Text('Dành ${dictationReview.minutes} phút chép chính tả lại'),
            subtitle: Text(dictationReview.recommendation.lesson.title),
            trailing: const Icon(Icons.chevron_right),
            onTap: _opening
                ? null
                : _planAction(planVersion,
                    () => _startDictationReview(dictationReview.recommendation)),
          ),
          _text(dictationReview.recommendation.reason),
          _text('Đây là quỹ phút gợi ý, không phải ước tính làm xong bài. '
              'Thời gian học thực được ghi riêng; bạn có thể luyện theo nhịp của mình.'),
        ],
        if (originalListening != null) ...[
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.headphones_outlined),
            title: Text('Dành $originalListening phút luyện nghe'),
            subtitle: const Text('Luyện nghe StudyDeck · 4 Part · 40 câu'),
            trailing: const Icon(Icons.chevron_right),
            onTap: _opening
                ? null
                : _planAction(planVersion, () => _open(
                      '/listening/studydeck-practice',
                      extra: _lease,
                    )),
          ),
          _text('Đây là quỹ phút gợi ý, không phải ước tính làm xong bài. '
              'Thời gian học thực được ghi riêng; bạn có thể luyện theo nhịp của mình.'),
        ],
        if (timebox != null) ...[
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.timer_outlined),
            title: Text('Học trong ${timebox.minutes} phút'),
            subtitle: Text('Ngữ pháp · ${timebox.target.title}'),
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
      OutlinedButton(
        onPressed: _planning || _readingDue
            ? null
            : () => _refreshStudyPlan(data, extraPractice: allowance == 0),
        child: Text(
          _planning
              ? 'Đang tìm bài…'
              : allowance == 0
                  ? (plan == null ? 'Học thêm' : 'Làm mới gợi ý học thêm')
                  : plan == null
                  ? 'Xem gợi ý hôm nay'
                  : 'Làm mới gợi ý',
        ),
      ),
    ]);
  }

  Future<void> _editPlan() async {
    // A survey goal can be broader than any supported roadmap choice. Keep
    // it visible but never preselect or persist an unrelated default.
    var goal = _goals.contains(_goal) ? _goal : null;
    String? goalOverride;
    var minutes = _duration;
    final skills = {..._skills};
    var saving = false;
    var failed = false;

    Future<void> save(BuildContext sheet, StateSetter update) async {
      if (saving || !_lease.isCurrent) return;
      update(() => saving = true);
      try {
        await _preferences.save(
            goal: goalOverride, minutes: minutes, skills: skills);
        if (mounted && _lease.isCurrent) {
          setState(() {
            if (goalOverride != null) _goal = goalOverride;
            _duration = minutes;
            _durationSelected = true;
            _skills = skills;
            _skillsExplicitlySaved = true;
            _clearStudyPlan();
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
                Wrap(
                  spacing: 8,
                  children: [
                    for (final key in _labels.keys)
                      FilterChip(
                        label: Text(_labels[key]!),
                        selected: skills.contains(key),
                        onSelected: saving
                            ? null
                            : (value) => update(() {
                                  if (value) {
                                    skills.add(key);
                                  } else {
                                    skills.remove(key);
                                  }
                                }),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                _text(failed
                    ? 'Chưa lưu được kế hoạch. Lựa chọn của bạn vẫn còn ở đây.'
                    : 'Thay đổi kế hoạch không làm mất tiến độ đã học.'),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: saving ? null : () => save(context, update),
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
  }

  String _path(String key) => switch (key) {
        'ipa' => '/listening/ipa',
        'dictation' => '/dictation',
        _ => _catalogPath(MaterialModule.values.byName(key)),
      };

  Widget _progress(String key) {
    final counts = _counts?[RoadmapSection.values.byName(key)] ??
        const RoadmapSectionProgress.readFailed();
    final done = counts.completed;
    final total = counts.total;
    final value = counts.fraction;
    final unit = switch (counts.unit) {
      RoadmapProgressUnit.deckCards => 'thẻ',
      RoadmapProgressUnit.lessons => key == 'dictation'
          ? 'bài đã kiểm đủ câu trong tối đa 20 lượt còn lưu'
          : 'bài',
      RoadmapProgressUnit.submittedTests => 'bài đã nộp',
      RoadmapProgressUnit.sentences => 'câu',
      RoadmapProgressUnit.soundPairs => total == null
          ? 'cặp âm từng hoàn thành trong lượt còn lưu'
          : 'cặp âm',
      null => '',
    };
    final module = key == 'ipa' || key == 'dictation'
        ? null
        : MaterialModule.values.byName(key);
    final area = materialArea(module ?? MaterialModule.listening);
    final color = area.foregroundFor(context);
    return InkWell(
      key: ValueKey('progress-$key'),
      onTap: () => _open(_path(key)),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: area.backgroundFor(context),
              child: Icon(
                module == null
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
                    key == 'dictation' ? 'Chép chính tả' : _labels[key]!,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 4),
                  if (done != null)
                    _text(
                      [
                        '$done${total == null ? '' : '/$total'}',
                        unit,
                        if (value != null) '· ${(value * 100).round()}%',
                      ].join(' '),
                    ),
                  if (value != null) ...[
                    const SizedBox(height: 6),
                    LearningProgressBar(value: value, color: color),
                  ] else if (counts.state ==
                      RoadmapProgressState.readFailed) ...[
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
                    _text(counts.state == RoadmapProgressState.notTracked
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
    return [
      _goalPanel(data),
      _panel([
        if (_agentDailyTime case final measured?)
          StudyTimeGoalProgress(time: measured)
        else ...[
          _text('Chưa đọc được thời gian học hôm nay.'),
          TextButton(onPressed: _load, child: const Text('Thử lại thời gian học')),
        ],
      ]),
      _section('Gợi ý theo quy tắc'),
      _studyPlanPanel(data),
      const SizedBox(height: AppSpace.s8),
      _text('Quỹ phút chỉ là gợi ý. Bạn có thể chọn bài học dài hơn hoặc tiếp tục học sau khi đạt mục tiêu.'),
      OutlinedButton.icon(
        onPressed: _opening ? null : _openAgentCatalog,
        icon: const Icon(Icons.arrow_forward_rounded),
        label: const Text('Tự chọn học liệu', textAlign: TextAlign.center),
      ),
      const SizedBox(height: 12),
      _text('AI Agent tự động chưa khả dụng. Đây không phải kế hoạch do AI sinh hoặc tự lưu.'),
    ];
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
        ]),
        _section(
          'Lịch sử học liệu',
          description: 'Xem lại tiến độ của từng bài đã lưu.',
        ),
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
