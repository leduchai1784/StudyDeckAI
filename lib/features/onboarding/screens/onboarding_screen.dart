import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../services/learner_setup.dart';
import '../../../shared/widgets/design_system.dart';
import '../../../shared/widgets/studydeck_logo_header.dart';
import '../../../shared/widgets/studydeck_policy.dart';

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
    final type = Theme.of(context).textTheme;
    final colors = AppColors.of(context);
    return Scaffold(
        body: SafeArea(
            child: Center(
                child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: AppSpacing.readingWidth),
      child: SingleChildScrollView(
          padding: EdgeInsets.all(
              AppSpacing.pagePadding(MediaQuery.sizeOf(context).width)),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const SizedBox(height: AppSpacing.s16),
            const Center(
                child: StudyDeckHeaderBadge(iconSize: AppDimensions.logo)),
            const SizedBox(height: AppSpacing.s8),
            Text('Học tiếng Anh thông minh',
                textAlign: TextAlign.center, style: type.bodySmall),
            const SizedBox(height: AppSpacing.s32),
            const _WelcomeIllustration(),
            const SizedBox(height: AppSpacing.s24),
            Semantics(
                header: true,
                child: Text('Chào mừng bạn!',
                    textAlign: TextAlign.center, style: type.headlineSmall)),
            const SizedBox(height: AppSpacing.s8),
            Text('Chinh phục tiếng Anh theo mục tiêu và nhịp học của bạn.',
                textAlign: TextAlign.center, style: type.bodyMedium),
            const SizedBox(height: AppSpacing.s12),
            Wrap(
                alignment: WrapAlignment.center,
                spacing: AppSpacing.s8,
                runSpacing: AppSpacing.s8,
                children: [
                  for (final label in ['IELTS', 'CEFR A1–C2'])
                    Chip(
                        label: Text(label),
                        backgroundColor: colors.primaryContainer,
                        side: BorderSide.none),
                ]),
            const SizedBox(height: AppSpacing.s24),
            GoogleSignInButton(onPressed: _openLogin),
            const SizedBox(height: AppSpacing.s12),
            PrimaryButton(
                label: 'Khám phá lộ trình học',
                icon: Icons.arrow_forward_rounded,
                onPressed: () => context.push(_setup.survey.resumePath)),
            const SizedBox(height: AppSpacing.s12),
            Text('Bạn có thể khám phá trước khi đăng nhập.',
                textAlign: TextAlign.center, style: type.bodySmall),
            const SizedBox(height: AppSpacing.s20),
            Wrap(
                alignment: WrapAlignment.center,
                spacing: AppSpacing.s8,
                children: [
                  for (final policy in StudyDeckPolicy.values)
                    TextButton(
                        onPressed: () => policy.show(context),
                        child: Text(policy.label)),
                ]),
          ])),
    ))));
  }
}

/// Original Flutter illustration; no external artwork or generated content.
class _WelcomeIllustration extends StatelessWidget {
  const _WelcomeIllustration();
  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return ExcludeSemantics(
        child: SizedBox(
            height: 176,
            child: Center(
                child: SizedBox(
                    width: 176,
                    height: 160,
                    child: Stack(alignment: Alignment.center, children: [
                      Container(
                          width: 160,
                          height: 144,
                          decoration: BoxDecoration(
                              color: colors.primaryContainer,
                              shape: BoxShape.circle)),
                      Transform.rotate(
                          angle: -.2,
                          child: Container(
                              width: 100,
                              height: 126,
                              decoration: BoxDecoration(
                                  color: colors.primary.withValues(alpha: .35),
                                  borderRadius: BorderRadius.circular(20)))),
                      Transform.rotate(
                          angle: .14,
                          child: Container(
                              width: 100,
                              height: 126,
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                  color: colors.primary,
                                  borderRadius: BorderRadius.circular(20)),
                              child: Column(children: [
                                Expanded(
                                    child: Container(
                                        alignment: Alignment.center,
                                        decoration: BoxDecoration(
                                            color: colors.surface,
                                            borderRadius:
                                                BorderRadius.circular(12)),
                                        child: Text('Aa',
                                            style: Theme.of(context)
                                                .textTheme
                                                .headlineLarge
                                                ?.copyWith(
                                                    color: colors.primary)))),
                                const SizedBox(height: 12),
                                Container(
                                    height: 4,
                                    decoration: BoxDecoration(
                                        color: colors.onPrimary,
                                        borderRadius:
                                            BorderRadius.circular(4))),
                                const SizedBox(height: 6),
                                Align(
                                    alignment: Alignment.centerLeft,
                                    child: Container(
                                        width: 44,
                                        height: 4,
                                        decoration: BoxDecoration(
                                            color: colors.onPrimary
                                                .withValues(alpha: .6),
                                            borderRadius:
                                                BorderRadius.circular(4)))),
                              ]))),
                      Positioned(
                          right: 0,
                          bottom: 6,
                          child: Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                  color: colors.surface,
                                  shape: BoxShape.circle),
                              child: Icon(Icons.check_circle,
                                  color: LearningArea.vocabulary
                                      .foregroundFor(context),
                                  size: 36))),
                    ])))));
  }
}
