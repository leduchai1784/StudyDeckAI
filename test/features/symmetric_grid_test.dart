import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/shared/widgets/learning_ui.dart';
import 'package:studydeck_ai/shared/widgets/stitch_bento_card.dart';

void main() {
  for (final size in const [
    Size(320, 568),
    Size(360, 640),
    Size(360, 800),
    Size(375, 812),
    Size(390, 844),
    Size(412, 915),
    Size(430, 932),
    Size(800, 1280),
  ]) {
    for (final scale in [1.0, 1.3, 1.5, 2.0]) {
      testWidgets('Sibling cards align at $size scale $scale', (tester) async {
        tester.view.devicePixelRatio = 2;
        tester.view.physicalSize = size * 2;
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        await tester.pumpWidget(MaterialApp(
          theme: AppTheme.lightTheme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: const Scaffold(
              body: SingleChildScrollView(
            padding: EdgeInsets.all(20),
            child: LearningGrid(compact: true, children: [
              LearningStat(
                  key: ValueKey('first'),
                  label: 'Bài học hoàn thành hôm nay',
                  value: '0/1',
                  icon: Icons.task_alt),
              LearningStat(
                  key: ValueKey('second'),
                  label: 'Chuỗi ngày học',
                  value: '0',
                  icon: Icons.local_fire_department_outlined),
              LearningStat(
                  key: ValueKey('third'),
                  label: 'Ngày có hoạt động học tập được lưu trên thiết bị',
                  value: '100',
                  icon: Icons.event),
            ]),
          )),
        ));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final first = tester.getRect(find.byKey(const ValueKey('first')));
        final second = tester.getRect(find.byKey(const ValueKey('second')));
        final third = tester.getRect(find.byKey(const ValueKey('third')));
        expect(first.width, closeTo(second.width, .01));
        if ((first.top - second.top).abs() < .01) {
          expect(first.bottom, closeTo(second.bottom, .01));
          expect(second.left - first.right, closeTo(AppSpace.s16, .01));
          expect(third.top - first.bottom, closeTo(AppSpace.s16, .01));
          expect(third.width, closeTo(first.width, .01));
        } else {
          expect(second.top - first.bottom, closeTo(AppSpace.s16, .01));
          expect(third.top - second.bottom, closeTo(AppSpace.s16, .01));
        }
        await tester.ensureVisible(
            find.text('Ngày có hoạt động học tập được lưu trên thiết bị'));
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('Bento grid has matching horizontal and vertical visible gaps',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 1000);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: SingleChildScrollView(
              child: LearningGrid(children: [
            for (var i = 0; i < 3; i++)
              StitchBentoCard(
                margin: EdgeInsets.zero,
                icon: Icons.school,
                title: 'Kỹ năng $i',
                description: i == 0
                    ? 'Nội dung học tập dài hơn cần nhiều dòng để hiển thị đầy đủ và không cắt chữ.'
                    : 'Luyện tập',
                iconBackgroundColor: AppTheme.primaryContainer,
                iconColor: AppTheme.primary,
              ),
          ])),
        )));
    final cards = find.byType(StitchBentoCard);
    final first = tester.getRect(cards.at(0));
    final second = tester.getRect(cards.at(1));
    final third = tester.getRect(cards.at(2));
    expect(first.height, closeTo(second.height, .01));
    expect(second.left - first.right, closeTo(16, .01));
    expect(third.top - first.bottom, closeTo(16, .01));
    expect(tester.takeException(), isNull);
  });
}
