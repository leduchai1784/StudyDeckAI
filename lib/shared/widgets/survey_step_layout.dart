import 'package:flutter/material.dart';
import '../../app/theme.dart';
import 'survey_progress_header.dart';
import 'foundation_buttons.dart';
import 'selection_card.dart';
import 'learning_ui.dart';

String titleForStep(int step) => switch (step) {
      1 => 'Bạn muốn học tiếng Anh để làm gì?',
      2 => 'Trình độ tiếng Anh hiện tại của bạn?',
      3 => 'Bạn có thể học bao lâu mỗi ngày?',
      _ => 'Bạn biết đến StudyDeck AI qua đâu?',
    };

String descriptionForStep(int step) => switch (step) {
      1 => 'Chọn mục tiêu chính để định hướng việc học của bạn.',
      2 =>
        'Đây là trình độ tự đánh giá, không phải kết quả thi IELTS hoặc CEFR.',
      3 => 'Một mục tiêu vừa sức sẽ giúp bạn học đều đặn hơn.',
      _ => 'Câu trả lời giúp chúng tôi cải thiện trải nghiệm của bạn.',
    };

/// Presentation only; each existing screen keeps its draft and navigation logic.
class SurveyStepLayout extends StatelessWidget {
  const SurveyStepLayout(
      {super.key,
      required this.step,
      required this.title,
      required this.description,
      required this.options,
      required this.selectedIndex,
      required this.onChanged,
      required this.onContinue,
      required this.saving});
  final int step;
  final String title;
  final String description;
  final List<Map<String, dynamic>> options;
  final int selectedIndex;
  final ValueChanged<int> onChanged;
  final VoidCallback onContinue;
  final bool saving;

  @override
  Widget build(BuildContext context) => Scaffold(
      bottomNavigationBar: SafeArea(
        top: false,
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AppSpace.readingWidth),
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                  AppSpace.pagePadding(MediaQuery.sizeOf(context).width),
                  AppSpace.s12,
                  AppSpace.pagePadding(MediaQuery.sizeOf(context).width),
                  AppSpace.s16),
              child: SizedBox(
                width: double.infinity,
                child: PrimaryButton(
                    label: saving ? 'Đang lưu…' : 'Tiếp tục',
                    icon: Icons.arrow_forward,
                    loading: saving,
                    onPressed: onContinue),
              ),
            ),
          ),
        ),
      ),
      body: SafeArea(
          bottom: false,
          child: SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              child: Center(
                  child: ConstrainedBox(
                      constraints:
                          const BoxConstraints(maxWidth: AppSpace.readingWidth),
                      child: Padding(
                          padding: EdgeInsets.all(AppSpace.pagePadding(
                              MediaQuery.sizeOf(context).width)),
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                SurveyProgressHeader(currentStep: step),
                                const SizedBox(height: AppSpace.s20),
                                LearningPageHeader(
                                    title: title, description: description),
                                const SizedBox(height: AppSpace.s20),
                                for (var index = 0;
                                    index < options.length;
                                    index++) ...[
                                  _choice(context, index),
                                  const SizedBox(height: AppSpace.s12),
                                ],
                              ])))))));

  Widget _choice(BuildContext context, int index) {
    final option = options[index];
    return SelectionCard(
      key: ValueKey('survey-choice-$index'),
      title: option['title'] as String,
      subtitle: option['subtitle'] as String?,
      icon: option['icon'] as IconData,
      selected: index == selectedIndex,
      onPressed: saving ? null : () => onChanged(index),
    );
  }
}
