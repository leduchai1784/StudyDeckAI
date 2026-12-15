import 'package:flutter/material.dart';
import '../../../services/survey_service.dart';
import '../../onboarding/screens/survey_question_screen.dart';

class SurveyCurrentLevelScreen extends StatelessWidget {
  const SurveyCurrentLevelScreen({super.key});
  @override
  Widget build(BuildContext context) =>
      const SurveyQuestionScreen(step: SurveyStep.level);
}
