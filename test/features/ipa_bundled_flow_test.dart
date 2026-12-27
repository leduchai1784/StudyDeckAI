// Synthetic account/catalog fixture using the exact repository b/p snapshot.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/skills/listening/data/ipa_bundled_catalog.dart';
import 'package:studydeck_ai/features/skills/listening/data/ipa_bundled_playback.dart';
import 'package:studydeck_ai/features/skills/listening/data/ipa_mock_data.dart';
import 'package:studydeck_ai/features/skills/listening/screens/listening_ipa_screen.dart';
import 'package:studydeck_ai/services/ipa_progress_service.dart';
import 'package:studydeck_ai/services/listening_service.dart';
import 'package:studydeck_ai/services/tts_service.dart';

import '../support/ipa_practice_fixtures.dart';

final _pair = IpaMockData.allCategories
    .firstWhere((p) => p.id == IpaBundledCatalog.categoryId);

class _BundledFixture implements IpaBundledPlayer {
  final calls = <IpaBundledClip>[];
  Completer<void>? pending;

  @override
  Future<void> play(IpaBundledClip clip) {
    calls.add(clip);
    pending = Completer<void>();
    return pending!.future;
  }

  void finish({bool success = true}) {
    final current = pending;
    if (current == null || current.isCompleted) return;
    if (success) {
      current.complete();
    } else {
      current.completeError(StateError('Synthetic failed playback'));
    }
  }

  @override
  Future<void> stop() async => finish(success: false);

  @override
  Future<void> dispose() => stop();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late UserScope scope;
  late IpaProgressService progress;
  late SupabaseClient catalogClient;
  late _BundledFixture player;
  final deviceCalls = <String>[];
  var deviceSucceeds = false;
  var activePair = _pair;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    deviceCalls.clear();
    deviceSucceeds = false;
    activePair = _pair;
    player = _BundledFixture();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('flutter_tts'),
            (call) async {
      if (call.method == 'isLanguageAvailable') return true;
      if (call.method == 'speak') {
        final args = call.arguments;
        deviceCalls.add(args is Map ? args['text'] as String : args as String);
        return deviceSucceeds ? 1 : 0; // Explicit test-only device transport outcome.
      }
      return 1;
    });
    scope = UserScope.forTesting()..selectForTesting('bundled-ipa-fixture');
    progress = IpaProgressService(scope: scope, remote: FakeIpaRemote());
    catalogClient = SupabaseClient(
        'https://ipa-fixture.invalid', 'public-fixture-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
        httpClient: MockClient((request) async {
      Object body = [];
      if (request.url.path.endsWith('/ipa_categories')) {
        body = [
          {
            'id': activePair.id,
            'sound_pair_title': activePair.soundPairTitle,
            'word_pair_label': activePair.wordPairLabel,
            'description': activePair.description,
            'total_questions': activePair.questions.length,
            'sound_type': activePair.soundType.name,
          },
        ];
      } else if (request.url.path.endsWith('/ipa_questions')) {
        body = [
          for (final q in activePair.questions)
            {
              'id': q.id,
              'category_id': activePair.id,
              'word_a': q.wordA,
              'ipa_a': q.ipaA,
              'word_b': q.wordB,
              'ipa_b': q.ipaB,
              'target_word': q.targetWord,
            },
        ];
      }
      return http.Response(jsonEncode(body), 200,
          request: request,
          headers: {'content-type': 'application/json; charset=utf-8'});
    }));
    ListeningService.overrideForTesting =
        ListeningService(client: catalogClient);
  });

  tearDown(() async {
    progress.dispose();
    scope.dispose();
    ListeningService.overrideForTesting = null;
    await catalogClient.dispose();
  });

  Future<void> render(WidgetTester tester, double width,
      {bool dark = false}) async {
    await tester.runAsync(() async {
      await ListeningService.effective.fetchIpaCategories();
      await TtsService().init();
      await TtsService().setVoice(TtsVoice.us);
      await TtsService().setAutoPlay(false);
    });
    await tester.binding.setSurfaceSize(Size(width, 850));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final router = GoRouter(initialLocation: '/ipa', routes: [
      GoRoute(
          path: '/ipa',
          builder: (_, __) => ListeningIpaScreen(
                progress: progress,
                initialSoundPairId: activePair.id,
                bundledPlayer: player,
              )),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(
      routerConfig: router,
      theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
      builder: (_, child) => MediaQuery(
          data: MediaQueryData(size: Size(width, 850),
              textScaler: const TextScaler.linear(1.5)),
          child: child!),
    ));
    await tester.pumpAndSettle();
  }

  Finder choice(String text) => find.descendant(
      of: find.byWidgetPredicate((w) => w is Visibility && w.visible),
      matching: find.text(text));

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.ensureVisible(target);
    await tester.pump();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  for (final width in [320.0, 390.0]) {
    testWidgets('exact bundled US clip unlocks only after completion at $width',
        (tester) async {
      await render(tester, width, dark: width == 320);
      final q = _pair.questions.first;
      expect(find.text(IpaBundledCatalog.sourceLabel), findsOneWidget);
      expect(progress.attempts.single.answers, isEmpty);
      await tap(tester, choice(q.targetWord));
      expect(progress.attempts.single.answers, isEmpty);

      final speaker = find.byTooltip('Nghe từ cần chọn');
      await tester.ensureVisible(speaker);
      await tester.tap(speaker);
      await tester.pump();
      expect(player.calls.single.questionId, q.id);
      expect(player.calls.single.word, q.targetWord);
      expect(deviceCalls, isEmpty);
      await tester.tap(choice(q.targetWord));
      await tester.pump();
      expect(progress.attempts.single.answers, isEmpty);
      player.finish();
      await tester.pumpAndSettle();
      expect(find.byTooltip('Nghe lại đề'), findsOneWidget);
      await tap(tester, choice(q.targetWord));
      expect(progress.attempts.single.answers, {q.id: q.targetWord});
      expect(progress.localExactPracticeHistory, isEmpty,
          reason: 'Stored source is not the old TTS fingerprint');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('explicit UK device failure does not substitute US; select stored then retry failed clip',
      (tester) async {
    await render(tester, 390);
    final q = _pair.questions.first;
    await tap(tester, find.byTooltip('Giọng đọc'));
    await tap(tester, find.text(TtsVoice.uk.label));
    await tap(tester, find.byTooltip('Nghe từ cần chọn'));
    expect(deviceCalls, [q.targetWord]);
    expect(player.calls, isEmpty);
    expect(progress.attempts.single.answers, isEmpty);
    await tap(tester, find.text('Chọn mẫu Mỹ lưu sẵn'));
    expect(find.text(IpaBundledCatalog.sourceLabel), findsOneWidget);
    final speaker = find.byTooltip('Nghe từ cần chọn');
    await tester.ensureVisible(speaker);
    await tester.tap(speaker);
    await tester.pump();
    player.finish(success: false);
    await tester.pumpAndSettle();
    expect(find.textContaining('Chưa phát được mẫu lưu sẵn.'), findsOneWidget);
    await tap(tester, choice(q.targetWord));
    expect(progress.attempts.single.answers, isEmpty);
    await tester.ensureVisible(find.text('Thử lại'));
    await tester.tap(find.text('Thử lại'));
    await tester.pump();
    player.finish();
    await tester.pumpAndSettle();
    await tap(tester, choice(q.targetWord));
    expect(progress.attempts.single.answers, {q.id: q.targetWord});
    expect(player.calls, hasLength(2));
  });

  testWidgets('account change stops pending stored clip and no stale answer survives',
      (tester) async {
    await render(tester, 390);
    final old = progress.attempts.single;
    final speaker = find.byTooltip('Nghe từ cần chọn');
    await tester.ensureVisible(speaker);
    await tester.tap(speaker);
    await tester.pump();
    expect(player.calls, hasLength(1));
    scope.selectForTesting('replacement-account');
    await tester.pumpAndSettle();
    player.finish();
    await tester.pumpAndSettle();
    expect(old.answers, isEmpty);
    expect(find.byTooltip('Nghe lại đề'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final (category, version) in [
    ('k-g-cold-vs-gold', 'v2'), ('m-n-mine-vs-nine', 'v2'),
    ('cheap-vs-sheep', 'v3'), ('s-z-bus-vs-buzz', 'v3'), ('sing-vs-thing', 'v3'),
    ('wet-vs-wait', 'v4'), ('f-h-fat-vs-hat', 'v4'), ('f-p-fan-vs-pan', 'v4'),
    ('so-vs-show', 'v4'), ('tank-vs-thank', 'v4'),
    ('i-vs-ee-it-vs-eat', 'v5'),
    ('want-vs-wont', 'v6'),
  ]) {
    testWidgets('stored $version clip has exact category binding and completion gate for $category',
        (tester) async {
      activePair = IpaMockData.allCategories.firstWhere((p) => p.id == category);
      await render(tester, 390);
      final q = activePair.questions.first;
      expect(find.text(IpaBundledCatalog.sourceLabel), findsOneWidget);
      await tap(tester, choice(q.targetWord));
      expect(progress.attempts.single.answers, isEmpty);
      final speaker = find.byTooltip('Nghe từ cần chọn');
      await tester.ensureVisible(speaker);
      await tester.tap(speaker);
      await tester.pump();
      expect(player.calls.single.categoryId, category);
      expect(player.calls.single.manifestVersion, version);
      expect(player.calls.single.questionId, q.id);
      expect(player.calls.single.word, q.targetWord);
      expect(deviceCalls, isEmpty);
      expect(progress.attempts.single.answers, isEmpty);
      player.finish();
      await tester.pumpAndSettle();
      await tap(tester, choice(q.targetWord));
      expect(progress.attempts.single.answers, {q.id: q.targetWord});
      expect(progress.localExactPracticeHistory, isEmpty);
    });
  }

  testWidgets('partial stored is per-question; covered-uncovered-covered never substitutes device',
      (tester) async {
    activePair = IpaMockData.allCategories.firstWhere((p) => p.id == 'cat-vs-cut');
    await render(tester, 390);
    await tap(tester, find.byTooltip('Giọng đọc'));
    await tap(tester, find.text(TtsVoice.uk.label));
    await tester.runAsync(() => TtsService().setAutoPlay(true));
    await tester.pumpAndSettle();

    final deviceLabel = 'Giọng tổng hợp · ${TtsVoice.uk.label}';
    for (var i = 0; i < 10; i++) {
      final attempt = progress.attempts.single;
      final q = activePair.questions.firstWhere((q) => q.id == attempt.currentId);
      final available = q.id != 'cat_vs_cut_q5';
      expect(find.text(deviceLabel), findsOneWidget);
      expect(find.text(IpaBundledCatalog.partialSourceLabel), findsNothing);
      expect(find.text(IpaBundledCatalog.sourceLabel), findsNothing);
      final callsBefore = player.calls.length;
      final deviceBefore = deviceCalls.length;
      expect(attempt.selectedWord, isNull);
      await tap(tester, choice(q.targetWord));
      expect(progress.attempts.single.selectedWord, isNull);
      await tap(tester, find.byTooltip('Giọng đọc'));
      if (available) {
        await tap(tester, find.text(IpaBundledCatalog.partialSourceLabel));
        expect(find.text(IpaBundledCatalog.partialSourceLabel), findsOneWidget);
        expect(TtsService().voice, TtsVoice.uk);
        final speaker = find.byTooltip('Nghe từ cần chọn');
        await tester.ensureVisible(speaker);
        await tester.tap(speaker);
        await tester.pump();
        expect(player.calls, hasLength(callsBefore + 1));
        expect(player.calls.last.questionId, q.id);
        expect(player.calls.last.manifestVersion, 'partial-v1');
        expect(deviceCalls, hasLength(deviceBefore));
        expect(progress.attempts.single.selectedWord, isNull);
        player.finish();
        await tester.pumpAndSettle();
        if (i == 0) {
          // A previously heard stored clip cannot unlock a changed device
          // source or certify this mixed attempt as uniform device audio.
          await tap(tester, find.byTooltip('Giọng đọc'));
          await tap(tester, find.text(TtsVoice.uk.label));
          await tap(tester, choice(q.targetWord));
          expect(progress.attempts.single.selectedWord, isNull);
          deviceSucceeds = true;
          await tap(tester, find.byTooltip('Nghe từ cần chọn'));
          deviceSucceeds = false;
          expect(deviceCalls, hasLength(deviceBefore + 1));
        }
      } else {
        expect(find.text(IpaBundledCatalog.partialSourceLabel), findsNothing);
        await tap(tester, find.text(TtsVoice.uk.label));
        expect(find.text('Chưa có mẫu lưu sẵn cho câu này.'), findsOneWidget);
        await tap(tester, find.byTooltip('Nghe từ cần chọn'));
        expect(player.calls, hasLength(callsBefore));
        expect(deviceCalls, hasLength(deviceBefore + 1));
        expect(progress.attempts.single.selectedWord, isNull);
        expect(find.text('Chọn mẫu Mỹ cho câu này'), findsNothing);
        deviceSucceeds = true;
        await tap(tester, find.text('Thử lại'));
        expect(deviceCalls, hasLength(deviceBefore + 2));
        expect(TtsService().voice, TtsVoice.uk);
      }
      await tap(tester, choice(q.targetWord));
      expect(progress.attempts.single.answers[q.id], q.targetWord);
      await tap(tester, find.text(i == 9 ? 'Xem kết quả' : 'Câu tiếp theo'));
      expect(deviceCalls, hasLength(deviceBefore + (available ? (i == 0 ? 1 : 0) : 2)),
          reason: 'Partial source transition never auto-substitutes device');
    }
    expect(progress.attempts.single.completed, isTrue);
    expect(progress.attempts.single.answers.length, 10);
    expect(progress.localExactPracticeHistory, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('partial h/r voice selection and pending audio do not survive owner change at 320',
      (tester) async {
    activePair = IpaMockData.allCategories.firstWhere((p) => p.id == 'h-r-hat-vs-rat');
    await render(tester, 320, dark: true);
    final old = progress.attempts.single;
    await tap(tester, find.byTooltip('Giọng đọc'));
    await tap(tester, find.text(IpaBundledCatalog.partialSourceLabel));
    final speaker = find.byTooltip('Nghe từ cần chọn');
    await tester.ensureVisible(speaker);
    await tester.tap(speaker);
    await tester.pump();
    expect(player.calls.last.questionId, old.currentId);
    expect(old.answers, isEmpty);
    scope.selectForTesting('replacement-partial-account');
    await tester.pumpAndSettle();
    player.finish();
    await tester.pumpAndSettle();
    expect(old.answers, isEmpty);
    expect(find.text(IpaBundledCatalog.partialSourceLabel), findsNothing);
    expect(find.byTooltip('Nghe lại đề'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
