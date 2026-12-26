import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/models/material_progress.dart';
import 'package:studydeck_ai/shared/widgets/material_progress_widgets.dart';

const _module = MaterialModule.listening;
const _history = MaterialActivity(
  id: 'old',
  module: _module,
  title: 'Phân biệt âm IPA',
  ipaCategoryId: 'pair',
  status: MaterialProgressStatus.unavailable,
  note: 'Lượt đã lưu: 1/1 câu đã làm.',
);

MaterialActivity _row(MaterialProgressStatus status, int done) =>
    MaterialActivity(
      id: status.name,
      module: _module,
      title: status.label,
      status: status,
      done: done,
      total: 2,
    );

void main() {
  final completed = _row(MaterialProgressStatus.completed, 2);
  final review = _row(MaterialProgressStatus.reviewDue, 2);
  final started = _row(MaterialProgressStatus.inProgress, 1);
  final fresh = _row(MaterialProgressStatus.notStarted, 0);
  final unknown = _row(MaterialProgressStatus.unavailable, 2);

  test('unavailable raw totals cannot establish a module percentage', () {
    final mixed = MaterialModuleProgress(_module, [completed, review, unknown]);
    expect(mixed.completed, 2);
    expect(mixed.fraction, isNull);
    expect(MaterialModuleProgress(_module, [unknown]).fraction, isNull);
  });

  test('known status retains completion count but missing totals hide percent', () {
    const missing = MaterialActivity(
      id: 'saved',
      module: _module,
      title: 'Saved',
      status: MaterialProgressStatus.completed,
    );
    final data = MaterialModuleProgress(_module, [missing, fresh]);
    expect(data.completed, 1);
    expect(data.fraction, isNull);
    expect(MaterialModuleProgress(_module, [review, started]).fraction, 0.5);
  });

  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      final size = '$width dp dark=$dark';
      Future<void> show(WidgetTester tester, MaterialModuleProgress data) async {
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        var opens = 0;
        await tester.pumpWidget(MaterialApp(
          theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
          home: MediaQuery(
            data: MediaQueryData(
              size: Size(width, 844),
              textScaler: const TextScaler.linear(1.5),
            ),
            child: Scaffold(
              body: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  ModuleProgressCard(data: data, onTap: () => opens++),
                ],
              ),
            ),
          ),
        ));
        await tester.pumpAndSettle();
        await tester.tap(find.byType(ModuleProgressCard));
        await tester.pumpAndSettle();
        expect(opens, 1);
        expect(tester.takeException(), isNull);
      }

      testWidgets('historical IPA has no current denominator at $size',
          (tester) async {
        await show(tester, const MaterialModuleProgress(_module, [_history]));
        expect(find.textContaining('0/1'), findsNothing);
        expect(find.textContaining('Chưa xác định'), findsWidgets);
        expect(find.textContaining('%'), findsNothing);
        expect(find.byType(LinearProgressIndicator), findsNothing);
      });

      testWidgets('mixed evidence separates unknown rows at $size',
          (tester) async {
        await show(tester, MaterialModuleProgress(
            _module, [completed, started, fresh, unknown, _history]));
        expect(find.textContaining('1/3 học liệu đã hoàn thành'), findsOneWidget);
        expect(find.textContaining('2 học liệu chưa xác định'), findsOneWidget);
        expect(find.textContaining('1/5'), findsNothing);
        expect(find.textContaining('%'), findsNothing);
        expect(find.byType(LinearProgressIndicator), findsNothing);
      });

      testWidgets('verified zero, empty and error stay distinct at $size',
          (tester) async {
        await show(tester, MaterialModuleProgress(_module, [fresh, started]));
        expect(find.textContaining('0/2 học liệu đã hoàn thành'), findsOneWidget);
        expect(find.text('0%'), findsOneWidget);
        await show(tester, const MaterialModuleProgress(_module, []));
        expect(find.text('Chưa có dữ liệu theo dõi'), findsOneWidget);
        expect(find.textContaining('%'), findsNothing);
        await show(tester, MaterialModuleProgress(_module, [completed],
            error: 'Chưa đọc được tiến độ IPA.'));
        expect(find.text('Chưa đọc được tiến độ IPA.'), findsOneWidget);
        expect(find.textContaining('1/1'), findsNothing);
        expect(find.textContaining('%'), findsNothing);
      });
    }
  }
}
