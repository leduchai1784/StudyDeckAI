import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/profile/screens/learning_progress_screen.dart';
import 'package:studydeck_ai/features/profile/screens/material_roadmap_screen.dart';
import 'package:studydeck_ai/models/material_progress.dart';
import 'package:studydeck_ai/models/roadmap_section_progress.dart';
import 'package:studydeck_ai/services/material_progress_repository.dart';
import 'package:studydeck_ai/shared/widgets/material_progress_widgets.dart';

RoadmapProgressSnapshot _snapshot({
  required ProfileCoverageEvidence forecast,
  required ProfileCoverageEvidence task2,
  required RoadmapSectionProgress translation,
}) =>
    RoadmapProgressSnapshot(
      {
        RoadmapSection.reading:
            RoadmapSectionProgress.count(RoadmapProgressUnit.submittedTests, 1),
        RoadmapSection.writing: translation,
      },
      completion: CompletionProfileSnapshot(
        // In a current-only snapshot this is the exact Forecast cohort.
        speaking: forecast,
        shadowing: const ProfileCoverageEvidence.notTracked(),
        writing: const ProfileCoverageEvidence.notTracked(),
        currentTask2: task2,
      ),
    );

class _ProjectionRepository extends MaterialProgressRepository {
  _ProjectionRepository(this.snapshot, {bool currentOnly = true})
      : super(currentCatalogOnly: currentOnly, loadIpa: false);

  RoadmapProgressSnapshot snapshot;
  Completer<RoadmapProgressSnapshot>? delayed;
  int reads = 0;

  @override
  Future<MaterialProgressSnapshot> load() async => MaterialProgressSnapshot(
        modules: [
          for (final module in MaterialModule.values)
            MaterialModuleProgress(module, const []),
        ],
        dueCards: 0,
        reviewedToday: 0,
        completedDecks: 0,
      );

  @override
  Future<RoadmapProgressSnapshot> loadRoadmapProgress() async {
    reads++;
    return delayed == null ? snapshot : await delayed!.future;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final font = FontLoader('BeVietnamPro');
    for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      font.addFont(rootBundle
          .load('assets/fonts/be_vietnam_pro/BeVietnamPro-$weight.ttf'));
    }
    await font.load();
    await (FontLoader('MaterialIcons')
            ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
        .load();
  });
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('projection-owner-a');
  });
  tearDown(() => UserScope.instance.selectForTesting(null));

  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      testWidgets('Same evidence in Profile and Roadmap at $width dark=$dark',
          (tester) async {
        final repo = _ProjectionRepository(_snapshot(
          forecast: ProfileCoverageEvidence.count(10, total: 576),
          task2: ProfileCoverageEvidence.count(1, total: 7),
          translation: RoadmapSectionProgress.count(
              RoadmapProgressUnit.sentences, 2),
        ));
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final router = GoRouter(routes: [
          GoRoute(
            path: '/',
            builder: (_, __) =>
                LearningProgressScreen(loadProgress: repo.loadRoadmapProgress),
          ),
          GoRoute(
            path: '/profile/roadmap',
            builder: (_, state) => MaterialRoadmapScreen(
              repository: repo,
              launchLease: (state.extra as Map<String, dynamic>)['launchLease']
                  as UserLease,
            ),
          ),
        ]);
        addTearDown(router.dispose);
        await tester.pumpWidget(MaterialApp.router(
          routerConfig: router,
          theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.5)),
            child: child!,
          ),
        ));
        await tester.pumpAndSettle();
        expect(find.text('10/576 câu Forecast hiện hành đã xác nhận'),
            findsOneWidget);
        expect(find.text('1/7 đề Task 2 đã xác nhận hoàn thành'), findsOneWidget);
        expect(find.text('2 câu hoàn thành · Chưa xác định tổng'), findsOneWidget);
        final open = find.text('Lộ trình & học liệu');
        await tester.ensureVisible(open);
        await tester.pumpAndSettle();
        await tester.tap(open);
        await tester.pumpAndSettle();
        expect(router.state.uri.path, '/profile/roadmap');
        Finder row(String key) => find.byKey(ValueKey('progress-$key'));
        Finder inside(String key, Finder child) =>
            find.descendant(of: row(key), matching: child);
        void expectText(String key, String label) =>
            expect(inside(key, find.text(label)), findsOneWidget);
        void expectBar(String key, double? fraction) {
          final bar = inside(key, find.byType(LearningProgressBar));
          if (fraction == null) {
            expect(bar, findsNothing);
          } else {
            expect(tester.widget<LearningProgressBar>(bar).value, fraction);
          }
        }

        expectText('speaking', 'Nói · Forecast');
        expectText('speaking', '10/576 câu Forecast hiện hành đã xác nhận · 2%');
        expectBar('speaking', 10 / 576);
        expectText('writing', 'Viết · Task 2');
        expectText('writing', '1/7 đề Task 2 đã xác nhận hoàn thành · 14%');
        expectBar('writing', 1 / 7);
        expectText('translation', 'Luyện dịch câu');
        expectText('translation', '2 câu dịch');
        expectText('translation', 'Chưa xác định tổng');
        expectBar('translation', null);
        expectText('reading', '1 bài đã nộp');
        expectBar('reading', null);
        expectText('listening', 'Chưa theo dõi');
        expectBar('listening', null);

        // Failed source and retained count-only evidence must not become zero
        // or a measured denominator. Retry the actual screen.
        repo.snapshot = _snapshot(
          forecast: ProfileCoverageEvidence.count(10),
          task2: const ProfileCoverageEvidence.notTracked(),
          translation: const RoadmapSectionProgress.readFailed(),
        );
        router.pop();
        await tester.pumpAndSettle();
        await tester.ensureVisible(open);
        await tester.pumpAndSettle();
        await tester.tap(open);
        await tester.pumpAndSettle();
        expectText('speaking', '10 câu Forecast đã xác nhận trong lịch sử còn lưu');
        expectText('speaking', 'Chưa xác định tổng');
        expectBar('speaking', null);
        expectText('writing', 'Chưa theo dõi');
        expectBar('writing', null);
        expectText('translation', 'Chưa đọc được tiến độ');
        expectBar('translation', null);
        final retry = inside('translation', find.text('Thử lại'));
        repo.snapshot = _snapshot(
          forecast: const ProfileCoverageEvidence.readFailed(),
          task2: const ProfileCoverageEvidence.readFailed(),
          translation: RoadmapSectionProgress.count(
              RoadmapProgressUnit.sentences, 0),
        );
        await tester.ensureVisible(retry);
        await tester.pumpAndSettle();
        await tester.tap(retry);
        await tester.pumpAndSettle();
        expectText('speaking', 'Chưa đọc được tiến độ');
        expectBar('speaking', null);
        expectText('writing', 'Chưa đọc được tiến độ');
        expectBar('writing', null);
        expectText('translation', '0 câu dịch');
        expectBar('translation', null);
        repo.snapshot = _snapshot(
          forecast: ProfileCoverageEvidence.count(1, total: 576),
          task2: ProfileCoverageEvidence.count(0, total: 7),
          translation: RoadmapSectionProgress.count(
              RoadmapProgressUnit.sentences, 0),
        );
        final speakingRetry = inside('speaking', find.text('Thử lại'));
        await tester.ensureVisible(speakingRetry);
        await tester.pumpAndSettle();
        await tester.tap(speakingRetry);
        await tester.pumpAndSettle();
        expectText('speaking', '1/576 câu Forecast hiện hành đã xác nhận · <1%');
        expectBar('speaking', 1 / 576);
        expectText('writing', '0/7 đề Task 2 đã xác nhận hoàn thành · 0%');
        expectBar('writing', 0);
        expectText('translation', '0 câu dịch');
        expectBar('translation', null);
        expect(tester.takeException(), isNull);

        // Switching account while the retained page is visible clears every
        // private cohort and prevents stale callbacks from revealing it.
        UserScope.instance.selectForTesting('projection-owner-b');
        await tester.pumpAndSettle();
        expect(find.text('Phiên đăng nhập đã thay đổi'), findsOneWidget);
        for (final key in ['speaking', 'writing', 'translation']) {
          expect(row(key), findsNothing);
        }
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('Archived combined Speaking counts are not Forecast coverage',
      (tester) async {
    final repo = _ProjectionRepository(
      RoadmapProgressSnapshot({}, completion: CompletionProfileSnapshot(
        speaking: ProfileCoverageEvidence.count(99),
        shadowing: const ProfileCoverageEvidence.notTracked(),
        writing: ProfileCoverageEvidence.count(4),
      )),
      currentOnly: false,
    );
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.lightTheme,
      home: MaterialRoadmapScreen(repository: repo),
    ));
    await tester.pumpAndSettle();
    for (final key in ['speaking', 'writing']) {
      final row = find.byKey(ValueKey('progress-$key'));
      expect(find.descendant(of: row, matching: find.text('Chưa theo dõi')),
          findsOneWidget);
      expect(find.descendant(of: row, matching: find.byType(LearningProgressBar)),
          findsNothing);
    }
    expect(find.textContaining('99 câu Forecast'), findsNothing);
    expect(find.textContaining('4 đề Task 2'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final returnToA in [false, true]) {
    testWidgets('Late projection cannot republish old owner return=$returnToA',
        (tester) async {
      final result = _snapshot(
        forecast: ProfileCoverageEvidence.count(10, total: 576),
        task2: ProfileCoverageEvidence.count(1, total: 7),
        translation: RoadmapSectionProgress.count(
            RoadmapProgressUnit.sentences, 2),
      );
      final repo = _ProjectionRepository(result)
        ..delayed = Completer<RoadmapProgressSnapshot>();
      final launchLease = UserScope.instance.capture();
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.lightTheme,
        home: MaterialRoadmapScreen(
            repository: repo, launchLease: launchLease),
      ));
      for (var i = 0; i < 20 && repo.reads == 0; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(repo.reads, 1);
      UserScope.instance.selectForTesting('projection-owner-b');
      if (returnToA) UserScope.instance.selectForTesting('projection-owner-a');
      repo.delayed!.complete(result);
      await tester.pumpAndSettle();
      expect(find.text('Phiên đăng nhập đã thay đổi'), findsOneWidget);
      for (final key in ['speaking', 'writing', 'translation']) {
        expect(find.byKey(ValueKey('progress-$key')), findsNothing);
      }
      expect(tester.takeException(), isNull);
    });
  }
}
