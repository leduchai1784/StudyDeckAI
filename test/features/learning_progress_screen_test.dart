import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/profile/screens/learning_progress_screen.dart';
import 'package:studydeck_ai/models/roadmap_section_progress.dart';

RoadmapProgressSnapshot _example() => RoadmapProgressSnapshot({
      RoadmapSection.cefr:
          RoadmapSectionProgress.count(RoadmapProgressUnit.deckCards, 7),
      RoadmapSection.ielts:
          RoadmapSectionProgress.count(RoadmapProgressUnit.deckCards, 0),
      RoadmapSection.grammar: RoadmapSectionProgress.count(
          RoadmapProgressUnit.lessons, 3, total: 12),
      RoadmapSection.reading:
          RoadmapSectionProgress.count(RoadmapProgressUnit.submittedTests, 2),
      RoadmapSection.writing:
          RoadmapSectionProgress.count(RoadmapProgressUnit.sentences, 4),
      RoadmapSection.ipa: const RoadmapSectionProgress.readFailed(),
    });

Future<void> _mount(
  WidgetTester tester,
  Future<RoadmapProgressSnapshot> Function() load, {
  double width = 390,
  double scale = 1,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 844);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(size: Size(width, 844), textScaler: TextScaler.linear(scale)),
      child: LearningProgressScreen(loadProgress: load),
    ),
  ));
  await tester.pump();
}

Finder _row(String label) =>
    find.byKey(ValueKey('learning-progress-$label'));

Finder _inside(String label, String description) => find.descendant(
      of: _row(label),
      matching: find.text(description),
    );

void main() {
  setUp(() => UserScope.instance.selectForTesting('progress-a'));
  tearDown(() => UserScope.instance.selectForTesting(null));

  for (final width in [320.0, 390.0]) {
    for (final scale in [1.0, 1.5]) {
      testWidgets('progress groups at $width dp and $scale text scale',
          (tester) async {
        await _mount(tester, () async => _example(), width: width, scale: scale);
        await tester.pumpAndSettle();
        expect(find.text('Tiến độ học tập'), findsOneWidget);
        expect(find.text('Từ vựng'), findsOneWidget);
        expect(find.text('4 kỹ năng IELTS'), findsOneWidget);
        expect(find.text('Bài bổ trợ'), findsOneWidget);
        expect(_inside('CEFR', '7 thẻ đã học · Chưa xác định tổng'), findsOneWidget);
        expect(_inside('IELTS theo chủ đề', '0 thẻ đã học · Chưa xác định tổng'),
            findsOneWidget);
        expect(_inside('Reading', '2 bài đã nộp · Chưa xác định tổng'),
            findsOneWidget);
        for (final label in ['Listening', 'Speaking', 'Writing', 'Chép chính tả']) {
          expect(_inside(label, 'Chưa theo dõi tiến độ tổng'), findsOneWidget);
        }
        expect(_inside('Luyện dịch câu', '4 câu hoàn thành · Chưa xác định tổng'),
            findsOneWidget);
        expect(_inside('Phân biệt âm IPA', 'Chưa đọc được dữ liệu'), findsOneWidget);
        expect(_inside('Ngữ pháp', '3/12 bài đã hoàn thành'), findsOneWidget);
        expect(_inside('Ngữ pháp', '25%'), findsOneWidget);
        // Unknown tracks are visible but have no determinate progress value.
        for (final label in ['CEFR', 'IELTS theo chủ đề', 'Listening',
          'Reading', 'Speaking', 'Writing', 'Chép chính tả',
          'Phân biệt âm IPA', 'Luyện dịch câu']) {
          expect(find.byKey(ValueKey('learning-progress-track-$label')),
              findsOneWidget);
        }
        expect(find.byKey(const ValueKey('learning-progress-track-Ngữ pháp')),
            findsNothing);
        expect(find.byType(LinearProgressIndicator), findsOneWidget);
        expect(tester.widget<LinearProgressIndicator>(
            find.byType(LinearProgressIndicator)).value, 0.25);
        await tester.ensureVisible(_row('Luyện dịch câu'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('loading, failed read, retry, unknown totals and verified zero',
      (tester) async {
    final delayed = Completer<RoadmapProgressSnapshot>();
    var reads = 0;
    await _mount(tester, () {
      reads++;
      if (reads == 1) return delayed.future;
      return Future.value(RoadmapProgressSnapshot({
        RoadmapSection.grammar: RoadmapSectionProgress.count(
            RoadmapProgressUnit.lessons, 0, total: 12),
      }));
    });
    expect(_row('CEFR'), findsNothing);
    delayed.completeError(StateError('offline'));
    await tester.pumpAndSettle();
    expect(find.text('Chưa thể tải dữ liệu'), findsOneWidget);
    expect(_row('CEFR'), findsNothing);
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(_inside('CEFR', 'Chưa theo dõi tiến độ tổng'), findsOneWidget);
    expect(_inside('Ngữ pháp', '0/12 bài đã hoàn thành'), findsOneWidget);
    expect(_inside('Ngữ pháp', '0%'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(reads, 2);
  });

  testWidgets('stale result is rejected after A to B to A', (tester) async {
    final delayed = Completer<RoadmapProgressSnapshot>();
    await _mount(tester, () => delayed.future);
    UserScope.instance.selectForTesting('progress-b');
    await tester.pump();
    UserScope.instance.selectForTesting('progress-a');
    await tester.pump();
    delayed.complete(_example());
    await tester.pumpAndSettle();
    expect(find.text('Cần đăng nhập'), findsOneWidget);
    expect(_row('CEFR'), findsNothing);
    expect(find.byType(LinearProgressIndicator), findsNothing);
  });

  testWidgets('existing data is removed on sign out; guest cannot load',
      (tester) async {
    var reads = 0;
    Future<RoadmapProgressSnapshot> load() async {
      reads++;
      return _example();
    }
    await _mount(tester, load);
    await tester.pumpAndSettle();
    expect(_row('CEFR'), findsOneWidget);
    UserScope.instance.selectForTesting(null);
    await tester.pumpAndSettle();
    expect(_row('CEFR'), findsNothing);
    expect(find.text('Cần đăng nhập'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await _mount(tester, load);
    await tester.pumpAndSettle();
    expect(reads, 1);
    expect(find.text('Cần đăng nhập'), findsOneWidget);
  });
}
