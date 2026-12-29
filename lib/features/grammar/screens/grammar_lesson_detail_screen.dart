import 'dart:async';
import 'dart:convert';
import 'dart:math' show max;

import '../../../shared/responsive/responsive_builder.dart';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../app/theme.dart';
import '../../../app/routes/study_time_tracking.dart';
import '../../../services/roadmap_progress_service.dart';
import '../../../services/assessment_service.dart';
import '../../../services/cloud_learning_catalog.dart';
import '../../../services/grammar_study_checkpoint_repository.dart';
import '../../../services/grammar_score_repository.dart';
import '../../../services/grammar_nouns_assessment_service.dart';
import '../../../services/grammar_remaining_assessment_service.dart';
import '../../../services/grammar_timebox_service.dart';
import '../../../services/grammar_recommendation_source.dart';
import '../../../core/network/supabase_service.dart';
import '../../../core/storage/user_scoped_storage.dart';
import '../../../core/storage/user_scope.dart';
import '../data/grammar_lessons_repository.dart';
import '../models/grammar_lesson_model.dart';
import '../widgets/grammar_answer_option.dart';
import '../../../shared/widgets/learning_ui.dart';
import '../../../shared/widgets/learn_hub.dart';
import '../../../shared/widgets/app_back_button.dart';

class GrammarLessonDetailScreen extends StatefulWidget {
  final String lessonId;
  final UserLease? launchLease;
  final int initialSubtopicIndex;
  final String? initialSubtopicId;
  final String? resumeSubtopicId;
  final String? startSubtopicId;
  final bool startWithTheory;
  final int? sessionMinutes;

  const GrammarLessonDetailScreen({
    super.key,
    required this.lessonId,
    this.launchLease,
    this.initialSubtopicIndex = 0,
    this.initialSubtopicId,
    this.resumeSubtopicId,
    this.startSubtopicId,
    this.startWithTheory = false,
    this.sessionMinutes,
  });

  @override
  State<GrammarLessonDetailScreen> createState() =>
      _GrammarLessonDetailScreenState();
}

enum _ExactAvailability { ready, denied, failed }

class _GrammarDraftWriteFailure implements Exception {
  const _GrammarDraftWriteFailure();
}

class _GrammarLessonDetailScreenState extends State<GrammarLessonDetailScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  late final RoadmapProgressService _roadmapService;
  final ScrollController _jumperScrollController = ScrollController();

  GrammarLessonModel? _lesson;
  int _activeSubtopicIndex = 0;
  int _currentQuestionIndex = 0;
  final _questionPositions = <String, int>{};
  final _theoryRead = <String>{};
  final _theoryScroll = ScrollController(keepScrollOffset: false);
  String? _theoryEndViewedId;
  final _contentIdentities = <String, String>{};
  late final UserLease _lease = widget.launchLease ?? UserScope.instance.capture();
  late final UserScopedStorage _draftStorage;
  late final _checkpoint = GrammarStudyCheckpointRepository(
    storage: _draftStorage,
  );
  Timer? _sessionTimer;
  int? _remainingSeconds;
  bool _resumeUnavailable = false;
  bool _startUnavailable = false;
  bool _startTheoryFallback = false;
  bool _showExerciseTopics = false;

  // subtopicId -> (questionIndex -> selectedOptionIndex)
  final Map<String, Map<int, int>> _subtopicAnswers = {};
  final Map<String, String> _submissionKeys = {};
  final Map<String, String> _attemptIds = {};
  final Map<String, Map<String, dynamic>> _serverReviews = {};
  final _submitted = <String>{};
  late final _scoreHistory = GrammarScoreRepository(storage: _draftStorage);
  final _pendingScoreReceipts = <String, GrammarPracticeScore>{};
  bool _recording = false;
  bool _completionSaveFailed = false;
  bool _submitting = false;
  String? _submissionError;
  AssessmentService? _assessment;
  GrammarNounsAssessmentService? _nounsAssessment;
  GrammarRemainingAssessmentService? _remainingAssessment;
  final _exactBackendSections = <String, String>{};
  final _exactChecking = <String>{};
  final _exactState = <String, _ExactAvailability>{};
  int _exactGeneration = 0;

  // Legacy opaque attempts keep their original transport. New exact lessons
  // use solely their dedicated backend; disabled/mismatched stays reference.
  String? _exactBackendFor(String sectionId) {
    if (!CloudLearningCatalog.enabled) return null;
    final lessonId = _lesson?.id;
    final candidate = lessonId == GrammarNounsAssessmentService.lessonId
        ? GrammarNounsAssessmentService.backend
        : lessonId != null &&
                GrammarRemainingAssessmentService.supportsLesson(lessonId)
            ? GrammarRemainingAssessmentService.backend
            : null;
    if (candidate == null ||
        (_attemptIds.containsKey(sectionId) &&
            _exactBackendSections[sectionId] != candidate)) {
      return null;
    }
    return candidate;
  }

  bool _exactUnavailable(String sectionId) =>
      _exactBackendFor(sectionId) != null &&
      _exactState[sectionId] != _ExactAvailability.ready;

  bool _exactPending(String sectionId) =>
      _exactChecking.contains(sectionId) || !_exactState.containsKey(sectionId);

  GrammarNounsAssessmentService get _nounsService =>
      _nounsAssessment ??= GrammarNounsAssessmentService(
        SupabaseService.instance.client,
      );

  GrammarRemainingAssessmentService get _remainingService =>
      _remainingAssessment ??= GrammarRemainingAssessmentService(
        SupabaseService.instance.client,
      );

  Future<void> _checkExactSection(GrammarSubTopic? sub,
      {bool retry = false}) async {
    final lesson = _lesson;
    if (!mounted || lesson == null || sub == null ||
        !_draftStorage.lease.isCurrent ||
        _exactChecking.contains(sub.id) ||
        (!retry && _exactState.containsKey(sub.id))) {
      return;
    }
    final backend = _exactBackendFor(sub.id);
    if (backend == null) return;
    final generation = _exactGeneration;
    setState(() => _exactChecking.add(sub.id));
    var availability = _ExactAvailability.failed;
    try {
      await (backend == GrammarNounsAssessmentService.backend
              ? _nounsService.checkSection(lesson.id, sub)
              : _remainingService.checkSection(lesson.id, sub))
          .timeout(const Duration(seconds: 15));
      if (_draftStorage.lease.isCurrent) {
        availability = _ExactAvailability.ready;
      }
    } on PostgrestException catch (error) {
      // These exact RPC responses are definitive audience/consent denials.
      // Network, missing RPC, unexpected responses and source drift are not.
      if (error.code == '42501' &&
          (error.message == 'Release unavailable' ||
              error.message == 'Learner consent required')) {
        availability = _ExactAvailability.denied;
      }
    } catch (_) {
      // Reference browsing survives transport and release projection errors.
    }
    if (mounted && _draftStorage.lease.isCurrent && _lesson == lesson &&
        generation == _exactGeneration) {
      setState(() {
        _exactChecking.remove(sub.id);
        _exactState[sub.id] = availability;
      });
    }
  }


  bool _reviewed(String subtopicId) =>
      !CloudLearningCatalog.enabled || _serverReviews.containsKey(subtopicId);

  GrammarQuestion _reviewQuestion(GrammarQuestion question) {
    final review = _serverReviews[_currentSubtopic?.id];
    final key = (review?['questions'] as Map?)?[question.id];
    if (key is! Map) return question;
    final index = int.tryParse(key['answer'].toString());
    if (index == null || index < 0 || index >= question.options.length) {
      return question;
    }
    return GrammarQuestion(
      id: question.id,
      questionText: question.questionText,
      options: question.options,
      correctIndex: index,
      explanation: key['explanation'] as String? ?? '',
    );
  }

  Future<void> _submitSubtopic() async {
    final sub = _currentSubtopic;
    final lesson = _lesson;
    if (!mounted || !_draftStorage.lease.isCurrent ||
        sub == null || lesson == null || _submitting || _reviewed(sub.id) ||
        _exactUnavailable(sub.id)) {
      return;
    }
    final answers = Map<int, int>.from(_currentAnswers);
    if (answers.length != sub.questions.length) {
      return;
    }
    setState(() {
      _submitting = true;
      _submissionError = null;
    });
    try {
      final exactBackend = _exactBackendFor(sub.id);
      final useNouns = exactBackend == GrammarNounsAssessmentService.backend;
      final useRemaining = exactBackend == GrammarRemainingAssessmentService.backend;
      final service = exactBackend != null ? null : (_assessment ??= AssessmentService(
        SupabaseService.instance.client,
      ));
      final restoredAttempt = _attemptIds[sub.id];
      if (exactBackend != null && _exactBackendSections[sub.id] != exactBackend) {
        // Preserve choices, but never reuse another transport's submission key.
        _submissionKeys.remove(sub.id);
        _exactBackendSections[sub.id] = exactBackend;
      }
      Future<String> begin(String key) {
        if (useNouns) return _nounsService.begin(lesson.id, sub, key);
        if (useRemaining) return _remainingService.begin(lesson.id, sub, key);
        return service!.beginAttempt('grammar', lesson.id, key, unitId: sub.id);
      }
      final submittedAnswers = {
        for (final entry in answers.entries)
          sub.questions[entry.key].id: entry.value.toString(),
      };
      // A restored legacy attempt without its original key cannot establish
      // lesson/section identity. Keep aggregate scoring compatible, but
      // never synthesize a new key or bind its result to a section.
      final key = restoredAttempt == null
          ? _submissionKeys.putIfAbsent(
              sub.id,
              AssessmentService.submissionKey,
            )
          : _submissionKeys[sub.id];
      final initialDraftSaved = await _saveDraft();
      if (!mounted || !_draftStorage.lease.isCurrent) return;
      late final String attempt;
      var exactSection = false;
      if (restoredAttempt == null) {
        // Never create an attempt if its idempotency key could disappear on Back.
        if (!initialDraftSaved) throw const _GrammarDraftWriteFailure();
        attempt = await begin(key!);
        exactSection = true;
      } else {
        attempt = restoredAttempt;
        // Back during server grading may leave the older unsubmitted draft
        // intact even though the exact receipt has since been acknowledged.
        // Resume the review, not another submission, for that same attempt.
        if (!_submitted.contains(sub.id) &&
            await _hasExactReceipt(lesson.id, sub, attempt)) {
          _submitted.add(sub.id);
        }
        if (!mounted || !_draftStorage.lease.isCurrent) return;
        if (!_submitted.contains(sub.id) && key != null) {
          if (!initialDraftSaved) throw const _GrammarDraftWriteFailure();
          // Server begin is idempotent for the same owner/key/resource/unit.
          // Confirm a restored opaque attempt before identifying its score.
          final confirmed = await begin(key);
          if (confirmed != attempt) {
            throw const FormatException('Mismatched Grammar attempt identity');
          }
          exactSection = true;
        }
      }
      if (!mounted || !_draftStorage.lease.isCurrent) return;
      _attemptIds[sub.id] = attempt;
      final attemptDraftSaved = await _saveDraft();
      if (!mounted || !_draftStorage.lease.isCurrent) return;
      // A failed review fetch must not submit the same attempt again.
      if (!_submitted.contains(sub.id)) {
        // The attempt and frozen choices must survive Back before submission.
        if (!attemptDraftSaved) throw const _GrammarDraftWriteFailure();
        final outcome = useNouns
            ? await _nounsService.submit(lesson.id, sub, attempt, submittedAnswers)
            : useRemaining
                ? await _remainingService.submit(lesson.id, sub, attempt, submittedAnswers)
                : await service!.submitAnswers(attempt, submittedAnswers);
        // An acknowledged server result is real even if the learner has
        // already left this screen. Keep the original owner lease, validated
        // identity and immutable receipt; never depend on a mounted widget.
        if (!_draftStorage.lease.isCurrent) return;
        _submitted.add(sub.id);
        try {
          _pendingScoreReceipts[sub.id] = GrammarPracticeScore.fromOutcome(
              attemptId: attempt,
              expectedTotal: sub.questions.length,
              outcome: outcome,
              receivedAt: DateTime.now(),
              lessonId: exactSection ? lesson.id : null,
              subtopicId: exactSection ? sub.id : null,
              contentFingerprint: exactSection
                  ? grammarSectionFingerprint(sub)
                  : null);
        } catch (_) {
          // An inconsistent receipt is never shown as a persisted score.
        }
        await _rememberScore(sub.id);
        // Do not let an old screen overwrite a newer draft or checkpoint.
        if (!mounted || !_draftStorage.lease.isCurrent) return;
        await _saveDraft();
      }
      if (!mounted || !_draftStorage.lease.isCurrent) return;
      final review = useNouns
          ? await _nounsService.review(lesson.id, sub, attempt, submittedAnswers)
          : useRemaining
              ? await _remainingService.review(lesson.id, sub, attempt, submittedAnswers)
              : await service!.getReview(attempt);
      final reviewed = review['questions'] as Map;
      for (final question in sub.questions) {
        final item = reviewed[question.id];
        final index = item is Map
            ? int.tryParse(item['answer'].toString())
            : null;
        if (index == null || index < 0 || index >= question.options.length) {
          throw const FormatException('Invalid grammar review');
        }
      }
      if (!mounted || !_draftStorage.lease.isCurrent) return;
      // Retry a failed device-local receipt write independently of the review.
      await _rememberScore(sub.id);
      if (!mounted || !_draftStorage.lease.isCurrent) return;
      setState(() {
        _serverReviews[sub.id] = review;
        _currentQuestionIndex = 0;
      });
      _saveDraft();
      _scrollToActiveQuestion(0);
      _checkTotalLessonCompletion();
    } on _GrammarDraftWriteFailure {
      if (mounted && _draftStorage.lease.isCurrent) {
        // A local write failure is not a denied or failed backend release.
        setState(() => _submissionError = _draftStorage.lease.owner == null
            ? 'Đăng nhập để lưu và kiểm tra lượt làm.'
            : 'Chưa lưu được lượt làm. Đáp án đã chọn được giữ lại; vui lòng thử lại.');
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          final exact = _exactBackendFor(sub.id) != null;
          if (exact) _exactState[sub.id] = _ExactAvailability.failed;
          _submissionError = exact && _submitted.contains(sub.id)
              ? null
              : 'Chưa thể xác nhận kết quả. Đáp án đã chọn được giữ lại; vui lòng thử lại.';
        });
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<bool> _hasExactReceipt(
      String lessonId, GrammarSubTopic sub, String attemptId) async {
    final receipt = await _scoreHistory.readReceiptForAttempt(attemptId);
    return receipt != null &&
        receipt.lessonId == lessonId &&
        receipt.subtopicId == sub.id &&
        receipt.total == sub.questions.length &&
        receipt.contentFingerprint == grammarSectionFingerprint(sub);
  }

  Future<void> _rememberScore(String subtopicId) async {
    final score = _pendingScoreReceipts[subtopicId];
    if (score == null || !_draftStorage.lease.isCurrent) return;
    try {
      await _scoreHistory.record(score);
      _pendingScoreReceipts.remove(subtopicId);
    } catch (_) {
      // Keep the score in this session for retry; a failed receipt write must
      // not hide the successful server result or trigger another submission.
    }
  }

  bool _isLessonCompleted = false;
  bool _isLoading = true;
  bool _loadError = false;

  @override
  void initState() {
    super.initState();
    _activeSubtopicIndex = widget.initialSubtopicIndex;
    _tabController = TabController(length: 2, vsync: this);
    _theoryScroll.addListener(_observeTheoryEnd);
    _lease.scope.addListener(_scopeChanged);
    if (!_lease.isCurrent) return;
    _draftStorage = UserScopedStorage(scope: _lease.scope);
    _roadmapService = RoadmapProgressService();
    _tabController.addListener(() {
      if (mounted && _lease.isCurrent) {
        if (_tabController.index == 1) {
          final viewed = _finishViewedTheory();
          _theoryEndViewedId = null;
          if (viewed) unawaited(_saveDraft());
          unawaited(_checkExactSection(_currentSubtopic));
        }
        setState(() {});
      }
    });
    _loadLesson();
  }

  Future<void> _loadLesson() async {
    if (!mounted || !_lease.isCurrent) return;
    setState(() {
      _isLoading = true;
      _loadError = false;
      _startUnavailable = false;
      _startTheoryFallback = false;
      _theoryEndViewedId = null;
    });
    try {
      final fresh = widget.startSubtopicId != null &&
          widget.resumeSubtopicId == null;
      if (fresh && CloudLearningCatalog.enabled) {
        // An old proposal does not grant catalog access. Re-fetch the current
        // public release before opening the requested exercise section.
        GrammarLessonsRepository.instance.clearCache();
      }
      GrammarLessonModel? repoLesson;
      int? recommendedIndex;
      final recommendationId = widget.initialSubtopicId;
      if (recommendationId != null) {
        if (!CloudLearningCatalog.enabled ||
            widget.startSubtopicId != null || widget.resumeSubtopicId != null) {
          throw const FormatException('Invalid recommended Grammar section');
        }
        // The recommendation's old order and title are not an access grant.
        // Resolve current visible source and stable ID before restoring data.
        final rows = await CloudLearningCatalog().load('grammar')
            .timeout(const Duration(seconds: 20));
        if (!mounted || !_lease.isCurrent) return;
        final target = resolveGrammarRecommendationTarget(
            rows, widget.lessonId, recommendationId);
        if (target == null) {
          throw const FormatException('Recommended Grammar section unavailable');
        }
        final parsed = GrammarLessonModel.fromJson(target.lesson);
        if (target.index >= parsed.subtopics.length ||
            parsed.subtopics[target.index].id != recommendationId) {
          throw const FormatException('Recommended Grammar section identity changed');
        }
        repoLesson = parsed;
        recommendedIndex = target.index;
      } else {
        repoLesson = await GrammarLessonsRepository.instance
            .getLessonById(widget.lessonId)
            .timeout(const Duration(seconds: 20));
      }

      if (mounted && _lease.isCurrent) {
        setState(() {
          _contentIdentities.clear();
          _exactGeneration++;
          _exactState.clear();
          _exactChecking.clear();
          _lesson = repoLesson;
          _activeSubtopicIndex = (recommendedIndex ?? widget.initialSubtopicIndex)
              .clamp(
                0,
                _effectiveSubtopics.isEmpty
                    ? 0
                    : _effectiveSubtopics.length - 1,
              )
              .toInt();
          _currentQuestionIndex = 0;
        });
        await _restoreDraft();
        if (!mounted || !_lease.isCurrent) return;
        if (fresh) {
          await _openNewSession();
        } else {
          _openResumedSession();
        }
        if (!mounted || !_lease.isCurrent) return;
        setState(() => _isLoading = false);
        if (_tabController.index == 1) {
          unawaited(_checkExactSection(_currentSubtopic));
        }
        _checkInitialCompletion();
      }
    } catch (_) {
      if (mounted) setState(() => _loadError = true);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  String get _draftKey =>
      GrammarStudyCheckpointRepository.draftKey(widget.lessonId);

  bool _finished(GrammarSubTopic sub) =>
      _submitted.contains(sub.id) ||
      _serverReviews.containsKey(sub.id) ||
      (!CloudLearningCatalog.enabled &&
          sub.questions.isNotEmpty &&
          _subtopicAnswers[sub.id]?.length == sub.questions.length);

  void _openResumedSession() {
    final targetId = widget.resumeSubtopicId;
    final minutes = widget.sessionMinutes;
    if (targetId == null || minutes == null || minutes < 1 || minutes > 30) {
      return;
    }
    final index = _effectiveSubtopics.indexWhere((sub) => sub.id == targetId);
    if (!_draftStorage.lease.isCurrent ||
        index == -1 ||
        _subtopicAnswers[targetId]?.isNotEmpty != true ||
        _finished(_effectiveSubtopics[index])) {
      _resumeUnavailable = true;
      // Content may have changed since the last practice. Never attach old
      // choices to the new questions or silently start the wrong section.
      unawaited(_discardCheckpoint(targetId));
      return;
    }
    _beginTimedSession(index, targetId, minutes);
  }

  Future<void> _openNewSession() async {
    final targetId = widget.startSubtopicId;
    final minutes = widget.sessionMinutes;
    final index = _effectiveSubtopics.indexWhere((sub) => sub.id == targetId);
    if (!CloudLearningCatalog.enabled ||
        !_draftStorage.lease.isCurrent ||
        _draftStorage.lease.owner == null ||
        targetId == null ||
        minutes == null ||
        minutes < 1 ||
        minutes > 30 ||
        index < 0 ||
        _lesson?.id != widget.lessonId ||
        _finished(_effectiveSubtopics[index])) {
      _startUnavailable = true;
      return;
    }
    try {
      final rows = await CloudLearningCatalog.instance.load('grammar');
      if (!mounted || !_lease.isCurrent) return;
      final approved = GrammarTimeboxTarget.candidates(rows).any((target) =>
          target.lessonId == widget.lessonId && target.subtopicId == targetId);
      final completed = await _roadmapService.getAllCompletedLessonIds();
      if (!mounted || !_draftStorage.lease.isCurrent) return;
      if (!approved || completed.contains(widget.lessonId)) {
        _startUnavailable = true;
        return;
      }
      final sub = _effectiveSubtopics[index];
      var theory = widget.startWithTheory;
      if (!theory) {
        // The proposal's earlier successful check is not an authorization.
        // Never start a fresh assessed session on an unverified release.
        await _checkExactSection(sub);
        if (!mounted || !_lease.isCurrent) return;
        if (_exactState[targetId] != _ExactAvailability.ready) {
          theory = true;
          _startTheoryFallback = true;
        }
      }
      if (theory && !_hasTheory(sub)) {
        _startTheoryFallback = false;
        _startUnavailable = true;
        return;
      }
      _beginTimedSession(index, targetId, minutes, theory: theory);
    } catch (_) {
      _startUnavailable = true;
    }
  }

  void _beginTimedSession(int index, String targetId, int minutes,
      {bool theory = false}) {
    _activeSubtopicIndex = index;
    _currentQuestionIndex = _questionPositions[targetId] ?? 0;
    _tabController.index = theory ? 0 : 1;
    _sessionTimer?.cancel();
    final total = minutes * 60;
    _remainingSeconds = total;
    _sessionTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || !_draftStorage.lease.isCurrent) {
        timer.cancel();
        return;
      }
      final remaining = (total - timer.tick).clamp(0, total).toInt();
      if (remaining == 0) timer.cancel();
      setState(() => _remainingSeconds = remaining);
    });
  }

  Future<void> _discardCheckpoint(String id) async {
    try {
      await _checkpoint.discard(widget.lessonId, id);
    } catch (_) {
      // A failed private write must not block the lesson.
    }
  }


  // Include order and option text, so draft choices never follow changed content.
  String _contentIdentity(GrammarSubTopic sub) =>
      _contentIdentities.putIfAbsent(
        sub.id,
        () => jsonEncode([
          for (final question in sub.questions)
            [
              question.id,
              question.questionText,
              question.options,
              question.correctIndex,
            ],
        ]),
      );

  Future<void> _restoreDraft() async {
    if (_draftStorage.namespace == null) return;
    try {
      final raw = await _draftStorage.run(
        () async => (await _draftStorage.open()).getString(_draftKey),
      );
      if (!mounted || raw == null || !_draftStorage.lease.isCurrent) return;
      final draft = jsonDecode(raw);
      if (draft is! Map) return;
      for (final sub in _effectiveSubtopics) {
        final entry = draft[sub.id];
        if (entry is! Map || entry['content'] != _contentIdentity(sub)) {
          continue;
        }
        if (entry['read'] == true) _theoryRead.add(sub.id);
        final position = entry['position'];
        if (position is int &&
            position >= 0 &&
            position < sub.questions.length) {
          _questionPositions[sub.id] = position;
        }
        final choices = entry['answers'];
        if (choices is Map) {
          final valid = <int, int>{};
          for (final choice in choices.entries) {
            final index = int.tryParse(choice.key.toString());
            final value = choice.value;
            if (index != null &&
                index >= 0 &&
                index < sub.questions.length &&
                value is int &&
                value >= 0 &&
                value < sub.questions[index].options.length) {
              valid[index] = value;
            }
          }
          _subtopicAnswers[sub.id] = valid;
        }
        if (!CloudLearningCatalog.enabled) continue;
        final key = entry['submissionKey'];
        final attempt = entry['attemptId'];
        final backend = entry['assessmentBackend'];
        if (backend != null) {
          final valid =
              backend == GrammarNounsAssessmentService.backend &&
                  GrammarNounsAssessmentService.supports(widget.lessonId, sub.id) ||
              backend == GrammarRemainingAssessmentService.backend &&
                  GrammarRemainingAssessmentService.supports(widget.lessonId, sub.id);
          // A marker for a different backend/resource must not carry opaque
          // attempts or keys into another assessment. Preserve choices only.
          if (!valid || backend is! String) continue;
          _exactBackendSections[sub.id] = backend;
        }
        if (key is String && key.isNotEmpty) _submissionKeys[sub.id] = key;
        if (attempt is String &&
            attempt.isNotEmpty &&
            _subtopicAnswers[sub.id]?.length == sub.questions.length) {
          _attemptIds[sub.id] = attempt;
          var acknowledged = entry['submitted'] == true;
          if (!acknowledged) {
            try {
              acknowledged = await _hasExactReceipt(widget.lessonId, sub, attempt);
            } catch (_) {
              // Unavailable score history must not erase a valid private draft.
              // No score or submission state is inferred from missing evidence.
            }
          }
          if (!mounted || !_draftStorage.lease.isCurrent) return;
          if (acknowledged) _submitted.add(sub.id);
        }
      }
      _currentQuestionIndex = _questionPositions[_currentSubtopic?.id] ?? 0;
    } catch (_) {
      // An unavailable private draft must not block the catalog lesson.
    }
  }

  Future<bool> _saveDraft() async {
    if (_draftStorage.namespace == null || !_draftStorage.lease.isCurrent) {
      return false;
    }
    final active = _currentSubtopic?.id;
    if (active != null) _questionPositions[active] = _currentQuestionIndex;
    final snapshot = jsonEncode({
      for (final sub in _effectiveSubtopics)
        if (_subtopicAnswers.containsKey(sub.id) ||
            _theoryRead.contains(sub.id))
          sub.id: {
            'content': _contentIdentity(sub),
            'position': _questionPositions[sub.id] ?? 0,
            'read': _theoryRead.contains(sub.id),
            'answers': {
              for (final choice
                  in (_subtopicAnswers[sub.id] ?? const <int, int>{}).entries)
                '${choice.key}': choice.value,
            },
            if (_submissionKeys.containsKey(sub.id))
              'submissionKey': _submissionKeys[sub.id],
            if (_exactBackendSections.containsKey(sub.id))
              'assessmentBackend': _exactBackendSections[sub.id],
            if (_attemptIds.containsKey(sub.id))
              'attemptId': _attemptIds[sub.id],
            if (_submitted.contains(sub.id) &&
                !_pendingScoreReceipts.containsKey(sub.id)) 'submitted': true,
            if (_finished(sub) && !_pendingScoreReceipts.containsKey(sub.id))
              'finished': true,
          },
    });
    try {
      final section = _currentSubtopic;
      await _checkpoint.saveDraft(
        lessonId: widget.lessonId,
        snapshot: snapshot,
        active: section != null &&
                _subtopicAnswers[section.id]?.isNotEmpty == true &&
                !_finished(section)
            ? GrammarStudyCheckpoint(
                lessonId: widget.lessonId,
                subtopicId: section.id,
                title: '${_lesson?.titleVi ?? 'Ngữ pháp'} · ${section.title}',
              )
            : null,
      );
      return _draftStorage.lease.isCurrent;
    } catch (_) {
      // Ordinary browsing remains usable; scoring requires its checkpoint.
      return false;
    }
  }

  Future<void> _checkInitialCompletion() async {
    // Retain local history, but do not present it as server-verified completion.
    if (CloudLearningCatalog.enabled || !_lease.isCurrent) return;
    try {
      final allCompleted = await _roadmapService.getAllCompletedLessonIds();
      if (mounted && _lease.isCurrent && _lesson != null && allCompleted.contains(_lesson!.id)) {
        setState(() {
          _isLessonCompleted = true;
        });
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _sessionTimer?.cancel();
    _lease.scope.removeListener(_scopeChanged);
    _theoryScroll.dispose();
    _tabController.dispose();
    _jumperScrollController.dispose();
    super.dispose();
  }

  List<GrammarSubTopic> get _effectiveSubtopics {
    if (_lesson == null) return const [];
    if (_lesson!.subtopics.isNotEmpty) {
      return _lesson!.subtopics;
    }
    // Synthetic fallback for legacy models
    return [
      GrammarSubTopic(
        id: '${_lesson!.id}_sub_all',
        title: 'Nội dung bài học',
        orderIndex: 1,
        theoryRows: _lesson!.theorySections.expand((s) => s.rows).toList(),
        examTips: _lesson!.theorySections.expand((s) => s.examTips).toList(),
        questions: _lesson!.questions,
        isMixedReview: false,
      ),
    ];
  }

  Widget _studySessionBanner(int remaining) {
    final clock =
        '${remaining ~/ 60}:${(remaining % 60).toString().padLeft(2, '0')}';
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        children: [
          Text(
            remaining > 0 ? 'Phiên học · Còn $clock' : 'Đã hết giờ phiên học',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          if (remaining == 0) ...[
            TextButton(
              onPressed: _submitting
                  ? null
                  : () async {
                      await _saveDraft();
                      if (mounted) Navigator.maybePop(context);
                    },
              child: const Text('Dừng và giữ tiến độ'),
            ),
            TextButton(
              onPressed: () => setState(() => _remainingSeconds = null),
              child: const Text('Học tiếp'),
            ),
          ],
        ],
      ),
    );
  }

  GrammarSubTopic? get _currentSubtopic {
    final subs = _effectiveSubtopics;
    if (subs.isEmpty) return null;
    if (_activeSubtopicIndex < 0 || _activeSubtopicIndex >= subs.length) {
      return subs.first;
    }
    return subs[_activeSubtopicIndex];
  }

  Map<int, int> get _currentAnswers {
    final sub = _currentSubtopic;
    if (sub == null) return const {};
    return _subtopicAnswers.putIfAbsent(sub.id, () => {});
  }

  void _onSelectSubtopic(int index) {
    if (!_draftStorage.lease.isCurrent || _submitting || index < 0 ||
        index >= _effectiveSubtopics.length) {
      return;
    }
    if (_tabController.index == 0 && index != _activeSubtopicIndex) {
      _finishViewedTheory();
    }
    _theoryEndViewedId = null;
    setState(() {
      final previous = _currentSubtopic;
      if (previous != null) {
        _questionPositions[previous.id] = _currentQuestionIndex;
      }
      _submissionError = null;
      _activeSubtopicIndex = index;
      _currentQuestionIndex = _questionPositions[_currentSubtopic!.id] ?? 0;
      _showExerciseTopics = false;
    });
    _scrollToActiveQuestion(_currentQuestionIndex);
    if (_tabController.index == 1) {
          unawaited(_checkExactSection(_currentSubtopic));
        }
    _saveDraft();
  }

  void _scrollToActiveQuestion(int index) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_jumperScrollController.hasClients) return;
      final double itemWidth =
          48 * MediaQuery.textScalerOf(context).scale(12) / 12 + 6;
      final double targetOffset = (index * itemWidth) - 80;
      _jumperScrollController.animateTo(
        targetOffset.clamp(
          0.0,
          _jumperScrollController.position.maxScrollExtent,
        ),
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeInOut,
      );
    });
  }

  void _onOptionSelected(int qIndex, int optIndex) {
    final sub = _currentSubtopic;
    if (sub == null || _exactUnavailable(sub.id) ||
        (!CloudLearningCatalog.enabled &&
            !sub.questions[qIndex].hasAnswerKey)) {
      return;
    }
    final answers = _subtopicAnswers.putIfAbsent(sub.id, () => {});
    if (_submitting ||
        _serverReviews.containsKey(sub.id) ||
        _attemptIds.containsKey(sub.id)) {
      return;
    }
    if (!CloudLearningCatalog.enabled && answers.containsKey(qIndex)) return;

    setState(() {
      answers[qIndex] = optIndex;
    });
    _saveDraft();
    _checkTotalLessonCompletion();
  }

  void _checkTotalLessonCompletion() {
    final lesson = _lesson;
    if (lesson == null || _isLessonCompleted) return;

    int totalQuestions = 0;
    int totalAnswered = 0;

    for (final sub in _effectiveSubtopics) {
      totalQuestions += sub.questions.length;
      final answers = _subtopicAnswers[sub.id];
      if (answers != null && _reviewed(sub.id)) {
        totalAnswered += answers.length;
      }
    }

    if (totalQuestions > 0 && totalAnswered >= totalQuestions) {
      unawaited(_completeLesson());
    }
  }

  Future<void> _completeLesson() async {
    final lesson = _lesson;
    final lease = _draftStorage.lease;
    if (!mounted ||
        !lease.isCurrent ||
        lease.owner == null ||
        lesson == null ||
        _isLessonCompleted ||
        _recording) {
      return;
    }
    setState(() => _recording = true);
    var saved = false;
    try {
      await _roadmapService.recordLessonCompleted(
        lesson.id,
        durationMinutes: lesson.durationMinutes,
        lessonTitle: lesson.title,
        countForDailyGoal: lesson.id != 'sample_a2_comparatives',
      );
      saved = true;
    } catch (_) {
      // The grade receipt and reviewed questions were already handled
      // independently. A rejected completion write never resubmits them.
    } finally {
      _recording = false;
    }
    if (!mounted || !lease.isCurrent || _lesson != lesson) return;
    setState(() {
      _completionSaveFailed = !saved;
      _isLessonCompleted = saved;
    });
    if (!saved) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(
              Icons.check_circle_rounded,
              color: Colors.white,
              size: AppDimensions.iconSmall,
            ),
            const SizedBox(width: AppSpace.s8),
            Expanded(
              child: Text(
                'Đã hoàn thành bài ${lesson.titleEn}. Tiến độ đã được ghi nhận.',
                style: const TextStyle(color: Colors.white),
              ),
            ),
          ],
        ),
        backgroundColor: AppTheme.success,
        duration: const Duration(seconds: 4),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => StudyTimeRoutePhase(
        // Match the content collections this screen actually renders. Loading,
        // failed and empty lessons carry no observed learning time.
        active: _lease.isCurrent && !_isLoading &&
            !_loadError &&
            _lesson != null &&
            _effectiveSubtopics.any((section) =>
                section.questions.isNotEmpty ||
                section.theoryContent.isNotEmpty ||
                section.theoryTables.isNotEmpty ||
                section.theoryRows.isNotEmpty ||
                section.examTips.isNotEmpty),
        child: _buildPage(context),
      );

  Widget _buildPage(BuildContext context) {
    if (!_lease.isCurrent) {
      return const LearningPage(
        title: 'Bài học ngữ pháp',
        showBackButton: true,
        children: [LearningStatePanel(
          kind: LearningStateKind.error,
          title: 'Phiên đăng nhập đã thay đổi.',
        )],
      );
    }
    if (_loadError) {
      return LearningPage(
        title: 'Bài học ngữ pháp',
        showBackButton: true,
        children: [
          LearningStatePanel(
            kind: LearningStateKind.error,
            onRetry: () {
              GrammarLessonsRepository.instance.clearCache();
              _loadLesson();
            },
          ),
        ],
      );
    }
    if (_isLoading) {
      return Scaffold(
        backgroundColor: AppColors.backgroundOf(context),
        appBar: AppBar(
          backgroundColor: AppColors.of(context).surface,
          elevation: 0,
          leading: const AppBackButton(),
          title: Text(
            'Bài học ngữ pháp',
            style: Theme.of(context).textTheme.titleMedium!.copyWith(
              fontWeight: FontWeight.bold,
              color: AppColors.of(context).onSurface,
            ),
          ),
        ),
        body: const ResponsiveContent(
          child: Center(
            child: LearningStatePanel(kind: LearningStateKind.loading),
          ),
        ),
      );
    }

    final lesson = _lesson;
    if (lesson == null) {
      return Scaffold(
        backgroundColor: AppColors.backgroundOf(context),
        appBar: AppBar(
          backgroundColor: AppColors.of(context).surface,
          elevation: 0,
          leading: const AppBackButton(),
          title: Text(
            'Bài học ngữ pháp',
            style: Theme.of(context).textTheme.titleMedium!.copyWith(
              fontWeight: FontWeight.bold,
              color: AppColors.of(context).onSurface,
            ),
          ),
        ),
        body: const ResponsiveContent(
          child: Center(
            child: LearningStatePanel(
              kind: LearningStateKind.empty,
              title: 'Không tìm thấy bài học',
            ),
          ),
        ),
      );
    }

    final currentSub = _currentSubtopic;
    final int questionCount = currentSub?.questions.length ?? 0;
    final theme = Theme.of(context);
    final titleStyle =
        theme.appBarTheme.titleTextStyle ?? theme.textTheme.titleLarge!;
    final titleLineHeight =
        MediaQuery.textScalerOf(context).scale(titleStyle.fontSize ?? 20) *
        (titleStyle.height ?? 1.5);

    return Scaffold(
      backgroundColor: AppColors.backgroundOf(context),
      appBar: AppBar(
        leading: const AppBackButton(),
        toolbarHeight: max(kToolbarHeight, 2 * titleLineHeight.ceilToDouble()),
        title: Text(
          lesson.titleVi,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        titleSpacing: 4,
        actions: [
          if (_tabController.index == 1 &&
              !_showExerciseTopics &&
              currentSub != null &&
              questionCount > 0)
            TextButton(
              onPressed: () =>
                  _showQuestionGridSheet(currentSub.questions, _currentAnswers),
              child: const Text('Xem tất cả'),
            ),
        ],
        bottom: PreferredSize(
          preferredSize: Size.fromHeight(
            48 * MediaQuery.textScalerOf(context).scale(14) / 14,
          ),
          child: TabBar(
            controller: _tabController,
            tabAlignment: TabAlignment.fill,
            indicatorSize: TabBarIndicatorSize.tab,
            indicatorPadding: const EdgeInsets.symmetric(
              horizontal: 8,
              vertical: 4,
            ),
            indicator: BoxDecoration(
              color: LearnHub.sky,
              borderRadius: BorderRadius.circular(AppRadius.button),
            ),
            labelColor: LearnHub.ink,
            labelStyle: Theme.of(context).textTheme.titleSmall,
            tabs: [
              Tab(
                height: 48 * MediaQuery.textScalerOf(context).scale(14) / 14,
                text: 'Lý thuyết',
              ),
              Tab(
                height: 48 * MediaQuery.textScalerOf(context).scale(14) / 14,
                text: 'Bài tập',
              ),
            ],
          ),
        ),
      ),
      body: ResponsiveContent(
        child: Column(
          children: [
            if (_resumeUnavailable)
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: Text(
                  'Không mở được phần đã lưu. Bạn vẫn có thể chọn phần để học.',
                ),
              ),
            if (_startUnavailable)
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: Text(
                  'Không mở được phiên học đã chọn. Bạn vẫn có thể chọn phần để học.',
                ),
              ),
            if (_startTheoryFallback)
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: Text('Chưa xác minh được chấm điểm. Mở lý thuyết của phần này.'),
              ),
            if (_remainingSeconds case final int remaining)
              _studySessionBanner(remaining),
            if (_completionSaveFailed && _draftStorage.lease.isCurrent)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: AppSpace.s8,
                  children: [
                    const Text('Chưa lưu được tiến độ bài học.'),
                    TextButton(
                      onPressed: _recording ? null : _checkTotalLessonCompletion,
                      child: Text(_recording
                          ? 'Đang lưu tiến độ…'
                          : 'Thử lại lưu tiến độ'),
                    ),
                  ],
                ),
              ),
            // Tab content area
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  // Tab 1: Theory
                  _buildTheoryTab(),

                  // Tab 2: Exercises
                  _showExerciseTopics
                      ? _buildExerciseTopics()
                      : _buildExerciseTab(currentSub),
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: _buildBottomBar(currentSub),
    );
  }

  // This published Advanced Tenses lesson stores its source explanations in
  // the section title rather than theoryContent. Keep the canonical model
  // intact (including its raw title and assessment identity); only project
  // that exact legacy shape into the theory view.
  List<String> _embeddedTensesTheory(GrammarSubTopic sub) {
    if (_lesson?.id != 'b2_tenses_v2' ||
        !RegExp(r'^b2-tenses-v2_sub_([2-9]|10)

  Widget _topicCard(GrammarSubTopic sub, int index) {
    final active = _activeSubtopicIndex == index;
    final total = sub.questions.length;
    final answered = _subtopicAnswers[sub.id]?.length ?? 0;
    final colors = AppColors.of(context);
    final ink = active ? LearnHub.ink : colors.onSurface;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.s12),
      child: Material(
        color: active ? LearnHub.sky : colors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
          side: const BorderSide(color: LearnHub.ink),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey('grammar-practice-${sub.id}'),
          onTap: _submitting
              ? null
              : () => _onSelectSubtopic(index),
          child: Padding(
            padding: const EdgeInsets.all(AppSpace.s12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${index + 1}'.padLeft(2, '0'),
                  style: TextStyle(color: ink, fontWeight: FontWeight.bold),
                ),
                const SizedBox(width: AppSpace.s12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _topicTitle(sub),
                        style: TextStyle(
                          color: ink,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: AppSpace.s4),
                      Text(
                        total == 0
                            ? 'Không có bài tập'
                            : 'Đã làm $answered/$total câu',
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: ink),
                      ),
                      if (total > 0) ...[
                        const SizedBox(height: AppSpace.s8),
                        LinearProgressIndicator(
                          value: answered / total,
                          minHeight: 5,
                          borderRadius: BorderRadius.circular(4),
                          backgroundColor: colors.outlineVariant,
                          color: ink,
                          semanticsLabel: _topicTitle(sub),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: AppSpace.s8),
                Icon(
                  Icons.chevron_right_rounded,
                  color: ink,
                  size: 20,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildExerciseTopics() => ListView(
    padding: const EdgeInsets.all(AppSpace.s16),
    children: [
      Text('Tiến độ từng phần', style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: AppSpace.s12),
      for (final (index, sub) in _effectiveSubtopics.indexed)
        _topicCard(sub, index),
    ],
  );

  bool _hasTheory(GrammarSubTopic sub) =>
      hasGrammarTheory(sub) || _embeddedTensesTheory(sub).isNotEmpty;

  void _scopeChanged() {
    if (!mounted || _lease.isCurrent) return;
    _theoryEndViewedId = null;
    setState(() {});
  }

  void _observeTheoryEnd() {
    final sub = _currentSubtopic;
    if (!mounted ||
        !_draftStorage.lease.isCurrent ||
        _isLoading || _loadError ||
        sub == null || !_hasTheory(sub) ||
        _tabController.index != 0 ||
        (_tabController.animation?.value ?? 1).abs() > .001 ||
        ModalRoute.of(context)?.isCurrent != true ||
        !_theoryScroll.hasClients ||
        _theoryScroll.positions.length != 1) {
      return;
    }
    final position = _theoryScroll.position;
    if (position.hasContentDimensions &&
        position.viewportDimension > 0 &&
        position.extentAfter <= .5) {
      // Eager vertical layout includes all source content and the actual end.
      // This is only session evidence; it never persists until a transition.
      _theoryEndViewedId = sub.id;
    }
  }

  bool _finishViewedTheory() {
    final sub = _currentSubtopic;
    if (sub == null ||
        !_draftStorage.lease.isCurrent ||
        _isLoading || _loadError ||
        ModalRoute.of(context)?.isCurrent != true ||
        _theoryEndViewedId != sub.id ||
        !_hasTheory(sub)) {
      return false;
    }
    return _theoryRead.add(sub.id);
  }

  Future<void> _showTheorySections() async {
    if (_submitting || !_draftStorage.lease.isCurrent) return;
    final selected = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => ListenableBuilder(
        listenable: _draftStorage.lease.scope,
        builder: (context, _) => SafeArea(
          child: SizedBox(
            height: MediaQuery.sizeOf(context).height * .72,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
                  child: Row(children: [
                    Expanded(
                      child: Text('Chọn mục lý thuyết',
                          style: Theme.of(context).textTheme.titleMedium),
                    ),
                    IconButton(
                      tooltip: 'Đóng',
                      onPressed: () => Navigator.pop(sheetContext),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ]),
                ),
                if (!_draftStorage.lease.isCurrent)
                  const Expanded(
                    child: Center(child: Text('Phiên đăng nhập đã thay đổi.')),
                  )
                else
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      children: [
                        for (final (index, sub) in _effectiveSubtopics.indexed)
                          ListTile(
                            key: ValueKey('grammar-theory-${sub.id}'),
                            selected: index == _activeSubtopicIndex,
                            leading: Text('${index + 1}'.padLeft(2, '0')),
                            title: Text(_topicTitle(sub)),
                            subtitle: Text(!_hasTheory(sub)
                                ? 'Chưa có lý thuyết'
                                : _theoryRead.contains(sub.id)
                                    ? 'Đã xem'
                                    : 'Chưa xem'),
                            trailing: index == _activeSubtopicIndex
                                ? const Icon(Icons.check_rounded)
                                : null,
                            onTap: () {
                              if (_draftStorage.lease.isCurrent) {
                                Navigator.pop(sheetContext, index);
                              }
                            },
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    if (!mounted || !_draftStorage.lease.isCurrent ||
        _tabController.index != 0 || selected == null ||
        selected == _activeSubtopicIndex) {
      return;
    }
    _onSelectSubtopic(selected);
  }

  Widget _buildTheoryTab() {
    final lesson = _lesson!;
    final sub = _currentSubtopic;
    if (sub == null) return const SizedBox.shrink();
    final available = _effectiveSubtopics.where(_hasTheory).toList();
    final viewed = available.where((item) => _theoryRead.contains(item.id)).length;
    final text = Theme.of(context).textTheme;
    final colors = AppColors.of(context);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _currentSubtopic?.id == sub.id) _observeTheoryEnd();
    });
    final padding = AppSpace.pagePadding(MediaQuery.sizeOf(context).width);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(padding, 8, padding, 4),
          child: OutlinedButton(
            key: const ValueKey('grammar-theory-selector'),
            onPressed: _submitting ? null : _showTheorySections,
            child: Row(children: [
              Expanded(
                child: Text(
                  'Mục ${_activeSubtopicIndex + 1}/${_effectiveSubtopics.length}'
                  '${available.isEmpty ? ' · Chưa có lý thuyết' : ' · Đã xem $viewed/${available.length}'}',
                  style: text.labelMedium,
                ),
              ),
              const Icon(Icons.expand_more_rounded),
            ]),
          ),
        ),
        if (available.isNotEmpty)
          Padding(
            padding: EdgeInsets.symmetric(horizontal: padding),
            child: LinearProgressIndicator(
              value: viewed / available.length,
              minHeight: 5,
              color: colors.primary,
              backgroundColor: Theme.of(context).brightness == Brightness.dark
                  ? colors.surfaceContainerHighest : colors.outlineVariant,
              semanticsLabel: 'Tiến độ xem lý thuyết',
            ),
          ),
        Expanded(
          child: SingleChildScrollView(
            key: ValueKey('grammar-theory-scroll-${sub.id}'),
            controller: _theoryScroll,
            padding: EdgeInsets.symmetric(horizontal: padding, vertical: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(lesson.titleEn, style: text.bodySmall),
                const SizedBox(height: AppSpace.s8),
                Text(_topicTitle(sub), style: text.headlineSmall),
                const SizedBox(height: AppSpace.s8),
                Wrap(
                  spacing: AppSpace.s8,
                  children: [
                    Chip(label: Text(lesson.bandText)),
                    if (_isLessonCompleted) const Chip(label: Text('Đã hoàn thành')),
                  ],
                ),
                const SizedBox(height: AppSpace.s12),
                if (!_hasTheory(sub))
                  const Text('Mục này chưa có nội dung lý thuyết.'),
                _buildTheoryContent(sub),
                if (_hasTheory(sub))
                  const Text('Hết nội dung mục',
                      key: ValueKey('grammar-theory-end'),
                      textAlign: TextAlign.center),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTheoryContent(GrammarSubTopic subtopic) {
    final isReview = subtopic.isMixedReview;
    final embedded = _embeddedTensesTheory(subtopic);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Existing source body encoded in the legacy section title.
        if (embedded.isNotEmpty) ...[
          ...embedded.skip(1).where((part) => part.isNotEmpty).map(
            (part) => _buildTheoryExplanationCard(part),
          ),
          const SizedBox(height: 14),
        ],

        // Overview Explanations
        if (subtopic.theoryContent.isNotEmpty) ...[
          ...subtopic.theoryContent.map(
            (content) => _buildTheoryExplanationCard(content),
          ),
          const SizedBox(height: 14),
        ],

        // Theory Tables
        if (subtopic.theoryTables.isNotEmpty) ...[
          ...subtopic.theoryTables.map((table) => _buildTheoryTableCard(table)),
          const SizedBox(height: 14),
        ],

        // Theory Rows (Formulas / Usages)
        if (subtopic.theoryRows.isNotEmpty) ...[
          _buildTheoryRowsSection(subtopic.theoryRows),
          _buildExamples(subtopic),
          const SizedBox(height: 14),
        ],

        // Exam Tips & Callouts
        if (subtopic.examTips.isNotEmpty) ...[
          _buildExamTipsCard(subtopic.examTips),
          const SizedBox(height: AppSpace.s16),
        ],

        // Mixed Review Note Card
        if (isReview) ...[
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppTheme.tintAmberBg,
              borderRadius: BorderRadius.circular(AppRadius.card),
              border: Border.all(color: const Color(0xFFBFDBFE)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.workspace_premium_rounded,
                  color: AppColors.of(context).primary,
                  size: AppDimensions.iconMedium,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Bài tập tổng hợp trộn tất cả các mục nhỏ trong bài học để rèn luyện phản xạ ngữ pháp IELTS. Hãy làm bài tập ngay!',
                    style: Theme.of(context).textTheme.titleSmall!.copyWith(
                      color: AppTheme.tintAmberText,
                      fontWeight: FontWeight.w500,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpace.s16),
        ],

        const SizedBox(height: AppSpace.s16),
      ],
    );
  }

  Widget _buildTheoryExplanationCard(String content) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.of(context).surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: AppColors.of(context).primary, width: 1.5),
      ),
      child: Text(
        content,
        style: Theme.of(context).textTheme.bodyMedium!
            .copyWith(color: AppColors.of(context).onSurface, height: 1.5),
      ),
    );
  }

  Widget _buildTheoryTableCard(GrammarTheoryTable table) {
    final text = Theme.of(context).textTheme;
    final colors = AppColors.of(context);
    // Each source row is an inline, stacked table record. No horizontally
    // hidden columns: reaching the vertical end includes every source cell,
    // even at 320dp or enlarged text.
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: LearnHub.surface(context, depth: 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(table.heading.isNotEmpty
              ? table.heading : 'Bảng tổng hợp ngữ pháp',
              style: text.titleMedium),
          if (table.rows.isEmpty)
            for (final header in table.headers)
              Text(header, style: text.labelMedium),
          for (final (rowIndex, row) in table.rows.indexed) ...[
            const SizedBox(height: AppSpace.s8),
            Container(
              padding: const EdgeInsets.all(AppSpace.s12),
              decoration: BoxDecoration(
                color: rowIndex.isEven
                    ? colors.surface : AppColors.backgroundOf(context),
                border: Border.all(color: colors.outlineVariant),
                borderRadius: BorderRadius.circular(AppRadius.small),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var i = 0; i < max(row.length, table.headers.length); i++) ...[
                    if (i > 0) const SizedBox(height: AppSpace.s8),
                    if (i < table.headers.length && table.headers[i].isNotEmpty)
                      Text(table.headers[i],
                          style: text.labelMedium?.copyWith(
                            color: colors.primary, fontWeight: FontWeight.bold)),
                    if (i < row.length)
                      Text(row[i], style: text.bodyMedium),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTheoryRowsSection(List<GrammarTheoryRow> rows) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.of(context).surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: AppColors.of(context).primary, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: rows.map((r) {
          return Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.backgroundOf(context),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: AppColors.of(context).primary,
                width: 1.5,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  r.title,
                  style: Theme.of(context).textTheme.titleSmall!.copyWith(
                    fontWeight: FontWeight.bold,
                    color: AppColors.of(context).onSurface,
                  ),
                ),
                if (r.usage.isNotEmpty) ...[
                  const SizedBox(height: AppSpace.s4),
                  Text(
                    r.usage,
                    style: Theme.of(context).textTheme.bodySmall!.copyWith(
                      color: AppColors.of(context).onSurfaceVariant,
                    ),
                  ),
                ],
                if (r.formula.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.of(context).primaryContainer,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      'Công thức: ${r.formula}',
                      style: Theme.of(context).textTheme.labelMedium!.copyWith(
                        fontWeight: FontWeight.bold,
                        color: AppColors.of(context).primary,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildExamples(GrammarSubTopic subtopic) {
    final rows = subtopic.theoryRows
        .where((row) => row.example.trim().isNotEmpty)
        .toList();
    if (rows.isEmpty) return const SizedBox.shrink();
    final text = Theme.of(context).textTheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpace.s12),
      decoration: LearnHub.surface(context, depth: 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Ví dụ', style: text.titleSmall),
          for (final row in rows) ...[
            const SizedBox(height: AppSpace.s8),
            if (row.title.isNotEmpty) Text(row.title, style: text.labelMedium),
            Text(row.example, style: text.bodyMedium),
          ],
        ],
      ),
    );
  }

  Widget _buildExamTipsCard(List<String> tips) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.tintAmberBg,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: AppTheme.tintAmberBg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.lightbulb_outline_rounded,
                color: AppTheme.tintAmberText,
                size: AppDimensions.iconSmall,
              ),
              const SizedBox(width: AppSpace.s8),
              Expanded(
                child: Text(
                  'Mẹo thực chiến & Lưu ý quan trọng:',
                  style: Theme.of(context).textTheme.titleSmall!.copyWith(
                    fontWeight: FontWeight.bold,
                    color: AppTheme.tintAmberText,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.s8),
          ...tips.map(
            (tip) => Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '• ',
                    style: Theme.of(context).textTheme.titleSmall!.copyWith(
                      color: AppTheme.tintAmberText,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Expanded(
                    child: Text(
                      tip,
                      style: Theme.of(context).textTheme.bodySmall!
                          .copyWith(color: AppTheme.tintAmberText, height: 1.4),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ================= TAB 2: EXERCISES =================
  Widget _buildExerciseTab(GrammarSubTopic? subtopic) {
    if (subtopic == null || subtopic.questions.isEmpty) {
      return SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            const Icon(Icons.menu_book_rounded, size: 48),
            const SizedBox(height: AppSpace.s12),
            const Text(
              'Mục này tập trung vào phần lý thuyết',
              textAlign: TextAlign.center,
            ),
            TextButton(
              onPressed: () => _tabController.animateTo(0),
              child: const Text('Ôn lại lý thuyết'),
            ),
          ],
        ),
      );
    }

    final questions = subtopic.questions;
    final q = _reviewQuestion(questions[_currentQuestionIndex]);
    final displayOptions = GrammarAnswerOption.displayAnswers(q.options);
    final answers = _currentAnswers;
    final selectedOpt = answers[_currentQuestionIndex];
    final isAnswered =
        q.hasAnswerKey && selectedOpt != null && _reviewed(subtopic.id);

    final hasReviewedAnswers = _reviewed(subtopic.id) && answers.isNotEmpty;
    int correctCount = 0;
    answers.forEach((qIdx, optIdx) {
      if (_reviewed(subtopic.id) &&
          qIdx < questions.length &&
          optIdx == _reviewQuestion(questions[qIdx]).correctIndex) {
        correctCount++;
      }
    });

    return SingleChildScrollView(
      key: ValueKey((
        subtopic.id,
        _currentQuestionIndex,
        _reviewed(subtopic.id),
      )),
      padding: EdgeInsets.symmetric(
        horizontal: AppSpace.pagePadding(MediaQuery.sizeOf(context).width),
        vertical: AppSpace.s16,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_effectiveSubtopics.length > 1)
            OutlinedButton.icon(
              onPressed: _submitting
                  ? null
                  : () => setState(() => _showExerciseTopics = true),
              icon: const Icon(Icons.list_rounded),
              label: Text(
                'Các phần bài tập · ${_activeSubtopicIndex + 1}/${_effectiveSubtopics.length}',
              ),
            ),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpace.s12,
            runSpacing: AppSpace.s8,
            children: [
              Text(
                'CÂU ${_currentQuestionIndex + 1} / ${questions.length}',
                style: Theme.of(context).textTheme.labelMedium!.copyWith(
                  fontWeight: FontWeight.bold,
                  color: AppColors.of(context).primary,
                  letterSpacing: 0.5,
                ),
              ),
              Container(
                key: const ValueKey('grammar-attempt-status'),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: hasReviewedAnswers
                      ? AppTheme.successContainer : LearnHub.sky,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  hasReviewedAnswers
                      ? 'Đúng: $correctCount/${answers.length}'
                      : 'Đã chọn: ${answers.length}/${questions.length}',
                  style: Theme.of(context).textTheme.labelMedium!.copyWith(
                    fontWeight: FontWeight.bold,
                    color: hasReviewedAnswers
                        ? AppTheme.success : LearnHub.ink,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.s8),

          // Linear Progress Indicator
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: answers.length / questions.length,
              semanticsLabel: 'Tiến độ trả lời',
              minHeight: 5,
              backgroundColor: Theme.of(context).brightness == Brightness.dark
                  ? AppColors.of(context).surfaceContainerHighest
                  : AppColors.of(context).outlineVariant,
              valueColor: AlwaysStoppedAnimation<Color>(
                AppColors.of(context).primary,
              ),
            ),
          ),
          const SizedBox(height: AppSpace.s12),

          // Horizontal Question Jumper (Auto-scrolling)
          if (CloudLearningCatalog.enabled && !_reviewed(subtopic.id)) ...[
            Text(
              _exactUnavailable(subtopic.id)
                  ? (_exactPending(subtopic.id)
                      ? 'Đang kiểm tra khả năng chấm điểm…'
                      : _submitted.contains(subtopic.id)
                          ? 'Đã nộp bài · Chưa tải được phần giải thích.'
                          : _exactState[subtopic.id] == _ExactAvailability.denied
                              ? 'Bản tham khảo · Chưa mở chấm điểm phần này cho phiên học.'
                              : 'Chưa xác minh được khả năng chấm điểm. Vui lòng thử lại.')
                  : 'Nộp đủ câu trong mục để xem đáp án và giải thích.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: AppSpace.s8),
            if (_exactUnavailable(subtopic.id))
              Wrap(
                spacing: AppSpace.s8,
                children: [
                  TextButton(
                    onPressed: _exactChecking.contains(subtopic.id)
                        ? null
                        : () => _checkExactSection(subtopic, retry: true),
                    child: Text(_exactChecking.contains(subtopic.id)
                        ? 'Đang kiểm tra…'
                        : _submitted.contains(subtopic.id)
                            ? 'Thử lại kết nối'
                            : _exactState[subtopic.id] == _ExactAvailability.denied
                                ? 'Thử lại mở chấm điểm'
                                : 'Thử lại kiểm tra chấm điểm'),
                  ),
                  TextButton(
                    onPressed: () => _tabController.animateTo(0),
                    child: const Text('Ôn lý thuyết'),
                  ),
                ],
              ),
            if (_submissionError != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpace.s8),
                child: Text(
                  _submissionError!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            const SizedBox(height: AppSpace.s12),
          ],
          _buildQuestionJumper(subtopic, answers),
          const SizedBox(height: 14),

          // Question Card
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.of(context).surface,
              borderRadius: BorderRadius.circular(AppRadius.card),
              border: Border.all(
                color: AppColors.of(context).primary,
                width: 1.5,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.help_outline_rounded,
                      size: AppDimensions.iconExtraSmall,
                      color: AppColors.of(context).onSurfaceVariant,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Chọn đáp án đúng nhất để hoàn thành câu:',
                        style: Theme.of(context).textTheme.labelMedium!
                            .copyWith(
                              fontWeight: FontWeight.w600,
                              color: AppColors.of(context).onSurfaceVariant,
                            ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpace.s12),
                Text(
                  q.questionText,
                  style: Theme.of(context).textTheme.titleMedium!.copyWith(
                    fontWeight: FontWeight.bold,
                    color: AppColors.of(context).onSurface,
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          if (!CloudLearningCatalog.enabled && !q.hasAnswerKey)
            const Text('Cần kết nối với kho bài học để kiểm tra câu này.'),
          // The lesson retains all scoring/answer state; options only render it.
          ...List.generate(
            q.options.length,
            (idx) => GrammarAnswerOption(
              label: String.fromCharCode(65 + idx),
              answer: q.options[idx],
              displayAnswer: displayOptions[idx],
              answered: isAnswered,
              selected: selectedOpt == idx,
              correct: isAnswered && q.correctIndex == idx,
              onTap:
                  _submitting ||
                      _exactUnavailable(subtopic.id) ||
                      _attemptIds.containsKey(subtopic.id) ||
                      (!CloudLearningCatalog.enabled && !q.hasAnswerKey)
                  ? null
                  : () => _onOptionSelected(_currentQuestionIndex, idx),
            ),
          ),

          // Vietnamese Explanation Box
          if (isAnswered) ...[
            const SizedBox(height: 10),
            if (q.explanation.trim().isNotEmpty) _FeedbackFrame(q),
          ],
          const SizedBox(height: AppSpace.s40),
        ],
      ),
    );
  }

  // Mini Question Jumper Bar (Horizontal row of numbers)
  // Match the answer cards: sky is a choice, green/red are evaluated results.
  // The current question gets a stronger outline, never a different result.
  Widget _questionNavigationTile({
    required BuildContext context,
    required int index,
    required GrammarQuestion question,
    required String sectionId,
    required Map<int, int> answers,
    required double radius,
    required VoidCallback onTap,
    double? extent,
  }) {
    final colors = AppColors.of(context);
    final isCurrent = index == _currentQuestionIndex;
    final choice = answers[index];
    final reviewedQuestion = _reviewQuestion(question);
    final isReviewed = choice != null &&
        _reviewed(sectionId) &&
        reviewedQuestion.hasAnswerKey;
    Color fill;
    Color ink;
    Color border;
    String status;
    if (isReviewed) {
      final correct = choice == reviewedQuestion.correctIndex;
      fill = correct ? AppTheme.successContainer : const Color(0xFFFDE7E5);
      ink = correct ? AppTheme.success : const Color(0xFFAB2929);
      border = fill;
      status = correct ? 'Đúng' : 'Sai';
    } else if (choice != null) {
      fill = AppColors.sky;
      ink = AppColors.ink;
      border = fill;
      status = 'Đã chọn';
    } else {
      fill = isCurrent ? colors.primary : AppColors.backgroundOf(context);
      ink = isCurrent ? colors.onPrimary : colors.onSurfaceVariant;
      border = isCurrent ? colors.primary : colors.outlineVariant;
      status = 'Chưa làm';
    }
    if (isCurrent && choice != null) border = AppColors.ink;

    return Semantics(
      button: true,
      selected: isCurrent,
      label: 'Câu ${index + 1}: $status${isCurrent ? ', đang xem' : ''}',
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(radius),
        child: Container(
          width: extent,
          height: extent,
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(
              color: border,
              width: isCurrent ? 2.5 : 1,
            ),
          ),
          child: Center(
            child: Text(
              '${index + 1}',
              style: Theme.of(context).textTheme.bodySmall!.copyWith(
                fontWeight: isCurrent ? FontWeight.bold : FontWeight.w600,
                color: ink,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildQuestionJumper(
    GrammarSubTopic subtopic,
    Map<int, int> answers,
  ) {
    final extent = 48 * MediaQuery.textScalerOf(context).scale(12) / 12;
    return SizedBox(
      height: extent,
      child: ListView.separated(
        controller: _jumperScrollController,
        scrollDirection: Axis.horizontal,
        itemCount: subtopic.questions.length,
        separatorBuilder: (context, index) => const SizedBox(width: 6),
        itemBuilder: (context, index) => _questionNavigationTile(
          context: context,
          index: index,
          question: subtopic.questions[index],
          sectionId: subtopic.id,
          answers: answers,
          extent: extent,
          radius: 4,
          onTap: () {
            setState(() => _currentQuestionIndex = index);
            _saveDraft();
            _scrollToActiveQuestion(index);
          },
        ),
      ),
    );
  }

  // Question Overview Modal Bottom Sheet
  void _showQuestionGridSheet(
    List<GrammarQuestion> questions,
    Map<int, int> answers,
  ) {
    final sectionId = _currentSubtopic?.id;
    if (sectionId == null || !_draftStorage.lease.isCurrent) return;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => ListenableBuilder(
        listenable: _draftStorage.lease.scope,
        builder: (context, _) {
        if (!_draftStorage.lease.isCurrent) {
          return SafeArea(
            child: Material(
              child: Row(children: [
                const Expanded(child: Text('Phiên đăng nhập đã thay đổi.')),
                IconButton(
                  tooltip: 'Đóng',
                  onPressed: () => Navigator.pop(ctx),
                  icon: const Icon(Icons.close_rounded),
                ),
              ]),
            ),
          );
        }
        return Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.72,
          ),
          decoration: BoxDecoration(
            color: AppColors.of(context).surface,
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(16),
              topRight: Radius.circular(16),
            ),
          ),
          padding: EdgeInsets.symmetric(
            horizontal: AppSpace.pagePadding(MediaQuery.sizeOf(context).width),
            vertical: AppSpace.s16,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: AppColors.of(context).outlineVariant,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Wrap(
                runSpacing: AppSpace.s8,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  Text(
                    'Danh sách câu hỏi (${questions.length} câu)',
                    style: Theme.of(context).textTheme.titleMedium!.copyWith(
                      fontWeight: FontWeight.bold,
                      color: AppColors.of(context).onSurface,
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(ctx),
                    icon: Icon(
                      Icons.close_rounded,
                      size: AppDimensions.iconSmall,
                      color: AppColors.of(context).onSurfaceVariant,
                    ),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              // Legend
              Wrap(
                spacing: 12,
                runSpacing: 6,
                children: [
                  if (_reviewed(sectionId)) ...[
                    _buildLegendItem(
                      AppTheme.successContainer,
                      'Đúng',
                    ),
                    _buildLegendItem(
                      const Color(0xFFFDE7E5),
                      'Sai',
                    ),
                  ] else
                    _buildLegendItem(
                      AppColors.sky,
                      'Đã chọn',
                    ),
                  _buildLegendItem(
                    AppColors.of(context).primary,
                    'Đang xem',
                    current: true,
                  ),
                  _buildLegendItem(
                    AppColors.backgroundOf(context),
                    'Chưa làm',
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.s12),
              Divider(height: 1, color: AppColors.of(context).outlineVariant),
              const SizedBox(height: AppSpace.s12),
              // Grid
              Expanded(
                child: GridView.builder(
                  itemCount: questions.length,
                  gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: AppDimensions.touchTarget * 2,
                    mainAxisExtent:
                        AppDimensions.touchTarget +
                        MediaQuery.textScalerOf(context).scale(12),
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                  ),
                  itemBuilder: (context, idx) => _questionNavigationTile(
                    context: context,
                    index: idx,
                    question: questions[idx],
                    sectionId: sectionId,
                    answers: answers,
                    radius: 6,
                    onTap: () {
                      Navigator.pop(ctx);
                      if (!mounted || !_draftStorage.lease.isCurrent ||
                          _currentSubtopic?.id != sectionId) {
                        return;
                      }
                      setState(() => _currentQuestionIndex = idx);
                      _saveDraft();
                      _scrollToActiveQuestion(idx);
                    },
                  ),
                ),
              ),
            ],
          ),
        );
      },
      ),
    );
  }

  Widget _buildLegendItem(Color bg, String label, {bool current = false}) {
    return Wrap(
      runSpacing: AppSpace.s8,
      children: [
        Container(
          width: 14,
          height: 14,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(3),
            border: Border.all(
              color: current
                  ? AppColors.of(context).onSurface
                  : AppColors.of(context).outlineVariant,
              width: current ? 2.5 : 0.5,
            ),
          ),
        ),
        const SizedBox(width: AppSpace.s4),
        Text(
          label,
          style: Theme.of(context).textTheme.labelMedium!
              .copyWith(
                color: AppColors.of(context).onSurface,
                fontWeight: FontWeight.w600,
              ),
        ),
      ],
    );
  }

  Future<void> _showResults(GrammarSubTopic sub) async {
    if (!_draftStorage.lease.isCurrent ||
        _currentSubtopic?.id != sub.id || !_reviewed(sub.id)) {
      return;
    }
    final answers = Map<int, int>.of(_currentAnswers);
    if (answers.isEmpty || answers.length != sub.questions.length) return;
    final wrong = <(int, GrammarQuestion)>[];
    for (final (i, question) in sub.questions.indexed) {
      final reviewed = _reviewQuestion(question);
      if (!reviewed.hasAnswerKey || !answers.containsKey(i)) return;
      if (answers[i] != reviewed.correctIndex) wrong.add((i, reviewed));
    }
    unawaited(_rememberScore(sub.id));
    final action = await Navigator.of(context, rootNavigator: true)
        .push<_GrammarResultAction>(
          MaterialPageRoute(
            builder: (_) => _GrammarResults(
              lease: _draftStorage.lease,
              title: sub.title,
              total: sub.questions.length,
              wrong: List.unmodifiable(wrong),
            ),
          ),
        );
    if (!mounted || !_draftStorage.lease.isCurrent ||
        _currentSubtopic?.id != sub.id || action == null) {
      return;
    }
    if (action == _GrammarResultAction.review) {
      _showQuestionGridSheet(sub.questions, _currentAnswers);
    } else if (_effectiveSubtopics.length > 1) {
      setState(() => _showExerciseTopics = true);
    }
  }

  Widget _buildBottomBar(GrammarSubTopic? sub) {
    if (sub != null && _tabController.index == 0) {
      final index = _activeSubtopicIndex;
      final hasNext = index + 1 < _effectiveSubtopics.length;
      void moveTo(int target) {
        if (_activeSubtopicIndex == index && _tabController.index == 0) {
          _onSelectSubtopic(target);
        }
      }
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Row(children: [
            Expanded(
              child: OutlinedButton(
                onPressed: index > 0 && !_submitting
                    ? () => moveTo(index - 1) : null,
                child: const Text('Mục trước', textAlign: TextAlign.center),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton(
                onPressed: _submitting ? null : hasNext
                    ? () => moveTo(index + 1)
                    : () {
                        if (_tabController.index == 0 &&
                            _activeSubtopicIndex == index) {
                          _tabController.animateTo(1);
                        }
                      },
                child: Text(hasNext ? 'Mục tiếp' : 'Sang bài tập',
                    textAlign: TextAlign.center),
              ),
            ),
          ]),
        ),
      );
    }
    if (sub == null || _showExerciseTopics) {
      return const SizedBox.shrink();
    }
    final questions = sub.questions;
    final answers = _currentAnswers;
    int missing = 0;
    while (missing < questions.length && answers.containsKey(missing)) {
      missing++;
    }
    final finished = missing == questions.length;
    final reviewed = _reviewed(sub.id);
    final current = _currentQuestionIndex;
    final last = current + 1 == questions.length;
    void go(int index) {
      // Ignore a second tap on the previous frame's button.
      if (_currentQuestionIndex != current || _currentSubtopic?.id != sub.id) {
        return;
      }
      setState(() => _currentQuestionIndex = index);
      _saveDraft();
      _scrollToActiveQuestion(index);
    }

    String label;
    VoidCallback? action;
    if (questions.isEmpty) {
      if (_activeSubtopicIndex + 1 < _effectiveSubtopics.length) {
        label = 'Mục tiếp theo';
        action = () {
          _onSelectSubtopic(_activeSubtopicIndex + 1);
          _tabController.animateTo(0);
        };
      } else {
        label = 'Về danh sách bài';
        action = () => context.pop();
      }
    } else if (!reviewed && finished) {
      label = _submitting
          ? 'Đang kiểm tra…'
          : _attemptIds.containsKey(sub.id)
          ? 'Thử lại'
          : 'Nộp bài để kiểm tra';
      action = _exactUnavailable(sub.id) ? null : _submitSubtopic;
    } else if (!last) {
      label = 'Câu tiếp theo';
      action = () => go(current + 1);
    } else if (!finished) {
      label = 'Câu chưa làm (${missing + 1})';
      if (missing != current) action = () => go(missing);
    } else {
      label = 'Xem kết quả';
      action = () => _showResults(sub);
    }

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: SizedBox(
          width: double.infinity,
          child: _submitting || action == null
              ? FilledButton(
                  onPressed: null,
                  child: Text(label, textAlign: TextAlign.center),
                )
              : HubAction(label, onPressed: action),
        ),
      ),
    );
  }
}

class _FeedbackFrame extends StatelessWidget {
  const _FeedbackFrame(this.question);
  final GrammarQuestion question;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: LearnHub.surface(context, depth: 0),
    child: Text(
      question.explanation,
      style: Theme.of(context).textTheme.bodyMedium,
    ),
  );
}

enum _GrammarResultAction { lesson, review }

Widget _staleGrammarResult() => Scaffold(
  appBar: AppBar(title: const Text('Bài tập ngữ pháp'), leading: const AppBackButton()),
  body: const Center(child: Text('Phiên đăng nhập đã thay đổi.')),
);

class _GrammarResults extends StatelessWidget {
  const _GrammarResults({
    required this.lease,
    required this.title,
    required this.total,
    required this.wrong,
  });
  final UserLease lease;
  final String title;
  final int total;
  final List<(int, GrammarQuestion)> wrong;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: lease.scope,
    builder: (context, _) => lease.isCurrent
        ? _buildCurrent(context) : _staleGrammarResult(),
  );

  Widget _buildCurrent(BuildContext context) {
    final correct = total - wrong.length;
    final accuracy = correct / total;
    final percentage = accuracy * 100;
    final percent = percentage.toStringAsFixed(
      percentage == percentage.roundToDouble() ? 0 : 1,
    ).replaceAll('.', ',');
    final text = Theme.of(context).textTheme;
    final pagePadding = AppSpace.pagePadding(MediaQuery.sizeOf(context).width);
    Widget stat(String label, int count, Color fill, Color ink) => Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 3),
        decoration: LearnHub.surface(context, color: fill, depth: 0),
        child: Column(
          children: [
            Text('$count', style: text.titleLarge?.copyWith(color: ink)),
            Text(
              label,
              textAlign: TextAlign.center,
              style: text.labelSmall?.copyWith(color: ink),
            ),
          ],
        ),
      ),
    );
    return Scaffold(
      key: const ValueKey('grammar-summary-screen'),
      backgroundColor: AppColors.backgroundOf(context),
      appBar: AppBar(
        title: const Text('Tổng kết bài tập'),
        leading: const AppBackButton(),
      ),
      body: ResponsiveContent(
        child: ListView(
          padding: EdgeInsets.fromLTRB(pagePadding, 16, pagePadding, 24),
          children: [
            Text(title, style: text.headlineSmall),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: LearnHub.surface(context, color: LearnHub.sky),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Kết quả lượt làm',
                    style: text.titleSmall?.copyWith(color: LearnHub.ink),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Đúng $correct/$total câu',
                    style: text.headlineMedium?.copyWith(
                      color: LearnHub.ink,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text('$percent% đúng',
                    style: text.titleMedium?.copyWith(color: LearnHub.ink)),
                  const SizedBox(height: 8),
                  LinearProgressIndicator(
                    key: const ValueKey('grammar-result-accuracy'),
                    value: accuracy,
                    minHeight: 6,
                    color: AppTheme.success,
                    semanticsLabel: 'Tỷ lệ trả lời đúng',
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Đã trả lời $total/$total câu',
                    style: text.bodyMedium?.copyWith(color: LearnHub.ink),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                stat(
                  'Đúng',
                  correct,
                  AppTheme.successContainer,
                  AppTheme.success,
                ),
                const SizedBox(width: 8),
                stat(
                  'Sai',
                  wrong.length,
                  const Color(0xFFFDE7E5),
                  const Color(0xFFAB2929),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Text(
              wrong.isEmpty ? 'Bạn đã làm đúng tất cả' : 'Câu cần ôn lại',
              style: text.titleMedium,
            ),
            for (final (index, question) in wrong)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Text('${index + 1}'.padLeft(2, '0')),
                title: Text(
                  question.questionText,
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => _WrongAnswerReview([question], lease: lease),
                  ),
                ),
              ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(pagePadding, 8, pagePadding, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (wrong.isNotEmpty)
                FilledButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => _WrongAnswerReview([
                        for (final entry in wrong) entry.$2,
                      ], lease: lease),
                    ),
                  ),
                  child: const Text('Ôn câu sai'),
                ),
              OutlinedButton(
                onPressed: () =>
                    Navigator.pop(context, _GrammarResultAction.review),
                child: const Text('Xem lại tất cả câu'),
              ),
              TextButton(
                onPressed: () =>
                    Navigator.pop(context, _GrammarResultAction.lesson),
                child: const Text('Về tab Bài tập'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// Released questions only. Choices live on this route and never enter scoring.
class _WrongAnswerReview extends StatefulWidget {
  const _WrongAnswerReview(this.questions, {required this.lease});
  final List<GrammarQuestion> questions;
  final UserLease lease;
  @override
  State<_WrongAnswerReview> createState() => _WrongAnswerReviewState();
}

class _WrongAnswerReviewState extends State<_WrongAnswerReview> {
  int index = 0;
  int? choice;
  bool checked = false;

  void advance() {
    if (!widget.lease.isCurrent || !checked ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    if (index == widget.questions.length - 1) {
      Navigator.of(context).pop();
    } else {
      setState(() {
        index++;
        choice = null;
        checked = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.lease.scope,
    builder: (context, _) => widget.lease.isCurrent
        ? _buildCurrent(context) : _staleGrammarResult(),
  );

  Widget _buildCurrent(BuildContext context) {
    final q = widget.questions[index];
    final last = index == widget.questions.length - 1;
    return Scaffold(
      key: const ValueKey('grammar-wrong-review-screen'),
      backgroundColor: AppColors.backgroundOf(context),
      appBar: AppBar(
        title: const Text('Ôn câu sai'),
        leading: const AppBackButton(),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          key: ValueKey(index),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'CÂU ${index + 1} / ${widget.questions.length}',
                style: Theme.of(context).textTheme.labelLarge,
              ),
              const SizedBox(height: 8),
              const Text('Luyện lại không thay đổi kết quả đã ghi nhận.'),
              const SizedBox(height: 16),
              Text(
                q.questionText,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 12),
              for (final (j, option) in q.options.indexed)
                GrammarAnswerOption(
                  label: String.fromCharCode(65 + j),
                  answer: option,
                  answered: checked,
                  reviewPractice: true,
                  selected: choice == j,
                  correct: checked && q.correctIndex == j,
                  onTap: () {
                    if (widget.lease.isCurrent) setState(() => choice = j);
                  },
                ),
              if (checked && q.explanation.trim().isNotEmpty) _FeedbackFrame(q),
            ],
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: FilledButton(
            onPressed: choice == null
                ? null
                : checked
                ? advance
                : () {
                    if (widget.lease.isCurrent) setState(() => checked = true);
                  },
            child: Text(
              !checked
                  ? 'Kiểm tra'
                  : last
                  ? 'Về kết quả'
                  : 'Câu tiếp theo',
            ),
          ),
        ),
      ),
    );
  }
}
).hasMatch(sub.id) ||
        hasGrammarTheory(sub)) {
      return const [];
    }
    final parts = sub.title.split(' | ').map((part) => part.trim()).toList();
    if (parts.length < 2 || parts.first.isEmpty ||
        parts.skip(1).every((part) => part.isEmpty)) {
      return const [];
    }
    return parts;
  }

  String _topicTitle(GrammarSubTopic sub) {
    final embedded = _embeddedTensesTheory(sub);
    final title = embedded.isEmpty ? sub.title : embedded.first;
    return title.replaceFirst(RegExp(r'\s*\(\d+\)\s*

  Widget _topicCard(GrammarSubTopic sub, int index) {
    final active = _activeSubtopicIndex == index;
    final total = sub.questions.length;
    final answered = _subtopicAnswers[sub.id]?.length ?? 0;
    final colors = AppColors.of(context);
    final ink = active ? LearnHub.ink : colors.onSurface;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.s12),
      child: Material(
        color: active ? LearnHub.sky : colors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
          side: const BorderSide(color: LearnHub.ink),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey('grammar-practice-${sub.id}'),
          onTap: _submitting
              ? null
              : () => _onSelectSubtopic(index),
          child: Padding(
            padding: const EdgeInsets.all(AppSpace.s12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${index + 1}'.padLeft(2, '0'),
                  style: TextStyle(color: ink, fontWeight: FontWeight.bold),
                ),
                const SizedBox(width: AppSpace.s12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _topicTitle(sub),
                        style: TextStyle(
                          color: ink,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: AppSpace.s4),
                      Text(
                        total == 0
                            ? 'Không có bài tập'
                            : 'Đã làm $answered/$total câu',
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: ink),
                      ),
                      if (total > 0) ...[
                        const SizedBox(height: AppSpace.s8),
                        LinearProgressIndicator(
                          value: answered / total,
                          minHeight: 5,
                          borderRadius: BorderRadius.circular(4),
                          backgroundColor: colors.outlineVariant,
                          color: ink,
                          semanticsLabel: _topicTitle(sub),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: AppSpace.s8),
                Icon(
                  Icons.chevron_right_rounded,
                  color: ink,
                  size: 20,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildExerciseTopics() => ListView(
    padding: const EdgeInsets.all(AppSpace.s16),
    children: [
      Text('Tiến độ từng phần', style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: AppSpace.s12),
      for (final (index, sub) in _effectiveSubtopics.indexed)
        _topicCard(sub, index),
    ],
  );

  bool _hasTheory(GrammarSubTopic sub) => hasGrammarTheory(sub);

  void _scopeChanged() {
    if (!mounted || _lease.isCurrent) return;
    _theoryEndViewedId = null;
    setState(() {});
  }

  void _observeTheoryEnd() {
    final sub = _currentSubtopic;
    if (!mounted ||
        !_draftStorage.lease.isCurrent ||
        _isLoading || _loadError ||
        sub == null || !_hasTheory(sub) ||
        _tabController.index != 0 ||
        (_tabController.animation?.value ?? 1).abs() > .001 ||
        ModalRoute.of(context)?.isCurrent != true ||
        !_theoryScroll.hasClients ||
        _theoryScroll.positions.length != 1) {
      return;
    }
    final position = _theoryScroll.position;
    if (position.hasContentDimensions &&
        position.viewportDimension > 0 &&
        position.extentAfter <= .5) {
      // Eager vertical layout includes all source content and the actual end.
      // This is only session evidence; it never persists until a transition.
      _theoryEndViewedId = sub.id;
    }
  }

  bool _finishViewedTheory() {
    final sub = _currentSubtopic;
    if (sub == null ||
        !_draftStorage.lease.isCurrent ||
        _isLoading || _loadError ||
        ModalRoute.of(context)?.isCurrent != true ||
        _theoryEndViewedId != sub.id ||
        !_hasTheory(sub)) {
      return false;
    }
    return _theoryRead.add(sub.id);
  }

  Future<void> _showTheorySections() async {
    if (_submitting || !_draftStorage.lease.isCurrent) return;
    final selected = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => ListenableBuilder(
        listenable: _draftStorage.lease.scope,
        builder: (context, _) => SafeArea(
          child: SizedBox(
            height: MediaQuery.sizeOf(context).height * .72,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
                  child: Row(children: [
                    Expanded(
                      child: Text('Chọn mục lý thuyết',
                          style: Theme.of(context).textTheme.titleMedium),
                    ),
                    IconButton(
                      tooltip: 'Đóng',
                      onPressed: () => Navigator.pop(sheetContext),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ]),
                ),
                if (!_draftStorage.lease.isCurrent)
                  const Expanded(
                    child: Center(child: Text('Phiên đăng nhập đã thay đổi.')),
                  )
                else
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      children: [
                        for (final (index, sub) in _effectiveSubtopics.indexed)
                          ListTile(
                            key: ValueKey('grammar-theory-${sub.id}'),
                            selected: index == _activeSubtopicIndex,
                            leading: Text('${index + 1}'.padLeft(2, '0')),
                            title: Text(_topicTitle(sub)),
                            subtitle: Text(!_hasTheory(sub)
                                ? 'Chưa có lý thuyết'
                                : _theoryRead.contains(sub.id)
                                    ? 'Đã xem'
                                    : 'Chưa xem'),
                            trailing: index == _activeSubtopicIndex
                                ? const Icon(Icons.check_rounded)
                                : null,
                            onTap: () {
                              if (_draftStorage.lease.isCurrent) {
                                Navigator.pop(sheetContext, index);
                              }
                            },
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    if (!mounted || !_draftStorage.lease.isCurrent ||
        _tabController.index != 0 || selected == null ||
        selected == _activeSubtopicIndex) {
      return;
    }
    _onSelectSubtopic(selected);
  }

  Widget _buildTheoryTab() {
    final lesson = _lesson!;
    final sub = _currentSubtopic;
    if (sub == null) return const SizedBox.shrink();
    final available = _effectiveSubtopics.where(_hasTheory).toList();
    final viewed = available.where((item) => _theoryRead.contains(item.id)).length;
    final text = Theme.of(context).textTheme;
    final colors = AppColors.of(context);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _currentSubtopic?.id == sub.id) _observeTheoryEnd();
    });
    final padding = AppSpace.pagePadding(MediaQuery.sizeOf(context).width);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(padding, 8, padding, 4),
          child: OutlinedButton(
            key: const ValueKey('grammar-theory-selector'),
            onPressed: _submitting ? null : _showTheorySections,
            child: Row(children: [
              Expanded(
                child: Text(
                  'Mục ${_activeSubtopicIndex + 1}/${_effectiveSubtopics.length}'
                  '${available.isEmpty ? ' · Chưa có lý thuyết' : ' · Đã xem $viewed/${available.length}'}',
                  style: text.labelMedium,
                ),
              ),
              const Icon(Icons.expand_more_rounded),
            ]),
          ),
        ),
        if (available.isNotEmpty)
          Padding(
            padding: EdgeInsets.symmetric(horizontal: padding),
            child: LinearProgressIndicator(
              value: viewed / available.length,
              minHeight: 5,
              color: colors.primary,
              backgroundColor: Theme.of(context).brightness == Brightness.dark
                  ? colors.surfaceContainerHighest : colors.outlineVariant,
              semanticsLabel: 'Tiến độ xem lý thuyết',
            ),
          ),
        Expanded(
          child: SingleChildScrollView(
            key: ValueKey('grammar-theory-scroll-${sub.id}'),
            controller: _theoryScroll,
            padding: EdgeInsets.symmetric(horizontal: padding, vertical: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(lesson.titleEn, style: text.bodySmall),
                const SizedBox(height: AppSpace.s8),
                Text(_topicTitle(sub), style: text.headlineSmall),
                const SizedBox(height: AppSpace.s8),
                Wrap(
                  spacing: AppSpace.s8,
                  children: [
                    Chip(label: Text(lesson.bandText)),
                    if (_isLessonCompleted) const Chip(label: Text('Đã hoàn thành')),
                  ],
                ),
                const SizedBox(height: AppSpace.s12),
                if (!_hasTheory(sub))
                  const Text('Mục này chưa có nội dung lý thuyết.'),
                _buildTheoryContent(sub),
                if (_hasTheory(sub))
                  const Text('Hết nội dung mục',
                      key: ValueKey('grammar-theory-end'),
                      textAlign: TextAlign.center),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTheoryContent(GrammarSubTopic subtopic) {
    final isReview = subtopic.isMixedReview;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Overview Explanations
        if (subtopic.theoryContent.isNotEmpty) ...[
          ...subtopic.theoryContent.map(
            (content) => _buildTheoryExplanationCard(content),
          ),
          const SizedBox(height: 14),
        ],

        // Theory Tables
        if (subtopic.theoryTables.isNotEmpty) ...[
          ...subtopic.theoryTables.map((table) => _buildTheoryTableCard(table)),
          const SizedBox(height: 14),
        ],

        // Theory Rows (Formulas / Usages)
        if (subtopic.theoryRows.isNotEmpty) ...[
          _buildTheoryRowsSection(subtopic.theoryRows),
          _buildExamples(subtopic),
          const SizedBox(height: 14),
        ],

        // Exam Tips & Callouts
        if (subtopic.examTips.isNotEmpty) ...[
          _buildExamTipsCard(subtopic.examTips),
          const SizedBox(height: AppSpace.s16),
        ],

        // Mixed Review Note Card
        if (isReview) ...[
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppTheme.tintAmberBg,
              borderRadius: BorderRadius.circular(AppRadius.card),
              border: Border.all(color: const Color(0xFFBFDBFE)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.workspace_premium_rounded,
                  color: AppColors.of(context).primary,
                  size: AppDimensions.iconMedium,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Bài tập tổng hợp trộn tất cả các mục nhỏ trong bài học để rèn luyện phản xạ ngữ pháp IELTS. Hãy làm bài tập ngay!',
                    style: Theme.of(context).textTheme.titleSmall!.copyWith(
                      color: AppTheme.tintAmberText,
                      fontWeight: FontWeight.w500,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpace.s16),
        ],

        const SizedBox(height: AppSpace.s16),
      ],
    );
  }

  Widget _buildTheoryExplanationCard(String content) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.of(context).surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: AppColors.of(context).primary, width: 1.5),
      ),
      child: Text(
        content,
        style: Theme.of(context).textTheme.bodyMedium!
            .copyWith(color: AppColors.of(context).onSurface, height: 1.5),
      ),
    );
  }

  Widget _buildTheoryTableCard(GrammarTheoryTable table) {
    final text = Theme.of(context).textTheme;
    final colors = AppColors.of(context);
    // Each source row is an inline, stacked table record. No horizontally
    // hidden columns: reaching the vertical end includes every source cell,
    // even at 320dp or enlarged text.
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: LearnHub.surface(context, depth: 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(table.heading.isNotEmpty
              ? table.heading : 'Bảng tổng hợp ngữ pháp',
              style: text.titleMedium),
          if (table.rows.isEmpty)
            for (final header in table.headers)
              Text(header, style: text.labelMedium),
          for (final (rowIndex, row) in table.rows.indexed) ...[
            const SizedBox(height: AppSpace.s8),
            Container(
              padding: const EdgeInsets.all(AppSpace.s12),
              decoration: BoxDecoration(
                color: rowIndex.isEven
                    ? colors.surface : AppColors.backgroundOf(context),
                border: Border.all(color: colors.outlineVariant),
                borderRadius: BorderRadius.circular(AppRadius.small),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var i = 0; i < max(row.length, table.headers.length); i++) ...[
                    if (i > 0) const SizedBox(height: AppSpace.s8),
                    if (i < table.headers.length && table.headers[i].isNotEmpty)
                      Text(table.headers[i],
                          style: text.labelMedium?.copyWith(
                            color: colors.primary, fontWeight: FontWeight.bold)),
                    if (i < row.length)
                      Text(row[i], style: text.bodyMedium),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTheoryRowsSection(List<GrammarTheoryRow> rows) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.of(context).surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: AppColors.of(context).primary, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: rows.map((r) {
          return Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.backgroundOf(context),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: AppColors.of(context).primary,
                width: 1.5,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  r.title,
                  style: Theme.of(context).textTheme.titleSmall!.copyWith(
                    fontWeight: FontWeight.bold,
                    color: AppColors.of(context).onSurface,
                  ),
                ),
                if (r.usage.isNotEmpty) ...[
                  const SizedBox(height: AppSpace.s4),
                  Text(
                    r.usage,
                    style: Theme.of(context).textTheme.bodySmall!.copyWith(
                      color: AppColors.of(context).onSurfaceVariant,
                    ),
                  ),
                ],
                if (r.formula.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.of(context).primaryContainer,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      'Công thức: ${r.formula}',
                      style: Theme.of(context).textTheme.labelMedium!.copyWith(
                        fontWeight: FontWeight.bold,
                        color: AppColors.of(context).primary,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildExamples(GrammarSubTopic subtopic) {
    final rows = subtopic.theoryRows
        .where((row) => row.example.trim().isNotEmpty)
        .toList();
    if (rows.isEmpty) return const SizedBox.shrink();
    final text = Theme.of(context).textTheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpace.s12),
      decoration: LearnHub.surface(context, depth: 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Ví dụ', style: text.titleSmall),
          for (final row in rows) ...[
            const SizedBox(height: AppSpace.s8),
            if (row.title.isNotEmpty) Text(row.title, style: text.labelMedium),
            Text(row.example, style: text.bodyMedium),
          ],
        ],
      ),
    );
  }

  Widget _buildExamTipsCard(List<String> tips) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.tintAmberBg,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: AppTheme.tintAmberBg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.lightbulb_outline_rounded,
                color: AppTheme.tintAmberText,
                size: AppDimensions.iconSmall,
              ),
              const SizedBox(width: AppSpace.s8),
              Expanded(
                child: Text(
                  'Mẹo thực chiến & Lưu ý quan trọng:',
                  style: Theme.of(context).textTheme.titleSmall!.copyWith(
                    fontWeight: FontWeight.bold,
                    color: AppTheme.tintAmberText,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.s8),
          ...tips.map(
            (tip) => Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '• ',
                    style: Theme.of(context).textTheme.titleSmall!.copyWith(
                      color: AppTheme.tintAmberText,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Expanded(
                    child: Text(
                      tip,
                      style: Theme.of(context).textTheme.bodySmall!
                          .copyWith(color: AppTheme.tintAmberText, height: 1.4),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ================= TAB 2: EXERCISES =================
  Widget _buildExerciseTab(GrammarSubTopic? subtopic) {
    if (subtopic == null || subtopic.questions.isEmpty) {
      return SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            const Icon(Icons.menu_book_rounded, size: 48),
            const SizedBox(height: AppSpace.s12),
            const Text(
              'Mục này tập trung vào phần lý thuyết',
              textAlign: TextAlign.center,
            ),
            TextButton(
              onPressed: () => _tabController.animateTo(0),
              child: const Text('Ôn lại lý thuyết'),
            ),
          ],
        ),
      );
    }

    final questions = subtopic.questions;
    final q = _reviewQuestion(questions[_currentQuestionIndex]);
    final displayOptions = GrammarAnswerOption.displayAnswers(q.options);
    final answers = _currentAnswers;
    final selectedOpt = answers[_currentQuestionIndex];
    final isAnswered =
        q.hasAnswerKey && selectedOpt != null && _reviewed(subtopic.id);

    final hasReviewedAnswers = _reviewed(subtopic.id) && answers.isNotEmpty;
    int correctCount = 0;
    answers.forEach((qIdx, optIdx) {
      if (_reviewed(subtopic.id) &&
          qIdx < questions.length &&
          optIdx == _reviewQuestion(questions[qIdx]).correctIndex) {
        correctCount++;
      }
    });

    return SingleChildScrollView(
      key: ValueKey((
        subtopic.id,
        _currentQuestionIndex,
        _reviewed(subtopic.id),
      )),
      padding: EdgeInsets.symmetric(
        horizontal: AppSpace.pagePadding(MediaQuery.sizeOf(context).width),
        vertical: AppSpace.s16,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_effectiveSubtopics.length > 1)
            OutlinedButton.icon(
              onPressed: _submitting
                  ? null
                  : () => setState(() => _showExerciseTopics = true),
              icon: const Icon(Icons.list_rounded),
              label: Text(
                'Các phần bài tập · ${_activeSubtopicIndex + 1}/${_effectiveSubtopics.length}',
              ),
            ),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpace.s12,
            runSpacing: AppSpace.s8,
            children: [
              Text(
                'CÂU ${_currentQuestionIndex + 1} / ${questions.length}',
                style: Theme.of(context).textTheme.labelMedium!.copyWith(
                  fontWeight: FontWeight.bold,
                  color: AppColors.of(context).primary,
                  letterSpacing: 0.5,
                ),
              ),
              Container(
                key: const ValueKey('grammar-attempt-status'),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: hasReviewedAnswers
                      ? AppTheme.successContainer : LearnHub.sky,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  hasReviewedAnswers
                      ? 'Đúng: $correctCount/${answers.length}'
                      : 'Đã chọn: ${answers.length}/${questions.length}',
                  style: Theme.of(context).textTheme.labelMedium!.copyWith(
                    fontWeight: FontWeight.bold,
                    color: hasReviewedAnswers
                        ? AppTheme.success : LearnHub.ink,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.s8),

          // Linear Progress Indicator
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: answers.length / questions.length,
              semanticsLabel: 'Tiến độ trả lời',
              minHeight: 5,
              backgroundColor: Theme.of(context).brightness == Brightness.dark
                  ? AppColors.of(context).surfaceContainerHighest
                  : AppColors.of(context).outlineVariant,
              valueColor: AlwaysStoppedAnimation<Color>(
                AppColors.of(context).primary,
              ),
            ),
          ),
          const SizedBox(height: AppSpace.s12),

          // Horizontal Question Jumper (Auto-scrolling)
          if (CloudLearningCatalog.enabled && !_reviewed(subtopic.id)) ...[
            Text(
              _exactUnavailable(subtopic.id)
                  ? (_exactPending(subtopic.id)
                      ? 'Đang kiểm tra khả năng chấm điểm…'
                      : _submitted.contains(subtopic.id)
                          ? 'Đã nộp bài · Chưa tải được phần giải thích.'
                          : _exactState[subtopic.id] == _ExactAvailability.denied
                              ? 'Bản tham khảo · Chưa mở chấm điểm phần này cho phiên học.'
                              : 'Chưa xác minh được khả năng chấm điểm. Vui lòng thử lại.')
                  : 'Nộp đủ câu trong mục để xem đáp án và giải thích.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: AppSpace.s8),
            if (_exactUnavailable(subtopic.id))
              Wrap(
                spacing: AppSpace.s8,
                children: [
                  TextButton(
                    onPressed: _exactChecking.contains(subtopic.id)
                        ? null
                        : () => _checkExactSection(subtopic, retry: true),
                    child: Text(_exactChecking.contains(subtopic.id)
                        ? 'Đang kiểm tra…'
                        : _submitted.contains(subtopic.id)
                            ? 'Thử lại kết nối'
                            : _exactState[subtopic.id] == _ExactAvailability.denied
                                ? 'Thử lại mở chấm điểm'
                                : 'Thử lại kiểm tra chấm điểm'),
                  ),
                  TextButton(
                    onPressed: () => _tabController.animateTo(0),
                    child: const Text('Ôn lý thuyết'),
                  ),
                ],
              ),
            if (_submissionError != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpace.s8),
                child: Text(
                  _submissionError!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            const SizedBox(height: AppSpace.s12),
          ],
          _buildQuestionJumper(subtopic, answers),
          const SizedBox(height: 14),

          // Question Card
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.of(context).surface,
              borderRadius: BorderRadius.circular(AppRadius.card),
              border: Border.all(
                color: AppColors.of(context).primary,
                width: 1.5,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.help_outline_rounded,
                      size: AppDimensions.iconExtraSmall,
                      color: AppColors.of(context).onSurfaceVariant,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Chọn đáp án đúng nhất để hoàn thành câu:',
                        style: Theme.of(context).textTheme.labelMedium!
                            .copyWith(
                              fontWeight: FontWeight.w600,
                              color: AppColors.of(context).onSurfaceVariant,
                            ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpace.s12),
                Text(
                  q.questionText,
                  style: Theme.of(context).textTheme.titleMedium!.copyWith(
                    fontWeight: FontWeight.bold,
                    color: AppColors.of(context).onSurface,
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          if (!CloudLearningCatalog.enabled && !q.hasAnswerKey)
            const Text('Cần kết nối với kho bài học để kiểm tra câu này.'),
          // The lesson retains all scoring/answer state; options only render it.
          ...List.generate(
            q.options.length,
            (idx) => GrammarAnswerOption(
              label: String.fromCharCode(65 + idx),
              answer: q.options[idx],
              displayAnswer: displayOptions[idx],
              answered: isAnswered,
              selected: selectedOpt == idx,
              correct: isAnswered && q.correctIndex == idx,
              onTap:
                  _submitting ||
                      _exactUnavailable(subtopic.id) ||
                      _attemptIds.containsKey(subtopic.id) ||
                      (!CloudLearningCatalog.enabled && !q.hasAnswerKey)
                  ? null
                  : () => _onOptionSelected(_currentQuestionIndex, idx),
            ),
          ),

          // Vietnamese Explanation Box
          if (isAnswered) ...[
            const SizedBox(height: 10),
            if (q.explanation.trim().isNotEmpty) _FeedbackFrame(q),
          ],
          const SizedBox(height: AppSpace.s40),
        ],
      ),
    );
  }

  // Mini Question Jumper Bar (Horizontal row of numbers)
  // Match the answer cards: sky is a choice, green/red are evaluated results.
  // The current question gets a stronger outline, never a different result.
  Widget _questionNavigationTile({
    required BuildContext context,
    required int index,
    required GrammarQuestion question,
    required String sectionId,
    required Map<int, int> answers,
    required double radius,
    required VoidCallback onTap,
    double? extent,
  }) {
    final colors = AppColors.of(context);
    final isCurrent = index == _currentQuestionIndex;
    final choice = answers[index];
    final reviewedQuestion = _reviewQuestion(question);
    final isReviewed = choice != null &&
        _reviewed(sectionId) &&
        reviewedQuestion.hasAnswerKey;
    Color fill;
    Color ink;
    Color border;
    String status;
    if (isReviewed) {
      final correct = choice == reviewedQuestion.correctIndex;
      fill = correct ? AppTheme.successContainer : const Color(0xFFFDE7E5);
      ink = correct ? AppTheme.success : const Color(0xFFAB2929);
      border = fill;
      status = correct ? 'Đúng' : 'Sai';
    } else if (choice != null) {
      fill = AppColors.sky;
      ink = AppColors.ink;
      border = fill;
      status = 'Đã chọn';
    } else {
      fill = isCurrent ? colors.primary : AppColors.backgroundOf(context);
      ink = isCurrent ? colors.onPrimary : colors.onSurfaceVariant;
      border = isCurrent ? colors.primary : colors.outlineVariant;
      status = 'Chưa làm';
    }
    if (isCurrent && choice != null) border = AppColors.ink;

    return Semantics(
      button: true,
      selected: isCurrent,
      label: 'Câu ${index + 1}: $status${isCurrent ? ', đang xem' : ''}',
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(radius),
        child: Container(
          width: extent,
          height: extent,
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(
              color: border,
              width: isCurrent ? 2.5 : 1,
            ),
          ),
          child: Center(
            child: Text(
              '${index + 1}',
              style: Theme.of(context).textTheme.bodySmall!.copyWith(
                fontWeight: isCurrent ? FontWeight.bold : FontWeight.w600,
                color: ink,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildQuestionJumper(
    GrammarSubTopic subtopic,
    Map<int, int> answers,
  ) {
    final extent = 48 * MediaQuery.textScalerOf(context).scale(12) / 12;
    return SizedBox(
      height: extent,
      child: ListView.separated(
        controller: _jumperScrollController,
        scrollDirection: Axis.horizontal,
        itemCount: subtopic.questions.length,
        separatorBuilder: (context, index) => const SizedBox(width: 6),
        itemBuilder: (context, index) => _questionNavigationTile(
          context: context,
          index: index,
          question: subtopic.questions[index],
          sectionId: subtopic.id,
          answers: answers,
          extent: extent,
          radius: 4,
          onTap: () {
            setState(() => _currentQuestionIndex = index);
            _saveDraft();
            _scrollToActiveQuestion(index);
          },
        ),
      ),
    );
  }

  // Question Overview Modal Bottom Sheet
  void _showQuestionGridSheet(
    List<GrammarQuestion> questions,
    Map<int, int> answers,
  ) {
    final sectionId = _currentSubtopic?.id;
    if (sectionId == null || !_draftStorage.lease.isCurrent) return;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => ListenableBuilder(
        listenable: _draftStorage.lease.scope,
        builder: (context, _) {
        if (!_draftStorage.lease.isCurrent) {
          return SafeArea(
            child: Material(
              child: Row(children: [
                const Expanded(child: Text('Phiên đăng nhập đã thay đổi.')),
                IconButton(
                  tooltip: 'Đóng',
                  onPressed: () => Navigator.pop(ctx),
                  icon: const Icon(Icons.close_rounded),
                ),
              ]),
            ),
          );
        }
        return Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.72,
          ),
          decoration: BoxDecoration(
            color: AppColors.of(context).surface,
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(16),
              topRight: Radius.circular(16),
            ),
          ),
          padding: EdgeInsets.symmetric(
            horizontal: AppSpace.pagePadding(MediaQuery.sizeOf(context).width),
            vertical: AppSpace.s16,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: AppColors.of(context).outlineVariant,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Wrap(
                runSpacing: AppSpace.s8,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  Text(
                    'Danh sách câu hỏi (${questions.length} câu)',
                    style: Theme.of(context).textTheme.titleMedium!.copyWith(
                      fontWeight: FontWeight.bold,
                      color: AppColors.of(context).onSurface,
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(ctx),
                    icon: Icon(
                      Icons.close_rounded,
                      size: AppDimensions.iconSmall,
                      color: AppColors.of(context).onSurfaceVariant,
                    ),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              // Legend
              Wrap(
                spacing: 12,
                runSpacing: 6,
                children: [
                  if (_reviewed(sectionId)) ...[
                    _buildLegendItem(
                      AppTheme.successContainer,
                      'Đúng',
                    ),
                    _buildLegendItem(
                      const Color(0xFFFDE7E5),
                      'Sai',
                    ),
                  ] else
                    _buildLegendItem(
                      AppColors.sky,
                      'Đã chọn',
                    ),
                  _buildLegendItem(
                    AppColors.of(context).primary,
                    'Đang xem',
                    current: true,
                  ),
                  _buildLegendItem(
                    AppColors.backgroundOf(context),
                    'Chưa làm',
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.s12),
              Divider(height: 1, color: AppColors.of(context).outlineVariant),
              const SizedBox(height: AppSpace.s12),
              // Grid
              Expanded(
                child: GridView.builder(
                  itemCount: questions.length,
                  gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: AppDimensions.touchTarget * 2,
                    mainAxisExtent:
                        AppDimensions.touchTarget +
                        MediaQuery.textScalerOf(context).scale(12),
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                  ),
                  itemBuilder: (context, idx) => _questionNavigationTile(
                    context: context,
                    index: idx,
                    question: questions[idx],
                    sectionId: sectionId,
                    answers: answers,
                    radius: 6,
                    onTap: () {
                      Navigator.pop(ctx);
                      if (!mounted || !_draftStorage.lease.isCurrent ||
                          _currentSubtopic?.id != sectionId) {
                        return;
                      }
                      setState(() => _currentQuestionIndex = idx);
                      _saveDraft();
                      _scrollToActiveQuestion(idx);
                    },
                  ),
                ),
              ),
            ],
          ),
        );
      },
      ),
    );
  }

  Widget _buildLegendItem(Color bg, String label, {bool current = false}) {
    return Wrap(
      runSpacing: AppSpace.s8,
      children: [
        Container(
          width: 14,
          height: 14,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(3),
            border: Border.all(
              color: current
                  ? AppColors.of(context).onSurface
                  : AppColors.of(context).outlineVariant,
              width: current ? 2.5 : 0.5,
            ),
          ),
        ),
        const SizedBox(width: AppSpace.s4),
        Text(
          label,
          style: Theme.of(context).textTheme.labelMedium!
              .copyWith(
                color: AppColors.of(context).onSurface,
                fontWeight: FontWeight.w600,
              ),
        ),
      ],
    );
  }

  Future<void> _showResults(GrammarSubTopic sub) async {
    if (!_draftStorage.lease.isCurrent ||
        _currentSubtopic?.id != sub.id || !_reviewed(sub.id)) {
      return;
    }
    final answers = Map<int, int>.of(_currentAnswers);
    if (answers.isEmpty || answers.length != sub.questions.length) return;
    final wrong = <(int, GrammarQuestion)>[];
    for (final (i, question) in sub.questions.indexed) {
      final reviewed = _reviewQuestion(question);
      if (!reviewed.hasAnswerKey || !answers.containsKey(i)) return;
      if (answers[i] != reviewed.correctIndex) wrong.add((i, reviewed));
    }
    unawaited(_rememberScore(sub.id));
    final action = await Navigator.of(context, rootNavigator: true)
        .push<_GrammarResultAction>(
          MaterialPageRoute(
            builder: (_) => _GrammarResults(
              lease: _draftStorage.lease,
              title: sub.title,
              total: sub.questions.length,
              wrong: List.unmodifiable(wrong),
            ),
          ),
        );
    if (!mounted || !_draftStorage.lease.isCurrent ||
        _currentSubtopic?.id != sub.id || action == null) {
      return;
    }
    if (action == _GrammarResultAction.review) {
      _showQuestionGridSheet(sub.questions, _currentAnswers);
    } else if (_effectiveSubtopics.length > 1) {
      setState(() => _showExerciseTopics = true);
    }
  }

  Widget _buildBottomBar(GrammarSubTopic? sub) {
    if (sub != null && _tabController.index == 0) {
      final index = _activeSubtopicIndex;
      final hasNext = index + 1 < _effectiveSubtopics.length;
      void moveTo(int target) {
        if (_activeSubtopicIndex == index && _tabController.index == 0) {
          _onSelectSubtopic(target);
        }
      }
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Row(children: [
            Expanded(
              child: OutlinedButton(
                onPressed: index > 0 && !_submitting
                    ? () => moveTo(index - 1) : null,
                child: const Text('Mục trước', textAlign: TextAlign.center),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton(
                onPressed: _submitting ? null : hasNext
                    ? () => moveTo(index + 1)
                    : () {
                        if (_tabController.index == 0 &&
                            _activeSubtopicIndex == index) {
                          _tabController.animateTo(1);
                        }
                      },
                child: Text(hasNext ? 'Mục tiếp' : 'Sang bài tập',
                    textAlign: TextAlign.center),
              ),
            ),
          ]),
        ),
      );
    }
    if (sub == null || _showExerciseTopics) {
      return const SizedBox.shrink();
    }
    final questions = sub.questions;
    final answers = _currentAnswers;
    int missing = 0;
    while (missing < questions.length && answers.containsKey(missing)) {
      missing++;
    }
    final finished = missing == questions.length;
    final reviewed = _reviewed(sub.id);
    final current = _currentQuestionIndex;
    final last = current + 1 == questions.length;
    void go(int index) {
      // Ignore a second tap on the previous frame's button.
      if (_currentQuestionIndex != current || _currentSubtopic?.id != sub.id) {
        return;
      }
      setState(() => _currentQuestionIndex = index);
      _saveDraft();
      _scrollToActiveQuestion(index);
    }

    String label;
    VoidCallback? action;
    if (questions.isEmpty) {
      if (_activeSubtopicIndex + 1 < _effectiveSubtopics.length) {
        label = 'Mục tiếp theo';
        action = () {
          _onSelectSubtopic(_activeSubtopicIndex + 1);
          _tabController.animateTo(0);
        };
      } else {
        label = 'Về danh sách bài';
        action = () => context.pop();
      }
    } else if (!reviewed && finished) {
      label = _submitting
          ? 'Đang kiểm tra…'
          : _attemptIds.containsKey(sub.id)
          ? 'Thử lại'
          : 'Nộp bài để kiểm tra';
      action = _exactUnavailable(sub.id) ? null : _submitSubtopic;
    } else if (!last) {
      label = 'Câu tiếp theo';
      action = () => go(current + 1);
    } else if (!finished) {
      label = 'Câu chưa làm (${missing + 1})';
      if (missing != current) action = () => go(missing);
    } else {
      label = 'Xem kết quả';
      action = () => _showResults(sub);
    }

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: SizedBox(
          width: double.infinity,
          child: _submitting || action == null
              ? FilledButton(
                  onPressed: null,
                  child: Text(label, textAlign: TextAlign.center),
                )
              : HubAction(label, onPressed: action),
        ),
      ),
    );
  }
}

class _FeedbackFrame extends StatelessWidget {
  const _FeedbackFrame(this.question);
  final GrammarQuestion question;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: LearnHub.surface(context, depth: 0),
    child: Text(
      question.explanation,
      style: Theme.of(context).textTheme.bodyMedium,
    ),
  );
}

enum _GrammarResultAction { lesson, review }

Widget _staleGrammarResult() => Scaffold(
  appBar: AppBar(title: const Text('Bài tập ngữ pháp'), leading: const AppBackButton()),
  body: const Center(child: Text('Phiên đăng nhập đã thay đổi.')),
);

class _GrammarResults extends StatelessWidget {
  const _GrammarResults({
    required this.lease,
    required this.title,
    required this.total,
    required this.wrong,
  });
  final UserLease lease;
  final String title;
  final int total;
  final List<(int, GrammarQuestion)> wrong;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: lease.scope,
    builder: (context, _) => lease.isCurrent
        ? _buildCurrent(context) : _staleGrammarResult(),
  );

  Widget _buildCurrent(BuildContext context) {
    final correct = total - wrong.length;
    final accuracy = correct / total;
    final percentage = accuracy * 100;
    final percent = percentage.toStringAsFixed(
      percentage == percentage.roundToDouble() ? 0 : 1,
    ).replaceAll('.', ',');
    final text = Theme.of(context).textTheme;
    final pagePadding = AppSpace.pagePadding(MediaQuery.sizeOf(context).width);
    Widget stat(String label, int count, Color fill, Color ink) => Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 3),
        decoration: LearnHub.surface(context, color: fill, depth: 0),
        child: Column(
          children: [
            Text('$count', style: text.titleLarge?.copyWith(color: ink)),
            Text(
              label,
              textAlign: TextAlign.center,
              style: text.labelSmall?.copyWith(color: ink),
            ),
          ],
        ),
      ),
    );
    return Scaffold(
      key: const ValueKey('grammar-summary-screen'),
      backgroundColor: AppColors.backgroundOf(context),
      appBar: AppBar(
        title: const Text('Tổng kết bài tập'),
        leading: const AppBackButton(),
      ),
      body: ResponsiveContent(
        child: ListView(
          padding: EdgeInsets.fromLTRB(pagePadding, 16, pagePadding, 24),
          children: [
            Text(title, style: text.headlineSmall),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: LearnHub.surface(context, color: LearnHub.sky),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Kết quả lượt làm',
                    style: text.titleSmall?.copyWith(color: LearnHub.ink),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Đúng $correct/$total câu',
                    style: text.headlineMedium?.copyWith(
                      color: LearnHub.ink,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text('$percent% đúng',
                    style: text.titleMedium?.copyWith(color: LearnHub.ink)),
                  const SizedBox(height: 8),
                  LinearProgressIndicator(
                    key: const ValueKey('grammar-result-accuracy'),
                    value: accuracy,
                    minHeight: 6,
                    color: AppTheme.success,
                    semanticsLabel: 'Tỷ lệ trả lời đúng',
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Đã trả lời $total/$total câu',
                    style: text.bodyMedium?.copyWith(color: LearnHub.ink),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                stat(
                  'Đúng',
                  correct,
                  AppTheme.successContainer,
                  AppTheme.success,
                ),
                const SizedBox(width: 8),
                stat(
                  'Sai',
                  wrong.length,
                  const Color(0xFFFDE7E5),
                  const Color(0xFFAB2929),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Text(
              wrong.isEmpty ? 'Bạn đã làm đúng tất cả' : 'Câu cần ôn lại',
              style: text.titleMedium,
            ),
            for (final (index, question) in wrong)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Text('${index + 1}'.padLeft(2, '0')),
                title: Text(
                  question.questionText,
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => _WrongAnswerReview([question], lease: lease),
                  ),
                ),
              ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(pagePadding, 8, pagePadding, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (wrong.isNotEmpty)
                FilledButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => _WrongAnswerReview([
                        for (final entry in wrong) entry.$2,
                      ], lease: lease),
                    ),
                  ),
                  child: const Text('Ôn câu sai'),
                ),
              OutlinedButton(
                onPressed: () =>
                    Navigator.pop(context, _GrammarResultAction.review),
                child: const Text('Xem lại tất cả câu'),
              ),
              TextButton(
                onPressed: () =>
                    Navigator.pop(context, _GrammarResultAction.lesson),
                child: const Text('Về tab Bài tập'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// Released questions only. Choices live on this route and never enter scoring.
class _WrongAnswerReview extends StatefulWidget {
  const _WrongAnswerReview(this.questions, {required this.lease});
  final List<GrammarQuestion> questions;
  final UserLease lease;
  @override
  State<_WrongAnswerReview> createState() => _WrongAnswerReviewState();
}

class _WrongAnswerReviewState extends State<_WrongAnswerReview> {
  int index = 0;
  int? choice;
  bool checked = false;

  void advance() {
    if (!widget.lease.isCurrent || !checked ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    if (index == widget.questions.length - 1) {
      Navigator.of(context).pop();
    } else {
      setState(() {
        index++;
        choice = null;
        checked = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.lease.scope,
    builder: (context, _) => widget.lease.isCurrent
        ? _buildCurrent(context) : _staleGrammarResult(),
  );

  Widget _buildCurrent(BuildContext context) {
    final q = widget.questions[index];
    final last = index == widget.questions.length - 1;
    return Scaffold(
      key: const ValueKey('grammar-wrong-review-screen'),
      backgroundColor: AppColors.backgroundOf(context),
      appBar: AppBar(
        title: const Text('Ôn câu sai'),
        leading: const AppBackButton(),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          key: ValueKey(index),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'CÂU ${index + 1} / ${widget.questions.length}',
                style: Theme.of(context).textTheme.labelLarge,
              ),
              const SizedBox(height: 8),
              const Text('Luyện lại không thay đổi kết quả đã ghi nhận.'),
              const SizedBox(height: 16),
              Text(
                q.questionText,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 12),
              for (final (j, option) in q.options.indexed)
                GrammarAnswerOption(
                  label: String.fromCharCode(65 + j),
                  answer: option,
                  answered: checked,
                  reviewPractice: true,
                  selected: choice == j,
                  correct: checked && q.correctIndex == j,
                  onTap: () {
                    if (widget.lease.isCurrent) setState(() => choice = j);
                  },
                ),
              if (checked && q.explanation.trim().isNotEmpty) _FeedbackFrame(q),
            ],
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: FilledButton(
            onPressed: choice == null
                ? null
                : checked
                ? advance
                : () {
                    if (widget.lease.isCurrent) setState(() => checked = true);
                  },
            child: Text(
              !checked
                  ? 'Kiểm tra'
                  : last
                  ? 'Về kết quả'
                  : 'Câu tiếp theo',
            ),
          ),
        ),
      ),
    );
  }
}
), '');
  }

  Widget _topicCard(GrammarSubTopic sub, int index) {
    final active = _activeSubtopicIndex == index;
    final total = sub.questions.length;
    final answered = _subtopicAnswers[sub.id]?.length ?? 0;
    final colors = AppColors.of(context);
    final ink = active ? LearnHub.ink : colors.onSurface;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.s12),
      child: Material(
        color: active ? LearnHub.sky : colors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
          side: const BorderSide(color: LearnHub.ink),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey('grammar-practice-${sub.id}'),
          onTap: _submitting
              ? null
              : () => _onSelectSubtopic(index),
          child: Padding(
            padding: const EdgeInsets.all(AppSpace.s12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${index + 1}'.padLeft(2, '0'),
                  style: TextStyle(color: ink, fontWeight: FontWeight.bold),
                ),
                const SizedBox(width: AppSpace.s12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _topicTitle(sub),
                        style: TextStyle(
                          color: ink,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: AppSpace.s4),
                      Text(
                        total == 0
                            ? 'Không có bài tập'
                            : 'Đã làm $answered/$total câu',
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: ink),
                      ),
                      if (total > 0) ...[
                        const SizedBox(height: AppSpace.s8),
                        LinearProgressIndicator(
                          value: answered / total,
                          minHeight: 5,
                          borderRadius: BorderRadius.circular(4),
                          backgroundColor: colors.outlineVariant,
                          color: ink,
                          semanticsLabel: _topicTitle(sub),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: AppSpace.s8),
                Icon(
                  Icons.chevron_right_rounded,
                  color: ink,
                  size: 20,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildExerciseTopics() => ListView(
    padding: const EdgeInsets.all(AppSpace.s16),
    children: [
      Text('Tiến độ từng phần', style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: AppSpace.s12),
      for (final (index, sub) in _effectiveSubtopics.indexed)
        _topicCard(sub, index),
    ],
  );

  bool _hasTheory(GrammarSubTopic sub) => hasGrammarTheory(sub);

  void _scopeChanged() {
    if (!mounted || _lease.isCurrent) return;
    _theoryEndViewedId = null;
    setState(() {});
  }

  void _observeTheoryEnd() {
    final sub = _currentSubtopic;
    if (!mounted ||
        !_draftStorage.lease.isCurrent ||
        _isLoading || _loadError ||
        sub == null || !_hasTheory(sub) ||
        _tabController.index != 0 ||
        (_tabController.animation?.value ?? 1).abs() > .001 ||
        ModalRoute.of(context)?.isCurrent != true ||
        !_theoryScroll.hasClients ||
        _theoryScroll.positions.length != 1) {
      return;
    }
    final position = _theoryScroll.position;
    if (position.hasContentDimensions &&
        position.viewportDimension > 0 &&
        position.extentAfter <= .5) {
      // Eager vertical layout includes all source content and the actual end.
      // This is only session evidence; it never persists until a transition.
      _theoryEndViewedId = sub.id;
    }
  }

  bool _finishViewedTheory() {
    final sub = _currentSubtopic;
    if (sub == null ||
        !_draftStorage.lease.isCurrent ||
        _isLoading || _loadError ||
        ModalRoute.of(context)?.isCurrent != true ||
        _theoryEndViewedId != sub.id ||
        !_hasTheory(sub)) {
      return false;
    }
    return _theoryRead.add(sub.id);
  }

  Future<void> _showTheorySections() async {
    if (_submitting || !_draftStorage.lease.isCurrent) return;
    final selected = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => ListenableBuilder(
        listenable: _draftStorage.lease.scope,
        builder: (context, _) => SafeArea(
          child: SizedBox(
            height: MediaQuery.sizeOf(context).height * .72,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
                  child: Row(children: [
                    Expanded(
                      child: Text('Chọn mục lý thuyết',
                          style: Theme.of(context).textTheme.titleMedium),
                    ),
                    IconButton(
                      tooltip: 'Đóng',
                      onPressed: () => Navigator.pop(sheetContext),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ]),
                ),
                if (!_draftStorage.lease.isCurrent)
                  const Expanded(
                    child: Center(child: Text('Phiên đăng nhập đã thay đổi.')),
                  )
                else
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      children: [
                        for (final (index, sub) in _effectiveSubtopics.indexed)
                          ListTile(
                            key: ValueKey('grammar-theory-${sub.id}'),
                            selected: index == _activeSubtopicIndex,
                            leading: Text('${index + 1}'.padLeft(2, '0')),
                            title: Text(_topicTitle(sub)),
                            subtitle: Text(!_hasTheory(sub)
                                ? 'Chưa có lý thuyết'
                                : _theoryRead.contains(sub.id)
                                    ? 'Đã xem'
                                    : 'Chưa xem'),
                            trailing: index == _activeSubtopicIndex
                                ? const Icon(Icons.check_rounded)
                                : null,
                            onTap: () {
                              if (_draftStorage.lease.isCurrent) {
                                Navigator.pop(sheetContext, index);
                              }
                            },
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    if (!mounted || !_draftStorage.lease.isCurrent ||
        _tabController.index != 0 || selected == null ||
        selected == _activeSubtopicIndex) {
      return;
    }
    _onSelectSubtopic(selected);
  }

  Widget _buildTheoryTab() {
    final lesson = _lesson!;
    final sub = _currentSubtopic;
    if (sub == null) return const SizedBox.shrink();
    final available = _effectiveSubtopics.where(_hasTheory).toList();
    final viewed = available.where((item) => _theoryRead.contains(item.id)).length;
    final text = Theme.of(context).textTheme;
    final colors = AppColors.of(context);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _currentSubtopic?.id == sub.id) _observeTheoryEnd();
    });
    final padding = AppSpace.pagePadding(MediaQuery.sizeOf(context).width);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(padding, 8, padding, 4),
          child: OutlinedButton(
            key: const ValueKey('grammar-theory-selector'),
            onPressed: _submitting ? null : _showTheorySections,
            child: Row(children: [
              Expanded(
                child: Text(
                  'Mục ${_activeSubtopicIndex + 1}/${_effectiveSubtopics.length}'
                  '${available.isEmpty ? ' · Chưa có lý thuyết' : ' · Đã xem $viewed/${available.length}'}',
                  style: text.labelMedium,
                ),
              ),
              const Icon(Icons.expand_more_rounded),
            ]),
          ),
        ),
        if (available.isNotEmpty)
          Padding(
            padding: EdgeInsets.symmetric(horizontal: padding),
            child: LinearProgressIndicator(
              value: viewed / available.length,
              minHeight: 5,
              color: colors.primary,
              backgroundColor: Theme.of(context).brightness == Brightness.dark
                  ? colors.surfaceContainerHighest : colors.outlineVariant,
              semanticsLabel: 'Tiến độ xem lý thuyết',
            ),
          ),
        Expanded(
          child: SingleChildScrollView(
            key: ValueKey('grammar-theory-scroll-${sub.id}'),
            controller: _theoryScroll,
            padding: EdgeInsets.symmetric(horizontal: padding, vertical: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(lesson.titleEn, style: text.bodySmall),
                const SizedBox(height: AppSpace.s8),
                Text(_topicTitle(sub), style: text.headlineSmall),
                const SizedBox(height: AppSpace.s8),
                Wrap(
                  spacing: AppSpace.s8,
                  children: [
                    Chip(label: Text(lesson.bandText)),
                    if (_isLessonCompleted) const Chip(label: Text('Đã hoàn thành')),
                  ],
                ),
                const SizedBox(height: AppSpace.s12),
                if (!_hasTheory(sub))
                  const Text('Mục này chưa có nội dung lý thuyết.'),
                _buildTheoryContent(sub),
                if (_hasTheory(sub))
                  const Text('Hết nội dung mục',
                      key: ValueKey('grammar-theory-end'),
                      textAlign: TextAlign.center),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTheoryContent(GrammarSubTopic subtopic) {
    final isReview = subtopic.isMixedReview;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Overview Explanations
        if (subtopic.theoryContent.isNotEmpty) ...[
          ...subtopic.theoryContent.map(
            (content) => _buildTheoryExplanationCard(content),
          ),
          const SizedBox(height: 14),
        ],

        // Theory Tables
        if (subtopic.theoryTables.isNotEmpty) ...[
          ...subtopic.theoryTables.map((table) => _buildTheoryTableCard(table)),
          const SizedBox(height: 14),
        ],

        // Theory Rows (Formulas / Usages)
        if (subtopic.theoryRows.isNotEmpty) ...[
          _buildTheoryRowsSection(subtopic.theoryRows),
          _buildExamples(subtopic),
          const SizedBox(height: 14),
        ],

        // Exam Tips & Callouts
        if (subtopic.examTips.isNotEmpty) ...[
          _buildExamTipsCard(subtopic.examTips),
          const SizedBox(height: AppSpace.s16),
        ],

        // Mixed Review Note Card
        if (isReview) ...[
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppTheme.tintAmberBg,
              borderRadius: BorderRadius.circular(AppRadius.card),
              border: Border.all(color: const Color(0xFFBFDBFE)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.workspace_premium_rounded,
                  color: AppColors.of(context).primary,
                  size: AppDimensions.iconMedium,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Bài tập tổng hợp trộn tất cả các mục nhỏ trong bài học để rèn luyện phản xạ ngữ pháp IELTS. Hãy làm bài tập ngay!',
                    style: Theme.of(context).textTheme.titleSmall!.copyWith(
                      color: AppTheme.tintAmberText,
                      fontWeight: FontWeight.w500,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpace.s16),
        ],

        const SizedBox(height: AppSpace.s16),
      ],
    );
  }

  Widget _buildTheoryExplanationCard(String content) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.of(context).surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: AppColors.of(context).primary, width: 1.5),
      ),
      child: Text(
        content,
        style: Theme.of(context).textTheme.bodyMedium!
            .copyWith(color: AppColors.of(context).onSurface, height: 1.5),
      ),
    );
  }

  Widget _buildTheoryTableCard(GrammarTheoryTable table) {
    final text = Theme.of(context).textTheme;
    final colors = AppColors.of(context);
    // Each source row is an inline, stacked table record. No horizontally
    // hidden columns: reaching the vertical end includes every source cell,
    // even at 320dp or enlarged text.
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: LearnHub.surface(context, depth: 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(table.heading.isNotEmpty
              ? table.heading : 'Bảng tổng hợp ngữ pháp',
              style: text.titleMedium),
          if (table.rows.isEmpty)
            for (final header in table.headers)
              Text(header, style: text.labelMedium),
          for (final (rowIndex, row) in table.rows.indexed) ...[
            const SizedBox(height: AppSpace.s8),
            Container(
              padding: const EdgeInsets.all(AppSpace.s12),
              decoration: BoxDecoration(
                color: rowIndex.isEven
                    ? colors.surface : AppColors.backgroundOf(context),
                border: Border.all(color: colors.outlineVariant),
                borderRadius: BorderRadius.circular(AppRadius.small),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var i = 0; i < max(row.length, table.headers.length); i++) ...[
                    if (i > 0) const SizedBox(height: AppSpace.s8),
                    if (i < table.headers.length && table.headers[i].isNotEmpty)
                      Text(table.headers[i],
                          style: text.labelMedium?.copyWith(
                            color: colors.primary, fontWeight: FontWeight.bold)),
                    if (i < row.length)
                      Text(row[i], style: text.bodyMedium),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTheoryRowsSection(List<GrammarTheoryRow> rows) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.of(context).surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: AppColors.of(context).primary, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: rows.map((r) {
          return Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.backgroundOf(context),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: AppColors.of(context).primary,
                width: 1.5,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  r.title,
                  style: Theme.of(context).textTheme.titleSmall!.copyWith(
                    fontWeight: FontWeight.bold,
                    color: AppColors.of(context).onSurface,
                  ),
                ),
                if (r.usage.isNotEmpty) ...[
                  const SizedBox(height: AppSpace.s4),
                  Text(
                    r.usage,
                    style: Theme.of(context).textTheme.bodySmall!.copyWith(
                      color: AppColors.of(context).onSurfaceVariant,
                    ),
                  ),
                ],
                if (r.formula.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.of(context).primaryContainer,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      'Công thức: ${r.formula}',
                      style: Theme.of(context).textTheme.labelMedium!.copyWith(
                        fontWeight: FontWeight.bold,
                        color: AppColors.of(context).primary,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildExamples(GrammarSubTopic subtopic) {
    final rows = subtopic.theoryRows
        .where((row) => row.example.trim().isNotEmpty)
        .toList();
    if (rows.isEmpty) return const SizedBox.shrink();
    final text = Theme.of(context).textTheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpace.s12),
      decoration: LearnHub.surface(context, depth: 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Ví dụ', style: text.titleSmall),
          for (final row in rows) ...[
            const SizedBox(height: AppSpace.s8),
            if (row.title.isNotEmpty) Text(row.title, style: text.labelMedium),
            Text(row.example, style: text.bodyMedium),
          ],
        ],
      ),
    );
  }

  Widget _buildExamTipsCard(List<String> tips) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.tintAmberBg,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: AppTheme.tintAmberBg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.lightbulb_outline_rounded,
                color: AppTheme.tintAmberText,
                size: AppDimensions.iconSmall,
              ),
              const SizedBox(width: AppSpace.s8),
              Expanded(
                child: Text(
                  'Mẹo thực chiến & Lưu ý quan trọng:',
                  style: Theme.of(context).textTheme.titleSmall!.copyWith(
                    fontWeight: FontWeight.bold,
                    color: AppTheme.tintAmberText,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.s8),
          ...tips.map(
            (tip) => Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '• ',
                    style: Theme.of(context).textTheme.titleSmall!.copyWith(
                      color: AppTheme.tintAmberText,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Expanded(
                    child: Text(
                      tip,
                      style: Theme.of(context).textTheme.bodySmall!
                          .copyWith(color: AppTheme.tintAmberText, height: 1.4),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ================= TAB 2: EXERCISES =================
  Widget _buildExerciseTab(GrammarSubTopic? subtopic) {
    if (subtopic == null || subtopic.questions.isEmpty) {
      return SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            const Icon(Icons.menu_book_rounded, size: 48),
            const SizedBox(height: AppSpace.s12),
            const Text(
              'Mục này tập trung vào phần lý thuyết',
              textAlign: TextAlign.center,
            ),
            TextButton(
              onPressed: () => _tabController.animateTo(0),
              child: const Text('Ôn lại lý thuyết'),
            ),
          ],
        ),
      );
    }

    final questions = subtopic.questions;
    final q = _reviewQuestion(questions[_currentQuestionIndex]);
    final displayOptions = GrammarAnswerOption.displayAnswers(q.options);
    final answers = _currentAnswers;
    final selectedOpt = answers[_currentQuestionIndex];
    final isAnswered =
        q.hasAnswerKey && selectedOpt != null && _reviewed(subtopic.id);

    final hasReviewedAnswers = _reviewed(subtopic.id) && answers.isNotEmpty;
    int correctCount = 0;
    answers.forEach((qIdx, optIdx) {
      if (_reviewed(subtopic.id) &&
          qIdx < questions.length &&
          optIdx == _reviewQuestion(questions[qIdx]).correctIndex) {
        correctCount++;
      }
    });

    return SingleChildScrollView(
      key: ValueKey((
        subtopic.id,
        _currentQuestionIndex,
        _reviewed(subtopic.id),
      )),
      padding: EdgeInsets.symmetric(
        horizontal: AppSpace.pagePadding(MediaQuery.sizeOf(context).width),
        vertical: AppSpace.s16,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_effectiveSubtopics.length > 1)
            OutlinedButton.icon(
              onPressed: _submitting
                  ? null
                  : () => setState(() => _showExerciseTopics = true),
              icon: const Icon(Icons.list_rounded),
              label: Text(
                'Các phần bài tập · ${_activeSubtopicIndex + 1}/${_effectiveSubtopics.length}',
              ),
            ),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpace.s12,
            runSpacing: AppSpace.s8,
            children: [
              Text(
                'CÂU ${_currentQuestionIndex + 1} / ${questions.length}',
                style: Theme.of(context).textTheme.labelMedium!.copyWith(
                  fontWeight: FontWeight.bold,
                  color: AppColors.of(context).primary,
                  letterSpacing: 0.5,
                ),
              ),
              Container(
                key: const ValueKey('grammar-attempt-status'),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: hasReviewedAnswers
                      ? AppTheme.successContainer : LearnHub.sky,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  hasReviewedAnswers
                      ? 'Đúng: $correctCount/${answers.length}'
                      : 'Đã chọn: ${answers.length}/${questions.length}',
                  style: Theme.of(context).textTheme.labelMedium!.copyWith(
                    fontWeight: FontWeight.bold,
                    color: hasReviewedAnswers
                        ? AppTheme.success : LearnHub.ink,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.s8),

          // Linear Progress Indicator
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: answers.length / questions.length,
              semanticsLabel: 'Tiến độ trả lời',
              minHeight: 5,
              backgroundColor: Theme.of(context).brightness == Brightness.dark
                  ? AppColors.of(context).surfaceContainerHighest
                  : AppColors.of(context).outlineVariant,
              valueColor: AlwaysStoppedAnimation<Color>(
                AppColors.of(context).primary,
              ),
            ),
          ),
          const SizedBox(height: AppSpace.s12),

          // Horizontal Question Jumper (Auto-scrolling)
          if (CloudLearningCatalog.enabled && !_reviewed(subtopic.id)) ...[
            Text(
              _exactUnavailable(subtopic.id)
                  ? (_exactPending(subtopic.id)
                      ? 'Đang kiểm tra khả năng chấm điểm…'
                      : _submitted.contains(subtopic.id)
                          ? 'Đã nộp bài · Chưa tải được phần giải thích.'
                          : _exactState[subtopic.id] == _ExactAvailability.denied
                              ? 'Bản tham khảo · Chưa mở chấm điểm phần này cho phiên học.'
                              : 'Chưa xác minh được khả năng chấm điểm. Vui lòng thử lại.')
                  : 'Nộp đủ câu trong mục để xem đáp án và giải thích.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: AppSpace.s8),
            if (_exactUnavailable(subtopic.id))
              Wrap(
                spacing: AppSpace.s8,
                children: [
                  TextButton(
                    onPressed: _exactChecking.contains(subtopic.id)
                        ? null
                        : () => _checkExactSection(subtopic, retry: true),
                    child: Text(_exactChecking.contains(subtopic.id)
                        ? 'Đang kiểm tra…'
                        : _submitted.contains(subtopic.id)
                            ? 'Thử lại kết nối'
                            : _exactState[subtopic.id] == _ExactAvailability.denied
                                ? 'Thử lại mở chấm điểm'
                                : 'Thử lại kiểm tra chấm điểm'),
                  ),
                  TextButton(
                    onPressed: () => _tabController.animateTo(0),
                    child: const Text('Ôn lý thuyết'),
                  ),
                ],
              ),
            if (_submissionError != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpace.s8),
                child: Text(
                  _submissionError!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            const SizedBox(height: AppSpace.s12),
          ],
          _buildQuestionJumper(subtopic, answers),
          const SizedBox(height: 14),

          // Question Card
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.of(context).surface,
              borderRadius: BorderRadius.circular(AppRadius.card),
              border: Border.all(
                color: AppColors.of(context).primary,
                width: 1.5,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.help_outline_rounded,
                      size: AppDimensions.iconExtraSmall,
                      color: AppColors.of(context).onSurfaceVariant,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Chọn đáp án đúng nhất để hoàn thành câu:',
                        style: Theme.of(context).textTheme.labelMedium!
                            .copyWith(
                              fontWeight: FontWeight.w600,
                              color: AppColors.of(context).onSurfaceVariant,
                            ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpace.s12),
                Text(
                  q.questionText,
                  style: Theme.of(context).textTheme.titleMedium!.copyWith(
                    fontWeight: FontWeight.bold,
                    color: AppColors.of(context).onSurface,
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          if (!CloudLearningCatalog.enabled && !q.hasAnswerKey)
            const Text('Cần kết nối với kho bài học để kiểm tra câu này.'),
          // The lesson retains all scoring/answer state; options only render it.
          ...List.generate(
            q.options.length,
            (idx) => GrammarAnswerOption(
              label: String.fromCharCode(65 + idx),
              answer: q.options[idx],
              displayAnswer: displayOptions[idx],
              answered: isAnswered,
              selected: selectedOpt == idx,
              correct: isAnswered && q.correctIndex == idx,
              onTap:
                  _submitting ||
                      _exactUnavailable(subtopic.id) ||
                      _attemptIds.containsKey(subtopic.id) ||
                      (!CloudLearningCatalog.enabled && !q.hasAnswerKey)
                  ? null
                  : () => _onOptionSelected(_currentQuestionIndex, idx),
            ),
          ),

          // Vietnamese Explanation Box
          if (isAnswered) ...[
            const SizedBox(height: 10),
            if (q.explanation.trim().isNotEmpty) _FeedbackFrame(q),
          ],
          const SizedBox(height: AppSpace.s40),
        ],
      ),
    );
  }

  // Mini Question Jumper Bar (Horizontal row of numbers)
  // Match the answer cards: sky is a choice, green/red are evaluated results.
  // The current question gets a stronger outline, never a different result.
  Widget _questionNavigationTile({
    required BuildContext context,
    required int index,
    required GrammarQuestion question,
    required String sectionId,
    required Map<int, int> answers,
    required double radius,
    required VoidCallback onTap,
    double? extent,
  }) {
    final colors = AppColors.of(context);
    final isCurrent = index == _currentQuestionIndex;
    final choice = answers[index];
    final reviewedQuestion = _reviewQuestion(question);
    final isReviewed = choice != null &&
        _reviewed(sectionId) &&
        reviewedQuestion.hasAnswerKey;
    Color fill;
    Color ink;
    Color border;
    String status;
    if (isReviewed) {
      final correct = choice == reviewedQuestion.correctIndex;
      fill = correct ? AppTheme.successContainer : const Color(0xFFFDE7E5);
      ink = correct ? AppTheme.success : const Color(0xFFAB2929);
      border = fill;
      status = correct ? 'Đúng' : 'Sai';
    } else if (choice != null) {
      fill = AppColors.sky;
      ink = AppColors.ink;
      border = fill;
      status = 'Đã chọn';
    } else {
      fill = isCurrent ? colors.primary : AppColors.backgroundOf(context);
      ink = isCurrent ? colors.onPrimary : colors.onSurfaceVariant;
      border = isCurrent ? colors.primary : colors.outlineVariant;
      status = 'Chưa làm';
    }
    if (isCurrent && choice != null) border = AppColors.ink;

    return Semantics(
      button: true,
      selected: isCurrent,
      label: 'Câu ${index + 1}: $status${isCurrent ? ', đang xem' : ''}',
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(radius),
        child: Container(
          width: extent,
          height: extent,
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(
              color: border,
              width: isCurrent ? 2.5 : 1,
            ),
          ),
          child: Center(
            child: Text(
              '${index + 1}',
              style: Theme.of(context).textTheme.bodySmall!.copyWith(
                fontWeight: isCurrent ? FontWeight.bold : FontWeight.w600,
                color: ink,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildQuestionJumper(
    GrammarSubTopic subtopic,
    Map<int, int> answers,
  ) {
    final extent = 48 * MediaQuery.textScalerOf(context).scale(12) / 12;
    return SizedBox(
      height: extent,
      child: ListView.separated(
        controller: _jumperScrollController,
        scrollDirection: Axis.horizontal,
        itemCount: subtopic.questions.length,
        separatorBuilder: (context, index) => const SizedBox(width: 6),
        itemBuilder: (context, index) => _questionNavigationTile(
          context: context,
          index: index,
          question: subtopic.questions[index],
          sectionId: subtopic.id,
          answers: answers,
          extent: extent,
          radius: 4,
          onTap: () {
            setState(() => _currentQuestionIndex = index);
            _saveDraft();
            _scrollToActiveQuestion(index);
          },
        ),
      ),
    );
  }

  // Question Overview Modal Bottom Sheet
  void _showQuestionGridSheet(
    List<GrammarQuestion> questions,
    Map<int, int> answers,
  ) {
    final sectionId = _currentSubtopic?.id;
    if (sectionId == null || !_draftStorage.lease.isCurrent) return;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => ListenableBuilder(
        listenable: _draftStorage.lease.scope,
        builder: (context, _) {
        if (!_draftStorage.lease.isCurrent) {
          return SafeArea(
            child: Material(
              child: Row(children: [
                const Expanded(child: Text('Phiên đăng nhập đã thay đổi.')),
                IconButton(
                  tooltip: 'Đóng',
                  onPressed: () => Navigator.pop(ctx),
                  icon: const Icon(Icons.close_rounded),
                ),
              ]),
            ),
          );
        }
        return Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.72,
          ),
          decoration: BoxDecoration(
            color: AppColors.of(context).surface,
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(16),
              topRight: Radius.circular(16),
            ),
          ),
          padding: EdgeInsets.symmetric(
            horizontal: AppSpace.pagePadding(MediaQuery.sizeOf(context).width),
            vertical: AppSpace.s16,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: AppColors.of(context).outlineVariant,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Wrap(
                runSpacing: AppSpace.s8,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  Text(
                    'Danh sách câu hỏi (${questions.length} câu)',
                    style: Theme.of(context).textTheme.titleMedium!.copyWith(
                      fontWeight: FontWeight.bold,
                      color: AppColors.of(context).onSurface,
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(ctx),
                    icon: Icon(
                      Icons.close_rounded,
                      size: AppDimensions.iconSmall,
                      color: AppColors.of(context).onSurfaceVariant,
                    ),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              // Legend
              Wrap(
                spacing: 12,
                runSpacing: 6,
                children: [
                  if (_reviewed(sectionId)) ...[
                    _buildLegendItem(
                      AppTheme.successContainer,
                      'Đúng',
                    ),
                    _buildLegendItem(
                      const Color(0xFFFDE7E5),
                      'Sai',
                    ),
                  ] else
                    _buildLegendItem(
                      AppColors.sky,
                      'Đã chọn',
                    ),
                  _buildLegendItem(
                    AppColors.of(context).primary,
                    'Đang xem',
                    current: true,
                  ),
                  _buildLegendItem(
                    AppColors.backgroundOf(context),
                    'Chưa làm',
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.s12),
              Divider(height: 1, color: AppColors.of(context).outlineVariant),
              const SizedBox(height: AppSpace.s12),
              // Grid
              Expanded(
                child: GridView.builder(
                  itemCount: questions.length,
                  gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: AppDimensions.touchTarget * 2,
                    mainAxisExtent:
                        AppDimensions.touchTarget +
                        MediaQuery.textScalerOf(context).scale(12),
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                  ),
                  itemBuilder: (context, idx) => _questionNavigationTile(
                    context: context,
                    index: idx,
                    question: questions[idx],
                    sectionId: sectionId,
                    answers: answers,
                    radius: 6,
                    onTap: () {
                      Navigator.pop(ctx);
                      if (!mounted || !_draftStorage.lease.isCurrent ||
                          _currentSubtopic?.id != sectionId) {
                        return;
                      }
                      setState(() => _currentQuestionIndex = idx);
                      _saveDraft();
                      _scrollToActiveQuestion(idx);
                    },
                  ),
                ),
              ),
            ],
          ),
        );
      },
      ),
    );
  }

  Widget _buildLegendItem(Color bg, String label, {bool current = false}) {
    return Wrap(
      runSpacing: AppSpace.s8,
      children: [
        Container(
          width: 14,
          height: 14,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(3),
            border: Border.all(
              color: current
                  ? AppColors.of(context).onSurface
                  : AppColors.of(context).outlineVariant,
              width: current ? 2.5 : 0.5,
            ),
          ),
        ),
        const SizedBox(width: AppSpace.s4),
        Text(
          label,
          style: Theme.of(context).textTheme.labelMedium!
              .copyWith(
                color: AppColors.of(context).onSurface,
                fontWeight: FontWeight.w600,
              ),
        ),
      ],
    );
  }

  Future<void> _showResults(GrammarSubTopic sub) async {
    if (!_draftStorage.lease.isCurrent ||
        _currentSubtopic?.id != sub.id || !_reviewed(sub.id)) {
      return;
    }
    final answers = Map<int, int>.of(_currentAnswers);
    if (answers.isEmpty || answers.length != sub.questions.length) return;
    final wrong = <(int, GrammarQuestion)>[];
    for (final (i, question) in sub.questions.indexed) {
      final reviewed = _reviewQuestion(question);
      if (!reviewed.hasAnswerKey || !answers.containsKey(i)) return;
      if (answers[i] != reviewed.correctIndex) wrong.add((i, reviewed));
    }
    unawaited(_rememberScore(sub.id));
    final action = await Navigator.of(context, rootNavigator: true)
        .push<_GrammarResultAction>(
          MaterialPageRoute(
            builder: (_) => _GrammarResults(
              lease: _draftStorage.lease,
              title: sub.title,
              total: sub.questions.length,
              wrong: List.unmodifiable(wrong),
            ),
          ),
        );
    if (!mounted || !_draftStorage.lease.isCurrent ||
        _currentSubtopic?.id != sub.id || action == null) {
      return;
    }
    if (action == _GrammarResultAction.review) {
      _showQuestionGridSheet(sub.questions, _currentAnswers);
    } else if (_effectiveSubtopics.length > 1) {
      setState(() => _showExerciseTopics = true);
    }
  }

  Widget _buildBottomBar(GrammarSubTopic? sub) {
    if (sub != null && _tabController.index == 0) {
      final index = _activeSubtopicIndex;
      final hasNext = index + 1 < _effectiveSubtopics.length;
      void moveTo(int target) {
        if (_activeSubtopicIndex == index && _tabController.index == 0) {
          _onSelectSubtopic(target);
        }
      }
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Row(children: [
            Expanded(
              child: OutlinedButton(
                onPressed: index > 0 && !_submitting
                    ? () => moveTo(index - 1) : null,
                child: const Text('Mục trước', textAlign: TextAlign.center),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton(
                onPressed: _submitting ? null : hasNext
                    ? () => moveTo(index + 1)
                    : () {
                        if (_tabController.index == 0 &&
                            _activeSubtopicIndex == index) {
                          _tabController.animateTo(1);
                        }
                      },
                child: Text(hasNext ? 'Mục tiếp' : 'Sang bài tập',
                    textAlign: TextAlign.center),
              ),
            ),
          ]),
        ),
      );
    }
    if (sub == null || _showExerciseTopics) {
      return const SizedBox.shrink();
    }
    final questions = sub.questions;
    final answers = _currentAnswers;
    int missing = 0;
    while (missing < questions.length && answers.containsKey(missing)) {
      missing++;
    }
    final finished = missing == questions.length;
    final reviewed = _reviewed(sub.id);
    final current = _currentQuestionIndex;
    final last = current + 1 == questions.length;
    void go(int index) {
      // Ignore a second tap on the previous frame's button.
      if (_currentQuestionIndex != current || _currentSubtopic?.id != sub.id) {
        return;
      }
      setState(() => _currentQuestionIndex = index);
      _saveDraft();
      _scrollToActiveQuestion(index);
    }

    String label;
    VoidCallback? action;
    if (questions.isEmpty) {
      if (_activeSubtopicIndex + 1 < _effectiveSubtopics.length) {
        label = 'Mục tiếp theo';
        action = () {
          _onSelectSubtopic(_activeSubtopicIndex + 1);
          _tabController.animateTo(0);
        };
      } else {
        label = 'Về danh sách bài';
        action = () => context.pop();
      }
    } else if (!reviewed && finished) {
      label = _submitting
          ? 'Đang kiểm tra…'
          : _attemptIds.containsKey(sub.id)
          ? 'Thử lại'
          : 'Nộp bài để kiểm tra';
      action = _exactUnavailable(sub.id) ? null : _submitSubtopic;
    } else if (!last) {
      label = 'Câu tiếp theo';
      action = () => go(current + 1);
    } else if (!finished) {
      label = 'Câu chưa làm (${missing + 1})';
      if (missing != current) action = () => go(missing);
    } else {
      label = 'Xem kết quả';
      action = () => _showResults(sub);
    }

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: SizedBox(
          width: double.infinity,
          child: _submitting || action == null
              ? FilledButton(
                  onPressed: null,
                  child: Text(label, textAlign: TextAlign.center),
                )
              : HubAction(label, onPressed: action),
        ),
      ),
    );
  }
}

class _FeedbackFrame extends StatelessWidget {
  const _FeedbackFrame(this.question);
  final GrammarQuestion question;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: LearnHub.surface(context, depth: 0),
    child: Text(
      question.explanation,
      style: Theme.of(context).textTheme.bodyMedium,
    ),
  );
}

enum _GrammarResultAction { lesson, review }

Widget _staleGrammarResult() => Scaffold(
  appBar: AppBar(title: const Text('Bài tập ngữ pháp'), leading: const AppBackButton()),
  body: const Center(child: Text('Phiên đăng nhập đã thay đổi.')),
);

class _GrammarResults extends StatelessWidget {
  const _GrammarResults({
    required this.lease,
    required this.title,
    required this.total,
    required this.wrong,
  });
  final UserLease lease;
  final String title;
  final int total;
  final List<(int, GrammarQuestion)> wrong;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: lease.scope,
    builder: (context, _) => lease.isCurrent
        ? _buildCurrent(context) : _staleGrammarResult(),
  );

  Widget _buildCurrent(BuildContext context) {
    final correct = total - wrong.length;
    final accuracy = correct / total;
    final percentage = accuracy * 100;
    final percent = percentage.toStringAsFixed(
      percentage == percentage.roundToDouble() ? 0 : 1,
    ).replaceAll('.', ',');
    final text = Theme.of(context).textTheme;
    final pagePadding = AppSpace.pagePadding(MediaQuery.sizeOf(context).width);
    Widget stat(String label, int count, Color fill, Color ink) => Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 3),
        decoration: LearnHub.surface(context, color: fill, depth: 0),
        child: Column(
          children: [
            Text('$count', style: text.titleLarge?.copyWith(color: ink)),
            Text(
              label,
              textAlign: TextAlign.center,
              style: text.labelSmall?.copyWith(color: ink),
            ),
          ],
        ),
      ),
    );
    return Scaffold(
      key: const ValueKey('grammar-summary-screen'),
      backgroundColor: AppColors.backgroundOf(context),
      appBar: AppBar(
        title: const Text('Tổng kết bài tập'),
        leading: const AppBackButton(),
      ),
      body: ResponsiveContent(
        child: ListView(
          padding: EdgeInsets.fromLTRB(pagePadding, 16, pagePadding, 24),
          children: [
            Text(title, style: text.headlineSmall),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: LearnHub.surface(context, color: LearnHub.sky),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Kết quả lượt làm',
                    style: text.titleSmall?.copyWith(color: LearnHub.ink),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Đúng $correct/$total câu',
                    style: text.headlineMedium?.copyWith(
                      color: LearnHub.ink,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text('$percent% đúng',
                    style: text.titleMedium?.copyWith(color: LearnHub.ink)),
                  const SizedBox(height: 8),
                  LinearProgressIndicator(
                    key: const ValueKey('grammar-result-accuracy'),
                    value: accuracy,
                    minHeight: 6,
                    color: AppTheme.success,
                    semanticsLabel: 'Tỷ lệ trả lời đúng',
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Đã trả lời $total/$total câu',
                    style: text.bodyMedium?.copyWith(color: LearnHub.ink),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                stat(
                  'Đúng',
                  correct,
                  AppTheme.successContainer,
                  AppTheme.success,
                ),
                const SizedBox(width: 8),
                stat(
                  'Sai',
                  wrong.length,
                  const Color(0xFFFDE7E5),
                  const Color(0xFFAB2929),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Text(
              wrong.isEmpty ? 'Bạn đã làm đúng tất cả' : 'Câu cần ôn lại',
              style: text.titleMedium,
            ),
            for (final (index, question) in wrong)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Text('${index + 1}'.padLeft(2, '0')),
                title: Text(
                  question.questionText,
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => _WrongAnswerReview([question], lease: lease),
                  ),
                ),
              ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(pagePadding, 8, pagePadding, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (wrong.isNotEmpty)
                FilledButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => _WrongAnswerReview([
                        for (final entry in wrong) entry.$2,
                      ], lease: lease),
                    ),
                  ),
                  child: const Text('Ôn câu sai'),
                ),
              OutlinedButton(
                onPressed: () =>
                    Navigator.pop(context, _GrammarResultAction.review),
                child: const Text('Xem lại tất cả câu'),
              ),
              TextButton(
                onPressed: () =>
                    Navigator.pop(context, _GrammarResultAction.lesson),
                child: const Text('Về tab Bài tập'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// Released questions only. Choices live on this route and never enter scoring.
class _WrongAnswerReview extends StatefulWidget {
  const _WrongAnswerReview(this.questions, {required this.lease});
  final List<GrammarQuestion> questions;
  final UserLease lease;
  @override
  State<_WrongAnswerReview> createState() => _WrongAnswerReviewState();
}

class _WrongAnswerReviewState extends State<_WrongAnswerReview> {
  int index = 0;
  int? choice;
  bool checked = false;

  void advance() {
    if (!widget.lease.isCurrent || !checked ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    if (index == widget.questions.length - 1) {
      Navigator.of(context).pop();
    } else {
      setState(() {
        index++;
        choice = null;
        checked = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.lease.scope,
    builder: (context, _) => widget.lease.isCurrent
        ? _buildCurrent(context) : _staleGrammarResult(),
  );

  Widget _buildCurrent(BuildContext context) {
    final q = widget.questions[index];
    final last = index == widget.questions.length - 1;
    return Scaffold(
      key: const ValueKey('grammar-wrong-review-screen'),
      backgroundColor: AppColors.backgroundOf(context),
      appBar: AppBar(
        title: const Text('Ôn câu sai'),
        leading: const AppBackButton(),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          key: ValueKey(index),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'CÂU ${index + 1} / ${widget.questions.length}',
                style: Theme.of(context).textTheme.labelLarge,
              ),
              const SizedBox(height: 8),
              const Text('Luyện lại không thay đổi kết quả đã ghi nhận.'),
              const SizedBox(height: 16),
              Text(
                q.questionText,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 12),
              for (final (j, option) in q.options.indexed)
                GrammarAnswerOption(
                  label: String.fromCharCode(65 + j),
                  answer: option,
                  answered: checked,
                  reviewPractice: true,
                  selected: choice == j,
                  correct: checked && q.correctIndex == j,
                  onTap: () {
                    if (widget.lease.isCurrent) setState(() => choice = j);
                  },
                ),
              if (checked && q.explanation.trim().isNotEmpty) _FeedbackFrame(q),
            ],
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: FilledButton(
            onPressed: choice == null
                ? null
                : checked
                ? advance
                : () {
                    if (widget.lease.isCurrent) setState(() => checked = true);
                  },
            child: Text(
              !checked
                  ? 'Kiểm tra'
                  : last
                  ? 'Về kết quả'
                  : 'Câu tiếp theo',
            ),
          ),
        ),
      ),
    );
  }
}
