import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../services/survey_service.dart';
import '../../../shared/widgets/design_system.dart';
import '../../../shared/widgets/survey_progress_header.dart';
import '../application/onboarding_controller.dart';
import '../domain/onboarding_questions.dart';

class SurveyQuestionScreen extends ConsumerStatefulWidget {
  const SurveyQuestionScreen({super.key, required this.step});
  final SurveyStep step;
  @override
  ConsumerState<SurveyQuestionScreen> createState() =>
      _SurveyQuestionScreenState();
}

class _SurveyQuestionScreenState extends ConsumerState<SurveyQuestionScreen> {
  bool _saving = false;
  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (mounted) ref.read(onboardingControllerProvider.notifier).load();
    });
  }

  Future<void> _select(OnboardingQuestion question, String option) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await ref
          .read(onboardingControllerProvider.notifier)
          .select(question, option);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: const Text('Chưa lưu được lựa chọn. Vui lòng thử lại.'),
          action: SnackBarAction(
              label: 'Thử lại', onPressed: () => _select(question, option)),
        ));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(widget.step.index == 0
          ? '/onboarding'
          : SurveyStep.values[widget.step.index - 1].path);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(onboardingControllerProvider);
    final draft = state.asData?.value;
    final question = OnboardingQuestion.forStep(widget.step,
        goal: draft?.answers[SurveyStep.goal]?.title);
    final selected =
        OnboardingQuestion.selections(draft?.answers[widget.step]?.title);
    final valid =
        selected.isNotEmpty && selected.every(question.options.contains);
    final completedSteps = <int>{};
    for (final step in SurveyStep.values) {
      final answers =
          OnboardingQuestion.selections(draft?.answers[step]?.title);
      final options = OnboardingQuestion.forStep(step,
              goal: draft?.answers[SurveyStep.goal]?.title)
          .options;
      if (answers.isNotEmpty && answers.every(options.contains)) {
        completedSteps.add(step.index + 1);
      }
    }
    final padding = AppSpacing.pagePadding(MediaQuery.sizeOf(context).width);
    return Scaffold(
      bottomNavigationBar: SafeArea(
          top: false,
          child: Center(
              heightFactor: 1,
              child: ConstrainedBox(
                  constraints:
                      const BoxConstraints(maxWidth: AppSpacing.readingWidth),
                  child: Padding(
                      padding: EdgeInsets.fromLTRB(padding, 12, padding, 16),
                      child: SizedBox(
                          width: double.infinity,
                          child: PrimaryButton(
                            label: _saving
                                ? 'Đang lưu…'
                                : widget.step == SurveyStep.values.last
                                    ? 'Hoàn thành khảo sát'
                                    : 'Tiếp tục',
                            loading: _saving,
                            icon: Icons.arrow_forward_rounded,
                            onPressed: valid && !_saving
                                ? () {
                                    final edit = GoRouterState.of(context)
                                            .uri
                                            .queryParameters['edit'] ==
                                        'true';
                                    if (edit &&
                                        draft?.complete == true &&
                                        context.canPop()) {
                                      context.pop();
                                    } else {
                                      context.push(widget.step.index ==
                                              SurveyStep.values.length - 1
                                          ? SurveyStep.resultPath
                                          : SurveyStep
                                              .values[widget.step.index + 1]
                                              .path);
                                    }
                                  }
                                : null,
                          )))))),
      body: SafeArea(
          bottom: false,
          child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints:
                    const BoxConstraints(maxWidth: AppSpacing.readingWidth),
                child: state.when(
                  loading: () => const LoadingState(
                      message: 'Đang khôi phục câu trả lời…'),
                  error: (_, __) => ErrorState(
                      title: 'Chưa tải được khảo sát',
                      message: 'Câu trả lời đã lưu vẫn được giữ trên thiết bị.',
                      onRetry: () => ref
                          .read(onboardingControllerProvider.notifier)
                          .load()),
                  data: (_) => SingleChildScrollView(
                      padding: EdgeInsets.all(padding),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SurveyProgressHeader(
                                currentStep: widget.step.index + 1,
                                totalSteps: 6,
                                completedSteps: completedSteps,
                                label: question.label,
                                onBack: _back),
                            const SizedBox(height: AppSpacing.s20),
                            Align(
                                alignment: Alignment.centerLeft,
                                child: AppIconBadge(icon: _stepIcon)),
                            const SizedBox(height: AppSpacing.s12),
                            Semantics(
                                header: true,
                                child: Text(question.title,
                                    style: Theme.of(context)
                                        .textTheme
                                        .headlineMedium)),
                            const SizedBox(height: AppSpacing.s8),
                            Text(question.description,
                                style: Theme.of(context).textTheme.bodyMedium),
                            const SizedBox(height: AppSpacing.s24),
                            for (var index = 0;
                                index < question.options.length;
                                index++) ...[
                              SelectionCard(
                                  key: ValueKey('survey-choice-$index'),
                                  title: question.options[index],
                                  subtitle: _subtitle(widget.step, index),
                                  icon: _icon(widget.step, index),
                                  iconLabel: switch (widget.step) {
                                    SurveyStep.level =>
                                      question.options[index] == 'Chưa xác định'
                                          ? '?'
                                          : question.options[index],
                                    SurveyStep.target => question.options[index]
                                        .replaceFirst('IELTS ', ''),
                                    SurveyStep.time =>
                                      question.options[index].split(' ').first,
                                    _ => null,
                                  },
                                  area: widget.step == SurveyStep.skills
                                      ? LearningArea.values[index]
                                      : null,
                                  multiple: question.multiple,
                                  selected: selected
                                      .contains(question.options[index]),
                                  onPressed: _saving
                                      ? null
                                      : () => _select(
                                          question, question.options[index])),
                              const SizedBox(height: AppSpacing.s8),
                            ],
                          ])),
                ),
              ))),
    );
  }

  IconData get _stepIcon => switch (widget.step) {
        SurveyStep.goal => Icons.my_location_outlined,
        SurveyStep.level => Icons.school_outlined,
        SurveyStep.target => Icons.flag_outlined,
        SurveyStep.skills => Icons.trending_up_rounded,
        SurveyStep.time => Icons.schedule_rounded,
        SurveyStep.preferences => Icons.auto_stories_outlined,
      };

  String? _subtitle(SurveyStep step, int index) => switch (step) {
        SurveyStep.goal => const [
            'Luyện bốn kỹ năng theo mục tiêu band điểm',
            'Tự tin trong những cuộc trò chuyện hằng ngày',
            'Sử dụng tiếng Anh trong môi trường làm việc',
            'Chuẩn bị tiếng Anh cho hành trình học tập',
            'Xây dựng nền tảng và phát triển lâu dài'
          ][index],
        SurveyStep.level => const [
            'Mới bắt đầu',
            'Cơ bản',
            'Trung cấp',
            'Trên trung cấp',
            'Nâng cao',
            'Thành thạo',
            'Tôi chưa biết trình độ hiện tại của mình'
          ][index],
        _ => null,
      };

  IconData _icon(SurveyStep step, int index) => switch (step) {
        SurveyStep.goal => const [
            Icons.school_outlined,
            Icons.chat_bubble_outline,
            Icons.work_outline,
            Icons.flight_takeoff_rounded,
            Icons.trending_up_rounded
          ][index],
        SurveyStep.skills => const [
            Icons.style_outlined,
            Icons.menu_book_outlined,
            Icons.headphones_rounded,
            Icons.auto_stories_outlined,
            Icons.edit_note_rounded,
            Icons.mic_none_rounded
          ][index],
        SurveyStep.time => Icons.schedule_rounded,
        SurveyStep.preferences => const [
            Icons.style_outlined,
            Icons.quiz_outlined,
            Icons.forum_outlined,
            Icons.menu_book_outlined
          ][index],
        _ => Icons.stairs_outlined,
      };
}
