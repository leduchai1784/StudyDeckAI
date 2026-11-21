import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'user_routes.dart';

class AppRouter {
  static final GoRouter router = GoRouter(
    initialLocation: '/onboarding',
    routes: userRoutes,
    errorBuilder: (context, state) => Scaffold(
      body: Center(
        child: Text('Trang không tồn tại: ${state.uri.path}'),
      ),
    ),
  );

  static GoRouter getRouter() => router;
}
