import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../services/survey_service.dart';
import '../../../shared/widgets/design_system.dart';
import '../../../shared/widgets/survey_step_layout.dart';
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
    if (_saving) return;
    if (GoRouterState.of(context).uri.queryParameters['edit'] == 'true') {
      if (context.canPop()) {
        context.pop();
      } else {
        context.go(SurveyStep.resultPath);
      }
    } else if (widget.step == SurveyStep.goal) {
      ref.read(onboardingSetupProvider).returnToWelcome();
      context.go('/onboarding');
    } else {
      context.go(widget.step.index == 0
          ? '/onboarding'
          : SurveyStep.values[widget.step.index - 1].path);
    }
  }

  Future<void> _advance() async {
    if (_saving) return;
    final survey = ref.read(onboardingSurveyProvider);
    final setup = ref.read(onboardingSetupProvider);
    final owner = setup.accountId;
    if (owner == null) return;
    if (survey.draft?.validAnswer(widget.step) != true) return;
    setState(() => _saving = true);
    try {
      await survey.confirmQuestion(widget.step);
      if (!mounted || setup.accountId != owner) return;
      await ref.read(onboardingControllerProvider.notifier).load();
      if (!mounted || setup.accountId != owner) return;
      if (!mounted) return;
      final edit =
          GoRouterState.of(context).uri.queryParameters['edit'] == 'true';
      if (edit) {
        if (context.canPop()) {
          context.pop();
        } else {
          context.go(SurveyStep.resultPath);
        }
      } else if (widget.step == SurveyStep.values.last) {
        if (survey.draft?.hasAnswers != true) {
          await setup.submitSurvey();
        } else {
          context.go(SurveyStep.resultPath);
        }
      } else {
        context.go(SurveyStep.values[widget.step.index + 1].path);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _skipSurvey() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await ref.read(onboardingSetupProvider).skipSurvey();
    } finally {
      if (mounted) setState(() => _saving = false);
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
    final valid = draft?.validAnswer(widget.step) == true;
    final completedSteps = <int>{};
    for (final step in SurveyStep.values) {
      if (draft?.resolved(step) == true) {
        completedSteps.add(step.index + 1);
      }
    }
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: state.when(
        loading: () => const Scaffold(
            body: SafeArea(child: LoadingState(message: 'Đang mở khảo sát…'))),
        error: (_, __) => Scaffold(
            body: SafeArea(
                child: ErrorState(
          title: 'Chưa tải được khảo sát',
          message: 'Không thể mở khảo sát. Vui lòng thử lại.',
          onRetry: () => ref.read(onboardingControllerProvider.notifier).load(),
        ))),
        data: (_) => SurveyStepLayout(
          step: widget.step.index + 1,
          title: question.title,
          description: question.description,
          options: [
            for (var index = 0; index < question.options.length; index++)
              {
                'title': question.labelFor(question.options[index]),
                'subtitle': _subtitles[widget.step]![index],
                'icon': _icons[widget.step]![index],
              }
          ],
          selectedIndex: valid ? question.options.indexOf(selected.single) : -1,
          saving: _saving,
          canContinue: valid && !_saving,
          completedSteps: completedSteps,
          onBack: _back,
          onChanged: (index) => _select(question, question.options[index]),
          onContinue: () => _advance(),
          onSkipSurvey: _skipSurvey,
          notice: widget.step == SurveyStep.time &&
                  draft?.unavailableStudyTime == true
              ? 'Mốc 60 phút không còn khả dụng. Bạn chọn lại thời lượng nhé.'
              : null,
        ),
      ),
    );
  }

  static const _icons = <SurveyStep, List<IconData>>{
    SurveyStep.goal: [
      Icons.work_outline,
      Icons.school_outlined,
      Icons.flight_takeoff_outlined,
      Icons.chat_bubble_outline,
      Icons.psychology_outlined
    ],
    SurveyStep.level: [
      Icons.psychology_alt_outlined,
      Icons.translate_outlined,
      Icons.chat_bubble_outline_sharp,
      Icons.language_outlined
    ],
    SurveyStep.time: [
      Icons.hourglass_empty_outlined,
      Icons.access_time_outlined,
      Icons.timer_outlined,
      Icons.alarm_outlined
    ],
    SurveyStep.priority: [
      Icons.style_outlined,
      Icons.menu_book_outlined,
      Icons.headphones_rounded,
      Icons.mic_none_rounded,
      Icons.auto_stories_outlined,
      Icons.edit_note_rounded,
      Icons.help_outline_rounded
    ],
  };
  static const _subtitles = <SurveyStep, List<String?>>{
    SurveyStep.goal: [
      "Phỏng vấn, giao tiếp công sở, email, đàm phán",
      "IELTS, TOEIC, TOEFL, VSTEP",
      "Tự tin giao tiếp tại sân bay, khách sạn, nhà hàng",
      "Tự tin trò chuyện với bạn bè quốc tế, xem phim",
      "Học thêm một ngôn ngữ để mở rộng tư duy"
    ],
    SurveyStep.level: [
      "Chưa từng học hoặc quên gần hết.",
      "Có thể hiểu những câu rất đơn giản.",
      "Hiểu và phản hồi được trong tình huống quen thuộc.",
      "Sử dụng tiếng Anh khá linh hoạt và trôi chảy."
    ],
    SurveyStep.time: ["Nhẹ nhàng", "Vừa sức", "Nghiêm túc", "Cấp tốc"],
    SurveyStep.priority: [null, null, null, null, null, null, null],
  };
}
