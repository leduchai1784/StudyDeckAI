import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/features/profile/screens/profile_screen.dart';
import 'package:studydeck_ai/features/profile/widgets/study_calendar.dart';
import 'package:studydeck_ai/models/user_profile.dart';

void main() {
  final calendar = StudyCalendarDates({
    '2026-12-28', '2026-12-31', '2027-01-01',
    '2027-01-02', // future
    '2026-12-32', '2026-02-29', '2026-1-01', 'not-a-date',
  }, DateTime(2027, 1, 1, 23));

  test('strict local dates and Mon-Sun cross-year week', () {
    expect(calendar.days, {'2026-12-28', '2026-12-31', '2027-01-01'});
    expect(calendar.monday, DateTime(2026, 12, 28));
    expect(calendar.monthCount(DateTime(2026, 12)), 2);
    expect(calendar.monthCount(DateTime(2027, 1)), 1);
    expect(calendar.monthCount(DateTime(2027, 2)), 0);
  });

  for (final width in [320.0, 390.0]) {
    testWidgets('weekly flames and monthly navigation at $width 200% text',
        (tester) async {
      tester.view.physicalSize = Size(width, 760);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.lightTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: const TextScaler.linear(2),
          ),
          child: child!,
        ),
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(children: [
              StudyWeekStrip(calendar: calendar),
              Builder(builder: (context) => TextButton(
                child: const Text('Lịch'),
                onPressed: () => showModalBottomSheet<void>(
                  context: context, isScrollControlled: true,
                  builder: (_) => StudyCalendarSheet(calendar: calendar),
                ),
              )),
            ]),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.local_fire_department_outlined), findsNWidgets(3));
      final studyDay = find.byKey(const ValueKey('study-day-2026-12-31'));
      final mark = find.descendant(of: studyDay, matching: find.byType(Stack));
      expect(find.descendant(of: mark, matching: find.text('31')), findsOneWidget);
      expect(find.descendant(of: mark,
          matching: find.byIcon(Icons.local_fire_department_outlined)), findsOneWidget);
      expect(find.byKey(const ValueKey('study-day-2027-01-03')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Lịch'));
      await tester.pumpAndSettle();
      final sheet = find.byType(StudyCalendarSheet);
      Finder inSheet(Finder finder) => find.descendant(of: sheet, matching: finder);
      expect(inSheet(find.text('Tháng 1/2027')), findsOneWidget);
      expect(inSheet(find.text('1 ngày học trong tháng')), findsOneWidget);
      expect(inSheet(find.byIcon(Icons.local_fire_department_outlined)), findsOneWidget);
      final nextMonth = find.byWidgetPredicate(
          (widget) => widget is IconButton && widget.tooltip == 'Tháng sau');
      expect(tester.widget<IconButton>(nextMonth).onPressed, isNull);
      await tester.tap(find.byTooltip('Tháng trước'));
      await tester.pumpAndSettle();
      expect(inSheet(find.text('Tháng 12/2026')), findsOneWidget);
      expect(inSheet(find.text('2 ngày học trong tháng')), findsOneWidget);
      expect(inSheet(find.byIcon(Icons.local_fire_department_outlined)), findsNWidgets(2));
      expect(tester.takeException(), isNull);
      await tester.tap(find.byTooltip('Tháng sau'));
      await tester.pumpAndSettle();
      expect(inSheet(find.text('Tháng 1/2027')), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(sheet, findsNothing);
    });
  }

  testWidgets('zero dates still open calendar from whole activity stat',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.lightTheme,
      home: Scaffold(
        body: SingleChildScrollView(
          child: ProfileFoundation(
            data: ProfileSnapshot(
              user: UserProfileModel(name: 'Fixture'),
              targetBand: null,
              streak: 0,
              favoriteCount: 0,
              activityDays: 0,
              completedDecks: 0,
              history: const [],
            ),
          ),
        ),
      ),
    ));
    final stat = find.text('Ngày hoạt động');
    await tester.ensureVisible(stat);
    await tester.pumpAndSettle();
    await tester.tap(stat);
    await tester.pumpAndSettle();
    final sheet = find.byType(StudyCalendarSheet);
    expect(sheet, findsOneWidget);
    expect(find.descendant(of: sheet, matching: find.byIcon(Icons.close)), findsOneWidget);
    expect(find.descendant(of: sheet, matching: find.text('Đóng')), findsNothing);
    expect(find.text('0 ngày học trong tháng'), findsOneWidget);
    expect(find.descendant(of: sheet,
        matching: find.byIcon(Icons.local_fire_department_outlined)), findsNothing);
    await tester.ensureVisible(find.byTooltip('Đóng'));
    await tester.tap(find.byTooltip('Đóng'));
    await tester.pumpAndSettle();
    expect(sheet, findsNothing);
    expect(tester.takeException(), isNull);
  });
}
