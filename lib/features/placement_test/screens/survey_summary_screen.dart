import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../services/learner_setup.dart';
import '../../../services/survey_service.dart';
import '../../../shared/widgets/survey_progress_header.dart';
import '../../../app/theme.dart';

import '../../../shared/widgets/survey_action_footer.dart';

class SurveySummaryScreen extends StatefulWidget {
  const SurveySummaryScreen({super.key, this.setup});
  final LearnerSetup? setup;

  @override
  State<SurveySummaryScreen> createState() => _SurveySummaryScreenState();
}

class _SurveySummaryScreenState extends State<SurveySummaryScreen> {
  late final _setup = widget.setup ?? LearnerSetup.instance;
  bool _submitting = false;

  Future<void> _continue() async {
    if (_submitting ||
        (_setup.status != SetupStatus.claimDraft &&
            _setup.survey.draft?.complete != true)) {
      return;
    }
    setState(() => _submitting = true);
    try {
      if (_setup.status == SetupStatus.claimDraft) {
        final router = GoRouter.of(context);
        final draftId = _setup.survey.guestDraft?.id;
        await _setup.resolveGuestDraft(useDraft: true);
        if (_setup.hasValidSession &&
            _setup.status == SetupStatus.survey &&
            _setup.survey.draft?.id == draftId) {
          router.go(_setup.survey.resumePath);
        }
      } else if (_setup.status == SetupStatus.guest) {
        if (GoRouter.of(context).routeInformationProvider.value.uri.path !=
            '/login') {
          context.push('/login?sheet=true&entry=survey');
        }
      } else if (_setup.hasValidSession) {
        await _setup.submitSurvey();
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: _setup,
      builder: (context, _) {
        final theme = Theme.of(context);
        final reviewingGuest = _setup.status == SetupStatus.claimDraft;
        final draft =
            reviewingGuest ? _setup.survey.guestDraft : _setup.survey.draft;
        const labels = {
          SurveyStep.goal: 'Mục tiêu học tập',
          SurveyStep.level: 'Trình độ tự đánh giá',
          SurveyStep.time: 'Thời gian học mỗi ngày',
          SurveyStep.priority: 'Ưu tiên luyện tập',
        };
        return Scaffold(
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
                            currentStep: SurveyStep.values.length,
                            totalSteps: SurveyStep.values.length,
                            completedSteps: {
                              for (final step in SurveyStep.values)
                                if (draft?.validAnswer(step) == true)
                                  step.index + 1,
                            },
                            label: 'Hoàn tất',
                            onBack: () {
                              if (reviewingGuest) {
                                _setup.resolveGuestDraft(useDraft: false);
                              } else if (context.canPop()) {
                                context.pop();
                              } else {
                                context.go(SurveyStep.values.last.path);
                              }
                            }),
                        const SizedBox(height: AppSpace.s24),
                        Text('Kết quả khảo sát của bạn',
                            style: theme.textTheme.headlineMedium),
                        const SizedBox(height: AppSpace.s8),
                        Text(
                            'Mục tiêu, trình độ tự đánh giá và thời gian học sẽ được dùng để cá nhân hóa lộ trình của bạn.',
                            style: theme.textTheme.bodyMedium),
                        const SizedBox(height: AppSpace.s16),
                        for (final step in SurveyStep.values)
                          Padding(
                              padding: const EdgeInsets.only(top: AppSpace.s12),
                              child: Card(
                                  child: ListTile(
                                title: Text(labels[step]!,
                                    style: theme.textTheme.titleMedium),
                                subtitle: Text(
                                    '${draft?.displayAnswer(step) ?? 'Chưa chọn'}${draft?.validAnswer(step) == true ? '' : '\nCần chọn lại'}',
                                    style: theme.textTheme.bodyMedium),
                                trailing: Icon(Icons.edit_outlined,
                                    semanticLabel: 'Sửa ${labels[step]}'),
                                onTap: _submitting
                                    ? null
                                    : () async {
                                        if (reviewingGuest) {
                                          final router = GoRouter.of(context);
                                          final draftId = draft?.id;
                                          await _setup.resolveGuestDraft(
                                              useDraft: true, submit: false);
                                          if (!_setup.hasValidSession ||
                                              _setup.status !=
                                                  SetupStatus.survey ||
                                              _setup.survey.draft?.id !=
                                                  draftId) {
                                            return;
                                          }
                                          router.go('${step.path}?edit=true');
                                          return;
                                        }
                                        await context
                                            .push('${step.path}?edit=true');
                                        if (mounted) setState(() {});
                                      },
                              ))),
                        const SizedBox(height: AppSpace.s24),
                        if (draft?.practicePriority != null) ...[
                          Text(
                              'Ưu tiên luyện tập chưa đồng bộ. Lựa chọn được giữ trên thiết bị cho đến khi lưu thành công.',
                              style: theme.textTheme.bodySmall),
                          const SizedBox(height: AppSpace.s12),
                        ],
                        if (draft?.complete != true)
                          const Text(
                              'Bạn cần hoàn tất các lựa chọn trước khi lưu.'),
                        if (_setup.oauthError case final error?)
                          Semantics(
                              liveRegion: true,
                              child: Text(error,
                                  style: TextStyle(
                                      color: theme.colorScheme.error))),
                        if (_setup.status == SetupStatus.guest) ...[
                          const SizedBox(height: AppSpace.s16),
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
          bottomNavigationBar: SurveyActionFooter(
            label: reviewingGuest && draft?.complete != true
                ? 'Tiếp tục khảo sát'
                : 'Hoàn thành khảo sát',
            loading: _submitting && _setup.hasValidSession,
            onPressed:
                (draft?.complete == true || reviewingGuest) && !_submitting
                    ? _continue
                    : null,
          ),
        );
      });
}
