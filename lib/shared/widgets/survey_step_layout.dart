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
      required this.saving,
      this.canContinue = true,
      this.completedSteps,
      this.onBack,
      this.notice});
  final int step;
  final String title;
  final String description;
  final List<Map<String, dynamic>> options;
  final int selectedIndex;
  final ValueChanged<int> onChanged;
  final VoidCallback onContinue;
  final bool saving;
  final bool canContinue;
  final Set<int>? completedSteps;
  final VoidCallback? onBack;
  final String? notice;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(child: LayoutBuilder(builder: (context, viewport) {
          final compact = step == 1 && viewport.maxHeight < 900;
          final pagePadding =
              AppSpace.pagePadding(MediaQuery.sizeOf(context).width);
          return SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            child: Center(
                child: ConstrainedBox(
              constraints:
                  const BoxConstraints(maxWidth: AppSpace.readingWidth),
              child: Padding(
                padding: EdgeInsets.symmetric(
                    horizontal: pagePadding,
                    vertical: compact ? AppSpace.s12 : pagePadding),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SurveyProgressHeader(
                          currentStep: step,
                          completedSteps: completedSteps,
                          onBack: onBack),
                      const SizedBox(height: AppSpace.s24),
                      Semantics(
                          header: true,
                          child: Text(title,
                              style:
                                  Theme.of(context).textTheme.headlineMedium)),
                      const SizedBox(height: AppSpace.s8),
                      Text(description),
                      if (notice != null) ...[
                        const SizedBox(height: AppSpace.s12),
                        Semantics(liveRegion: true, child: Text(notice!)),
                      ],
                      const SizedBox(height: AppSpace.s24),
                      LayoutBuilder(builder: (context, constraints) {
                        final height = compact ? 56.0 : 80.0;
                        return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (var index = 0;
                                  index < options.length;
                                  index++) ...[
                                _choice(context, index, height,
                                    compact: compact),
                                if (index < options.length - 1)
                                  const SizedBox(height: AppSpace.s12),
                              ],
                            ]);
                      }),
                      SizedBox(height: compact ? AppSpace.s16 : AppSpace.s24),
                      CustomButton(
                          label: saving ? 'Đang lưu…' : 'Tiếp tục',
                          icon: Icons.arrow_forward,
                          loading: saving,
                          onPressed:
                              canContinue && !saving ? onContinue : null),
                      SizedBox(height: compact ? AppSpace.s8 : AppSpace.s16),
                    ]),
              ),
            )),
          );
        })),
      );

  Widget _choice(BuildContext context, int index, double minHeight,
      {bool compact = false}) {
    final option = options[index];
    final selected = index == selectedIndex;
    final colors = Theme.of(context).colorScheme;
    return Semantics(
        key: ValueKey('survey-choice-$index'),
        hint: compact ? option['subtitle'] as String? : null,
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
                        padding: EdgeInsets.all(
                            compact ? AppSpace.s12 : AppSpace.s16),
                        child: Row(
                            crossAxisAlignment:
                                !compact && option['subtitle'] is! String
                                    ? CrossAxisAlignment.center
                                    : CrossAxisAlignment.start,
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
                                    if (!compact &&
                                        option['subtitle'] is String) ...[
                                      const SizedBox(height: AppSpace.s4),
                                      Text(option['subtitle'] as String,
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
