import 'package:flutter/foundation.dart';
import 'package:studydeck_ai/services/learner_setup.dart';
import 'package:studydeck_ai/services/survey_service.dart';

/// Presentation fixture only; real save/read-back contracts are tested separately.
class SurveyUiSetup extends ChangeNotifier implements LearnerSetup {
  SurveyUiSetup(this.survey);
  @override
  final SurveyService survey;
  SetupStatus _status = SetupStatus.survey;
  int saves = 0, submissions = 0;
  Future<void>? submissionDelay;
  bool failNextSave = false;
  final snapshots = <OnboardingDraft>[];
  @override
  SetupStatus get status => _status;
  @override
  bool get hasValidSession => true;
  bool _welcome = false;
  @override
  bool get awaitingWelcomeContinue => _welcome;
  @override
  void returnToWelcome() {
    _welcome = true;
    notifyListeners();
  }

  @override
  void continueFromWelcome() {
    _welcome = false;
    notifyListeners();
  }

  @override
  String? get accountId => 'fixture-owner';
  @override
  bool get sessionExpired => false;
  @override
  String? get surveySaveError => 'Chưa lưu được lựa chọn. Vui lòng thử lại.';
  @override
  Future<bool> saveSurveyProgress() async {
    saves++;
    if (failNextSave) {
      failNextSave = false;
      return false;
    }
    snapshots.add(survey.draft!);
    return true;
  }

  @override
  Future<void> submitSurvey() async {
    submissions++;
    await submissionDelay;
    _status = SetupStatus.ready;
    notifyListeners();
  }

  @override
  Future<void> skipSurvey() async {
    await survey.skipAllQuestions();
    await submitSurvey();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
