import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/features/skills/listening/screens/dictation_library_screen.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/skills/listening/data/dictation_original_practice.dart';
import 'package:studydeck_ai/features/skills/listening/models/dictation_model.dart';
import 'package:studydeck_ai/services/dictation_score_repository.dart';
import 'package:studydeck_ai/services/listening_service.dart';

class _NoCloud extends ListeningService {
  @override
  Future<List<DictationExercise>> fetchDictationExercises(
      {bool forceRefresh = false}) async => throw StateError('offline');
}

DictationPracticeScore score(String id, DictationExercise exercise,
    DateTime completedAt, {required int checked, String? fingerprint}) =>
    DictationPracticeScore(
      attemptId: id,
      exerciseId: exercise.id,
      exactCount: 0,
      checkedCount: checked,
      totalCount: exercise.sentences.length,
      wordMatchRatio: 0,
      completedAt: completedAt,
      contentFingerprint: fingerprint ?? dictationExerciseFingerprint(exercise),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ListeningService.overrideForTesting = _NoCloud();
    UserScope.instance.selectForTesting('dictation-original-progress-A');
  });
  tearDown(() {
    ListeningService.overrideForTesting = null;
    UserScope.instance.selectForTesting(null);
  });

  Future<void> mount(WidgetTester tester, double width, Brightness brightness,
      {GlobalKey? captureKey}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 844);
    addTearDown(tester.view.reset);
    final router = GoRouter(initialLocation: '/dictation', routes: [
      GoRoute(path: '/dictation', builder: (_, __) => DictationLibraryScreen(archivedFixtureExercises: DictationOriginalPractice.exercises)),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(
      theme: brightness == Brightness.light ? AppTheme.lightTheme : AppTheme.darkTheme,
      routerConfig: router,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.5)),
        child: captureKey == null ? child! : RepaintBoundary(key: captureKey, child: child!),
      ),
    ));
    await tester.pumpAndSettle();
  }

  for (final width in [320.0, 390.0]) {
    for (final brightness in Brightness.values) {
      testWidgets('current exact latest receipt shows section checked coverage $width $brightness',
        (tester) async {
        final station = DictationOriginalPractice.exercises.first;
        final campus = DictationOriginalPractice.exercises[1];
        final now = DateTime.now().toUtc().subtract(const Duration(seconds: 4));
        await tester.runAsync(() async {
          final repository = DictationScoreRepository();
          // A previous 5/5 attempt isn't cumulative completion/mastery.
          await repository.record(score('old-full', station, now, checked: 5));
          await repository.record(score('new-partial', station,
              now.add(const Duration(seconds: 1)), checked: 2));
          await repository.record(score('old-campus', campus, now, checked: 4));
          // A newer incompatible scoring fingerprint must suppress older evidence.
          await repository.record(score('changed-campus', campus,
              now.add(const Duration(seconds: 1)), checked: 1,
              fingerprint: 'a' * 64));
        });
        final captureKey = GlobalKey();
        await mount(tester, width, brightness, captureKey: captureKey);
        final bar = find.byKey(const ValueKey('dictation-original-progress-station'));
        expect(bar, findsOneWidget);
        expect(tester.widget<LinearProgressIndicator>(bar).value, 0.4);
        expect(find.text('Đã kiểm tra 2/5 câu · Lượt gần nhất'), findsOneWidget);
        expect(find.byKey(const ValueKey('dictation-original-progress-campus')), findsNothing);
        expect(find.byKey(const ValueKey('dictation-original-progress-market')), findsNothing);
        final directory = Platform.environment['DICTATION_LIBRARY_CAPTURE_DIR'];
        if (directory != null) {
          final boundary = captureKey.currentContext!.findRenderObject() as RenderRepaintBoundary;
          await tester.runAsync(() async {
            final image = await boundary.toImage(pixelRatio: 2);
            final png = await image.toByteData(format: ui.ImageByteFormat.png);
            File('$directory/${width.toInt()}-${brightness.name}-dictation-original-progress.png')
              .writeAsBytesSync(png!.buffer.asUint8List());
            image.dispose();
          });
        }
        UserScope.instance.selectForTesting('dictation-original-progress-B');
        await tester.pumpAndSettle();
        expect(bar, findsNothing);
        expect(find.text('Đã kiểm tra 2/5 câu · Lượt gần nhất'), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('simultaneous conflicting latest receipts do not invent coverage',
      (tester) async {
    final market = DictationOriginalPractice.exercises[2];
    final now = DateTime.now().toUtc().subtract(const Duration(seconds: 2));
    await tester.runAsync(() async {
      final repository = DictationScoreRepository();
      await repository.record(score('tie-A', market, now, checked: 5));
      await repository.record(score('tie-B', market, now, checked: 1));
    });
    await mount(tester, 390, Brightness.light);
    expect(find.byKey(const ValueKey('dictation-original-progress-market')), findsNothing);
    expect(find.text('5 câu · Chưa có kết quả khớp'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
