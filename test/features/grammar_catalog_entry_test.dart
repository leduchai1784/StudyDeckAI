import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/grammar/data/grammar_lessons_repository.dart';
import 'package:studydeck_ai/features/learning/screens/course_list_screen.dart';

import 'catalog_fixture.dart';

void main() {
  // Use one actual bundled reference lesson through the public catalog contract.
  // The release has no other parts or advanced lessons, not a fabricated score.
  final source = (jsonDecode(
          File('assets/data/grammar_lessons.json').readAsStringSync()) as List)
      .cast<Map<String, dynamic>>();
  final reference =
      source.firstWhere((lesson) => lesson['category'] == 'reference');
  useCatalogFixture(grammarLessons: [reference]);

  for (final (width, scale) in [
    (320.0, 1.0),
    (390.0, 1.0),
    (320.0, 1.5),
  ]) {
    testWidgets('Partial grammar catalog $width dp text scale $scale',
        (tester) async {
      tester.view.physicalSize = Size(width, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      UserScope.instance.selectForTesting('grammar-catalog-fixture');
      addTearDown(() => UserScope.instance.selectForTesting(null));
      GrammarLessonsRepository.instance.clearCache();
      final capture = Platform.environment['GRAMMAR_CATALOG_CAPTURE_DIR'];
      final shot = GlobalKey();

      await tester.runAsync(() async {
        if (capture != null && scale == 1) {
          final font = FontLoader('BeVietnamPro');
          for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
            font.addFont(rootBundle
                .load('assets/fonts/be_vietnam_pro/BeVietnamPro-$weight.ttf'));
          }
          await font.load();
          await (FontLoader('MaterialIcons')
                ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
              .load();
        }
        await GrammarLessonsRepository.instance.getAllLessons();
        await tester.pumpWidget(MaterialApp(
          theme: AppTheme.lightTheme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: RepaintBoundary(key: shot, child: child),
          ),
          home: const CourseListScreen(),
        ));
      });
      await tester.pumpAndSettle();
      Future<void> frame(String name) async {
        if (capture == null || scale != 1) return;
        final boundary =
            shot.currentContext!.findRenderObject() as RenderRepaintBoundary;
        await tester.runAsync(() async {
          final image = await boundary.toImage(pixelRatio: 2);
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          File('$capture/${width.toInt()}-$name.png')
              .writeAsBytesSync(png!.buffer.asUint8List());
          image.dispose();
        });
      }

      expect(find.text('Toàn Tập (1 Chủ Đề)'), findsOneWidget);
      expect(find.text('Chưa có bài học'), findsNWidgets(5));
      expect(find.text('Chưa xác minh tiến độ'), findsOneWidget);
      expect(find.byKey(const ValueKey('grammar-part-progress-1')), findsNothing);
      expect(tester.takeException(), isNull);
      await frame('partial');
      final missingPart = find.text('Động Từ & Thì');
      await tester.ensureVisible(missingPart);
      await tester.tap(missingPart);
      await tester.pumpAndSettle();
      // A partial release does not navigate to a blank part.
      expect(find.text('Toàn Tập (1 Chủ Đề)'), findsOneWidget);
      expect(find.byTooltip('Quay lại 6 Phần lớn'), findsNothing);

      final availablePart = find.text('Từ Loại & Cấu Tạo Từ');
      await tester.ensureVisible(availablePart);
      await tester.tap(availablePart);
      await tester.pumpAndSettle();
      expect(find.byTooltip('Quay lại 6 Phần lớn'), findsOneWidget);
      expect(find.textContaining('1.1'), findsWidgets);
      expect(find.textContaining('Bắt đầu học chuyên đề'), findsNothing);
      expect(tester.takeException(), isNull);
      await frame('part-detail');
      await tester.tap(find.byTooltip('Quay lại 6 Phần lớn'));
      await tester.pumpAndSettle();

      final search = find.byType(TextField);
      await tester.ensureVisible(search);
      await tester.enterText(search, 'topic-not-in-release');
      await tester.pumpAndSettle();
      expect(find.text('Không tìm thấy chủ đề nào'), findsOneWidget);
      expect(find.text('Xóa tìm kiếm'), findsOneWidget);
      await frame('search-empty');
      final clear = find.text('Xóa tìm kiếm');
      await tester.ensureVisible(clear);
      await tester.tap(clear);
      await tester.pumpAndSettle();
      expect(find.text('Từ Loại & Cấu Tạo Từ'), findsOneWidget);

      final advanced = find.text('Nâng Cao (Band 7+)');
      await tester.ensureVisible(advanced);
      await tester.tap(advanced);
      await tester.pumpAndSettle();
      expect(find.text('Chưa có bài ngữ pháp nâng cao'), findsOneWidget);
      expect(find.text('Không tìm thấy chủ đề nào'), findsNothing);
      expect(tester.takeException(), isNull);
      await frame('advanced-empty');

      // Retry re-reads the catalog rather than treating no data as a search error.
      final retry = find.text('Thử lại');
      await tester.ensureVisible(retry);
      await tester.runAsync(() async {
        await tester.tap(retry);
        await tester.pump();
        await Future<void>.delayed(const Duration(milliseconds: 150));
      });
      await tester.pumpAndSettle();
      expect(find.text('Chưa có bài ngữ pháp nâng cao'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
