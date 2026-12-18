import 'dart:math';
import 'package:flutter/foundation.dart';

import 'package:shared_preferences/shared_preferences.dart';
import '../features/onboarding/domain/onboarding_questions.dart';
import '../features/onboarding/domain/survey_step.dart';
export '../features/onboarding/domain/survey_step.dart';
import '../features/onboarding/domain/practice_priority.dart';
export '../features/onboarding/domain/practice_priority.dart';

enum DraftStatus { inProgress, completed, pendingAuthentication, pendingSync }

typedef SurveyAnswer = ({String title, String icon});

class OnboardingDraft {
  const OnboardingDraft({
    required this.id,
    required this.answers,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
    this.dismissedBy = const {},
    this.legacyAnswers = const {},
    this.skippedSteps = const {},
    this.handledSteps,
  });

  static const schemaVersion = 5;
  final String id;
  final Map<SurveyStep, SurveyAnswer> answers;
  final DraftStatus status;
  final DateTime createdAt;
  final DateTime updatedAt;
  final Set<String> dismissedBy;
  final Map<String, dynamic> legacyAnswers;
  final Set<SurveyStep> skippedSteps;
  final Set<SurveyStep>? handledSteps;

  bool validAnswer(SurveyStep step) =>
      OnboardingQuestion.validAnswer(step, answers[step]?.title,
          goal: answers[SurveyStep.goal]?.title);

  PracticePriority? get practicePriority =>
      PracticePriority.fromCode(answers[SurveyStep.priority]?.title);
  String? displayAnswer(SurveyStep step) => step == SurveyStep.priority
      ? practicePriority?.label
      : answers[step]?.title;

  bool resolved(SurveyStep step) =>
      (validAnswer(step) && (handledSteps?.contains(step) ?? true)) ||
      skippedSteps.contains(step);
  bool get complete => SurveyStep.values.every(resolved);
  bool get hasAnswers => SurveyStep.values.any(validAnswer);

  int? get studyMinutes {
    final match = RegExp(r'^(5|10|15|30) phút/ngày$')
        .firstMatch(answers[SurveyStep.time]?.title ?? '');
    return match == null ? null : int.parse(match.group(1)!);
  }

  bool get unavailableStudyTime =>
      answers[SurveyStep.time]?.title == '60 phút/ngày';

  String get resumePath {
    for (final step in SurveyStep.values) {
      if (!resolved(step)) {
        return step.path;
      }
    }
    return SurveyStep.resultPath;
  }

  Map<String, dynamic> get responses => {
        for (final step in SurveyStep.values)
          if (answers[step] case final answer?)
            (step == SurveyStep.priority ? 'practice_priority' : step.name):
                answer.title,
      };
  Map<String, dynamic> get validResponses => {
        for (final entry in responses.entries)
          if (SurveyStep.values.any((step) =>
              (step == SurveyStep.priority ? 'practice_priority' : step.name) ==
                  entry.key &&
              resolved(step) &&
              validAnswer(step)))
            entry.key: entry.value,
      };

  Map<String, dynamic> toJson() => {
        'schemaVersion': schemaVersion,
        'draftId': id,
        'status': status.name,
        'currentStep': resumePath,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
        'dismissedBy': dismissedBy.toList(),
        'skippedSteps': [
          for (final step in SurveyStep.values)
            if (skippedSteps.contains(step)) step.name
        ],
        if (handledSteps != null)
          'handledSteps': [
            for (final step in SurveyStep.values)
              if (handledSteps!.contains(step)) step.name
          ],
        if (legacyAnswers.isNotEmpty) 'legacyAnswers': legacyAnswers,
        'answers': {
          for (final entry in answers.entries)
            entry.key.name: {
              'title': entry.value.title,
              'icon': entry.value.icon,
            },
        },
      };

  static OnboardingDraft? parse(Object? value) {
    if (value is! Map ||
        !const [1, 2, 3, 4, schemaVersion].contains(value['schemaVersion'])) {
      return null;
    }
    final id = value['draftId'];
    final rawAnswers = value['answers'];
    final createdAt = DateTime.tryParse(value['createdAt']?.toString() ?? '');
    final updatedAt = DateTime.tryParse(value['updatedAt']?.toString() ?? '');
    if (id is! String ||
        id.isEmpty ||
        id.length > 64 ||
        rawAnswers is! Map ||
        createdAt == null ||
        updatedAt == null) {
      return null;
    }
    final answers = <SurveyStep, SurveyAnswer>{};
    for (final step in SurveyStep.values) {
      final raw = rawAnswers[step.name];
      if (raw is Map &&
          raw['title'] is String &&
          (raw['title'] as String).trim().isNotEmpty &&
          (raw['title'] as String).length <= 160 &&
          raw['icon'] is String) {
        answers[step] = (title: raw['title'], icon: raw['icon']);
      }
    }
    final status = DraftStatus.values.firstWhere(
      (status) => status.name == value['status'],
      orElse: () => DraftStatus.inProgress,
    );
    final draft = OnboardingDraft(
      id: id,
      answers: Map.unmodifiable(answers),
      status: status,
      createdAt: createdAt,
      updatedAt: updatedAt,
      dismissedBy: value['dismissedBy'] is List
          ? Set<String>.unmodifiable(
              (value['dismissedBy'] as List).whereType<String>())
          : const {},
      legacyAnswers: {
        if (value['legacyAnswers'] is Map)
          ...Map<String, dynamic>.from(value['legacyAnswers'] as Map),
        if (value['schemaVersion'] != schemaVersion)
          ...Map<String, dynamic>.from(rawAnswers),
      },
      skippedSteps: {
        if (value['skippedSteps'] is List)
          for (final step in SurveyStep.values)
            if ((value['skippedSteps'] as List).contains(step.name) &&
                !answers.containsKey(step))
              step,
      },
      handledSteps: value['handledSteps'] is List
          ? {
              for (final step in SurveyStep.values)
                if ((value['handledSteps'] as List).contains(step.name)) step,
            }
          : null,
    );
    return draft.complete ? draft : draft.withStatus(DraftStatus.inProgress);
  }

  OnboardingDraft withStatus(DraftStatus value) => OnboardingDraft(
        id: id,
        answers: answers,
        status: value,
        createdAt: createdAt,
        updatedAt: DateTime.now().toUtc(),
        dismissedBy: dismissedBy,
        legacyAnswers: legacyAnswers,
        skippedSteps: skippedSteps,
        handledSteps: handledSteps,
      );
}

class SurveyService extends ChangeNotifier {
  factory SurveyService() => _instance;
  SurveyService.isolated();
  static final _instance = SurveyService.isolated();
  // Legacy key, retained only to remove surveys stored by older app versions.
  static const storageKey = 'studydeck_onboarding_drafts_v1';
  static const _guest = 'guest';

  Future<void>? _load;
  Future<void> _writes = Future.value();
  int _sessionGeneration = 0;
  Map<String, OnboardingDraft> _drafts = {};
  String _scope = _guest;
  int? _savedStudyMinutes;
  PracticePriority? _savedPracticePriority;
  PracticePriority? get practicePriority => _savedPracticePriority;

  OnboardingDraft? get draft => _drafts[_scope];
  String? get selectedAccountId => _scope == _guest ? null : _scope;
  OnboardingDraft? get guestDraft => _drafts[_guest];
  String get resumePath => draft?.resumePath ?? SurveyStep.goal.path;
  int? get studyMinutes => _savedStudyMinutes;
  int? get dailyLessonTarget => studyMinutes == null
      ? null
      : (studyMinutes! < 15 ? 1 : (studyMinutes! < 30 ? 2 : 3));
  String get studyTimeLabel =>
      studyMinutes == null ? 'Chưa chọn thời lượng' : '$studyMinutes phút';

  void selectAccount(String? userId,
      {int? savedStudyMinutes, PracticePriority? savedPracticePriority}) {
    final nextScope = userId ?? _guest;
    if (_scope != _guest && _scope != nextScope) {
      // Signing out or switching accounts ends this in-memory survey session.
      // A guest-to-account transition still permits the current OAuth claim.
      ++_sessionGeneration;
      _drafts.clear();
    }
    _scope = nextScope;
    _savedStudyMinutes = savedStudyMinutes;
    _savedPracticePriority = savedPracticePriority;
    notifyListeners();
  }

  /// Never import a previous anonymous survey into a Google account.
  void discardGuestDraft() {
    _drafts.remove(_guest);
  }

  Future<void> loadSurveyData() async {
    final loading = _load ??= _removeStoredDrafts();
    try {
      await loading;
    } catch (_) {
      if (_load == loading) _load = null;
      rethrow;
    }
  }

  Future<void> _removeStoredDrafts() async {
    final prefs = await SharedPreferences.getInstance();
    final obsoleteKeys = prefs.getKeys().where(
        (key) => key == storageKey || key.startsWith('studydeck_survey_'));
    for (final key in obsoleteKeys) {
      if (!await prefs.remove(key)) {
        throw StateError('Stored survey cleanup failed');
      }
    }
  }

  OnboardingDraft _makeDraft(
    Map<SurveyStep, SurveyAnswer> answers, [
    OnboardingDraft? previous,
    Map<String, dynamic>? legacyResponses,
    Set<SurveyStep>? skippedSteps,
    String? draftId,
    Set<SurveyStep>? handledSteps,
  ]) {
    final now = DateTime.now().toUtc();
    final result = OnboardingDraft(
      id: draftId ??
          '${now.microsecondsSinceEpoch}-${Random.secure().nextInt(1 << 31)}',
      answers: Map.unmodifiable(answers),
      status: DraftStatus.inProgress,
      createdAt: previous?.createdAt ?? now,
      updatedAt: now,
      legacyAnswers: previous?.legacyAnswers ?? legacyResponses ?? const {},
      skippedSteps: Set.unmodifiable(
          (skippedSteps ?? previous?.skippedSteps ?? <SurveyStep>{})
              .difference(answers.keys.toSet())),
      handledSteps: Set.unmodifiable(
          (handledSteps ?? previous?.handledSteps ?? answers.keys.toSet())
              .intersection(answers.keys.toSet())),
    );
    return result.complete ? result.withStatus(DraftStatus.completed) : result;
  }

  Future<void> _update(void Function(Map<String, OnboardingDraft>) change) {
    final generation = _sessionGeneration;
    final write = _writes.then((_) async {
      await loadSurveyData();
      if (generation != _sessionGeneration) return;
      final next = Map<String, OnboardingDraft>.of(_drafts);
      change(next);
      _drafts = next;
      notifyListeners();
    });
    _writes = write.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return write;
  }

  Future<void> answer(SurveyStep step, String title, String icon,
      {bool confirmed = true}) {
    if (title.trim().isEmpty || title.length > 160) {
      return Future.error(ArgumentError('Invalid survey answer'));
    }
    final scope = _scope;
    return _update((next) {
      final previous = next[scope];
      final answers = <SurveyStep, SurveyAnswer>{
        ...?previous?.answers,
        step: (title: title, icon: icon),
      };
      final handled = {
        ...?previous?.handledSteps,
        ...?((previous?.handledSteps == null) ? previous?.answers.keys : null)
      };
      if (confirmed) {
        handled.add(step);
      } else {
        handled.remove(step);
      }
      next[scope] = _makeDraft(answers, previous, null, null, null, handled);
    });
  }

  /// Multi-select may clear its last choice; incomplete drafts stay resumable.
  Future<void> setAnswer(SurveyStep step, String title, String icon,
      {bool confirmed = true}) {
    if (title.isNotEmpty) {
      return answer(step, title, icon, confirmed: confirmed);
    }
    final scope = _scope;
    return _update((next) {
      final previous = next[scope];
      if (previous == null) return;
      final answers = Map<SurveyStep, SurveyAnswer>.of(previous.answers)
        ..remove(step);
      next[scope] = _makeDraft(answers, previous);
    });
  }

  Future<void> confirmQuestion(SurveyStep step) async {
    final current = draft;
    if (current?.validAnswer(step) != true) {
      throw StateError('Question has no valid choice');
    }
    if (current!.resolved(step)) return;
    final selected = current.answers[step]!;
    await answer(step, selected.title, selected.icon);
  }

  /// Restore only the authenticated owner's unfinished server answers. In-memory
  /// edits win, and guest/other-account drafts are never consulted here.
  Future<void> restoreServerAnswers(
          String userId, Map<String, dynamic> responses, int? minutes,
          {Set<SurveyStep> skippedSteps = const {}, String? draftId}) =>
      _update((next) {
        final previous = next[userId];
        if (previous != null) return;
        final answers = <SurveyStep, SurveyAnswer>{};
        for (final step in SurveyStep.values) {
          final title = responses[
              step == SurveyStep.priority ? 'practice_priority' : step.name];
          if (title is String &&
              title.trim().isNotEmpty &&
              title.length <= 160) {
            answers[step] = (title: title, icon: '');
          }
        }
        if (answers.isEmpty && skippedSteps.isEmpty) return;
        next[userId] =
            _makeDraft(answers, null, responses, skippedSteps, draftId);
      });

  Future<void> skipQuestion(SurveyStep step) {
    final scope = _scope;
    return _update((next) {
      final previous = next[scope];
      if (previous?.skippedSteps.contains(step) == true &&
          !previous!.answers.containsKey(step)) {
        return;
      }
      final answers = Map<SurveyStep, SurveyAnswer>.of(previous?.answers ?? {})
        ..remove(step);
      next[scope] = _makeDraft(
          answers, previous, null, {...?previous?.skippedSteps, step});
    });
  }

  Future<void> skipAllQuestions() {
    final scope = _scope;
    return _update((next) {
      if (next[scope]?.complete == true && next[scope]?.hasAnswers == false) {
        return;
      }
      next[scope] =
          _makeDraft({}, next[scope], null, SurveyStep.values.toSet());
    });
  }

  Future<void> prepareGoogle({required bool fromSurvey}) => _update((next) {
        final guest = next[_guest];
        if (guest?.complete == true) {
          next[_guest] = guest!.withStatus(fromSurvey
              ? DraftStatus.pendingAuthentication
              : DraftStatus.completed);
        }
      });

  Future<void> deferGuestDraft(String userId) => _update((next) {
        final guest = next[_guest];
        if (guest == null) return;
        next[_guest] = OnboardingDraft(
          id: guest.id,
          answers: guest.answers,
          status: guest.complete ? DraftStatus.completed : guest.status,
          createdAt: guest.createdAt,
          updatedAt: DateTime.now().toUtc(),
          dismissedBy: {...guest.dismissedBy, userId},
          legacyAnswers: guest.legacyAnswers,
        );
      });

  Future<void> claimGuestDraft(String userId,
          {OnboardingDraft? expectedDraft, bool Function()? isCurrent}) =>
      _update((next) {
        final guest = next[_guest];
        // Recheck inside the serialized write, after any queued survey edits.
        if (expectedDraft != null &&
            (isCurrent?.call() != true ||
                next[userId] != null ||
                guest == null ||
                !guest.complete ||
                guest.status != DraftStatus.pendingAuthentication ||
                guest.dismissedBy.contains(userId) ||
                guest.id != expectedDraft.id ||
                guest.updatedAt != expectedDraft.updatedAt)) {
          return;
        }
        if (guest != null &&
            (guest.status == DraftStatus.pendingAuthentication ||
                guest.status == DraftStatus.inProgress)) {
          final previous = next[userId];
          if (previous != null && previous.id != guest.id) {
            next['archive:$userId:${previous.id}'] = previous;
          }
          next[userId] = guest.withStatus(guest.complete
              ? DraftStatus.pendingSync
              : DraftStatus.inProgress);
          next.remove(_guest);
        }
      });

  Future<void> markForSync(String userId) => _update((next) {
        final current = next[userId];
        if (current == null || !current.complete) {
          throw StateError('Incomplete onboarding draft');
        }
        next[userId] = current.withStatus(DraftStatus.pendingSync);
      });

  Future<void> keepForLater(String userId) => _update((next) {
        final current = next[userId];
        if (current?.complete == true) {
          next[userId] = current!.withStatus(DraftStatus.completed);
        }
      });

  Future<void> finishSync(String userId, OnboardingDraft saved) =>
      _update((next) {
        final current = next[userId];
        if (current?.id == saved.id && current?.updatedAt == saved.updatedAt) {
          next.remove(userId);
        }
      });
}
