import 'dart:io';
import 'dart:ui' as ui;
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/features/home/screens/home_screen.dart';
import 'package:studydeck_ai/services/roadmap_progress_service.dart';
import 'package:studydeck_ai/shared/widgets/learning_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final loader = FontLoader('BeVietnamPro');
    for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      loader.addFont(rootBundle.load('assets/fonts/be_vietnam_pro/BeVietnamPro-$weight.ttf'));
    }
    await loader.load();
    final material = FontLoader('MaterialIcons');
    final bundledIcons = File('${Platform.environment["RUNNER_TEMP"]}/studydeck-flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
    material.addFont(Future.value(ByteData.sublistView(await bundledIcons.readAsBytes())));
    await material.load();
  });
  for (final width in [320.0, 390.0]) {
    testWidgets('Render synthetic Home fixture $width', (tester) async {
      final isNarrow = width == 320;
      final shot = GlobalKey();
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, isNarrow ? 640 : 844);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      const daily = RoadmapDailyGoalSummary(
        targetLessons: 2,
        completedLessons: 1,
        remainingLessons: 1,
        progressPercent: .5,
        timeGoalLabel: '15 phút',
        subtitle: '',
        nextLessonId: '',
        nextLessonTitle: '',
        nextLessonRoute: '/learning',
      );
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.lightTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(isNarrow ? 1.4 : 1),
          ),
          child: child!,
        ),
        home: RepaintBoundary(
          key: shot,
          child: LearningPage(
            title: 'Trang chủ',
            showAppBar: false,
            children: [
              HomeFoundation(
                data: HomeSnapshot(
                  streak: 3,
                  roadmap: daily,
                  dueCount: 2,
                  continuingDeck: isNarrow ? null : 'A1',
                  continuingIndex: isNarrow ? 0 : 7,
                ),
              ),
            ],
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.text(isNarrow ? 'Ôn ngay' : 'Học tiếp'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.runAsync(() async {
        final boundary = shot.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final image = await boundary.toImage(pixelRatio: 1);
        final data = (await image.toByteData(format: ui.ImageByteFormat.png))!;
        File('/tmp/studydeck-home-fixture/home-fixture-${width.toInt()}.png')
          .writeAsBytesSync(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
        image.dispose();
      });
    });
  }
}
