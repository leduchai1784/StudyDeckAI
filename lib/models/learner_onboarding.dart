import 'package:flutter/foundation.dart';
import '../features/onboarding/domain/practice_priority.dart';

/// Server onboarding record. Survey labels are self-reported, never test scores.
class LearnerOnboarding {
  LearnerOnboarding(this.data, {required String expectedUserId}) {
    if (data['user_id'] != expectedUserId) {
      throw const FormatException('Unexpected onboarding owner');
    }
  }

  static const columns = 'user_id,terms_version,privacy_policy_version,'
      'terms_accepted_at,privacy_accepted_at,age_declaration,age_declaration_at,'
      'completed_draft_id,responses,study_minutes,onboarding_completed_at,legacy_learning,preferred_skills';
  final Map<String, dynamic> data;
  int get surveyRevision => (data['survey_revision'] as num?)?.toInt() ?? 0;
  String get surveyStatus => data['onboarding_completed_at'] != null
      ? (data['onboarding_status'] == 'skipped' ? 'skipped' : 'completed')
      : data['onboarding_status'] as String? ?? 'not_started';
  Map<String, dynamic> get draftResponses =>
      Map<String, dynamic>.from(data['survey_draft_id'] != null
          ? data['survey_draft_responses'] as Map? ?? {}
          : data['responses'] as Map? ?? {});
  Set<String> get skippedQuestions =>
      (data['survey_skipped_questions'] as List? ?? [])
          .whereType<String>()
          .toSet();
  String? get surveyDraftId => data['survey_draft_id'] as String?;
  String? get completedDraftId => data['completed_draft_id'] as String?;
  int? get studyMinutes =>
      data['responses'] is Map && (data['responses'] as Map)['time'] is String
          ? data['study_minutes'] as int?
          : null;
  PracticePriority? get practicePriority {
    final responses = data['responses'];
    final explicit = responses is Map
        ? PracticePriority.fromCode(responses['practice_priority'])
        : null;
    if (explicit != null) return explicit;
    final skills = data['preferred_skills'];
    return skills is List && skills.length == 1
        ? PracticePriority.fromCode(skills.single)
        : null;
  }

  bool get complete =>
      data['onboarding_completed_at'] != null ||
      data['verified_learning_progress'] == true;

  bool confirmsSurvey(String draftId, Map<String, dynamic> responses,
          Set<String> skipped, String action) =>
      surveyDraftId == draftId &&
      data['survey_last_action'] == action &&
      mapEquals(draftResponses, responses) &&
      setEquals(skippedQuestions, skipped) &&
      (action == 'draft'
          ? surveyStatus == 'in_progress'
          : data['onboarding_completed_at'] != null &&
              data['onboarding_status'] ==
                  (action == 'skip' ? 'skipped' : 'completed') &&
              completedDraftId == draftId &&
              data['responses'] is Map &&
              mapEquals(Map<String, dynamic>.from(data['responses'] as Map),
                  responses) &&
              (responses.containsKey('practice_priority')
                  ? listEquals(
                      data['preferred_skills'] is List
                          ? List<Object?>.from(data['preferred_skills'] as List)
                          : null,
                      responses['practice_priority'] == 'no_preference'
                          ? <Object?>[]
                          : <Object?>[responses['practice_priority']])
                  : data['preferred_skills'] == null) &&
              studyMinutes ==
                  (responses['time'] is String
                      ? int.tryParse(
                          (responses['time'] as String).split(' ').first)
                      : null));

  bool hasConsent(
          {required int terms, required int privacy, required String age}) =>
      data['terms_version'] == terms &&
      data['privacy_policy_version'] == privacy &&
      data['terms_accepted_at'] != null &&
      data['privacy_accepted_at'] != null &&
      data['age_declaration'] == age &&
      data['age_declaration_at'] != null;

  bool confirmsDraft(
          String draftId, Map<String, dynamic> responses, int? minutes) =>
      data['onboarding_completed_at'] != null &&
      completedDraftId == draftId &&
      studyMinutes == minutes &&
      data['responses'] is Map &&
      mapEquals(
          Map<String, dynamic>.from(data['responses'] as Map), responses) &&
      (!responses.containsKey('practice_priority') ||
          listEquals(
              data['preferred_skills'] is List
                  ? List<Object?>.from(data['preferred_skills'] as List)
                  : null,
              responses['practice_priority'] == 'no_preference'
                  ? <Object?>[]
                  : <Object?>[responses['practice_priority']]));
}
