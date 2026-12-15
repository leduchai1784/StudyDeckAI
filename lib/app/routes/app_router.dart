import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../services/learner_setup.dart';
import '../../services/survey_service.dart';
import 'user_routes.dart';

class AppRouter {
  static final GoRouter router = create(LearnerSetup.instance);

  static GoRouter create(LearnerSetup setup) => GoRouter(
        initialLocation: '/entry',
        routes: userRoutes,
        refreshListenable: setup,
        redirect: (context, state) => redirectFor(setup, state.matchedLocation),
        errorBuilder: (context, state) => const Scaffold(
          body: Center(child: Text('Trang này không tồn tại.')),
        ),
      );

  static String? redirectFor(LearnerSetup setup, String path) {
    if (setup.status == SetupStatus.ready && !setup.hasValidSession) {
      return const ['/reauth', '/login'].contains(path) ? null : '/reauth';
    }
    final surveyStep = SurveyStep.values.any((step) => step.path == path);
    final surveyPage = surveyStep || path == SurveyStep.resultPath;
    final firstRun = path == '/entry' || path == '/setup-loading';

    if ((setup.status == SetupStatus.guest ||
            setup.status == SetupStatus.survey) &&
        surveyStep) {
      const steps = SurveyStep.values;
      final requested = steps.indexWhere((step) => step.path == path);
      final incomplete =
          steps.indexWhere((step) => step.path == setup.survey.resumePath);
      if (incomplete >= 0 && requested > incomplete) {
        return setup.survey.resumePath;
      }
    }

    switch (setup.status) {
      case SetupStatus.loading:
        return path == '/setup-loading' ? null : '/setup-loading';
      case SetupStatus.error:
        return path == '/setup-error' ? null : '/setup-error';
      case SetupStatus.consent:
        return path == '/consent' ? null : '/consent';
      case SetupStatus.conflict:
      case SetupStatus.claimDraft:
        return path == '/setup-conflict' ? null : '/setup-conflict';
      case SetupStatus.guest:
        if (firstRun) {
          if (setup.sessionExpired) return '/reauth';
          return '/onboarding';
        }
        if (setup.sessionExpired &&
            !const ['/login', '/reauth'].contains(path)) {
          return '/reauth';
        }
        if (path == SurveyStep.resultPath &&
            setup.survey.draft?.complete != true) {
          return setup.survey.resumePath;
        }
        if (surveyPage ||
            path == '/login' ||
            path == '/onboarding' ||
            path == '/reauth' ||
            legacyPasswordPaths.contains(path)) {
          return null;
        }
        return '/onboarding';
      case SetupStatus.survey:
        if (path == SurveyStep.resultPath &&
            setup.survey.draft?.complete != true) {
          return setup.survey.resumePath;
        }
        return surveyPage ? null : setup.survey.resumePath;
      case SetupStatus.ready:
        if (firstRun ||
            const {
              '/onboarding',
              '/login',
              '/reauth',
              '/consent',
              '/setup-conflict',
              '/setup-error',
            }.contains(path)) {
          return '/';
        }
        return null;
    }
  }

  static GoRouter getRouter() => router;
}
