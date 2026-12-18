import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../app/theme.dart';
import '../../../services/learner_setup.dart';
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
    if (_setup.awaitingWelcomeContinue) {
      _setup.continueFromWelcome();
      context.go(
          _setup.status == SetupStatus.ready ? '/' : _setup.survey.resumePath);
      return;
    }
    await context.push(widget.reauthenticate
        ? '/login?sheet=true&entry=expired'
        : '/login?sheet=true');
    if (mounted && widget.reauthenticate && _setup.sessionExpired) {
      _setup.dismissExpired();
      context.go('/onboarding');
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: _setup, builder: (context, _) => _buildContent(context));

  Widget _buildContent(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AppSpace.readingWidth),
            child: LayoutBuilder(builder: (context, constraints) {
              final padding =
                  AppSpace.pagePadding(MediaQuery.sizeOf(context).width);
              return SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                  child: IntrinsicHeight(
                      child: Padding(
                    padding: EdgeInsets.all(padding),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Center(
                            child: StudyDeckHeaderBadge(
                                iconSize: AppDimensions.logo)),
                        const SizedBox(height: AppSpace.s16),
                        _flashcardIllustration(),
                        const SizedBox(height: AppSpace.s24),
                        Semantics(
                            header: true,
                            child: Text(
                              'Học tiếng Anh\ntheo cách của bạn',
                              style: theme.textTheme.displaySmall,
                              textAlign: TextAlign.center,
                            )),
                        const SizedBox(height: AppSpace.s8),
                        Text(
                            'Xây dựng thói quen học mỗi ngày\nphù hợp mục tiêu và trình độ của bạn.',
                            style: theme.textTheme.bodyMedium,
                            textAlign: TextAlign.center),
                        const SizedBox(height: AppSpace.s20),
                        _benefit(
                            context,
                            Icons.style_outlined,
                            'Ghi nhớ từ vựng hiệu quả',
                            'Flashcards và ôn tập',
                            AppTheme.chipIndigoBg,
                            AppTheme.primary),
                        const SizedBox(height: AppSpace.s8),
                        _benefit(
                            context,
                            Icons.track_changes_outlined,
                            'Học theo mục tiêu',
                            'IELTS, CEFR và tiếng Anh nền tảng',
                            AppTheme.tintGreenBg,
                            AppTheme.tintGreenText),
                        const SizedBox(height: AppSpace.s8),
                        _benefit(
                            context,
                            Icons.trending_up_rounded,
                            'Theo dõi tiến độ',
                            'Lưu lại hành trình học tập',
                            AppTheme.tintAmberBg,
                            AppTheme.tintAmberText),
                        const SizedBox(height: AppSpace.s24),
                        if (_setup.awaitingWelcomeContinue) ...[
                          Semantics(
                            liveRegion: true,
                            child: Text(
                              'Đăng nhập thành công. Nhấn Bắt đầu ngay để tiếp tục.',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                  color: theme.colorScheme.primary,
                                  fontWeight: FontWeight.w600),
                              textAlign: TextAlign.center,
                            ),
                          ),
                          const SizedBox(height: AppSpace.s12),
                        ],
                        FilledButton(
                            onPressed: _openLogin,
                            child: const Text('Bắt đầu ngay')),
                        const SizedBox(height: AppSpace.s4),
                        Text(
                            _setup.awaitingWelcomeContinue
                                ? 'Tài khoản của bạn đã sẵn sàng.'
                                : 'Dùng tài khoản Google để bắt đầu hoặc học tiếp.',
                            style: theme.textTheme.bodyMedium,
                            textAlign: TextAlign.center),
                      ],
                    ),
                  )),
                ),
              );
            }),
          ),
        ),
      ),
    );
  }

  Widget _benefit(BuildContext context, IconData icon, String title,
      String description, Color background, Color foreground) {
    final type = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(AppSpace.s16),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: AppTheme.brandBorder),
      ),
      child: Row(children: [
        Container(
          width: AppDimensions.iconContainerMedium,
          height: AppDimensions.iconContainerMedium,
          decoration: BoxDecoration(
              color: background,
              borderRadius: BorderRadius.circular(AppRadius.small)),
          child: Icon(icon, size: AppDimensions.iconMedium, color: foreground),
        ),
        const SizedBox(width: AppSpace.s12),
        Expanded(
            child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: type.titleSmall),
            const SizedBox(height: AppSpace.s4),
            Text(description, style: type.bodyMedium),
          ],
        )),
      ]),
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
      child: Stack(clipBehavior: Clip.none, children: [
        Positioned(
            left: 48,
            top: 16,
            child: Transform.rotate(
                angle: .22,
                child: Container(
                    width: 128,
                    height: 140,
                    decoration: BoxDecoration(
                        color: AppTheme.primary.withValues(alpha: .14),
                        borderRadius: shape)))),
        Positioned(
            left: 30,
            top: 12,
            child: Transform.rotate(
                angle: -.20,
                child: Container(
                    width: 132,
                    height: 144,
                    decoration: BoxDecoration(
                        color: AppTheme.primary.withValues(alpha: .25),
                        borderRadius: shape)))),
        Positioned(
            left: 44,
            top: 12,
            child: Container(
              width: 132,
              height: 144,
              padding: const EdgeInsets.all(AppSpace.s12),
              decoration: BoxDecoration(
                  color: AppTheme.surface,
                  borderRadius: shape,
                  border: Border.all(color: AppTheme.brandBorder)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: AppSpace.s8, vertical: 2),
                          decoration: BoxDecoration(
                              color: AppTheme.chipIndigoBg,
                              borderRadius:
                                  BorderRadius.circular(AppRadius.small)),
                          child: Text('A1',
                              style: type.labelSmall!
                                  .copyWith(color: AppTheme.primary)))),
                  Expanded(
                      child: Center(
                          child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text('Achieve', style: type.titleLarge),
                                    Text('Đạt được', style: type.bodySmall),
                                  ])))),
                  Center(
                      child: Container(
                          width: 62,
                          height: 4,
                          alignment: Alignment.centerLeft,
                          decoration: BoxDecoration(
                              color: AppTheme.chipIndigoBg,
                              borderRadius: shape),
                          child: Container(
                              width: 37,
                              decoration: BoxDecoration(
                                  color: AppTheme.primary,
                                  borderRadius: shape)))),
                ],
              ),
            )),
        const Positioned(
            right: 0,
            top: 0,
            child: CircleAvatar(
                radius: AppDimensions.iconContainerSmall / 2,
                backgroundColor: AppTheme.tintGreenBg,
                child: Icon(Icons.check_rounded,
                    color: AppTheme.tintGreenText,
                    size: AppDimensions.iconSmall))),
      ]),
    )));
  }
}
