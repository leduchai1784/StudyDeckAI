import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/skills/speaking/data/speaking_forecast_repository.dart';
import 'package:studydeck_ai/features/skills/speaking/screens/speaking_part1_topic_card.dart';
import 'package:studydeck_ai/features/skills/speaking/screens/speaking_practice_screen.dart';

import 'speaking_cloud_fixture.dart';

const _expired =
    'Phiên luyện nói đã kết thúc. Hãy mở lại chủ đề để luyện tiếp.';

void main() {
  useSpeakingFixture();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('speaking-entry-a');
  });
  tearDown(() => UserScope.instance.selectForTesting(null));

  void mockMedia(WidgetTester tester, List<String> calls) {
    final messenger = tester.binding.defaultBinaryMessenger;
    void channel(String name, Future<dynamic> Function(MethodCall) handler) {
      messenger.setMockMethodCallHandler(MethodChannel(name), handler);
      addTearDown(() => messenger.setMockMethodCallHandler(
          MethodChannel(name), null));
    }
    channel('flutter_tts', (call) async {
      calls.add('tts:${call.method}');
      return 1;
    });
    channel('xyz.luan/audioplayers.global', (call) async {
      calls.add('player-global:${call.method}');
      return null;
    });
    channel('xyz.luan/audioplayers.global/events', (_) async => null);
    channel('xyz.luan/audioplayers', (call) async {
      calls.add('player:${call.method}');
      if (call.method == 'create') {
        channel('xyz.luan/audioplayers/events/${call.arguments['playerId']}',
            (_) async => null);
      }
      return null;
    });
    channel('com.llfbandit.record/messages', (call) async {
      calls.add('recorder:${call.method}');
      return null;
    });
  }

  Future<GoRouter> mount(WidgetTester tester, String path, double width,
      bool dark, List<String> media) async {
    tester.view.physicalSize = Size(width, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    mockMedia(tester, media);
    await tester.runAsync(() => SpeakingForecastRepository.ensureLoaded());
    final router = GoRouter(initialLocation: path, routes: userRoutes);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(
      theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
      routerConfig: router,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: const TextScaler.linear(1.5)),
        child: child!,
      ),
    ));
    await tester.pumpAndSettle();
    return router;
  }

  Future<void> readyTap(WidgetTester tester, Finder button) async {
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
  }

  Future<void> back(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  }

  final practice = find.byType(SpeakingPracticeScreen);
  void expectExpired() {
    expect(practice, findsOneWidget);
    expect(find.text(_expired), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
  }

  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      for (final path in [
        '/speaking/part1-compulsory',
        '/speaking/part1-topics',
      ]) {
        testWidgets('Speaking $path keeps first queued topic $width dark=$dark',
            (tester) async {
          final media = <String>[];
          await mount(tester, path, width, dark, media);
          final cards = find.byType(SpeakingPart1TopicCard);
          expect(cards.evaluate().length, greaterThanOrEqualTo(2));
          final first = tester.widget<SpeakingPart1TopicCard>(cards.first);
          final second = tester.widget<SpeakingPart1TopicCard>(cards.at(1));
          final firstAction = find.descendant(
              of: cards.first, matching: find.text('Luyện tập'));
          await readyTap(tester, firstAction);
          // An action queued from another card in the old frame cannot
          // replace the first-selected topic or add another practice route.
          first.onPractice(0);
          second.onPractice(0);
          await tester.pumpAndSettle();
          expect(tester.widget<SpeakingPracticeScreen>(practice).topic.id,
              first.topic.id);
          await back(tester);
          expect(practice, findsNothing);
          final secondAction = find.descendant(
              of: cards.at(1), matching: find.text('Luyện tập'));
          await readyTap(tester, secondAction);
          await tester.pumpAndSettle();
          expect(tester.widget<SpeakingPracticeScreen>(practice).topic.id,
              second.topic.id);
          await back(tester);
          expect(practice, findsNothing);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox.shrink());
        });
      }

      for (final path in [
        '/speaking/part1-compulsory',
        '/speaking/part1-topics',
        '/speaking/part2-3',
        '/speaking/forecast',
      ]) {
        testWidgets('Speaking $path rejects account switch before mount $width dark=$dark',
            (tester) async {
          final media = <String>[];
          await mount(tester, path, width, dark, media);
          final launch = find.text('Luyện tập').first;
          media.clear();
          await readyTap(tester, launch);
          UserScope.instance.selectForTesting('speaking-entry-b');
          await tester.pumpAndSettle();
          expectExpired();
          // No old session may initialize even synthetic TTS/player/recorder.
          expect(media, isEmpty);
          await back(tester);
          expect(practice, findsNothing);
          expect(media, isEmpty);
          await readyTap(tester, launch);
          await tester.pumpAndSettle();
          expect(practice, findsOneWidget);
          expect(find.text(_expired), findsNothing);
          expect(find.byType(TextField), findsOneWidget);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox.shrink());
        });
      }

      testWidgets('Speaking Part2 detail rejects owner switch and keeps Back $width dark=$dark',
          (tester) async {
        final media = <String>[];
        await mount(tester, '/speaking/part2-3', width, dark, media);
        await readyTap(tester, find.text('Xem đề').first);
        await tester.pumpAndSettle();
        media.clear();
        await readyTap(tester, find.text('Luyện tập từ Part 2'));
        UserScope.instance.selectForTesting('speaking-entry-b');
        await tester.pumpAndSettle();
        expectExpired();
        expect(media, isEmpty);
        await back(tester);
        expect(practice, findsNothing);
        expect(find.text('Luyện tập từ Part 2'), findsNothing,
            reason: 'practice replaces the preview on this route');
        expect(find.text('Xem đề'), findsWidgets);
        expect(media, isEmpty);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      });

      testWidgets('Speaking mixed confirmation cannot adopt new owner $width dark=$dark',
          (tester) async {
        final media = <String>[];
        await mount(tester, '/speaking/forecast', width, dark, media);
        await readyTap(tester, find.text('Luyện tổng hợp Part 1–3'));
        await tester.pumpAndSettle();
        expect(find.text('Bắt đầu phiên luyện'), findsOneWidget);
        UserScope.instance.selectForTesting('speaking-entry-b');
        media.clear();
        await readyTap(tester, find.text('Bắt đầu phiên luyện'));
        await tester.pumpAndSettle();
        expect(practice, findsNothing);
        expect(find.text('Luyện tổng hợp Part 1–3'), findsOneWidget);
        expect(media, isEmpty);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      });

      testWidgets('Speaking Roulette cannot launch new owner after old action $width dark=$dark',
          (tester) async {
        final media = <String>[];
        await mount(tester, '/speaking/roulette', width, dark, media);
        final launch = find.byKey(const ValueKey('roulette-practice'));
        media.clear();
        await readyTap(tester, launch);
        UserScope.instance.selectForTesting('speaking-entry-b');
        await tester.pumpAndSettle();
        // The async audio stop can either finish before owner switch (stale
        // route) or after (cancelled launch); neither may open a new editor.
        if (practice.evaluate().isNotEmpty) {
          expectExpired();
          await back(tester);
        }
        expect(practice, findsNothing);
        expect(media, isEmpty);
        expect(launch, findsOneWidget);
        await readyTap(tester, launch);
        await tester.pumpAndSettle();
        expect(practice, findsOneWidget);
        expect(find.text(_expired), findsNothing);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      });

      testWidgets('Speaking intentional guest direct route remains open $width dark=$dark',
          (tester) async {
        final media = <String>[];
        UserScope.instance.selectForTesting(null);
        final router = await mount(tester, '/speaking', width, dark, media);
        final topic = SpeakingForecastRepository.getAllTopics().first;
        router.push<void>('/speaking/practice',
            extra: {'topic': topic, 'initialIndex': 0});
        await tester.pumpAndSettle();
        expect(practice, findsOneWidget);
        expect(find.text(_expired), findsNothing);
        expect(find.byType(TextField), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }
  }
}
