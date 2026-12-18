import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../shared/widgets/learn_hub.dart';
import '../../../shared/widgets/studydeck_logo_header.dart';
import '../../../services/learner_setup.dart';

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
    if (_setup.hasValidSession &&
        const {SetupStatus.survey, SetupStatus.ready}.contains(_setup.status)) {
      _setup.continueFromWelcome();
      context.go(
        _setup.status == SetupStatus.ready ? '/' : _setup.survey.resumePath,
      );
      return;
    }
    await context.push(
      widget.reauthenticate
          ? '/login?sheet=true&entry=expired'
          : '/login?sheet=true',
    );
    if (mounted && widget.reauthenticate && _setup.sessionExpired) {
      _setup.dismissExpired();
      context.go('/onboarding');
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: _setup,
        builder: (context, _) => _buildContent(context),
      );

  Widget _buildContent(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AppSpace.readingWidth),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final padding = AppSpace.pagePadding(
                  MediaQuery.sizeOf(context).width,
                );
                return SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: constraints.maxHeight,
                    ),
                    child: IntrinsicHeight(
                      child: Padding(
                        padding: EdgeInsets.all(padding),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Center(
                                child: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 2),
                                    decoration: BoxDecoration(
                                        color: AppColors.background,
                                        borderRadius:
                                            BorderRadius.circular(14)),
                                    child: const StudyDeckLogoHeader(
                                        height: 74, width: 212))),
                            const SizedBox(height: AppSpace.s16),
                            _flashcardIllustration(),
                            const SizedBox(height: AppSpace.s24),
                            Semantics(
                              header: true,
                              child: Text(
                                'Học tiếng Anh\ntheo cách của bạn',
                                style: theme.textTheme.displaySmall,
                                textAlign: TextAlign.center,
                              ),
                            ),
                            const SizedBox(height: AppSpace.s8),
                            Text(
                              'Xây dựng thói quen học mỗi ngày\nphù hợp mục tiêu và trình độ của bạn.',
                              style: theme.textTheme.bodyMedium,
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: AppSpace.s20),
                            const HubTile(
                              icon: Icons.style_outlined,
                              title: 'Ghi nhớ từ vựng hiệu quả',
                              description: 'Flashcards và ôn tập',
                              tint: LearnHub.sky,
                            ),
                            const SizedBox(height: 12),
                            const HubTile(
                              icon: Icons.track_changes_outlined,
                              title: 'Học theo mục tiêu',
                              description: 'IELTS, CEFR và tiếng Anh nền tảng',
                              tint: LearnHub.mint,
                            ),
                            const SizedBox(height: 12),
                            const HubTile(
                              icon: Icons.trending_up_rounded,
                              title: 'Theo dõi tiến độ',
                              description: 'Lưu lại hành trình học tập',
                              tint: LearnHub.gold,
                            ),
                            const SizedBox(height: 20),
                            HubAction('Bắt đầu ngay', onPressed: _openLogin),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _flashcardIllustration() {
    final type = Theme.of(context).textTheme;
    final shape = BorderRadius.circular(AppRadius.button);
    return ExcludeSemantics(
      child: Center(
        child: SizedBox(
          width: 210,
          height: 172,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: 48,
                top: 16,
                child: Transform.rotate(
                  angle: .22,
                  child: Container(
                    width: 128,
                    height: 140,
                    decoration: LearnHub.surface(context, color: LearnHub.sky),
                  ),
                ),
              ),
              Positioned(
                left: 30,
                top: 12,
                child: Transform.rotate(
                  angle: -.20,
                  child: Container(
                    width: 132,
                    height: 144,
                    decoration:
                        LearnHub.surface(context, color: LearnHub.peach),
                  ),
                ),
              ),
              Positioned(
                left: 44,
                top: 12,
                child: Container(
                  width: 132,
                  height: 144,
                  padding: const EdgeInsets.all(AppSpace.s12),
                  decoration: LearnHub.surface(context),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpace.s8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: LearnHub.sky,
                            borderRadius: BorderRadius.circular(
                              AppRadius.small,
                            ),
                          ),
                          child: Text(
                            'A1',
                            style: type.labelSmall!.copyWith(
                              color: LearnHub.ink,
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: Center(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text('Achieve', style: type.titleLarge),
                                Text('Đạt được', style: type.bodySmall),
                              ],
                            ),
                          ),
                        ),
                      ),
                      Center(
                        child: Container(
                          width: 62,
                          height: 4,
                          alignment: Alignment.centerLeft,
                          decoration: BoxDecoration(
                            color: LearnHub.sky,
                            borderRadius: shape,
                          ),
                          child: Container(
                            width: 37,
                            decoration: BoxDecoration(
                              color: LearnHub.ink,
                              borderRadius: shape,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const Positioned(
                right: 0,
                top: 0,
                child: CircleAvatar(
                  radius: AppDimensions.iconContainerSmall / 2,
                  backgroundColor: LearnHub.mint,
                  child: Icon(
                    Icons.check_rounded,
                    color: LearnHub.ink,
                    size: AppDimensions.iconSmall,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
