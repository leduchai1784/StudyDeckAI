import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/theme.dart';
import '../../../../shared/widgets/app_icon_badge.dart';
import '../../../../services/learner_setup.dart';
import '../../../../shared/widgets/studydeck_policy.dart';
import '../../../../shared/widgets/foundation_buttons.dart';

class LoginSheetPage extends Page<void> {
  const LoginSheetPage(
      {super.key, required this.entry, this.consentOnly = false});

  final AuthEntryPoint entry;
  final bool consentOnly;

  @override
  Route<void> createRoute(BuildContext context) => ModalBottomSheetRoute<void>(
        settings: this,
        builder: (context) =>
            LoginScreen(asSheet: true, entry: entry, consentOnly: consentOnly),
        barrierLabel:
            MaterialLocalizations.of(context).modalBarrierDismissLabel,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: AppColors.of(context).surface,
        sheetAnimationStyle: MediaQuery.disableAnimationsOf(context)
            ? AnimationStyle.noAnimation
            : const AnimationStyle(
                duration: Duration(milliseconds: 250),
                reverseDuration: Duration(milliseconds: 250)),
        constraints: const BoxConstraints(maxWidth: 520),
        shape: RoundedRectangleBorder(
          side: BorderSide(color: AppColors.of(context).onSurface, width: 2),
          borderRadius: const BorderRadius.vertical(
              top: Radius.circular(AppRadius.sheet)),
        ),
        clipBehavior: Clip.antiAlias,
      );
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({
    super.key,
    this.asSheet = false,
    this.entry = AuthEntryPoint.welcomeLogin,
    this.consentOnly = false,
  });

  final bool asSheet;
  final AuthEntryPoint entry;
  final bool consentOnly;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> with WidgetsBindingObserver {
  final _setup = LearnerSetup.instance;
  bool _acceptedPolicies = false;
  bool _confirmedAge = false;
  bool _leftForBrowser = false;
  bool _viewingPolicy = false;
  Timer? _resumeTimer;
  bool _closing = false;
  late final _termsTap = TapGestureRecognizer()
    ..onTap = () => _readPolicy(StudyDeckPolicy.terms);
  late final _privacyTap = TapGestureRecognizer()
    ..onTap = () => _readPolicy(StudyDeckPolicy.privacy);

  @override
  void initState() {
    super.initState();
    if (!widget.consentOnly) WidgetsBinding.instance.addObserver(this);
    _setup.addListener(_onSetupChanged);
  }

  void _onSetupChanged() {
    if (_setup.awaitingWelcomeContinue && !_closing) {
      _closing = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) context.go('/onboarding');
      });
      return;
    }
    if (widget.consentOnly &&
        !_closing &&
        _setup.hasValidSession &&
        const {SetupStatus.survey, SetupStatus.ready}.contains(_setup.status)) {
      final owner = _setup.accountId;
      _closing = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _setup.accountId == owner) {
          context.go(_setup.status == SetupStatus.ready
              ? '/'
              : _setup.survey.resumePath);
        }
      });
      return;
    }
    if (!widget.consentOnly &&
        _setup.oauthCancelled &&
        !_setup.hasValidSession &&
        !_closing) {
      _closing = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _close(revokeConsent: false);
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused && _setup.oauthBusy) {
      _leftForBrowser = true;
    } else if (state == AppLifecycleState.resumed && _leftForBrowser) {
      _leftForBrowser = false;
      _resumeTimer?.cancel();
      _resumeTimer = Timer(
        const Duration(seconds: 2),
        () => _setup.returnedWithoutAuthentication(revokeConsent: false),
      );
    }
  }

  @override
  void dispose() {
    _resumeTimer?.cancel();
    _termsTap.dispose();
    _privacyTap.dispose();
    WidgetsBinding.instance.removeObserver(this);
    _setup.removeListener(_onSetupChanged);
    if (!widget.consentOnly) {
      // Route replacement/lifecycle cancellation is not explicit withdrawal.
      // The OAuth callback may still be exchanging its code for a session.
      _setup.returnedWithoutAuthentication(revokeConsent: false, notify: false);
    }
    super.dispose();
  }

  void _close({bool revokeConsent = true}) {
    _closing = true;
    if (revokeConsent && !widget.consentOnly) {
      _setup.returnedWithoutAuthentication();
    }
    if (widget.entry == AuthEntryPoint.sessionExpired) {
      _setup.dismissExpired();
      context.go('/onboarding');
    } else if (context.canPop()) {
      context.pop();
    } else {
      context.go('/onboarding');
    }
  }

  Future<void> _readPolicy(StudyDeckPolicy policy) async {
    if (_viewingPolicy) return;
    _viewingPolicy = true;
    try {
      await policy.show(context);
    } finally {
      _viewingPolicy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (title, description) = widget.consentOnly
        ? ('Tiếp tục', '')
        : switch (widget.entry) {
            AuthEntryPoint.welcomeLogin => (
                'Tiếp tục với Google',
                '',
              ),
            AuthEntryPoint.onboardingCompleted => (
                'Lưu câu trả lời khảo sát',
                'Tạo tài khoản để lưu kết quả khảo sát và đồng bộ tiến độ học tập.',
              ),
            AuthEntryPoint.sessionExpired => (
                'Đăng nhập lại',
                'Phiên đăng nhập của bạn đã hết hạn. Vui lòng đăng nhập lại để tiếp tục học tập.',
              ),
          };

    final content = SafeArea(
      top: !widget.asSheet,
      child: Center(
        heightFactor: widget.asSheet ? 1 : null,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: widget.asSheet ? 520 : 440),
          child: SingleChildScrollView(
            primary: false,
            padding: const EdgeInsets.fromLTRB(
                AppSpace.s24, AppSpace.s12, AppSpace.s24, AppSpace.s24),
            child: ListenableBuilder(
              listenable: _setup,
              builder: (context, _) => Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (widget.asSheet) ...[
                    Center(
                        child: Container(
                            width: 44,
                            height: 4,
                            decoration: BoxDecoration(
                                color: theme.colorScheme.outlineVariant,
                                borderRadius:
                                    BorderRadius.circular(AppRadius.small)))),
                    const SizedBox(height: AppSpace.s12),
                  ],
                  Row(children: [
                    const AppIconBadge(icon: Icons.verified_user_outlined),
                    const Spacer(),
                    if (widget.asSheet)
                      SizedBox.square(
                          dimension: 48,
                          child: IconButton(
                              onPressed: _close,
                              tooltip: 'Đóng',
                              icon: Container(
                                  width: 32,
                                  height: 32,
                                  decoration: BoxDecoration(
                                      color: AppColors.backgroundOf(context),
                                      shape: BoxShape.circle),
                                  child: Icon(Icons.close_rounded,
                                      size: 18,
                                      color: theme
                                          .colorScheme.onSurfaceVariant)))),
                  ]),
                  const SizedBox(height: AppSpace.s16),
                  Text(title,
                      style: theme.textTheme.headlineMedium?.copyWith(
                          fontSize: 24, fontWeight: FontWeight.w700)),
                  if (description.isNotEmpty) ...[
                    const SizedBox(height: AppSpace.s8),
                    Text(description,
                        style: theme.textTheme.bodyMedium
                            ?.copyWith(fontSize: 14, height: 1.5)),
                    const SizedBox(height: AppSpace.s16),
                  ] else
                    const SizedBox(height: AppSpace.s8),
                  Divider(height: 1, color: theme.colorScheme.outlineVariant),
                  const SizedBox(height: AppSpace.s16),
                  if (widget.consentOnly)
                    ..._consentControls(context)
                  else ...[
                    ..._consentControls(context, showSubmit: false),
                    if (!_setup.oauthCancelled)
                      if (_setup.oauthError case final error?) ...[
                        Semantics(
                          liveRegion: true,
                          child: Text(error,
                              style: Theme.of(context)
                                  .textTheme
                                  .bodyMedium!
                                  .copyWith(color: theme.colorScheme.error)),
                        ),
                        const SizedBox(height: AppSpace.s16),
                        TextButton(
                            onPressed: _setup.oauthBusy ||
                                    !_acceptedPolicies ||
                                    !_confirmedAge
                                ? null
                                : () => _setup.beginGoogle(widget.entry,
                                    acceptedConsent: true),
                            child: const Text('Thử lại')),
                      ],
                    GoogleSignInButton(
                      loading: _setup.oauthBusy,
                      onPressed: _setup.oauthBusy ||
                              !_acceptedPolicies ||
                              !_confirmedAge
                          ? null
                          : () => _setup.beginGoogle(widget.entry,
                              acceptedConsent: true),
                    ),
                    const SizedBox(height: AppSpace.s16),
                    Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Icon(Icons.lock_outline_rounded,
                          size: 14, color: theme.colorScheme.onSurfaceVariant),
                      const SizedBox(width: AppSpace.s4),
                      Flexible(
                          child: Text('Xác thực an toàn qua Google',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodySmall
                                  ?.copyWith(fontSize: 12))),
                    ]),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
    final page = widget.asSheet
        ? content
        : Scaffold(
            backgroundColor: AppColors.backgroundOf(context),
            appBar: AppBar(
              automaticallyImplyLeading: false,
              actions: [
                IconButton(
                    onPressed: _close,
                    tooltip: 'Đóng',
                    icon: const Icon(Icons.close)),
              ],
            ),
            body: content,
          );
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop && !_closing && !widget.consentOnly) {
          _closing = true;
          _setup.returnedWithoutAuthentication(notify: false);
        }
      },
      child: page,
    );
  }

  List<Widget> _consentControls(BuildContext context,
      {bool showSubmit = true}) {
    final theme = Theme.of(context);
    final textStyle = theme.textTheme.bodyMedium;

    final linkStyle = textStyle?.copyWith(
        fontWeight: FontWeight.w500, color: theme.colorScheme.primary);

    Widget consentRow({
      required bool value,
      required String label,
      required ValueChanged<bool?> onChanged,
      required Widget child,
    }) =>
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox.square(
                dimension: 48,
                child: Transform.scale(
                    scale: 1.25,
                    child: Checkbox(
                        value: value,
                        semanticLabel: label,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(4)),
                        onChanged: _setup.oauthBusy ? null : onChanged))),
            const SizedBox(width: AppSpace.s8),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: AppSpace.s12),
                child: child,
              ),
            ),
          ],
        );

    return [
      consentRow(
        value: _acceptedPolicies,
        label: 'Đồng ý với chính sách bảo mật và điều khoản sử dụng',
        onChanged: (value) => setState(() => _acceptedPolicies = value == true),
        child: Text.rich(
            TextSpan(children: [
              const TextSpan(text: 'Tôi đồng ý với '),
              TextSpan(
                  text: StudyDeckPolicy.terms.label,
                  style: linkStyle,
                  recognizer: _termsTap),
              const TextSpan(text: ' và '),
              TextSpan(
                  text: StudyDeckPolicy.privacy.label,
                  style: linkStyle,
                  recognizer: _privacyTap),
              const TextSpan(text: '.'),
            ]),
            style: textStyle),
      ),
      const SizedBox(height: AppSpace.s16),
      consentRow(
        value: _confirmedAge,
        label: 'Xác nhận điều kiện độ tuổi đăng ký',
        onChanged: (value) => setState(() => _confirmedAge = value == true),
        child: InkWell(
            onTap: _setup.oauthBusy
                ? null
                : () => setState(() => _confirmedAge = !_confirmedAge),
            child: Text(
              'Tôi từ đủ 16 tuổi hoặc đã được cha mẹ hoặc người giám hộ đồng ý cho đăng ký.',
              style: textStyle,
            )),
      ),
      const SizedBox(height: AppSpace.s16),
      if (showSubmit)
        ElevatedButton(
          onPressed:
              _acceptedPolicies && _confirmedAge ? _setup.acceptConsent : null,
          child: const Text('Xác nhận và tiếp tục'),
        ),
    ];
  }
}
