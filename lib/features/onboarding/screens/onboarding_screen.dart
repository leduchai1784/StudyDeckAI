import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../app/theme.dart';
import '../../../services/learner_setup.dart';
import '../../../services/survey_service.dart';
import '../../../shared/widgets/stitch_bento_card.dart';
import '../../../shared/widgets/studydeck_logo_header.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key, this.reauthenticate = false});

  final bool reauthenticate;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _setup = LearnerSetup.instance;

  @override
  void initState() {
    super.initState();
    if (widget.reauthenticate) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _openLogin());
    }
  }

  Future<void> _openLogin() async {
    if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
    await context.push(widget.reauthenticate
        ? '/login?sheet=true&entry=expired'
        : '/login?sheet=true');
    if (mounted && widget.reauthenticate && _setup.sessionExpired) {
      _setup.dismissExpired();
      context.go('/onboarding');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
        body: SafeArea(
            child: LayoutBuilder(
                builder: (context, constraints) => SingleChildScrollView(
                    child: Center(
                        child: ConstrainedBox(
                            constraints: const BoxConstraints(
                                maxWidth: AppSpace.readingWidth),
                            child: Padding(
                                padding: EdgeInsets.all(
                                    AppSpace.pagePadding(constraints.maxWidth)),
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      const SizedBox(height: AppSpace.s24),
                                      const Center(
                                          child: StudyDeckHeaderBadge(
                                              iconSize: 32)),
                                      const SizedBox(height: AppSpace.s32),
                                      Semantics(
                                          header: true,
                                          child: Text(
                                              'Học tiếng Anh thông minh với AI',
                                              style:
                                                  theme.textTheme.displayMedium,
                                              textAlign: TextAlign.center)),
                                      const SizedBox(height: AppSpace.s16),
                                      const Text(
                                          'Bắt đầu từ mục tiêu của bạn. Luyện tập từng ngày, lưu lại những gì đã học.',
                                          textAlign: TextAlign.center),
                                      const SizedBox(height: AppSpace.s32),
                                      const StitchBentoCard(
                                          icon: Icons.style_outlined,
                                          title: 'Flashcards thông minh',
                                          description:
                                              'Từ vựng, bộ thẻ cá nhân và lịch ôn tập.',
                                          iconBackgroundColor:
                                              AppTheme.chipIndigoBg,
                                          iconColor: AppTheme.primary),
                                      const StitchBentoCard(
                                          icon: Icons.tune_rounded,
                                          title: 'Học theo mục tiêu',
                                          description:
                                              'Chọn mục tiêu và thời gian phù hợp với bạn.',
                                          iconBackgroundColor:
                                              AppTheme.tintGreenBg,
                                          iconColor: AppTheme.tintGreenText),
                                      const StitchBentoCard(
                                          icon: Icons.auto_awesome_outlined,
                                          title: 'AI Tutor & Learning Agent',
                                          description:
                                              'Các công cụ AI đang được phát triển.',
                                          status: 'Chưa khả dụng',
                                          iconBackgroundColor:
                                              AppTheme.tintPurpleBg,
                                          iconColor: AppTheme.tintPurpleText),
                                      const SizedBox(height: AppSpace.s24),
                                      FilledButton(
                                          onPressed: () => context.push(
                                              _setup.survey.draft?.complete ==
                                                      true
                                                  ? SurveyStep.goal.path
                                                  : _setup.survey.resumePath),
                                          child: const Text('Bắt đầu ngay')),
                                      const SizedBox(height: AppSpace.s8),
                                      Wrap(
                                          alignment: WrapAlignment.center,
                                          crossAxisAlignment:
                                              WrapCrossAlignment.center,
                                          children: [
                                            const Text('Đã có tài khoản?'),
                                            TextButton(
                                                onPressed: _openLogin,
                                                child: const Text('Đăng nhập'))
                                          ]),
                                      const SizedBox(height: AppSpace.s16),
                                    ]))))))));
  }
}
