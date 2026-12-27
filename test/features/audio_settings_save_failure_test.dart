import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/features/profile/screens/audio_settings_screen.dart';
import 'package:studydeck_ai/services/tts_service.dart';

const _voice = 'studydeck_tts_voice_v1';
const _auto = 'studydeck_tts_autoplay_v1';
const _rate = 'studydeck_tts_rate_v1';

enum _Failure { rejected, exception }

class _Store extends InMemorySharedPreferencesStore {
  _Store() : super.empty();

  Completer<void>? hold;
  final started = Completer<void>();
  String? target;
  _Failure? failure;
  final attempts = <Object>[];
  int failedReads = 0;

  @override
  Future<Map<String, Object>> getAll() async {
    if (failedReads > 0) {
      failedReads--;
      throw StateError('synthetic read failure');
    }
    return super.getAll();
  }

  @override
  Future<bool> setValue(String type, String key, Object value) async {
    if (key == 'flutter.$target') {
      attempts.add(value);
      if (attempts.length == 1) {
        if (!started.isCompleted) started.complete();
        await hold?.future;
        if (failure == _Failure.exception) {
          throw StateError('synthetic device write failure');
        }
        if (failure == _Failure.rejected) return false;
      }
    }
    return super.setValue(type, key, value);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final tts = TtsService();
  final native = <MethodCall>[];
  late SharedPreferences prefs;
  late _Store store;
  late int initialVersion;

  setUp(() async {
    const channel = MethodChannel('flutter_tts');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      native.add(call);
      return 1;
    });
    final original = SharedPreferencesStorePlatform.instance;
    addTearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
      SharedPreferences.setMockInitialValues({});
      SharedPreferencesStorePlatform.instance = original;
    });
    SharedPreferences.setMockInitialValues({});
    store = _Store();
    SharedPreferencesStorePlatform.instance = store;
    await store.setValue('String', 'flutter.$_voice', 'us');
    await store.setValue('Bool', 'flutter.$_auto', false);
    await store.setValue('Double', 'flutter.$_rate', .48);
    prefs = await SharedPreferences.getInstance();
    // The singleton survives between tests. Restore it before arming the fault.
    await tts.init();
    await tts.setVoice(TtsVoice.us);
    await tts.setAutoPlay(false);
    await tts.setSpeechRate(.48);
    native.clear();
    initialVersion = tts.settingsVersionNotifier.value;
  });

  Future<Map<String, Object?>> snapshot(String key) async => {
        'device': (await store.getAll())['flutter.$key'],
        'cache': prefs.get(key),
        'effective': switch (key) {
          _voice => tts.voice.name,
          _auto => tts.autoPlay,
          _rate => tts.speechRate,
          _ => throw ArgumentError(key),
        },
        'versionDelta': tts.settingsVersionNotifier.value - initialVersion,
      };

  Map<String, Object> expected(Object value, int delta) => {
        'device': value,
        'cache': value,
        'effective': value,
        'versionDelta': delta,
      };

  test('Stop during a pending rate save cancels checked playback', () async {
    final hold = Completer<void>();
    store
      ..target = _rate
      ..hold = hold;
    await tts.init();
    final save = tts.setSpeechRate(.72);
    await store.started.future;
    final checked = expectLater(
      tts.speakAndWait('fixture'),
      throwsA(isA<TtsPlaybackException>()),
    );
    await Future<void>.delayed(const Duration(milliseconds: 30));
    await tts.stop();
    final stoppedAt = native.length;
    hold.complete();
    await save;
    await checked;
    expect(native.skip(stoppedAt).where((c) => c.method == 'speak'), isEmpty);
    expect(tts.isSpeaking, isFalse);
  });

  test('obsolete checked completion cannot clear newer speech', () async {
    final started = [Completer<void>(), Completer<void>()];
    final release = [Completer<int>(), Completer<int>()];
    var count = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('flutter_tts'),
            (call) async {
      if (call.method == 'speak') {
        final index = count++;
        started[index].complete();
        return release[index].future;
      }
      if (call.method == 'isLanguageAvailable') return true;
      return 1;
    });
    final first = expectLater(
      tts.speakAndWait('first'),
      throwsA(isA<TtsPlaybackException>()),
    );
    await started.first.future;
    final second = tts.speakAndWait('second');
    await started.last.future;
    release.first.complete(1);
    await first;
    expect(tts.isSpeaking, isTrue);
    release.last.complete(1);
    await second;
    expect(tts.isSpeaking, isFalse);
    expect(count, 2);
  });

  for (final fault in [null, ..._Failure.values]) {
    test('immediate flashcard speech uses confirmed rate after $fault', () async {
      final hold = Completer<void>();
      store
        ..target = _rate
        ..failure = fault
        ..hold = hold;
      final saving = tts.setSpeechRate(.72);
      final speaking = tts.speak('fixture');
      await store.started.future;
      await Future<void>.delayed(Duration.zero);
      final spokeEarly = native.any((call) => call.method == 'speak');
      hold.complete();
      await Future.wait([saving, speaking]);
      expect(spokeEarly, isFalse);
      expect(native.where((call) => call.method == 'speak'), hasLength(1));
      final rates = native.where((call) => call.method == 'setSpeechRate');
      expect(rates.last.arguments, fault == null ? .72 : .48);
    });
  }

  for (final failure in _Failure.values) {
    for (final (key, oldValue, requested, save) in [
      (_voice, 'us', 'uk', () => tts.setVoice(TtsVoice.uk)),
      (_auto, false, true, () => tts.setAutoPlay(true)),
      (_rate, .48, .72, () => tts.setSpeechRate(.72)),
    ]) {
      test('$key $failure keeps the saved setting until one retry', () async {
        store
          ..target = key
          ..failure = failure;
        try {
          await save();
        } catch (_) {
          // A setter may propagate the write failure to its caller.
        }
        final failed = await snapshot(key);
        await save();
        expect(store.attempts, [requested, requested]);
        expect([failed, await snapshot(key)],
            [expected(oldValue, 0), expected(requested, 1)]);
      });
    }

    test('delayed $failure serializes recovery and native updates', () async {
      await prefs.setString('unrelated', 'retained');
      final hold = Completer<void>();
      store
        ..target = _rate
        ..failure = failure
        ..hold = hold;

      final first = tts.setSpeechRate(.62);
      await store.started.future;
      final next = tts.trySetSpeechRate(.74);
      final voice = tts.trySetVoice(TtsVoice.uk);
      await Future<void>.delayed(Duration.zero);
      expect(store.attempts, [.62]);
      expect(tts.speechRate, .48);
      expect(native, isEmpty);
      expect(tts.settingsVersionNotifier.value, initialVersion);
      hold.complete();
      await first;
      expect(await next, isTrue);
      expect(await voice, isTrue);
      expect(store.attempts, [.62, .74]);
      expect(await snapshot(_rate), expected(.74, 2));
      expect(await snapshot(_voice), expected('uk', 2));
      expect(native.map((call) => call.method), ['setSpeechRate', 'setLanguage']);
      expect(native.first.arguments, .74);
      expect(native.last.arguments, 'en-GB');
      expect(prefs.getString('unrelated'), 'retained');
      expect((await store.getAll())['flutter.unrelated'], 'retained');
    });

    test('cache recovery retries a temporary read failure after $failure',
        () async {
      store
        ..target = _voice
        ..failure = failure
        ..failedReads = 1;
      expect(await tts.trySetVoice(TtsVoice.uk), isFalse);
      expect(await snapshot(_voice), expected('us', 0));
      expect(native, isEmpty);
    });

    test('legacy callers consume $failure without native changes', () async {
      for (final (key, save) in [
        (_voice, () => tts.setVoice(TtsVoice.uk)),
        (_auto, () => tts.setAutoPlay(true)),
        (_rate, () => tts.setSpeechRate(.72)),
      ]) {
        store
          ..target = key
          ..failure = failure
          ..attempts.clear();
        await expectLater(save(), completes);
        expect(store.attempts, hasLength(1));
      }
      expect(native, isEmpty);
      expect(tts.settingsVersionNotifier.value, initialVersion);
    });

    for (final width in [320, 390]) {
      for (final dark in [false, true]) {
        testWidgets('audio slider $failure retry $width dark=$dark text=150%',
            (tester) async {
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = Size(width.toDouble(), 844);
          addTearDown(tester.view.resetDevicePixelRatio);
          addTearDown(tester.view.resetPhysicalSize);
          store
            ..target = _rate
            ..failure = failure;
          await tester.pumpWidget(MaterialApp(
            theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: const TextScaler.linear(1.5),
              ),
              child: child!,
            ),
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: TextButton(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const AudioSettingsScreen(),
                      ),
                    ),
                    child: const Text('Audio'),
                  ),
                ),
              ),
            ),
          ));
          await tester.pumpAndSettle();
          Future<void> openAudio() async {
            await tester.tap(find.text('Audio'));
            await tester.pumpAndSettle();
          }

          await openAudio();
          final slider = find.byType(Slider);
          final error = find.textContaining('Chưa lưu');
          Future<void> selectRate() async {
            await tester.ensureVisible(slider);
            await tester.pumpAndSettle();
            await tester.tap(slider);
            await tester.pumpAndSettle();
          }

          expect(find.text('Tốc độ 0.48'), findsOneWidget);
          await selectRate();
          final requested = store.attempts.single as double;
          expect(requested, isNot(.48));
          final failed = {
            ...await snapshot(_rate),
            'error': error.evaluate().length,
            'slider': tester.widget<Slider>(slider).value,
            'oldLabel': find.text('Tốc độ 0.48').evaluate().length,
          };

          if (dark) {
            await tester.binding.handlePopRoute();
            await tester.pumpAndSettle();
            await openAudio();
            expect(error, findsNothing);
            expect(tester.widget<Slider>(slider).value, .48);
            expect(find.text('Tốc độ 0.48'), findsOneWidget);
          }

          // Re-select the same speed through the actual control.
          await selectRate();
          expect(store.attempts, [requested, requested]);
          expect(error, findsNothing);
          expect(tester.widget<Slider>(slider).value, requested);
          expect(find.text('Tốc độ ${requested.toStringAsFixed(2)}'),
              findsOneWidget);
          expect([failed, await snapshot(_rate)], [
            {
              ...expected(.48, 0),
              'error': 1,
              'slider': .48,
              'oldLabel': 1,
            },
            expected(requested, 1),
          ]);
        });
      }
    }
  }
}
