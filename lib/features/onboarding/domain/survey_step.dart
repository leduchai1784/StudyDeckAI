enum SurveyStep {
  goal('/survey-goal'),
  level('/survey-level'),
  time('/survey-time'),
  priority('/survey-priority');

  const SurveyStep(this.path);
  final String path;
  static const resultPath = '/survey-summary';
}
