import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/skills/writing/data/writing_translation_repository.dart';
import 'package:studydeck_ai/features/skills/writing/models/writing_translation_model.dart';
import 'package:studydeck_ai/features/skills/writing/screens/writing_translation_hub_screen.dart';
import 'package:studydeck_ai/features/skills/writing/screens/writing_translation_topics_screen.dart';

import 'writing_translation_fixture.dart';

class _DeferredProgress extends WritingTranslationRepository {
  _DeferredProgress() : super(useCloud: false);

  Completer<void>? gate;

  @override
  Future<Set<int>> getCompletedSentenceIndices(String exerciseId,
      {bool strict = false}) async {
    final pending = gate;
    if (pending != null) await pending.future;
    return super.getCompletedSentenceIndices(exerciseId, strict: strict);
  }
}

void main() {
  useWritingTranslationFixture();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('translation-scroll-fixture');
  });
  tearDown(() => UserScope.instance.selectForTesting(null));

  for (final width in [320.0, 390.0]) {
    Future<void> mount(WidgetTester t, Widget home) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = Size(width, 640);
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(
        theme: AppTheme.lightTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(width == 320 ? 1.5 : 1)),
          child: child!,
        ),
        home: home,
      ));
      await t.pumpAndSettle();
    }

    double scrollOffset(WidgetTester t) {
      final list = find.byType(SingleChildScrollView).first;
      final scrollable = find.descendant(
          of: list, matching: find.byType(Scrollable)).first;
      return t.state<ScrollableState>(scrollable).position.pixels;
    }

    testWidgets('Return to topic list retains scroll during delayed receipt read $width',
        (t) async {
      final repo = _DeferredProgress();
      final lessons = await repo.getExercisesByStep(2);
      final target = lessons[11];
      await mount(t, WritingTranslationTopicsScreen(
          stepMeta: WritingTranslationStepMeta.allSteps[1], repository: repo));
      final title = find.text(target.title);
      await t.ensureVisible(title);
      await t.pumpAndSettle();
      final before = scrollOffset(t);
      expect(before, greaterThan(0));
      await t.tap(title);
      await t.pumpAndSettle();
      expect(find.text(target.sentences.first.vi), findsOneWidget);
      final pending = Completer<void>();
      repo.gate = pending;
      await t.binding.handlePopRoute();
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      // A delayed progress read must not replace the catalog with a spinner.
      expect(find.byType(WritingTranslationTopicsScreen), findsOneWidget);
      expect(title, findsOneWidget);
      expect(scrollOffset(t), closeTo(before, 1));
      pending.complete();
      repo.gate = null;
      await t.pumpAndSettle();
      expect(scrollOffset(t), closeTo(before, 1));
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('Revoked owner cannot restore a delayed catalogue $width',
        (t) async {
      final repo = _DeferredProgress();
      final lessons = await repo.getExercisesByStep(1);
      await mount(t, WritingTranslationTopicsScreen(
          stepMeta: WritingTranslationStepMeta.allSteps[0], repository: repo));
      final title = find.text(lessons.first.title);
      await t.tap(title);
      await t.pumpAndSettle();
      final pending = Completer<void>();
      repo.gate = pending;
      await t.binding.handlePopRoute();
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      UserScope.instance.selectForTesting('different-owner');
      await t.pumpAndSettle();
      expect(find.text('Phiên học đã kết thúc vì tài khoản thay đổi.'),
          findsOneWidget);
      expect(title, findsNothing);
      pending.complete();
      repo.gate = null;
      await t.pumpAndSettle();
      expect(title, findsNothing);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('Return to five-step hub retains scroll during delayed progress $width',
        (t) async {
      final repo = _DeferredProgress();
      await mount(t, WritingTranslationHubScreen(repository: repo));
      final target = find.text(WritingTranslationStepMeta.allSteps.last.title);
      await t.ensureVisible(target);
      await t.pumpAndSettle();
      final before = scrollOffset(t);
      expect(before, greaterThan(0));
      await t.tap(target);
      await t.pumpAndSettle();
      expect(find.byType(WritingTranslationTopicsScreen), findsOneWidget);
      final pending = Completer<void>();
      repo.gate = pending;
      await t.binding.handlePopRoute();
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      expect(find.byType(WritingTranslationHubScreen), findsOneWidget);
      expect(target, findsOneWidget);
      expect(scrollOffset(t), closeTo(before, 1));
      pending.complete();
      repo.gate = null;
      await t.pumpAndSettle();
      expect(scrollOffset(t), closeTo(before, 1));
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox.shrink());
    });
  }
}
