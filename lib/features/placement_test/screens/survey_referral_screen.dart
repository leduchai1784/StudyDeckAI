import 'package:flutter/material.dart';
import '../../../services/survey_service.dart';
import '../../onboarding/screens/survey_question_screen.dart';

class SurveyReferralScreen extends StatelessWidget {
  const SurveyReferralScreen({super.key});
  @override
  Widget build(BuildContext context) =>
      const SurveyQuestionScreen(step: SurveyStep.preferences);
}
