import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../../services/learner_setup.dart';
import '../../services/survey_service.dart';
import '../../shared/widgets/route_error_screen.dart';
import 'user_routes.dart';

class AppRouter {
  static final GoRouter router = create(LearnerSetup.instance);

  static GoRouter create(LearnerSetup setup,
      {List<NavigatorObserver> observers = const []}) => GoRouter(
        initialLocation: '/entry',
        routes: userRoutes,
        observers: observers,
        refreshListenable: setup,
        redirect: (context, state) => redirectFor(setup, state.matchedLocation,
            editing: state.uri.queryParameters['edit'] == 'true'),
        errorBuilder: (context, state) => const RouteErrorScreen(),
      );

  static String? redirectFor(LearnerSetup setup, String path,
      {bool editing = false}) {
    if (setup.status == SetupStatus.ready && !setup.hasValidSession) {
      return const ['/reauth', '/login'].contains(path) ? null : '/reauth';
    }
    if (setup.awaitingWelcomeContinue) {
      return path == '/onboarding' ? null : '/onboarding';
    }
    if (const ['/survey-target', '/survey-skills', '/survey-preferences']
            .contains(path) &&
        const {SetupStatus.guest, SetupStatus.survey}.contains(setup.status)) {
      return setup.status == SetupStatus.guest
          ? '/onboarding'
          : setup.survey.resumePath;
    }
    if (path == '/survey-referral') {
      return redirectFor(setup, '/survey-priority', editing: editing) ??
          '/survey-priority';
    }
    final surveyStep = SurveyStep.values.any((step) => step.path == path);
    final surveyPage = surveyStep || path == SurveyStep.resultPath;
    final firstRun = path == '/entry' || path == '/setup-loading';
    if (setup.status == SetupStatus.guest && surveyPage) return '/onboarding';

    if ((setup.status == SetupStatus.guest ||
            setup.status == SetupStatus.survey) &&
        setup.survey.draft?.unavailableStudyTime == true &&
        (path == SurveyStep.resultPath || path == SurveyStep.priority.path)) {
      return SurveyStep.time.path;
    }

    if ((setup.status == SetupStatus.guest ||
            setup.status == SetupStatus.survey) &&
        surveyStep &&
        !editing) {
      const steps = SurveyStep.values;
      final requested = steps.indexWhere((step) => step.path == path);
      final incomplete = steps
          .indexWhere((step) => setup.survey.draft?.resolved(step) != true);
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
        return path == '/onboarding' || path == '/login' ? null : '/onboarding';
      case SetupStatus.conflict:
        return path == '/setup-conflict' ? null : '/setup-conflict';
      case SetupStatus.claimDraft:
        return path == SurveyStep.resultPath ? null : SurveyStep.resultPath;
      case SetupStatus.guest:
        if (firstRun) {
          if (setup.sessionExpired) return '/reauth';
          return '/onboarding';
        }
        if (setup.sessionExpired &&
            !const ['/login', '/reauth'].contains(path)) {
          return '/reauth';
        }
        if (path == SurveyStep.resultPath && setup.survey.draft == null) {
          return setup.survey.resumePath;
        }
        if (path == '/login' ||
            path == '/onboarding' ||
            path == '/reauth' ||
            legacyPasswordPaths.contains(path)) {
          return null;
        }
        return '/onboarding';
      case SetupStatus.survey:
        if (path == '/onboarding') return null;
        if (path == SurveyStep.resultPath &&
            setup.survey.draft?.complete != true) {
          return setup.survey.resumePath;
        }
        if (path == SurveyStep.resultPath &&
            setup.survey.draft?.hasAnswers != true) {
          return SurveyStep.priority.path;
        }
        return surveyPage ? null : setup.survey.resumePath;
      case SetupStatus.ready:
        if (firstRun ||
            surveyPage ||
            path == '/survey-referral' ||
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
