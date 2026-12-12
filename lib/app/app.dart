import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/network/supabase_service.dart';
import '../services/auth_service.dart';
import 'theme.dart';
import 'routes/app_router.dart';

class StudyDeckApp extends StatefulWidget {
  const StudyDeckApp({super.key});

  @override
  State<StudyDeckApp> createState() => _StudyDeckAppState();
}

class _StudyDeckAppState extends State<StudyDeckApp> {
  StreamSubscription<AuthState>? _authSub;

  @override
  void initState() {
    super.initState();
    _authSub = SupabaseService.instance.auth.onAuthStateChange.listen((data) {
      if (data.event == AuthChangeEvent.passwordRecovery) {
        if (AuthService.isVerifyingOtp) {
          AuthService.isVerifyingOtp = false;
          return;
        }
        AppRouter.router.go('/reset-password');
        return;
      }
      if ((data.event == AuthChangeEvent.signedIn || data.event == AuthChangeEvent.userUpdated) &&
          !AuthService.isRegistering) {
        AuthService().syncCurrentOAuthUser();
      }
    });
  }

  @override
  void dispose() {
    _authSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'StudyDeck AI',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: ThemeMode.system,
      scrollBehavior: const _NoStretchScrollBehavior(),
      routerConfig: AppRouter.router,
      builder: (context, child) {
        return GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: () {
            FocusManager.instance.primaryFocus?.unfocus();
          },
          child: child ?? const SizedBox.shrink(),
        );
      },
    );
  }
}

class _NoStretchScrollBehavior extends MaterialScrollBehavior {
  const _NoStretchScrollBehavior();

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    return child;
  }
}
