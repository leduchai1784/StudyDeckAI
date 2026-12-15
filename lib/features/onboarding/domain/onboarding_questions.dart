import '../../../services/survey_service.dart';

/// Product choices only; these answers are never assessment results.
class OnboardingQuestion {
  const OnboardingQuestion(
      this.step, this.label, this.title, this.description, this.options,
      {this.multiple = false});
  final SurveyStep step;
  final String label, title, description;
  final List<String> options;
  final bool multiple;

  static const separator = ' · ';
  static List<String> selections(String? value) =>
      value == null ? const [] : value.split(separator);

  static OnboardingQuestion forStep(SurveyStep step, {String? goal}) =>
      switch (step) {
        SurveyStep.goal => const OnboardingQuestion(
              SurveyStep.goal,
              'Mục tiêu',
              'Bạn học tiếng Anh để làm gì?',
              'Chọn mục tiêu quan trọng nhất với bạn.', [
            'Chinh phục IELTS',
            'Giao tiếp tiếng Anh',
            'Công việc',
            'Du học',
            'Nâng cao trình độ'
          ]),
        SurveyStep.level => const OnboardingQuestion(
            SurveyStep.level,
            'Hiện tại',
            'Bạn đang ở trình độ nào?',
            'Chọn theo cảm nhận của bạn. Đây không phải kết quả đánh giá CEFR hay IELTS.',
            ['A1', 'A2', 'B1', 'B2', 'C1', 'C2', 'Chưa xác định']),
        SurveyStep.target => OnboardingQuestion(
            SurveyStep.target,
            'Đích đến',
            goal == 'Chinh phục IELTS'
                ? 'Bạn muốn đạt IELTS bao nhiêu?'
                : 'Trình độ bạn muốn đạt là gì?',
            'Đây là mục tiêu học tập, không phải điểm thi hoặc năng lực đã được xác nhận.',
            goal == 'Chinh phục IELTS'
                ? [
                    for (var band = 8; band <= 18; band++)
                      'IELTS ${(band / 2).toStringAsFixed(1)}'
                  ]
                : const ['A1', 'A2', 'B1', 'B2', 'C1', 'C2']),
        SurveyStep.skills => const OnboardingQuestion(
            SurveyStep.skills,
            'Kỹ năng',
            'Bạn muốn ưu tiên kỹ năng nào?',
            'Chọn một hoặc nhiều kỹ năng bạn muốn tập trung.',
            [
              'Vocabulary',
              'Grammar',
              'Listening',
              'Reading',
              'Writing',
              'Speaking'
            ],
            multiple: true),
        SurveyStep.time => const OnboardingQuestion(
              SurveyStep.time,
              'Mỗi ngày',
              'Mỗi ngày bạn có bao nhiêu thời gian?',
              'Chọn thời lượng phù hợp với lịch của bạn.', [
            '5 phút/ngày',
            '10 phút/ngày',
            '15 phút/ngày',
            '30 phút/ngày',
            '60 phút/ngày'
          ]),
        SurveyStep.preferences => const OnboardingQuestion(
            SurveyStep.preferences,
            'Cách học',
            'Bạn thích học theo cách nào?',
            'Chọn một hoặc nhiều hình thức bạn muốn trải nghiệm.',
            [
              'Flashcards',
              'Quizzes and exercises',
              'AI conversations',
              'In-depth lessons'
            ],
            multiple: true),
      };
}
