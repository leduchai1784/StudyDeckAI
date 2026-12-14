import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/features/learning/pilot/pilot_repository.dart';
import 'package:studydeck_ai/features/learning/pilot/pilot_view.dart';
import 'package:studydeck_ai/features/learning/widgets/learning_overview.dart';
import 'package:studydeck_ai/main_phase4.dart' as preview;

void main() {
  test('rejects malformed and out-of-slice payloads', () {
    for (final input in ['', '{', '{"unit.other":{}}', '$pilotPayload ']) {
      expect(() => PilotRepository.decode(input), throwsFormatException);
    }
  });

  testWidgets('Learning overview gates the offline entry', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: LearningOverview()));
    expect(find.text(pilotTitle), pilotEnabled ? findsOneWidget : findsNothing);
  });

  testWidgets('standalone Learning entry opens each pinned lesson', (
    tester,
  ) async {
    preview.main();
    await tester.pumpAndSettle();
    if (!pilotEnabled) {
      expect(find.text(pilotTitle), findsNothing);
      return;
    }
    final units = PilotRepository.decode(pilotPayload).units;
    expect(units.keys, [
      'unit.a1.first-meeting',
      'unit.if.campus-registration',
    ]);
    await tester.tap(find.text(pilotTitle));
    await tester.pumpAndSettle();
    for (final unit in units.entries) {
      final tile = find.text(
        unit.key.startsWith('unit.a1.')
            ? 'Lần đầu gặp mặt'
            : 'Đăng ký ở trường',
      );
      await tester.ensureVisible(tile);
      await tester.tap(tile);
      await tester.pumpAndSettle();
      final ids = [
        'foundation',
        'listening',
        'reading',
        'speaking',
        'writing',
      ].map((skill) => 'lesson.${unit.key.substring(5)}.$skill');
      expect(unit.value.keys, orderedEquals(ids));
      for (final id in ids) {
        final entry = find.byKey(ValueKey(id));
        await tester.ensureVisible(entry);
        await tester.tap(entry);
        await tester.pumpAndSettle();
        expect(find.text(unit.value[id]!.first), findsOneWidget);
        expect(
          find.text('Chưa có audio.'),
          id.endsWith('.listening') ? findsOneWidget : findsNothing,
        );
        await tester.pageBack();
        await tester.pumpAndSettle();
      }
      await tester.tap(tile);
      await tester.pumpAndSettle();
    }
  });
}
