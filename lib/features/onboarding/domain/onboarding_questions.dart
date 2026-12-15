import 'survey_step.dart';
import 'practice_priority.dart';

/// Owner-restored four-question survey. Answers are self-reported, not scores.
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
      value == null ? const [] : [value];
  static bool validAnswer(SurveyStep step, String? value, {String? goal}) =>
      forStep(step).options.contains(value);
  static OnboardingQuestion forStep(SurveyStep step, {String? goal}) =>
      switch (step) {
        SurveyStep.goal => const OnboardingQuestion(
              SurveyStep.goal,
              "Mục tiêu",
              "Bạn muốn học tiếng Anh để làm gì?",
              "Chọn mục tiêu chính để định hướng việc học của bạn.", [
            "Cơ hội nghề nghiệp & Thăng tiến",
            "Luyện thi chứng chỉ quốc tế",
            "Du lịch & Định cư nước ngoài",
            "Giao tiếp hàng ngày trôi chảy",
            "Phát triển bản thân & Rèn luyện trí não"
          ]),
        SurveyStep.level => const OnboardingQuestion(
              SurveyStep.level,
              "Hiện tại",
              "Trình độ tiếng Anh hiện tại của bạn?",
              "Đây là trình độ tự đánh giá, không phải kết quả thi IELTS hoặc CEFR.",
              [
                "Mới bắt đầu hoàn toàn",
                "Biết một vài từ cơ bản",
                "Giao tiếp được câu đơn giản",
                "Tự tin nói nhiều chủ đề"
              ]),
        SurveyStep.time => const OnboardingQuestion(
            SurveyStep.time,
            "Mỗi ngày",
            "Bạn có thể học bao lâu mỗi ngày?",
            "Một mục tiêu vừa sức sẽ giúp bạn học đều đặn hơn.",
            ["5 phút/ngày", "10 phút/ngày", "15 phút/ngày", "30 phút/ngày"]),
        SurveyStep.priority => OnboardingQuestion(
            SurveyStep.priority,
            'Ưu tiên luyện tập',
            'Bạn muốn luyện phần nào trước?',
            'Chọn một mục để StudyDeck AI gợi ý bài học đầu tiên cho bạn.',
            [for (final priority in PracticePriority.values) priority.code]),
      };

  String labelFor(String value) => step == SurveyStep.priority
      ? PracticePriority.fromCode(value)?.label ?? 'Chưa chọn'
      : value;
}
