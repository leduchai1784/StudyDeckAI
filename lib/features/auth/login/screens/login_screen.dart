import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/theme.dart';
import '../../../../services/learner_setup.dart';
import '../../../../shared/widgets/confirm_sign_out.dart';
import '../../../../shared/widgets/studydeck_policy.dart';

class LoginSheetPage extends Page<void> {
  const LoginSheetPage({super.key, required this.entry});

  final AuthEntryPoint entry;

  @override
  Route<void> createRoute(BuildContext context) => ModalBottomSheetRoute<void>(
        settings: this,
        builder: (context) => LoginScreen(asSheet: true, entry: entry),
        barrierLabel:
            MaterialLocalizations.of(context).modalBarrierDismissLabel,
        isScrollControlled: true,
        useSafeArea: true,
        constraints: const BoxConstraints(maxWidth: 520),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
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

  @override
  void initState() {
    super.initState();
    if (!widget.consentOnly) WidgetsBinding.instance.addObserver(this);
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
    WidgetsBinding.instance.removeObserver(this);
    if (!widget.consentOnly) {
      _setup.returnedWithoutAuthentication(notify: false);
    }
    super.dispose();
  }

  void _close() {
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
        ? (
            'Xác nhận trước khi học',
            'Đọc các chính sách và xác nhận để tiếp tục.'
          )
        : switch (widget.entry) {
            AuthEntryPoint.welcomeLogin => (
                'Chào mừng trở lại!',
                'Đăng nhập để tiếp tục với hồ sơ và tiến độ của bạn.',
              ),
            AuthEntryPoint.onboardingCompleted => (
                'Lưu lộ trình học tập của bạn',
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
          constraints: const BoxConstraints(maxWidth: 440),
          child: SingleChildScrollView(
            primary: false,
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
            child: ListenableBuilder(
              listenable: _setup,
              builder: (context, _) => Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                          child: Text(title,
                              style: widget.asSheet
                                  ? theme.textTheme.titleLarge
                                  : theme.textTheme.headlineSmall)),
                      if (widget.asSheet)
                        IconButton(
                          onPressed: _close,
                          tooltip: 'Đóng',
                          icon: const Icon(Icons.close),
                        ),
                    ],
                  ),
                  if (description.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(description, style: theme.textTheme.bodyMedium),
                    const SizedBox(height: 16),
                  ] else
                    const SizedBox(height: 8),
                  if (widget.consentOnly)
                    ..._consentControls(context)
                  else ...[
                    ..._consentControls(context, showSubmit: false),
                    if (_setup.oauthError case final error?) ...[
                      Semantics(
                        liveRegion: true,
                        child: Text(error,
                            style: TextStyle(color: theme.colorScheme.error)),
                      ),
                      const SizedBox(height: 12),
                    ],
                    OutlinedButton.icon(
                      onPressed: _setup.oauthBusy ||
                              !_acceptedPolicies ||
                              !_confirmedAge
                          ? null
                          : () => _setup.beginGoogle(widget.entry,
                              acceptedConsent: true),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 48),
                        backgroundColor: theme.colorScheme.surface,
                        foregroundColor: theme.colorScheme.onSurface,
                        side: BorderSide(color: theme.colorScheme.outline),
                      ),
                      icon: _setup.oauthBusy
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Image.asset('assets/icons/google_g.png',
                              width: 18, height: 18),
                      label: Text(_setup.oauthBusy
                          ? 'Đang đăng nhập…'
                          : 'Tiếp tục với Google'),
                    ),
                    if (_setup.oauthBusy)
                      TextButton(
                        onPressed: _setup.returnedWithoutAuthentication,
                        child: const Text('Tôi đã quay lại từ Google'),
                      ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (widget.asSheet) return content;
    return Scaffold(
      backgroundColor: AppTheme.brandBackground,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        actions: [
          if (widget.consentOnly)
            TextButton(
                onPressed: () => confirmSignOut(context),
                child: const Text('Đăng xuất'))
          else
            IconButton(
                onPressed: _close,
                tooltip: 'Đóng',
                icon: const Icon(Icons.close)),
        ],
      ),
      body: content,
    );
  }

  List<Widget> _consentControls(BuildContext context,
      {bool showSubmit = true}) {
    final theme = Theme.of(context);
    final textStyle = theme.textTheme.bodyMedium;

    WidgetSpan link(StudyDeckPolicy policy) => WidgetSpan(
          alignment: PlaceholderAlignment.baseline,
          baseline: TextBaseline.alphabetic,
          child: Semantics(
            link: true,
            child: InkWell(
              onTap: () => _readPolicy(policy),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Text(
                  policy.label,
                  textScaler: TextScaler.noScaling,
                  style: textStyle?.copyWith(
                    color: theme.colorScheme.primary,
                    decoration: TextDecoration.underline,
                  ),
                ),
              ),
            ),
          ),
        );

    return [
      Row(
        children: [
          Checkbox(
            value: _acceptedPolicies,
            semanticLabel:
                'Đồng ý với chính sách bảo mật và điều khoản sử dụng',
            onChanged: _setup.oauthBusy
                ? null
                : (value) => setState(() => _acceptedPolicies = value == true),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text.rich(
              TextSpan(children: [
                const TextSpan(text: 'Tôi đồng ý với ', semanticsLabel: ''),
                link(StudyDeckPolicy.privacy),
                const TextSpan(text: ' và ', semanticsLabel: ''),
                link(StudyDeckPolicy.terms),
                const TextSpan(text: '.', semanticsLabel: ''),
              ]),
              style: textStyle,
            ),
          ),
        ],
      ),
      CheckboxListTile(
        value: _confirmedAge,
        onChanged: _setup.oauthBusy
            ? null
            : (value) => setState(() => _confirmedAge = value == true),
        controlAffinity: ListTileControlAffinity.leading,
        contentPadding: EdgeInsets.zero,
        materialTapTargetSize: MaterialTapTargetSize.padded,
        horizontalTitleGap: 8,
        title: Text(
          'Tôi từ đủ 16 tuổi hoặc đã được cha mẹ hoặc người giám hộ đồng ý cho đăng ký.',
          style: textStyle,
        ),
      ),
      const SizedBox(height: 16),
      if (showSubmit)
        ElevatedButton(
          onPressed:
              _acceptedPolicies && _confirmedAge ? _setup.acceptConsent : null,
          child: const Text('Xác nhận và tiếp tục'),
        ),
    ];
  }
}
