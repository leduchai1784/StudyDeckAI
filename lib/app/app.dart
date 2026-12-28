import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../services/learner_setup.dart';

import 'routes/app_router.dart';
import 'routes/study_time_tracking.dart';
import 'theme.dart';
import 'theme_mode_provider.dart';
import '../core/storage/user_scope.dart';

class StudyDeckApp extends StatefulWidget {
  const StudyDeckApp({super.key});

  @override
  State<StudyDeckApp> createState() => _StudyDeckAppState();
}

class _StudyDeckAppState extends State<StudyDeckApp> {
  late GoRouter _router;
  late StudyTimeNavigatorObserver _studyObserver;
  int _epoch = UserScope.instance.generation;

  @override
  void initState() {
    super.initState();
    _studyObserver = StudyTimeNavigatorObserver();
    _router = AppRouter.create(LearnerSetup.instance,
        observers: [_studyObserver]);
    _epoch = UserScope.instance.generation;
    UserScope.instance.addListener(_scopeChanged);
  }

  void _scopeChanged() {
    if (!mounted || _epoch == UserScope.instance.generation) return;
    final previous = _router;
    setState(() {
      _epoch = UserScope.instance.generation;
      // Discard the old back stack, route extras and shell branch caches.
      _studyObserver = StudyTimeNavigatorObserver();
      _router = AppRouter.create(LearnerSetup.instance,
          observers: [_studyObserver]);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      previous.dispose();
    });
  }

  @override
  void dispose() {
    UserScope.instance.removeListener(_scopeChanged);
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ProviderScope(
        child: Consumer(
            builder: (context, ref, _) => MaterialApp.router(
                  key: ValueKey(_epoch),
                  title: 'StudyDeck AI',
                  debugShowCheckedModeBanner: false,
                  theme: AppTheme.lightTheme,
                  darkTheme: AppTheme.darkTheme,
                  themeMode: ref.watch(themeModeProvider),
                  scrollBehavior: const _NoStretchScrollBehavior(),
                  routerConfig: _router,
                  builder: (context, child) {
                    return StudyTimeTracking(
                      active: _studyObserver.active,
                      observer: _studyObserver,
                      child: GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onTap: () {
                        FocusManager.instance.primaryFocus?.unfocus();
                      },
                      child: child ?? const SizedBox.shrink(),
                      ),
                    );
                  },
                )));
  }
}

class _NoStretchScrollBehavior extends MaterialScrollBehavior {
  const _NoStretchScrollBehavior();

  // A visual no-stretch indicator alone does not prevent iOS from moving
  // the content outside its scroll range. Use bounded physics for each
  // platform, while retaining normal in-range scrolling and range changes.
  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      const ClampingScrollPhysics(parent: RangeMaintainingScrollPhysics());

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    return child;
  }
}
