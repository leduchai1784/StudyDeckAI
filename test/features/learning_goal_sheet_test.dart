import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/profile/widgets/learning_goal_sheet.dart';
import 'package:studydeck_ai/services/flashcard_progress_service.dart';
import 'package:studydeck_ai/services/roadmap_preferences_service.dart';

class _Store extends InMemorySharedPreferencesStore {
  _Store() : super.empty();
  bool reject = false;
  int writes = 0;
  @override
  Future<bool> setValue(String type, String key, Object value) async {
    writes++;
    if (reject) return false;
    return super.setValue(type, key, value);
  }
}

void main() {
  for (final width in [320, 390]) {
    for (final dark in [true, false]) {
      testWidgets('goals $width dark=$dark 150%', (t) async {
        final original = SharedPreferencesStorePlatform.instance;
        SharedPreferences.setMockInitialValues({});
        final store = _Store();
        SharedPreferencesStorePlatform.instance = store;
        final scope = UserScope.instance..selectForTesting('goal-a');
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = Size(width.toDouble(), 800);
        addTearDown(() {
          t.view.resetPhysicalSize();
          t.view.resetDevicePixelRatio();
          scope.selectForTesting(null);
          SharedPreferences.setMockInitialValues({});
          SharedPreferencesStorePlatform.instance = original;
        });
        final roadmap = RoadmapPreferencesService();
        final progress = FlashcardProgressService();
        final storage = UserScopedStorage();
        await storage.run(() async {
          await (await storage.open()).setString('progress.fixture', 'kept');
        });
        final baseline = await store.getAll();
        var notifications = 0;
        void changed() {
          notifications++;
        }

        RoadmapPreferencesService.changes.addListener(changed);
        addTearDown(
            () => RoadmapPreferencesService.changes.removeListener(changed));
        LearningGoalResult? saved;
        final boundary = GlobalKey();
        await t.pumpWidget(MaterialApp(
            theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
            builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: const TextScaler.linear(1.5)),
                child: RepaintBoundary(key: boundary, child: child!)),
            home: Scaffold(
                body: Builder(
                    builder: (context) => Center(
                        child: TextButton(
                            onPressed: () async {
                              saved = await showLearningGoalSheet(context);
                            },
                            child: const Text('Mở')))))));
        Future<void> tap(String label) async {
          final f = find.text(label);
          await t.ensureVisible(f);
          await t.pumpAndSettle();
          await t.tap(f);
          await t.pumpAndSettle();
        }

        bool selected(String label) => t
            .widget<FilterChip>(find.widgetWithText(FilterChip, label))
            .selected;
        await tap('Mở');
        expect(selected('Học đều tất cả'), isTrue);
        await tap('Nghe');
        await tap('Đọc');
        expect(selected('Học đều tất cả'), isFalse);
        expect(selected('Nghe'), isTrue);
        await tap('Nghe');
        expect(selected('Đọc'), isTrue);
        await tap('Viết');
        await tap('Nói');
        expect(selected('Nói'), isTrue);
        await tap('Nghe');
        expect(selected('Nghe'), isFalse);
        expect(find.text('Chỉ chọn tối đa 3 kỹ năng ưu tiên.'), findsOneWidget);
        if (const bool.fromEnvironment('CAPTURE_SKILL_PICKER')) {
          final render = boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          await t.runAsync(() async {
            final shot = await render.toImage(pixelRatio: 1);
            final bytes = await shot.toByteData(format: ui.ImageByteFormat.png);
            final folder = Directory('scratch/skill-picker')..createSync(recursive: true);
            await File('${folder.path}/$width-${dark ? 'dark' : 'light'}.png')
                .writeAsBytes(bytes!.buffer.asUint8List());
            shot.dispose();
          });
        }
        await tap('Nói');
        final minutes =
            dark ? (width == 320 ? 5 : 10) : (width == 320 ? 15 : 30);
        await tap('$minutes phút');
        await tap('Band 6.5');
        store.reject = true;
        await tap('Lưu mục tiêu');
        expect(find.text('Thử lại'), findsOneWidget);
        expect(await store.getAll(), baseline);
        expect((await roadmap.load()).savedSkills, isNull);
        expect(await progress.getSavedTargetBand(), isNull);
        expect(notifications, 0);
        store.reject = false;
        final prior = store.writes;
        await tap('Thử lại');
        expect(store.writes, prior + 1);
        expect(notifications, 1);
        expect(saved?.band, 6.5);
        expect(await progress.getSavedTargetBand(), 6.5);
        expect((await roadmap.load()).minutes, minutes);
        expect((await roadmap.load()).skills, {'reading', 'writing'});
        await tap('Mở');
        expect(selected('Đọc'), isTrue);
        expect(selected('Viết'), isTrue);
        await tap('Học đều tất cả');
        expect(selected('Đọc'), isFalse);
        expect(selected('Viết'), isFalse);
        await t.binding.handlePopRoute();
        await t.pumpAndSettle();
        expect(saved, isNull);
        expect((await roadmap.load()).skills, {'reading', 'writing'});
        await tap('Mở');
        await tap('Học đều tất cả');
        await tap('Bỏ mục tiêu IELTS');
        await tap('Lưu mục tiêu');
        expect(saved, isNotNull);
        expect(saved?.band, isNull);
        expect(await progress.getSavedTargetBand(), isNull);
        expect((await roadmap.load()).savedSkills, isEmpty);
        expect(
            await storage.run(() async =>
                (await storage.open()).getString('progress.fixture')),
            'kept');
        // A legacy >3 selection is read exactly and never auto-truncated.
        const legacy = ['reading', 'writing', 'listening', 'grammar'];
        await storage.run(() async => (await storage.open())
            .setStringList('roadmap.skills', legacy));
        expect((await roadmap.load()).savedSkills, legacy.toSet());
        final legacyWrites = store.writes;
        await tap('Mở');
        for (final label in ['Đọc', 'Viết', 'Nghe', 'Ngữ pháp']) {
          expect(selected(label), isTrue);
        }
        expect(find.textContaining('Đang ưu tiên 4 kỹ năng'), findsOneWidget);
        expect(t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Lưu mục tiêu')).onPressed, isNull);
        await tap('Nói');
        expect(selected('Nói'), isFalse);
        await tap('Ngữ pháp');
        expect(t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Lưu mục tiêu')).onPressed, isNotNull);
        await t.binding.handlePopRoute();
        await t.pumpAndSettle();
        expect(store.writes, legacyWrites);
        expect((await roadmap.load()).savedSkills, legacy.toSet());
        await tap('Mở');
        await tap('Học đều tất cả');
        await tap('Lưu mục tiêu');
        expect((await roadmap.load()).savedSkills, isEmpty);
        await tap('Mở');
        await tap('Nghe');
        final writes = store.writes;
        scope.selectForTesting('goal-b');
        scope.selectForTesting('goal-a');
        await t.pumpAndSettle();
        expect(find.text('Lưu mục tiêu'), findsNothing);
        expect(store.writes, writes);
        expect(t.takeException(), isNull);
      });
    }
  }
}
