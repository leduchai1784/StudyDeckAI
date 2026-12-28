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
    for (final dark in [false, true]) {
    testWidgets('weekly flames and monthly navigation at $width 200% text, dark=$dark',
        (tester) async {
      tester.view.physicalSize = Size(width, 760);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(MaterialApp(
        theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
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
      final flame = find.descendant(of: mark,
          matching: find.byIcon(Icons.local_fire_department_outlined));
      expect(flame, findsOneWidget);
      expect((tester.getCenter(flame) - tester.getCenter(
          find.descendant(of: mark, matching: find.text('31')))).distance,
          lessThanOrEqualTo(1));
      _expectDayContrast(tester, studyDay, '31');
      expect(find.byKey(const ValueKey('study-day-2027-01-03')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Lịch'));
      await tester.pumpAndSettle();
      final sheet = find.byType(StudyCalendarSheet);
      Finder inSheet(Finder finder) => find.descendant(of: sheet, matching: finder);
      expect(inSheet(find.text('Tháng 1/2027')), findsOneWidget);
      expect(inSheet(find.text('1 ngày học trong tháng')), findsOneWidget);
      expect(inSheet(find.byIcon(Icons.local_fire_department_outlined)), findsOneWidget);
      _expectDayContrast(tester, inSheet(find.byKey(const ValueKey('study-day-2027-01-01'))), '1');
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
  }


  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      testWidgets('month sheet is stable across four, five and six week months '
          'at $width dark=$dark', (tester) async {
        tester.view.physicalSize = Size(width, 720);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        var historyOpenCount = 0;
        final dates = StudyCalendarDates({
          '2027-03-01', '2027-02-28', '2027-01-31', '2026-11-30',
        }, DateTime(2027, 3, 1));
        await tester.pumpWidget(MaterialApp(
          theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: const TextScaler.linear(1.5),
            ),
            child: child!,
          ),
          home: Scaffold(body: Builder(builder: (context) => TextButton(
            onPressed: () => showModalBottomSheet<void>(
              context: context,
              isScrollControlled: true,
              builder: (_) => StudyCalendarSheet(
                calendar: dates, onOpenHistory: () => historyOpenCount++,
              ),
            ),
            child: const Text('Mở lịch'),
          ))),
        ));
        await tester.tap(find.text('Mở lịch'));
        await tester.pumpAndSettle();
        final sheet = find.byType(StudyCalendarSheet);
        final geometry = tester.getRect(sheet);
        final historyAction = find.text('Danh sách ngày học');
        final actionGeometry = tester.getRect(historyAction);
        final headerTop = tester.getTopLeft(
            find.byTooltip('Đóng')).dy;
        final previous = find.byTooltip('Tháng trước');
        final next = find.byTooltip('Tháng sau');

        for (final (month, total) in [
          ('2027-03', 31),
          ('2027-02', 28),
          ('2027-01', 31),
          ('2026-12', 31),
          ('2026-11', 30),
        ]) {
          if (month != '2027-03') {
            await tester.tap(previous);
            await tester.pumpAndSettle();
          }
          final days = find.descendant(of: sheet, matching:
              find.byWidgetPredicate((w) => w.key is ValueKey<String> &&
                  (w.key! as ValueKey<String>).value.startsWith('study-day-')));
          expect(days, findsNWidgets(total));
          expect(days.evaluate().map((e) => e.widget.key).toSet().length,
              total);
          expect(tester.getRect(sheet), geometry, reason: month);
          expect(tester.getRect(historyAction), actionGeometry, reason: month);
          expect(tester.getTopLeft(find.byTooltip('Đóng')).dy, headerTop,
              reason: month);
          expect(tester.takeException(), isNull);
        }

        for (var i = 0; i < 4; i++) {
          await tester.tap(next);
          await tester.pumpAndSettle();
          expect(tester.getRect(sheet), geometry);
        }
        final nextButton = find.byWidgetPredicate((widget) =>
            widget is IconButton && widget.tooltip == 'Tháng sau');
        expect(tester.widget<IconButton>(nextButton).onPressed, isNull);
        await tester.ensureVisible(historyAction);
        await tester.pumpAndSettle();
        expect(historyAction.hitTestable(), findsOneWidget);
        await tester.tap(historyAction);
        await tester.pumpAndSettle();
        expect(historyOpenCount, 1);
        await tester.ensureVisible(find.byTooltip('Đóng'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Đóng'));
        await tester.pumpAndSettle();
        expect(sheet, findsNothing);
      });
    }
  }


  testWidgets('short calendar viewport keeps history action reachable and Back closes',
      (tester) async {
    tester.view.physicalSize = const Size(320, 400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var calls = 0;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.darkTheme,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: const TextScaler.linear(1.5)),
        child: child!,
      ),
      home: Scaffold(body: Builder(builder: (context) => TextButton(
        onPressed: () => showModalBottomSheet<void>(
          isScrollControlled: true,
          context: context,
          builder: (_) => StudyCalendarSheet(
            calendar: calendar, onOpenHistory: () => calls++,
          ),
        ),
        child: const Text('Mở lịch'),
      ))),
    ));
    await tester.tap(find.text('Mở lịch'));
    await tester.pumpAndSettle();
    final sheet = find.byType(StudyCalendarSheet);
    final action = find.descendant(of: sheet,
        matching: find.text('Danh sách ngày học'));
    await tester.ensureVisible(action);
    await tester.pumpAndSettle();
    expect(action.hitTestable(), findsOneWidget);
    await tester.tap(action);
    await tester.pumpAndSettle();
    expect(calls, 1);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(sheet, findsNothing);
    expect(tester.takeException(), isNull);
  });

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
    final stat = find.byTooltip('Xem lịch học');
    await tester.ensureVisible(stat);
    await tester.pumpAndSettle();
    await tester.tap(stat);
    await tester.pumpAndSettle();
    final sheet = find.byType(StudyCalendarSheet);
    expect(sheet, findsOneWidget);
    expect(find.text('Danh sách ngày học'), findsNothing);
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

void _expectDayContrast(WidgetTester tester, Finder day, String number) {
  final decoration = tester.widget<Container>(day).decoration! as BoxDecoration;
  final fill = decoration.color!;
  final flame = tester.widget<Icon>(find.descendant(
      of: day, matching: find.byIcon(Icons.local_fire_department_outlined)));
  final numeral = tester.widget<Text>(find.descendant(
      of: day, matching: find.text(number)));
  expect(_contrast(flame.color!, fill), greaterThanOrEqualTo(3));
  expect(_contrast(numeral.style!.color!, fill), greaterThanOrEqualTo(4.5));
  expect(_contrast(numeral.style!.color!, flame.color!), greaterThanOrEqualTo(4.5));
}

double _contrast(Color a, Color b) {
  final x = a.computeLuminance();
  final y = b.computeLuminance();
  return x >= y ? (x + .05) / (y + .05) : (y + .05) / (x + .05);
}
