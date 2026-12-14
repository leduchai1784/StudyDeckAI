import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../services/learner_setup.dart';
import '../../../services/survey_service.dart';
import '../../../shared/widgets/survey_progress_header.dart';
import '../../../shared/widgets/custom_button.dart';
import '../../../app/theme.dart';

class SurveySummaryScreen extends StatefulWidget {
  const SurveySummaryScreen({super.key});

  @override
  State<SurveySummaryScreen> createState() => _SurveySummaryScreenState();
}

class _SurveySummaryScreenState extends State<SurveySummaryScreen> {
  final _setup = LearnerSetup.instance;

  Future<void> _continue() async {
    if (_setup.status == SetupStatus.guest) {
      if (GoRouter.of(context).routeInformationProvider.value.uri.path ==
          '/login') {
        return;
      }
      context.push('/login?sheet=true&entry=survey');
    } else {
      await _setup.submitSurvey();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final draft = _setup.survey.draft;
    const labels = {
      SurveyStep.goal: 'Mục tiêu học tập',
      SurveyStep.level: 'Trình độ tự đánh giá',
      SurveyStep.time: 'Thời gian học mỗi ngày',
      SurveyStep.referral: 'Bạn biết đến StudyDeck AI qua',
    };
    return Scaffold(
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AppSpace.readingWidth),
            child: SingleChildScrollView(
              padding: EdgeInsets.all(
                  AppSpace.pagePadding(MediaQuery.sizeOf(context).width)),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SurveyProgressHeader(currentStep: 4),
                    const SizedBox(height: AppSpace.s24),
                    Text('Kết quả khảo sát của bạn',
                        style: theme.textTheme.headlineMedium),
                    const SizedBox(height: AppSpace.s8),
                    Text(
                      'Mục tiêu, trình độ tự đánh giá và thời gian học sẽ được dùng để cá nhân hóa lộ trình của bạn.',
                      style: theme.textTheme.bodyMedium,
                    ),
                    const SizedBox(height: AppSpace.s16),
                    for (final step in SurveyStep.values)
                      if (draft?.answers[step] case final answer?)
                        Padding(
                            padding: const EdgeInsets.only(top: AppSpace.s12),
                            child: Card(
                                child: ListTile(
                              leading: Text(answer.icon,
                                  style: theme.textTheme.titleLarge),
                              title: Text(labels[step]!,
                                  style: theme.textTheme.titleMedium),
                              subtitle: Text(answer.title,
                                  style: theme.textTheme.bodyMedium),
                              trailing: const Icon(Icons.edit_outlined),
                              onTap: () async {
                                await context.push('${step.path}?edit=true');
                                if (mounted) setState(() {});
                              },
                            ))),
                    if (draft?.studyMinutes case final minutes?) ...[
                      const SizedBox(height: AppSpace.s12),
                      Text(
                        'Gợi ý ban đầu theo thời gian bạn chọn: ${minutes < 15 ? 1 : minutes < 30 ? 2 : 3} bài/ngày. Đây chưa phải kế hoạch do AI tạo.',
                        style: theme.textTheme.bodyMedium,
                      ),
                    ],
                    const SizedBox(height: AppSpace.s24),
                    CustomButton(
                      onPressed: draft?.complete == true ? _continue : null,
                      label: 'Lưu lộ trình và bắt đầu học',
                    ),
                    if (_setup.status == SetupStatus.guest) ...[
                      const SizedBox(height: AppSpace.s8),
                      Text(
                        'Tạo tài khoản để lưu lộ trình và đồng bộ tiến độ học tập của bạn.',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium,
                      ),
                    ],
                  ]),
            ),
          ),
        ),
      ),
    );
  }
}
