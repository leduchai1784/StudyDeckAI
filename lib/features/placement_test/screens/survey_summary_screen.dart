import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../services/learner_setup.dart';
import '../../../services/survey_service.dart';
import '../../../shared/widgets/survey_progress_header.dart';
import '../../../shared/widgets/survey_action_footer.dart';
import '../../../app/theme.dart';

class SurveySummaryScreen extends StatefulWidget {
  const SurveySummaryScreen({super.key, this.setup});
  final LearnerSetup? setup;
  @override
  State<SurveySummaryScreen> createState() => _SurveySummaryScreenState();
}

class _SurveySummaryScreenState extends State<SurveySummaryScreen> {
  LearnerSetup get _setup => widget.setup ?? LearnerSetup.instance;
  bool _submitting = false;
  void _back() {
    if (_submitting) return;
    context.go(SurveyStep.priority.path);
  }

  Future<void> _continue() async {
    if (_submitting ||
        !_setup.hasValidSession ||
        _setup.survey.draft?.complete != true ||
        _setup.survey.draft?.hasAnswers != true) {
      return;
    }
    setState(() => _submitting = true);
    try {
      await _setup.submitSurvey();
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: _setup,
      builder: (context, _) {
        final theme = Theme.of(context);
        final draft = _setup.survey.draft;
        const labels = {
          SurveyStep.goal: 'Mục tiêu học tập',
          SurveyStep.level: 'Trình độ tự đánh giá',
          SurveyStep.time: 'Thời gian học mỗi ngày',
          SurveyStep.priority: 'Ưu tiên luyện tập',
        };
        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) _back();
          },
          child: Scaffold(
            body: SafeArea(
                child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints:
                    const BoxConstraints(maxWidth: AppSpace.readingWidth),
                child: SingleChildScrollView(
                  padding: EdgeInsets.all(
                      AppSpace.pagePadding(MediaQuery.sizeOf(context).width)),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SurveyProgressHeader(
                            backEnabled: !_submitting,
                            currentStep: 4,
                            completedSteps: {
                              for (final step in SurveyStep.values)
                                if (draft?.resolved(step) == true)
                                  step.index + 1,
                            },
                            onBack: _back),
                        const SizedBox(height: AppSpace.s24),
                        Text('Xem lại câu trả lời',
                            style: theme.textTheme.headlineMedium),
                        const SizedBox(height: AppSpace.s8),
                        Text(
                            'Bạn có thể sửa câu trả lời trước khi hoàn tất. Trình độ bạn chọn là tự đánh giá.',
                            style: theme.textTheme.bodyMedium),
                        for (final step in SurveyStep.values)
                          if (draft?.validAnswer(step) == true)
                            Padding(
                                padding:
                                    const EdgeInsets.only(top: AppSpace.s12),
                                child: Card(
                                    child: ListTile(
                                  title: Text(labels[step]!,
                                      style: theme.textTheme.titleMedium),
                                  subtitle: Text(draft!.displayAnswer(step)!,
                                      style: theme.textTheme.bodyMedium),
                                  trailing: Icon(Icons.edit_outlined,
                                      semanticLabel: 'Sửa ${labels[step]}'),
                                  onTap: _submitting
                                      ? null
                                      : () async {
                                          await context
                                              .push('${step.path}?edit=true');
                                          if (mounted) setState(() {});
                                        },
                                ))),
                        const SizedBox(height: AppSpace.s24),
                        Text(
                            'Câu trả lời chỉ được lưu khi bạn hoàn tất khảo sát. Khảo sát chưa tạo lộ trình học.',
                            style: theme.textTheme.bodySmall),
                      ]),
                ),
              ),
            )),
            bottomNavigationBar: SurveyActionFooter(
                label: 'Hoàn tất khảo sát',
                loading: _submitting,
                onPressed: !_submitting &&
                        draft?.complete == true &&
                        draft?.hasAnswers == true
                    ? _continue
                    : null),
          ),
        );
      });
}
