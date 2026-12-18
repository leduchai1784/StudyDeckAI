import 'package:flutter/material.dart';
import '../../app/theme.dart';
import 'survey_progress_header.dart';
import 'survey_action_footer.dart';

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
      this.onSkipQuestion,
      this.onSkipSurvey,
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
  final VoidCallback? onSkipQuestion;
  final VoidCallback? onSkipSurvey;
  final String? notice;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
            bottom: false,
            child: LayoutBuilder(builder: (context, viewport) {
              final compact = viewport.maxHeight < 900;
              final pagePadding =
                  AppSpace.pagePadding(MediaQuery.sizeOf(context).width);
              return SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                child: Center(
                    child: ConstrainedBox(
                  constraints:
                      const BoxConstraints(maxWidth: AppSpace.readingWidth),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                        pagePadding,
                        compact ? AppSpace.s12 : pagePadding,
                        pagePadding,
                        MediaQuery.sizeOf(context).height < 840
                            ? 0
                            : compact
                                ? AppSpace.s12
                                : pagePadding),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SurveyProgressHeader(
                              currentStep: step,
                              completedSteps: completedSteps,
                              onSkipSurvey: saving ? null : onSkipSurvey,
                              onBack: onBack),
                          SizedBox(
                              height: compact ? AppSpace.s16 : AppSpace.s24),
                          Semantics(
                              header: true,
                              child: Text(title,
                                  style: Theme.of(context)
                                      .textTheme
                                      .headlineMedium)),
                          const SizedBox(height: AppSpace.s8),
                          Text(description),
                          if (notice != null) ...[
                            const SizedBox(height: AppSpace.s12),
                            Semantics(liveRegion: true, child: Text(notice!)),
                          ],
                          SizedBox(
                              height: compact ? AppSpace.s16 : AppSpace.s24),
                          LayoutBuilder(builder: (context, constraints) {
                            final grid = step == 4 &&
                                options.length == 7 &&
                                constraints.maxWidth /
                                        MediaQuery.textScalerOf(context)
                                            .scale(1) >=
                                    280;
                            final width = grid
                                ? (constraints.maxWidth - AppSpace.s12) / 2
                                : constraints.maxWidth;
                            final height = _choiceHeight(context, width,
                                compact: compact, grid: grid);
                            return Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  for (var index = 0;
                                      index < options.length;
                                      index += grid ? 2 : 1) ...[
                                    if (grid && index + 1 < options.length)
                                      Row(children: [
                                        Expanded(
                                            child: _choice(
                                                context, index, height,
                                                compact: compact)),
                                        const SizedBox(width: AppSpace.s12),
                                        Expanded(
                                            child: _choice(
                                                context, index + 1, height,
                                                compact: compact)),
                                      ])
                                    else
                                      _choice(context, index, height,
                                          compact: compact),
                                    if (index + (grid ? 2 : 1) < options.length)
                                      const SizedBox(height: AppSpace.s12),
                                  ],
                                ]);
                          }),
                        ]),
                  ),
                )),
              );
            })),
        bottomNavigationBar: SurveyActionFooter(
          label: 'Tiếp tục',
          loading: saving,
          onPressed: canContinue && !saving ? onContinue : null,
          onSkipQuestion: saving ? null : onSkipQuestion,
        ),
      );

  // Measure using the same typography and available text width as the cards.
  // A shared minimum aligns siblings while allowing scaled text to grow.
  double _choiceHeight(BuildContext context, double width,
      {required bool compact, required bool grid}) {
    final padding = compact ? AppSpace.s12 : AppSpace.s16;
    final gap = compact ? AppSpace.s8 : AppSpace.s16;
    final trailingGap = compact ? AppSpace.s8 : AppSpace.s12;
    final textWidth =
        (width - padding * 2 - AppDimensions.iconMedium * 2 - gap - trailingGap)
            .clamp(1.0, double.infinity);
    final typography = Theme.of(context).textTheme;
    double textHeight(String text, TextStyle? style, double availableWidth) {
      final painter = TextPainter(
          text: TextSpan(text: text, style: style),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          locale: Localizations.maybeLocaleOf(context))
        ..layout(maxWidth: availableWidth);
      final height = painter.height;
      painter.dispose();
      return height;
    }

    var height = grid ? 72.0 : (compact ? 56.0 : 80.0);
    for (var index = 0; index < options.length; index++) {
      final option = options[index];
      final availableWidth = grid && index == options.length - 1
          ? textWidth + width + AppSpace.s12
          : textWidth;
      var content = textHeight(
          option['title'] as String, typography.titleMedium, availableWidth);
      if (!(compact && step == 1) && option['subtitle'] is String) {
        content += AppSpace.s4 +
            textHeight(option['subtitle'] as String, typography.bodyMedium,
                availableWidth);
      }
      final needed = content.clamp(AppDimensions.iconMedium, double.infinity) +
          padding * 2;
      if (needed > height) height = needed;
    }
    return height;
  }

  Widget _choice(BuildContext context, int index, double minHeight,
      {bool compact = false}) {
    final option = options[index];
    final selected = index == selectedIndex;
    final colors = Theme.of(context).colorScheme;
    return Semantics(
        key: ValueKey('survey-choice-$index'),
        hint: compact && step == 1 ? option['subtitle'] as String? : null,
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
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Icon(option['icon'] as IconData,
                                  color: colors.primary,
                                  size: AppDimensions.iconMedium),
                              SizedBox(
                                  width: compact ? AppSpace.s8 : AppSpace.s16),
                              Expanded(
                                  child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                    Text(option['title'] as String,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium),
                                    if (!(compact && step == 1) &&
                                        option['subtitle'] is String) ...[
                                      const SizedBox(height: AppSpace.s4),
                                      Text(option['subtitle'] as String,
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodyMedium),
                                    ],
                                  ])),
                              SizedBox(
                                  width: compact ? AppSpace.s8 : AppSpace.s12),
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
