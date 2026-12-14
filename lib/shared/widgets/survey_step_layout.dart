import 'package:flutter/material.dart';
import '../../app/theme.dart';
import 'survey_progress_header.dart';
import 'custom_button.dart';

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
      body: SafeArea(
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
                                const SizedBox(height: AppSpace.s24),
                                Semantics(
                                    header: true,
                                    child: Text(title,
                                        style: Theme.of(context)
                                            .textTheme
                                            .headlineMedium)),
                                const SizedBox(height: AppSpace.s8),
                                Text(description),
                                const SizedBox(height: AppSpace.s24),
                                LayoutBuilder(builder: (context, constraints) {
                                  final height = _choiceHeight(
                                      context, constraints.maxWidth);
                                  return Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        for (var index = 0;
                                            index < options.length;
                                            index++) ...[
                                          _choice(context, index, height),
                                          const SizedBox(height: AppSpace.s12),
                                        ],
                                      ]);
                                }),
                                const SizedBox(height: AppSpace.s12),
                                CustomButton(
                                    label: saving ? 'Đang lưu…' : 'Tiếp tục',
                                    icon: Icons.arrow_forward,
                                    loading: saving,
                                    onPressed: onContinue),
                                const SizedBox(height: AppSpace.s16),
                              ])))))));

  // Measure this group's real labels at the available width and system scale.
  // The longest option sets a minimum, never a clipping/fixed height.
  double _choiceHeight(BuildContext context, double width) {
    final theme = Theme.of(context).textTheme;
    final textWidth = width -
        AppSpace.s16 * 2 -
        AppDimensions.iconMedium * 2 -
        AppSpace.s16 -
        AppSpace.s12;
    double measure(String text, TextStyle? style) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        locale: Localizations.maybeLocaleOf(context),
      )..layout(maxWidth: textWidth.clamp(1, double.infinity));
      final height = painter.height;
      painter.dispose();
      return height;
    }

    var tallest = AppDimensions.iconMedium;
    for (final option in options) {
      var height = measure(option['title'] as String, theme.titleMedium);
      if (option['subtitle'] case final String subtitle) {
        height += AppSpace.s4 + measure(subtitle, theme.bodyMedium);
      }
      if (height > tallest) tallest = height;
    }
    return tallest + AppSpace.s16 * 2;
  }

  Widget _choice(BuildContext context, int index, double minHeight) {
    final option = options[index];
    final selected = index == selectedIndex;
    final colors = Theme.of(context).colorScheme;
    return Semantics(
        key: ValueKey('survey-choice-$index'),
        selected: selected,
        inMutuallyExclusiveGroup: true,
        button: true,
        child: Material(
            color: selected ? colors.primaryContainer : colors.surface,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.card),
                side: BorderSide(
                    color: selected ? colors.primary : colors.outlineVariant,
                    width: selected ? 2 : 1)),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
                onTap: saving ? null : () => onChanged(index),
                child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: minHeight),
                    child: Padding(
                        padding: const EdgeInsets.all(AppSpace.s16),
                        child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(option['icon'] as IconData,
                                  color: colors.primary,
                                  size: AppDimensions.iconMedium),
                              const SizedBox(width: AppSpace.s16),
                              Expanded(
                                  child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                    Text(option['title'] as String,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium),
                                    if (option['subtitle']
                                        case final String subtitle) ...[
                                      const SizedBox(height: AppSpace.s4),
                                      Text(subtitle,
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodyMedium),
                                    ],
                                  ])),
                              const SizedBox(width: AppSpace.s12),
                              ExcludeSemantics(
                                  child: Icon(
                                      selected
                                          ? Icons.radio_button_checked
                                          : Icons.radio_button_off,
                                      size: AppDimensions.iconMedium,
                                      color: selected
                                          ? colors.primary
                                          : colors.onSurfaceVariant)),
                            ]))))));
  }
}
