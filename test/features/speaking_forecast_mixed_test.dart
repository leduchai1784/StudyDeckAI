import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/skills/speaking/data/speaking_forecast_repository.dart';
import 'package:studydeck_ai/features/skills/speaking/models/speaking_model.dart';
import 'package:studydeck_ai/features/skills/speaking/screens/speaking_forecast_screen.dart';
import 'package:studydeck_ai/features/skills/speaking/screens/speaking_practice_screen.dart';

import 'speaking_cloud_fixture.dart';

void main() {
  var fault = 'none';
  useSpeakingFixture(fault: () => fault);
  setUp(() {
    fault = 'none';
    SpeakingForecastRepository.clearCache();
    UserScope.instance.selectForTesting('mixed-speaking-fixture');
  });
  tearDown(() => UserScope.instance.selectForTesting(null));

  Future<void> mount(WidgetTester tester, ThemeData theme, double scale) async {
    await tester.runAsync(() async {
      await tester.pumpWidget(MaterialApp(
        theme: theme,
        home: const SpeakingForecastScreen(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
      ));
      try {
        await SpeakingForecastRepository.ensureLoaded();
      } catch (_) {}
    });
    await tester.pumpAndSettle();
  }

  testWidgets('Legacy Speaking fails closed and can retry without fake exam',
      (tester) async {
    fault = 'unready';
    await mount(tester, AppTheme.lightTheme, 1);
    expect(find.text('Không thể tải chủ đề Speaking.'), findsOneWidget);
    expect(find.text('Luyện tổng hợp Part 1–3'), findsNothing);
    expect(SpeakingForecastRepository.getAllTopics(), isEmpty);
    fault = 'none';
    await tester.runAsync(() async {
      await tester.tap(find.text('Thử lại'));
      await SpeakingForecastRepository.ensureLoaded();
    });
    await tester.pumpAndSettle();
    expect(find.text('Luyện tổng hợp Part 1–3'), findsOneWidget);
    expect(SpeakingForecastRepository.getAllTopics(), hasLength(112));
    expect(tester.takeException(), isNull);
  });

  for (final (width, brightness, scale) in [
    (320.0, Brightness.dark, 1.5),
    (390.0, Brightness.light, 1.0),
  ]) {
    testWidgets('Legacy mixed Speaking uses real questions $width $brightness',
        (tester) async {
      tester.view.physicalSize = Size(width, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final messenger = tester.binding.defaultBinaryMessenger;
      void mock(String name, Future<dynamic> Function(MethodCall) handler) {
        messenger.setMockMethodCallHandler(MethodChannel(name), handler);
        addTearDown(() => messenger.setMockMethodCallHandler(MethodChannel(name), null));
      }
      mock('flutter_tts', (_) async => 1);
      mock('xyz.luan/audioplayers.global', (_) async => null);
      mock('xyz.luan/audioplayers.global/events', (_) async => null);
      mock('xyz.luan/audioplayers', (call) async {
        if (call.method == 'create') {
          mock('xyz.luan/audioplayers/events/${call.arguments['playerId']}',
              (_) async => null);
        }
        return null;
      });
      mock('com.llfbandit.record/messages', (call) async {
        if (call.method == 'create') {
          mock('com.llfbandit.record/events/${call.arguments['recorderId']}',
              (_) async => null);
        }
        return null;
      });

      await mount(tester, brightness == Brightness.dark
          ? AppTheme.darkTheme : AppTheme.lightTheme, scale);
      expect(find.text('PART 1 CƠ BẢN (2)'), findsOneWidget);
      expect(find.text('PART 1 CHỦ ĐỀ (44)'), findsOneWidget);
      expect(find.text('PART 2 + 3 (66)'), findsOneWidget);
      expect(find.textContaining('BẮT BUỘC THI'), findsNothing);
      expect(find.textContaining('thi thật'), findsNothing);
      final entry = find.text('Luyện tổng hợp Part 1–3');
      await tester.ensureVisible(entry);
      await tester.tap(entry);
      await tester.pumpAndSettle();
      expect(find.textContaining('không có giám khảo AI'), findsOneWidget);
      final countLabel = tester.widget<Text>(
          find.textContaining('câu lấy từ kho chủ đề đã tải.')).data!;
      final number = int.parse(countLabel.split(' ').first);
      expect(number, inInclusiveRange(4, 10));
      final start = find.text('Bắt đầu phiên luyện');
      await tester.ensureVisible(start);
      await tester.tap(start);
      await tester.pumpAndSettle();
      final practice = tester.widget<SpeakingPracticeScreen>(
          find.byType(SpeakingPracticeScreen));
      final all = SpeakingForecastRepository.getAllTopics()
          .expand((item) => item.questions).toList();
      expect(practice.topic.questions, hasLength(number));
      expect(practice.topic.questions.every((q) => all.any((source) =>
          source.id == q.id && source.questionText == q.questionText &&
          source.part == q.part)), isTrue);
      expect(practice.topic.questions.where((q) => q.part == SpeakingPart.part2),
          hasLength(1));
      final parts = practice.topic.questions.map((q) => q.part.index).toList();
      expect(parts.toSet(), {0, 1, 2});
      expect(parts, [...parts]..sort());
      expect(practice.topic.bandTarget, 'Tham khảo');
      expect(practice.initialQuestionIndex, 0);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
