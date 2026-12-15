import '../../../../app/theme.dart';
import 'package:flutter/material.dart';

import '../../../../services/auth_service.dart';
import '../../../../services/learner_setup.dart';
import '../../../../services/setup_error.dart';
import '../../../../shared/widgets/confirm_sign_out.dart';
import '../../../../shared/widgets/app_states.dart';

class LearnerSetupScreen extends StatelessWidget {
  const LearnerSetupScreen({super.key, this.setup});

  final LearnerSetup? setup;

  @override
  Widget build(BuildContext context) {
    final setup = this.setup ?? LearnerSetup.instance;
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: SingleChildScrollView(
              padding: EdgeInsets.all(
                  AppSpace.pagePadding(MediaQuery.sizeOf(context).width)),
              child: ListenableBuilder(
                listenable: setup,
                builder: (context, _) => Column(
                  mainAxisSize: MainAxisSize.min,
                  children: switch (setup.status) {
                    SetupStatus.error => [
                        Text(setup.failure.title,
                            style: theme.textTheme.titleLarge,
                            textAlign: TextAlign.center),
                        const SizedBox(height: AppSpace.s8),
                        Text(setup.error, textAlign: TextAlign.center),
                        const SizedBox(height: AppSpace.s16),
                        ElevatedButton(
                            onPressed:
                                setup.failure.kind == SetupErrorKind.session
                                    ? setup.reauthenticate
                                    : setup.retry,
                            child: Text(
                                setup.failure.kind == SetupErrorKind.session
                                    ? 'Đăng nhập lại'
                                    : 'Thử lại')),
                        if (setup.hasValidSession)
                          TextButton(
                              onPressed: () => confirmSignOut(context),
                              child: const Text('Đăng xuất')),
                      ],
                    SetupStatus.claimDraft => [
                        Text('Lưu kết quả khảo sát?',
                            style: theme.textTheme.titleLarge,
                            textAlign: TextAlign.center),
                        const SizedBox(height: AppSpace.s8),
                        Text(
                          'Lưu kết quả khảo sát trên thiết bị vào tài khoản ${AuthService().currentSupabaseUser?.email ?? ''}?',
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: AppSpace.s16),
                        ElevatedButton(
                          onPressed: () =>
                              setup.resolveGuestDraft(useDraft: true),
                          child: const Text('Tiếp tục với kết quả này'),
                        ),
                        TextButton(
                          onPressed: () =>
                              setup.resolveGuestDraft(useDraft: false),
                          child: const Text('Để kết quả trên thiết bị'),
                        ),
                        TextButton(
                            onPressed: () => confirmSignOut(context),
                            child: const Text('Đăng xuất')),
                      ],
                    SetupStatus.conflict => [
                        Text('Tài khoản đã có lộ trình',
                            style: theme.textTheme.titleLarge,
                            textAlign: TextAlign.center),
                        const SizedBox(height: AppSpace.s8),
                        const Text(
                          'Bạn có thể giữ lộ trình hiện tại hoặc dùng kết quả khảo sát mới để cập nhật mục tiêu và thời gian học.',
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: AppSpace.s16),
                        ElevatedButton(
                          onPressed: () =>
                              setup.resolveConflict(replace: false),
                          child: const Text('Giữ lộ trình hiện tại'),
                        ),
                        TextButton(
                          onPressed: () => setup.resolveConflict(replace: true),
                          child: const Text('Dùng kết quả khảo sát mới'),
                        ),
                        TextButton(
                            onPressed: () => confirmSignOut(context),
                            child: const Text('Đăng xuất')),
                      ],
                    _ => [
                        LoadingState(
                            title: 'Đang đồng bộ tài khoản',
                            message: setup.loadingMessage),
                      ],
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
