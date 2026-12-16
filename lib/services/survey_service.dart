import 'dart:convert';
import 'dart:math';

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
  });

  static const schemaVersion = 4;
  final String id;
  final Map<SurveyStep, SurveyAnswer> answers;
  final DraftStatus status;
  final DateTime createdAt;
  final DateTime updatedAt;
  final Set<String> dismissedBy;
  final Map<String, dynamic> legacyAnswers;

  bool validAnswer(SurveyStep step) =>
      OnboardingQuestion.validAnswer(step, answers[step]?.title,
          goal: answers[SurveyStep.goal]?.title);

  PracticePriority? get practicePriority =>
      PracticePriority.fromCode(answers[SurveyStep.priority]?.title);
  String? displayAnswer(SurveyStep step) => step == SurveyStep.priority
      ? practicePriority?.label
      : answers[step]?.title;

  bool get complete => SurveyStep.values.every(validAnswer);

  int? get studyMinutes {
    final match = RegExp(r'^(5|10|15|30) phút/ngày$')
        .firstMatch(answers[SurveyStep.time]?.title ?? '');
    return match == null ? null : int.parse(match.group(1)!);
  }

  bool get unavailableStudyTime =>
      answers[SurveyStep.time]?.title == '60 phút/ngày';

  String get resumePath {
    for (final step in SurveyStep.values) {
      if (!validAnswer(step)) {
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

  Map<String, dynamic> toJson() => {
        'schemaVersion': schemaVersion,
        'draftId': id,
        'status': status.name,
        'currentStep': resumePath,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
        'dismissedBy': dismissedBy.toList(),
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
        !const [1, 2, 3, schemaVersion].contains(value['schemaVersion'])) {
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
      );
}

class SurveyService {
  factory SurveyService() => _instance;
  SurveyService.isolated();
  static final _instance = SurveyService.isolated();
  static const storageKey = 'studydeck_onboarding_drafts_v1';
  static const _guest = 'guest';

  Future<void>? _load;
  Future<void> _writes = Future.value();
  Map<String, OnboardingDraft> _drafts = {};
  String _scope = _guest;
  int? _savedStudyMinutes;
  PracticePriority? _savedPracticePriority;
  PracticePriority? get practicePriority =>
      draft?.practicePriority ?? _savedPracticePriority;

  OnboardingDraft? get draft => _drafts[_scope];
  OnboardingDraft? get guestDraft => _drafts[_guest];
  String get resumePath => draft?.resumePath ?? SurveyStep.goal.path;
  int get studyMinutes => _savedStudyMinutes ?? 15;
  int get dailyLessonTarget =>
      studyMinutes < 15 ? 1 : (studyMinutes < 30 ? 2 : 3);
  String get studyTimeLabel => '$studyMinutes phút';

  void selectAccount(String? userId,
      {int? savedStudyMinutes, PracticePriority? savedPracticePriority}) {
    _scope = userId ?? _guest;
    _savedStudyMinutes = savedStudyMinutes;
    _savedPracticePriority = savedPracticePriority;
  }

  Future<void> loadSurveyData() async {
    final loading = _load ??= _restore();
    try {
      await loading;
    } catch (_) {
      if (_load == loading) _load = null;
      rethrow;
    }
  }

  Future<void> _restore() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.get(storageKey);
    if (raw != null) {
      try {
        final decoded = jsonDecode(raw as String);
        if (decoded is Map<String, dynamic>) {
          _drafts = {
            for (final entry in decoded.entries)
              if (OnboardingDraft.parse(entry.value) case final restored?)
                entry.key: restored,
          };
        }
      } on FormatException {
        // Keep malformed storage intact until the next explicit save.
      } on TypeError {
        // Older preferences may contain a different value type.
      }
      return;
    }
    final answers = <SurveyStep, SurveyAnswer>{};
    for (final step in SurveyStep.values) {
      final key = 'studydeck_survey_${step.name}';
      final title = prefs.get('${key}_title_v1');
      final icon = prefs.get('${key}_icon_v1');
      if (title is String && title.isNotEmpty && icon is String) {
        answers[step] = (title: title, icon: icon);
      }
    }
    if (answers.isNotEmpty) {
      _drafts[_guest] = _makeDraft(answers);
    }
  }

  OnboardingDraft _makeDraft(
    Map<SurveyStep, SurveyAnswer> answers, [
    OnboardingDraft? previous,
    Map<String, dynamic>? legacyResponses,
  ]) {
    final now = DateTime.now().toUtc();
    final result = OnboardingDraft(
      id: '${now.microsecondsSinceEpoch}-${Random.secure().nextInt(1 << 31)}',
      answers: Map.unmodifiable(answers),
      status: DraftStatus.inProgress,
      createdAt: previous?.createdAt ?? now,
      updatedAt: now,
      legacyAnswers: previous?.legacyAnswers ?? legacyResponses ?? const {},
    );
    return result.complete ? result.withStatus(DraftStatus.completed) : result;
  }

  Future<void> _update(void Function(Map<String, OnboardingDraft>) change) {
    final write = _writes.then((_) async {
      await loadSurveyData();
      final next = Map<String, OnboardingDraft>.of(_drafts);
      change(next);
      final prefs = await SharedPreferences.getInstance();
      final saved = await prefs.setString(
          storageKey,
          jsonEncode({
            for (final entry in next.entries) entry.key: entry.value.toJson(),
          }));
      if (!saved) throw StateError('Onboarding draft save failed');
      _drafts = next;
    });
    _writes = write.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return write;
  }

  Future<void> answer(SurveyStep step, String title, String icon) {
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
      next[scope] = _makeDraft(answers, previous);
    });
  }

  /// Multi-select may clear its last choice; incomplete drafts stay resumable.
  Future<void> setAnswer(SurveyStep step, String title, String icon) {
    if (title.isNotEmpty) return answer(step, title, icon);
    final scope = _scope;
    return _update((next) {
      final previous = next[scope];
      if (previous == null) return;
      final answers = Map<SurveyStep, SurveyAnswer>.of(previous.answers)
        ..remove(step);
      next[scope] = _makeDraft(answers, previous);
    });
  }

  /// Restore only the authenticated owner's unfinished server answers. Local
  /// edits win, and guest/other-account drafts are never consulted here.
  Future<void> restoreServerAnswers(
          String userId, Map<String, dynamic> responses, int? minutes) =>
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
        if (!answers.containsKey(SurveyStep.time) && minutes != null) {
          answers[SurveyStep.time] = (title: '$minutes phút/ngày', icon: '');
        }
        if (answers.isEmpty) return;
        next[userId] = _makeDraft(answers, null, responses);
      });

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
