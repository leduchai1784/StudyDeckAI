import 'package:flutter/foundation.dart';

/// Server onboarding record. Survey labels are self-reported, never test scores.
class LearnerOnboarding {
  LearnerOnboarding(this.data, {required String expectedUserId}) {
    if (data['user_id'] != expectedUserId) {
      throw const FormatException('Unexpected onboarding owner');
    }
  }

  static const columns = 'user_id,terms_version,privacy_policy_version,'
      'terms_accepted_at,privacy_accepted_at,age_declaration,age_declaration_at,'
      'completed_draft_id,responses,study_minutes,onboarding_completed_at,legacy_learning';
  final Map<String, dynamic> data;
  String? get completedDraftId => data['completed_draft_id'] as String?;
  int? get studyMinutes => data['study_minutes'] as int?;
  bool get complete =>
      data['onboarding_completed_at'] != null ||
      data['legacy_learning'] == true;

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
      mapEquals(Map<String, dynamic>.from(data['responses'] as Map), responses);
}
