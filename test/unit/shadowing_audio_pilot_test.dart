import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/skills/speaking/data/speaking_shadowing_data.dart';
import 'package:studydeck_ai/features/skills/speaking/models/speaking_shadowing_model.dart';
import 'package:studydeck_ai/features/skills/speaking/services/shadowing_audio_pilot.dart';

import '../fixtures/shadowing_audio_fixture.dart';

void main() {
  final prompt = SpeakingShadowingData.allExercises.first.sentences.first;
  late UserScope scope;
  late ShadowingAudioPilot pilot;
  late List<ShadowingRequest> calls;
  setUp(() {
    scope = UserScope.forTesting()..selectForTesting('a');
    calls = [];
    pilot = ShadowingAudioPilot.fixture((request) async {
      calls.add(request);
      return (status: 200, body: fixtureReview(request));
    });
  });
  tearDown(() => scope.dispose());

  ShadowingAttempt? prepare({
    Uint8List? bytes,
    int ms = 2000,
    ShadowingSentence? sentence,
  }) =>
      pilot.prepare(
        lease: scope.capture(),
        sentence: sentence ?? prompt,
        decodedDuration: Duration(milliseconds: ms),
        bytes: bytes ?? fixtureContainer(),
      );
  Future<PilotStatus> run(
    ShadowingAttempt attempt, {
    bool consent = true,
  }) async =>
      (await attempt.review(
        askConsent: () async => consent,
        stillCurrent: () => true,
      ))
          .status;

  test('default off, signed out and mismatched reference fail closed', () {
    expect(
      prepare(
        sentence: ShadowingSentence(
          id: prompt.id,
          englishText: 'typed answer',
          vietnameseTranslation: '',
          phonetic: '',
          stressWords: const [],
        ),
      ),
      isNull,
    );
    scope.selectForTesting(null);
    expect(prepare(), isNull);
    scope.selectForTesting('a');
    pilot = ShadowingAudioPilot.disabled();
    expect(pilot.available, isFalse);
    expect(prepare(), isNull);
    expect(calls, isEmpty);
  });

  test('requires bounded duration, BMFF audio track and AAC-LC config', () {
    for (final ms in [0, 1499, 30001]) {
      expect(prepare(ms: ms), isNull);
    }
    expect(prepare(ms: 1500), isNotNull);
    expect(prepare(ms: 30000), isNotNull);
    for (final bytes in [
      Uint8List(0),
      Uint8List.fromList('typed answer.mp4a'.codeUnits),
      Uint8List(ShadowingAudioPilot.maxBytes + 1),
      fixtureContainer(profile: 0x0a),
      fixtureContainer(track: 'vide'),
      fixtureContainer(codec: 'alac'),
      fixtureContainer(extraTrack: true),
      fixtureContainer()..[0] = 255,
    ]) {
      expect(prepare(bytes: bytes), isNull);
    }
    final valid = fixtureContainer();
    for (var i = 0; i < valid.length; i++) {
      expect(prepare(bytes: Uint8List.sublistView(valid, 0, i)), isNull);
    }
    expect(calls, isEmpty);
  });

  test('one consent per immutable clip, no duplicate or replay', () async {
    final data = fixtureContainer();
    final attempt = prepare(bytes: data)!;
    final duplicate = prepare()!;
    data[0] = 99;
    expect(await run(attempt, consent: false), PilotStatus.declined);
    expect(calls, isEmpty);
    final first = run(attempt);
    expect(await run(attempt), PilotStatus.unavailable);
    expect(await first, PilotStatus.reviewed);
    expect(await run(duplicate), PilotStatus.unavailable);
    expect(prepare(), isNull);
    expect(calls.single.audio, fixtureContainer());
    expect(calls.single.mime, 'audio/m4a');
    expect(calls.single.durationMs, 2000);
    expect(calls.single.requestId, matches(RegExp(r'^[a-f0-9]{32}$')));
    calls.single.audio[0] = 1;
    expect(calls.single.audio, fixtureContainer());
    expect(calls.single.consentVersion, 'local-fixture-v1');
    await run(prepare(bytes: fixtureContainer(marker: 2))!);
    expect(calls.last.requestId, isNot(calls.first.requestId));
  });

  test(
    'no speech, text-only, partial or mismatched evidence never renders',
    () async {
      for (final corrupt in <void Function(Map<String, dynamic>)>[
        (m) => m['speech'] = false,
        (m) => m['modality'] = 'transcript',
        (m) => m['transcript'] = '',
        (m) => m['version'] = 'unknown',
        (m) => m['requestId'] = 'old',
        (m) => m['digest'] = 'other',
        (m) => m['promptId'] = 'different',
        (m) => m['band'] = 9,
        (m) => m['observations'].remove('stress'),
        (m) => m['observations']['stress']['signal'] = 'text',
        (m) => m['observations']['stress']['finding'] = 'aligned',
        (m) => m['observations']['stress'].remove('finding'),
        (m) => m['observations']['fidelity']['excerpt'] = 'as',
        (m) => m['observations']['rhythm']['startMs'] = -1,
        (m) => m['observations']['rhythm']['endMs'] = 2001,
        (m) => m['observations']['clarity']['endMs'] = 610,
        (m) => m['observations']['clarity']['excerpt'] = 'invented',
        (m) => m['observations']['fidelity']['score'] = 100,
      ]) {
        pilot = ShadowingAudioPilot.fixture((request) async {
          final body = fixtureReview(request);
          corrupt(body);
          return (status: 200, body: body);
        });
        final result = await prepare()!.review(
          askConsent: () async => true,
          stillCurrent: () => true,
        );
        expect(result.status, PilotStatus.unassessed);
        expect(result.observations, isEmpty);
      }
    },
  );

  test('quota, denial, transport failure do not retry', () async {
    for (final code in [401, 403, 422, 429, 503, 0]) {
      pilot = ShadowingAudioPilot.fixture((request) async {
        calls.add(request);
        if (code == 0) throw TimeoutException('fixture');
        return (status: code, body: fixtureReview(request));
      });
      expect(
        await run(prepare()!),
        code == 429 ? PilotStatus.quota : PilotStatus.unavailable,
      );
      expect(prepare(), isNull);
    }
    expect(calls, hasLength(6));
  });

  test(
    'A to B to A during consent and in flight invalidates the lease',
    () async {
      final attempt = prepare()!;
      final result = await attempt.review(
        askConsent: () async {
          scope.selectForTesting('b');
          scope.selectForTesting('a');
          return true;
        },
        stillCurrent: () => true,
      );
      expect(result.status, PilotStatus.unavailable);
      expect(calls, isEmpty);
      pilot = ShadowingAudioPilot.fixture((request) async {
        scope.selectForTesting('b');
        scope.selectForTesting('a');
        return (status: 200, body: fixtureReview(request));
      });
      expect(await run(prepare()!), PilotStatus.unavailable);
    },
  );
}
