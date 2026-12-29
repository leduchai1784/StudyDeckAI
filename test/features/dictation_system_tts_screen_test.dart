import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/skills/listening/models/dictation_model.dart';
import 'package:studydeck_ai/features/skills/listening/models/dictation_practice_evidence.dart';
import 'package:studydeck_ai/features/skills/listening/screens/listening_dictation_screen.dart';
import 'package:studydeck_ai/services/dictation_score_repository.dart';
import 'package:studydeck_ai/services/listening_service.dart';

const _exerciseId = 'current-dictation-source';
const _answer = 'A current source sentence.';
const _companionKey = 'dictation-system-tts-evidence:v1';
_Fixture? _activeFixture;

class _FailCompanionOnce extends InMemorySharedPreferencesStore {
  _FailCompanionOnce() : super.empty();
  bool fail = true;

  @override
  Future<bool> setValue(String type, String key, Object value) async {
    if (fail && value is String && value.contains('"$_companionKey"')) {
      fail = false;
      return false;
    }
    return super.setValue(type, key, value);
  }
}

class _Fixture {
  _Fixture({this.recorded = false, this.sourceIds = true,
    this.mismatched = false, this.ack = true, this.failFirstSpeech = false,
    this.blockMetadata = false, this.wrongReview = false});

  final bool recorded, sourceIds, mismatched, ack, failFirstSpeech,
      blockMetadata, wrongReview;
  final metadataEntered = Completer<void>();
  final metadataRelease = Completer<void>();
  final completionRequests = <Object?>[];
  var sourceRequests = 0;
  var speechCalls = 0;
  var recordingCalls = 0;
  Completer<Object?>? nextSpeech;
  Completer<Object?>? nextWebLanguage;
  final _pendingPlatform = <Completer<Object?>>[];
  bool rejectNextSpeech = false;
  bool webLanguageAvailable = true;

  void releaseOutstanding() {
    if (!metadataRelease.isCompleted) metadataRelease.complete();
    for (final pending in [..._pendingPlatform, if (nextSpeech != null) nextSpeech!,
      if (nextWebLanguage != null) nextWebLanguage!]) {
      if (!pending.isCompleted) pending.complete(0);
    }
  }

  Map<String, Object?> get _textRow => {
    'id': 101, 'exercise_id': _exerciseId, 'sentence_number': 1,
    'target_text': mismatched ? 'Changed current source.' : _answer,
    'time_start': null, 'time_end': null,
  };

  DictationExercise get detail => DictationExercise.fromJson({
    'id': _exerciseId, 'title': 'Current study source',
    'total_sentences': 1, 'duration_minutes': 1,
    'sentences': [
      {
        if (sourceIds) ...{'id': 101, 'exercise_id': _exerciseId},
        'sentence_number': 1, 'target_text': _answer,
        if (recorded) 'audio_url': 'https://recording.invalid/existing',
      },
    ],
  });

  Future<http.Response> respond(http.Request request) async {
    sourceRequests++;
    final metadata = request.url.path.endsWith('/dictation_exercises');
    if (metadata) {
      expect(request.url.queryParameters['select'], 'id,total_sentences');
      if (!metadataEntered.isCompleted) metadataEntered.complete();
      if (blockMetadata) await metadataRelease.future;
    } else {
      expect(request.url.path, endsWith('/dictation_sentences'));
      expect(request.url.queryParameters['select'],
          'id,exercise_id,sentence_number,target_text,time_start,time_end');
    }
    final values = metadata
        ? [{'id': _exerciseId, 'total_sentences': 1}]
        : [_textRow];
    return http.Response(jsonEncode(values), 200, request: request, headers: {
      'content-type': 'application/json', 'content-range': '0-0/1',
    });
  }

  Future<void> mount(WidgetTester tester, double width, {
    TargetPlatform platform = TargetPlatform.android,
    bool dark = false,
  }) async {
    debugDefaultTargetPlatformOverride = platform;
    _activeFixture = this;
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(const MethodChannel('flutter_tts'), (call) async {
      if (kIsWeb && call.method == 'isLanguageAvailable') {
        final pending = nextWebLanguage;
        if (pending != null) {
          nextWebLanguage = null;
          _pendingPlatform.add(pending);
          return await pending.future;
        }
        return webLanguageAvailable;
      }
      if (call.method == 'awaitSpeakCompletion') {
        completionRequests.add(call.arguments);
        return ack ? 1 : 0;
      }
      if (call.method == 'speak') {
        speechCalls++;
        if ((failFirstSpeech && speechCalls == 1) || rejectNextSpeech) {
          rejectNextSpeech = false;
          return 0;
        }
        final pending = nextSpeech;
        if (pending != null) {
          nextSpeech = null;
          _pendingPlatform.add(pending);
          return await pending.future;
        }
        if (kIsWeb) return null; // pinned Web onEnd success contract
      }
      return 1;
    });
    messenger.setMockMethodCallHandler(const MethodChannel('xyz.luan/audioplayers.global'),
        (_) async => null);
    messenger.setMockMethodCallHandler(const MethodChannel('xyz.luan/audioplayers.global/events'),
        (_) async => null);
    messenger.setMockMethodCallHandler(const MethodChannel('xyz.luan/audioplayers'), (call) async {
      if (call.method == 'create') {
        final id = (call.arguments as Map)['playerId'];
        messenger.setMockMethodCallHandler(
            MethodChannel('xyz.luan/audioplayers/events/$id'), (_) async => null);
      }
      return null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(const MethodChannel('flutter_tts'), null);
      messenger.setMockMethodCallHandler(const MethodChannel('xyz.luan/audioplayers.global'), null);
      messenger.setMockMethodCallHandler(const MethodChannel('xyz.luan/audioplayers.global/events'), null);
      messenger.setMockMethodCallHandler(const MethodChannel('xyz.luan/audioplayers'), null);
    });
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 844);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.5)),
        child: child!,
      ),
      home: ListeningDictationScreen(
        exercise: detail, isWrongReview: wrongReview,
        stopRecordedAudio: () async {},
        playRecordedAudio: (_, __) async { recordingCalls++; },
      ),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> waitForSource(WidgetTester tester) async {
    for (var i = 0; i < 40 && sourceRequests < 2; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(sourceRequests, 2);
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    expect(target.hitTestable(), findsOneWidget);
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  ElevatedButton check(WidgetTester tester) => tester.widget<ElevatedButton>(
      find.widgetWithText(ElevatedButton, 'Kiểm tra câu trả lời'));

  Future<void> enter(WidgetTester tester) async {
    final field = find.byType(TextField);
    await tester.ensureVisible(field);
    await tester.enterText(field, _answer);
    await tester.pumpAndSettle();
  }

  Future<void> finish(WidgetTester tester) async {
    await tap(tester, find.text('Kiểm tra câu trả lời'));
    await tap(tester, find.text('Hoàn thành bài tập'));
    await tap(tester, find.text('Xem kết quả'));
    await tester.pumpAndSettle();
  }

  Future<List<DictationPracticeScore>> scores(WidgetTester tester) async =>
      (await tester.runAsync(() => DictationScoreRepository().readHistory()))!;

  Future<List<DictationSystemTtsReceipt>> companions(WidgetTester tester) async =>
      (await tester.runAsync(() => DictationScoreRepository().readSystemTtsHistory()))!;
}

// Always unmount inside the same widget fake-async zone, including on
// intentional RED assertions. SDK setup/disposal stays in outer real zone.
void _testWidgets(String description,
    Future<void> Function(WidgetTester) body) {
  testWidgets(description, (tester) async {
    try {
      await body(tester);
    } catch (error, stack) {
      if (kIsWeb) {
        // Browser runner otherwise reports only the generic widget failure.
        // ignore: avoid_print
        print('DICTATION_BROWSER_FIXTURE_FAILURE: $error\n$stack');
      }
      rethrow;
    } finally {
      _activeFixture?.releaseOutstanding();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      debugDefaultTargetPlatformOverride = null;
    }
  }, timeout: const Timeout(Duration(seconds: 45)));
}

void main() {
  late SupabaseClient client;
  // Match the existing Dictation widget suite: create and dispose SDK
  // clients in the outer real test zone, never inside WidgetTester.
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('dictation-screen-source-owner');
    _activeFixture = null;
    client = SupabaseClient('https://dictation-fixture.invalid', 'public-fixture',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) => _activeFixture!.respond(request)),
    );
    ListeningService.overrideForTesting = ListeningService(client: client);
  });
  tearDown(() async {
    final fixture = _activeFixture;
    fixture?.releaseOutstanding();
    _activeFixture = null;
    ListeningService.overrideForTesting = null;
    UserScope.instance.selectForTesting(null);
    await client.dispose();
  });

  if (kIsWeb) {
    _testWidgets('Browser Dictation TTS missing selected voice fails closed',
        (tester) async {
      final f = _Fixture()..webLanguageAvailable = false;
      await f.mount(tester, 390);
      await f.waitForSource(tester);
      await f.enter(tester);
      expect(f.speechCalls, 0);
      expect(f.check(tester).enabled, isFalse);
      expect(find.textContaining('Chưa chọn được giọng Anh–Anh'), findsOneWidget);
      expect(await f.scores(tester), isEmpty);
      expect(await f.companions(tester), isEmpty);
      // Simulate the user installing the selected locale, not silently
      // substituting a different browser voice.
      f.webLanguageAvailable = true;
      await f.tap(tester, find.text('Thử nghe lại'));
      expect(f.speechCalls, 1);
      expect(f.check(tester).enabled, isTrue);
      expect(await f.scores(tester), isEmpty);
      expect(await f.companions(tester), isEmpty);
      expect(tester.takeException(), isNull);
    });

    _testWidgets('Browser Dictation TTS pending voice setup times out safely',
        (tester) async {
      final pending = Completer<Object?>();
      final f = _Fixture()..nextWebLanguage = pending;
      await f.mount(tester, 390);
      await f.waitForSource(tester);
      await f.enter(tester);
      expect(f.speechCalls, 0);
      expect(f.check(tester).enabled, isFalse);
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
      expect(find.textContaining('Bộ đọc trên trình duyệt không phản hồi'),
          findsOneWidget);
      expect(f.check(tester).enabled, isFalse);
      pending.complete(true);
      await tester.pumpAndSettle();
      // A timed-out setup cannot dispatch speech after its late reply.
      expect(f.speechCalls, 0);
      expect(f.check(tester).enabled, isFalse);
      await f.tap(tester, find.text('Thử nghe lại'));
      expect(f.speechCalls, 1);
      expect(f.check(tester).enabled, isTrue);
      expect(await f.scores(tester), isEmpty);
      expect(await f.companions(tester), isEmpty);
      expect(tester.takeException(), isNull);
    });

    _testWidgets('Browser Dictation TTS pending utterance times out without credit',
        (tester) async {
      final f = _Fixture(failFirstSpeech: true);
      await f.mount(tester, 320, dark: true);
      await f.waitForSource(tester);
      await f.enter(tester);
      expect(f.check(tester).enabled, isFalse);
      final pending = Completer<Object?>();
      f.nextSpeech = pending;
      await f.tap(tester, find.byTooltip('Phát câu nghe'));
      expect(f.check(tester).enabled, isFalse);
      await tester.pump(const Duration(seconds: 61));
      await tester.pumpAndSettle();
      expect(find.textContaining('Bộ đọc trên trình duyệt không phản hồi'),
          findsOneWidget);
      expect(f.check(tester).enabled, isFalse);
      expect(await f.scores(tester), isEmpty);
      expect(await f.companions(tester), isEmpty);
      // A late onEnd from the timed-out request must not unlock checking.
      pending.complete(null);
      await tester.pumpAndSettle();
      expect(f.check(tester).enabled, isFalse);
      await f.tap(tester, find.text('Thử nghe lại'));
      expect(f.check(tester).enabled, isTrue);
      expect(await f.scores(tester), isEmpty);
      expect(await f.companions(tester), isEmpty);
      expect(tester.takeException(), isNull);
    });
  }

  test('current failure after completion revokes only uncommitted modality proof', () {
    final evidence = DictationPracticeEvidence();
    evidence.beginPlayback(0, 1, systemTts: true);
    evidence.confirmSystemTtsCompletion(0, 1, confirmedByPlugin: true);
    evidence.markPlaybackFailed(0, 1);
    expect(evidence.checked(0, _answer, selectedSystemTts: true), isTrue);
    expect(evidence.verifiedSystemTtsFirstCheckIndices, isNull);
  });

  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      _testWidgets('Dictation sentence jump meets 48dp $width dark=$dark', (tester) async {
        final f = _Fixture();
        await f.mount(tester, width, dark: dark);
        final tab = find.byKey(const ValueKey('dictation-sentence-tab-0'));
        await tester.ensureVisible(tab);
        final size = tester.getSize(tab);
        expect(size.width, greaterThanOrEqualTo(48));
        expect(size.height, greaterThanOrEqualTo(48));
        expect(tester.takeException(), isNull);
      });
      _testWidgets('Dictation feedback replay meets 48dp $width dark=$dark', (tester) async {
        final f = _Fixture();
        await f.mount(tester, width, dark: dark);
        await f.waitForSource(tester);
        await f.tap(tester, find.byTooltip('Phát câu nghe'));
        await f.enter(tester);
        await f.tap(tester, find.text('Kiểm tra câu trả lời'));
        final replay = find.ancestor(of: find.text('Nghe lại'),
            matching: find.byType(InkWell)).first;
        await tester.ensureVisible(replay);
        final size = tester.getSize(replay);
        expect(size.width, greaterThanOrEqualTo(48));
        expect(size.height, greaterThanOrEqualTo(48));
        expect(await f.scores(tester), isEmpty);
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final width in [320.0, 390.0]) {
    _testWidgets('current system TTS completion creates one exact companion at $width',
        (tester) async {
      final f = _Fixture(failFirstSpeech: true);
      await f.mount(tester, width);
      await f.waitForSource(tester);
      await f.enter(tester);
      expect(f.check(tester).enabled, isFalse);
      final pending = Completer<Object?>();
      f.nextSpeech = pending;
      await f.tap(tester, find.byTooltip('Phát câu nghe'));
      expect(f.check(tester).enabled, isFalse);
      expect(await f.scores(tester), isEmpty);
      expect(await f.companions(tester), isEmpty);
      pending.complete(1);
      await tester.pumpAndSettle();
      expect(f.completionRequests, contains(true));
      expect(f.check(tester).enabled, isTrue);
      await f.finish(tester);
      final base = (await f.scores(tester)).single;
      final companion = (await f.companions(tester)).single;
      expect(companion.attemptId, base.attemptId);
      expect(companion.checkedRowIds, [101]);
      expect(companion.totalCount, 1);
      expect(base.exactCount, 1);
      expect(f.sourceRequests, 2); // no more source calls during checks/finish
      expect(tester.takeException(), isNull);
    });
  }

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    _testWidgets('unsupported completion leaves ordinary practice only $platform',
        (tester) async {
      final f = _Fixture(ack: platform != TargetPlatform.android);
      await f.mount(tester, 390, platform: platform);
      await f.waitForSource(tester);
      await f.enter(tester);
      await f.tap(tester, find.byTooltip('Phát câu nghe'));
      expect(f.check(tester).enabled, isTrue);
      await f.finish(tester);
      expect((await f.scores(tester)).single.exactCount, 1);
      expect(await f.companions(tester), isEmpty);
      if (platform == TargetPlatform.iOS) {
        expect(f.completionRequests, isNot(contains(true)));
      }
      expect(tester.takeException(), isNull);
    });
  }

  _testWidgets('recorded then system TTS stays ordinary mixed practice', (tester) async {
    final f = _Fixture(recorded: true);
    await f.mount(tester, 320);
    await f.waitForSource(tester);
    expect(f.recordingCalls, 1);
    await f.tap(tester, find.byTooltip('Cài đặt giọng đọc'));
    await f.tap(tester, find.widgetWithText(ListTile, 'Giọng đọc hệ thống · Anh–Mỹ'));
    expect(f.speechCalls, 0);
    await f.tap(tester, find.byTooltip('Phát câu nghe'));
    await f.enter(tester);
    await f.finish(tester);
    expect((await f.scores(tester)).single.checkedCount, 1);
    expect(await f.companions(tester), isEmpty);
    expect(tester.takeException(), isNull);
  });

  for (final sourceIds in [false, true]) {
    _testWidgets('legacy or revised source never binds companion (ids=$sourceIds)',
        (tester) async {
      final f = _Fixture(sourceIds: sourceIds, mismatched: true);
      await f.mount(tester, 390);
      if (sourceIds) {
        await f.waitForSource(tester);
      } else {
        expect(f.sourceRequests, 0);
      }
      await f.tap(tester, find.byTooltip('Phát câu nghe'));
      await f.enter(tester);
      await f.finish(tester);
      expect((await f.scores(tester)).single.checkedCount, 1);
      expect(await f.companions(tester), isEmpty);
    });
  }

  _testWidgets('superseded completion cannot unlock failed latest playback',
      (tester) async {
    final f = _Fixture(failFirstSpeech: true);
    await f.mount(tester, 390);
    await f.waitForSource(tester);
    await f.enter(tester);
    final stale = Completer<Object?>();
    f.nextSpeech = stale;
    await f.tap(tester, find.byTooltip('Phát câu nghe'));
    f.rejectNextSpeech = true;
    await f.tap(tester, find.byTooltip('Phát câu nghe'));
    stale.complete(1);
    await tester.pumpAndSettle();
    expect(f.check(tester).enabled, isFalse);
    expect(await f.scores(tester), isEmpty);
    expect(await f.companions(tester), isEmpty);
  });

  _testWidgets('stale owner during current snapshot cannot create evidence', (tester) async {
    final f = _Fixture(blockMetadata: true);
    await f.mount(tester, 320);
    for (var i = 0; i < 40 && !f.metadataEntered.isCompleted; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(f.metadataEntered.isCompleted, isTrue);
    UserScope.instance.selectForTesting('other');
    UserScope.instance.selectForTesting('dictation-screen-source-owner');
    f.metadataRelease.complete();
    await tester.pumpAndSettle();
    expect(f.sourceRequests, 1);
    expect(await f.scores(tester), isEmpty);
    expect(await f.companions(tester), isEmpty);
  });

  _testWidgets('source lookup must not block or retrofit an ordinary first check',
      (tester) async {
    final f = _Fixture(blockMetadata: true);
    await f.mount(tester, 390);
    for (var i = 0; i < 40 && !f.metadataEntered.isCompleted; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(f.metadataEntered.isCompleted, isTrue);
    await f.enter(tester);
    expect(f.check(tester).enabled, isTrue);
    await f.finish(tester);
    final before = (await f.scores(tester)).single.toJson();
    expect(await f.companions(tester), isEmpty);
    f.metadataRelease.complete();
    await tester.pumpAndSettle();
    expect((await f.scores(tester)).single.toJson(), before);
    expect(await f.companions(tester), isEmpty);
  });

  _testWidgets('wrong review never fetches or saves companion evidence', (tester) async {
    final f = _Fixture(wrongReview: true);
    await f.mount(tester, 390);
    expect(f.sourceRequests, 0);
    await f.enter(tester);
    await f.finish(tester);
    expect(await f.scores(tester), isEmpty);
    expect(await f.companions(tester), isEmpty);
  });

  _testWidgets('actual companion write failure preserves saved V1 and retry', (tester) async {
    final platform = SharedPreferencesStorePlatform.instance;
    final injected = _FailCompanionOnce();
    SharedPreferencesStorePlatform.instance = injected;
    addTearDown(() => SharedPreferencesStorePlatform.instance = platform);
    final f = _Fixture();
    await f.mount(tester, 320);
    await f.waitForSource(tester);
    await f.tap(tester, find.byTooltip('Phát câu nghe'));
    await f.enter(tester);
    await f.finish(tester);
    expect(injected.fail, isFalse);
    final before = (await f.scores(tester)).single.toJson();
    expect(await f.companions(tester), isEmpty);
    await tester.pumpAndSettle();
    final retry = find.text('Thử lưu tiến độ giọng đọc');
    // At 320dp + 150% text the result ListView lazily lays out the
    // lower score-status section. Require the real reachable retry.
    await tester.scrollUntilVisible(retry.hitTestable(), 120,
        scrollable: find.descendant(of: find.byType(ListView),
            matching: find.byType(Scrollable)).first);
    expect(retry, findsOneWidget);
    await f.tap(tester, retry);
    expect(await f.companions(tester), hasLength(1));
    expect((await f.scores(tester)).single.toJson(), before);
    expect(retry, findsNothing);
    expect(tester.takeException(), isNull);
  });
}
