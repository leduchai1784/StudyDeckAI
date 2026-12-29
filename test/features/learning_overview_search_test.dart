import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/features/learning/widgets/learning_overview.dart';

void main() {
  for (final (width, scale) in [(320.0, 1.0), (390.0, 1.0), (320.0, 1.5)]) {
    testWidgets('Single filtered skill uses full row at $width dp, scale $scale',
        (tester) async {
      tester.view.physicalSize = Size(width, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final capture = Platform.environment['LEARNING_SEARCH_CAPTURE_DIR'];
      final shotKey = GlobalKey();
      if (capture != null && scale == 1) {
        await tester.runAsync(() async {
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
      }
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.lightTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: RepaintBoundary(key: shotKey, child: child),
        ),
        home: const LearningOverview(),
      ));
      await tester.pumpAndSettle();
      expect(find.text('Học tập'), findsOneWidget);
      expect(find.text('Tìm kỹ năng, công cụ'), findsOneWidget);
      expect(find.text('Tìm học liệu'), findsNothing);
      expect(find.text('Xây nền tảng, luyện từng kỹ năng.'), findsNothing);
      Future<void> frame(String name) async {
        if (capture == null || scale != 1) return;
        final layer =
            shotKey.currentContext!.findRenderObject() as RenderRepaintBoundary;
        await tester.runAsync(() async {
          final image = await layer.toImage(pixelRatio: 2);
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          File('$capture/${width.toInt()}-$name.png')
              .writeAsBytesSync(png!.buffer.asUint8List());
          image.dispose();
        });
      }

      final search = find.byType(TextField);
      final reading = find.widgetWithText(InkWell, 'Reading');
      final listening = find.widgetWithText(InkWell, 'Listening');
      await tester.ensureVisible(reading);
      await tester.pumpAndSettle();
      final searchWidth = tester.getRect(search).width;
      final original = tester.getRect(reading);
      expect(original.width, lessThan(searchWidth));
      expect(original.top, tester.getRect(listening).top);
      expect(original.size, tester.getRect(listening).size);
      await frame('grid');

      await tester.ensureVisible(search);
      await tester.enterText(search, 'reading');
      await tester.pumpAndSettle();
      expect(reading, findsOneWidget);
      expect(listening, findsNothing);
      expect(tester.getRect(reading).width, closeTo(searchWidth, 1));
      expect(tester.takeException(), isNull);
      await frame('filtered');
      await tester.tap(find.byTooltip('Xóa tìm kiếm'));
      await tester.pumpAndSettle();
      expect(listening, findsOneWidget);
      expect(tester.getRect(reading).width, closeTo(original.width, 1));
      expect(tester.takeException(), isNull);
      await tester.enterText(search, 'Stepwells');
      await tester.pumpAndSettle();
      expect(find.text('Không tìm thấy kỹ năng phù hợp'), findsOneWidget);
      expect(find.text('Thử tên kỹ năng hoặc công cụ.'), findsOneWidget);
      await tester.tap(find.byTooltip('Xóa tìm kiếm'));
      await tester.pumpAndSettle();
      expect(reading, findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
