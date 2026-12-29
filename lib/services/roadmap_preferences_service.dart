import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../core/storage/user_scoped_storage.dart';
import 'learner_setup.dart';
import 'grammar_nouns_path_service.dart';
import 'flashcard_progress_service.dart';
import 'survey_service.dart';

/// Current plan preferences. The saved onboarding survey remains historical;
/// only an explicit roadmap field overrides the matching survey answer.
class RoadmapPreferences {
  RoadmapPreferences({
    required this.minutes,
    required this.savedGoal,
    required this.surveyGoal,
    required this.surveyPriority,
    required Set<String>? savedSkills,
  }) : savedSkills = savedSkills == null ? null : Set.unmodifiable(savedSkills);

  final int? minutes;
  final String? savedGoal, surveyGoal;
  final PracticePriority? surveyPriority;

  /// Null means the learner has never saved this field; an empty set means
  /// they explicitly cleared the priority filter.
  final Set<String>? savedSkills;

  String? get goal => savedGoal ?? surveyGoal;

  String? get profileGoal =>
      savedGoal ??
      (surveyGoal == 'Giao tiếp hàng ngày trôi chảy' ? 'Giao tiếp' : surveyGoal);

  Set<String> get skills =>
      savedSkills ??
      switch (surveyPriority) {
        PracticePriority.vocabulary => {'cefr'},
        null || PracticePriority.noPreference => <String>{},
        _ => {surveyPriority!.code},
      };

  Set<String> get planSkills => savedSkills != null || skills.isNotEmpty
      ? skills
      : switch (profileGoal) {
          'Luyện thi IELTS' => {'ielts'},
          'Giao tiếp' => {'speaking'},
          _ => <String>{},
        };

  String pathPreferenceKey({double? targetBand}) =>
      canonicalPathKey(goal: profileGoal, skills: planSkills,
          targetBand: targetBand);

  static String canonicalPathKey({required String? goal,
      required Set<String> skills, double? targetBand}) => jsonEncode([
        goal, if (goal == 'Luyện thi IELTS') targetBand else null,
        skills.toList()..sort(),
      ]);

}

class RoadmapPreferencesService {
  RoadmapPreferencesService({
    SurveyService? survey,
    String? Function()? surveyGoal,
  })  : _survey = survey ?? SurveyService(),
        _surveyGoal = surveyGoal ?? (() => LearnerSetup.instance.savedGoal);

  final SurveyService _survey;
  final String? Function() _surveyGoal;
  final UserScopedStorage _storage = UserScopedStorage();

  static const goals = ['Xây nền tảng', 'Giao tiếp', 'Luyện thi IELTS'];
  static const durations = [5, 10, 15, 30];
  static const maxPreferredSkills = 3;
  static const skillLabels = {
    'cefr': 'Từ vựng CEFR',
    'grammar': 'Ngữ pháp',
    'listening': 'Nghe',
    'reading': 'Đọc',
    'speaking': 'Nói',
    'writing': 'Viết',
    'ielts': 'Từ vựng IELTS',
    'ipa': 'Luyện âm IPA',
    'dictation': 'Chép chính tả',
  };

  /// Empty is the existing explicit all-skills choice. Historical larger
  /// selections remain readable; only a new saved selection is bounded.
  static bool validSkillSelection(Set<String> skills) =>
      skills.length <= maxPreferredSkills && skills.every(skillLabels.containsKey);

  // Home lives in a persistent IndexedStack. Notify after the account-scoped
  // commit succeeds, never while the edit sheet contains an unsaved draft.
  static final _changes = ValueNotifier<int>(0);
  static Listenable get changes => _changes;

  Future<RoadmapPreferences> load() => _storage.run(() async {
        final prefs = await _storage.open();
        final savedGoal = prefs.getString('roadmap.goal');
        final savedMinutes = prefs.getInt('roadmap.minutes');
        final savedSkills = prefs.getStringList('roadmap.skills');
        final ownSurvey = _storage.lease.owner != null &&
            _survey.selectedAccountId == _storage.lease.owner;
        final surveyMinutes = ownSurvey ? _survey.studyMinutes : null;
        return RoadmapPreferences(
          minutes: durations.contains(savedMinutes)
              ? savedMinutes
              : durations.contains(surveyMinutes)
                  ? surveyMinutes
                  : null,
          savedGoal: goals.contains(savedGoal) ? savedGoal : null,
          surveyGoal: ownSurvey ? _surveyGoal() : null,
          surveyPriority: ownSurvey ? _survey.practicePriority : null,
          savedSkills: savedSkills?.where(skillLabels.containsKey).toSet(),
        );
      });

  /// Change only the daily actual-study target. A Settings edit must not
  /// materialize inherited survey skills or replace an explicit empty filter.
  Future<void> saveMinutes(int minutes) async {
    if (!durations.contains(minutes)) {
      throw ArgumentError('Invalid daily study target');
    }
    _storage.lease.validate(writing: true);
    await _storage.run(() async {
      final prefs = await _storage.open();
      await prefs.setInt('roadmap.minutes', minutes);
    });
    _storage.lease.validate(writing: true);
    _changes.value++;
  }

  Future<void> save({
    String? goal,
    required int minutes,
    required Set<String> skills,
    // A daily-time/goal-only edit must not materialize inherited priorities.
    bool preserveSkills = false,
    // Optional scoped band write shares this commit and its notification.
    Future<void> Function()? saveTargetBand,
  }) async {
    final checkedSkills = Set<String>.unmodifiable(skills);
    if ((goal != null && !goals.contains(goal)) ||
        !durations.contains(minutes) ||
        !validSkillSelection(checkedSkills)) {
      throw ArgumentError('Invalid roadmap preferences');
    }
    await _storage.run(() async {
      final prefs = await _storage.open();
      final path = GrammarNounsPathService(storage: _storage);
      final progress = FlashcardProgressService();
      final before = await path.hasStoredPath()
          ? (await load()).pathPreferenceKey(
              targetBand: await progress.getSavedTargetBand())
          : null;
      // Omitted goal means the learner did not choose a new goal. Preserve
      // any existing override, or the original survey fallback.
      if (goal != null) await prefs.setString('roadmap.goal', goal);
      await prefs.setInt('roadmap.minutes', minutes);
      if (!preserveSkills) {
        await prefs.setStringList('roadmap.skills', checkedSkills.toList());
      }
      if (saveTargetBand != null) await saveTargetBand();
      if (before != null) {
        final after = (await load()).pathPreferenceKey(
            targetBand: await progress.getSavedTargetBand());
        if (before != after) {
          await path.clearForPreferenceChange(previousPreferenceKey: before,
              newPreferenceKey: after);
        }
      }
    });
    _storage.lease.validate();
    _changes.value++;
  }
}
