import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/features/skills/listening/data/ipa_bundled_catalog.dart';
import 'package:studydeck_ai/features/skills/listening/data/ipa_bundled_playback.dart';
import 'package:studydeck_ai/features/skills/listening/data/ipa_mock_data.dart';
import 'package:studydeck_ai/features/skills/listening/models/dictation_model.dart';

IpaMinimalPairCategory get pair => IpaMockData.allCategories
    .firstWhere((p) => p.id == IpaBundledCatalog.categoryId);

IpaMinimalPairCategory modified(List<IpaQuestion> questions, {String? id}) =>
    IpaMinimalPairCategory(
      id: id ?? pair.id,
      soundPairTitle: pair.soundPairTitle,
      wordPairLabel: pair.wordPairLabel,
      description: pair.description,
      soundType: pair.soundType,
      questions: questions,
    );

class _BadBundle extends CachingAssetBundle {
  _BadBundle(this.path);
  final String path;

  @override
  Future<ByteData> load(String key) async {
    if (key == path) return ByteData.view(Uint8List.fromList([1, 2, 3]).buffer);
    return rootBundle.load(key);
  }
}

class _Transport implements IpaClipTransport {
  final events = StreamController<void>.broadcast();
  final started = Completer<void>();
  bool disposed = false;
  @override
  Stream<void> get completed => events.stream;
  @override
  Future<void> start(Uint8List bytes) async {
    expect(bytes, isNotEmpty);
    started.complete();
  }
  @override
  Future<void> stop() async {}
  @override
  Future<void> dispose() async {
    disposed = true;
    await events.close();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('20 exact source clips match the actual pinned manifest and distinct audio bytes', () async {
    expect(IpaBundledCatalog.coversPair(pair), isTrue);
    final text = await rootBundle.loadString(IpaBundledCatalog.manifestPath);
    expect(sha256.convert(utf8.encode(text)).toString(),
        IpaBundledCatalog.manifestSha256);
    final assets = IpaBundledAssets();
    final digests = <String>{};
    var total = 0;
    for (final q in pair.questions) {
      for (final word in [q.wordA, q.wordB]) {
        final clip = IpaBundledCatalog.clipFor(pair, q.id, word)!;
        final bytes = await assets.verifiedBytes(clip);
        total += bytes.length;
        expect(digests.add(sha256.convert(bytes).toString()), isTrue);
        final repeat = await assets.verifiedBytes(clip);
        expect(repeat, orderedEquals(bytes));
        expect(identical(repeat, bytes), isFalse);
      }
    }
    expect(digests.length, 20);
    expect(total, 70576);
  });

  test('different sound pair, question, spelling, IPA or answer cannot borrow a clip', () {
    final q = pair.questions.first;
    expect(IpaBundledCatalog.clipFor(pair, q.id, q.wordA), isNotNull);
    expect(IpaBundledCatalog.clipFor(pair, 'unknown-question', q.wordA), isNull);
    expect(IpaBundledCatalog.clipFor(pair, q.id, 'BIG'), isNull);
    expect(IpaBundledCatalog.clipFor(pair, q.id, 'big '), isNull);
    expect(IpaBundledCatalog.clipFor(pair, q.id, 'bog'), isNull);
    expect(IpaBundledCatalog.clipFor(
        modified(pair.questions, id: 'different-pair'), q.id, q.wordA), isNull);
    final changed = IpaQuestion(
        id: q.id, wordA: q.wordA, ipaA: '/wrong/',
        wordB: q.wordB, ipaB: q.ipaB, targetWord: q.targetWord);
    final changedPair = modified([changed, ...pair.questions.skip(1)]);
    expect(IpaBundledCatalog.coversPair(changedPair), isFalse);
    expect(IpaBundledCatalog.clipFor(changedPair, q.id, q.wordA), isNull);
    final next = pair.questions[1];
    expect(IpaBundledCatalog.clipFor(changedPair, next.id, next.wordA), isNotNull);
    final changedTarget = IpaQuestion(
        id: q.id, wordA: q.wordA, ipaA: q.ipaA,
        wordB: q.wordB, ipaB: q.ipaB,
        targetWord: q.targetWord == q.wordA ? q.wordB : q.wordA);
    expect(IpaBundledCatalog.clipFor(modified([changedTarget]), q.id, q.wordA),
        isNull);
  });

  test('tampered manifest or audio bytes fail before playback', () async {
    final q = pair.questions.first;
    final clip = IpaBundledCatalog.clipFor(pair, q.id, q.wordA)!;
    for (final path in [IpaBundledCatalog.manifestPath, clip.assetPath]) {
      final assets = IpaBundledAssets(bundle: _BadBundle(path));
      await expectLater(assets.verifiedBytes(clip), throwsFormatException);
    }
  });

  test('start acknowledgement alone does not complete a bundled clip', () async {
    final transport = _Transport();
    final player = IpaBundledPlayback.forTesting(
        bytes: (_) async => Uint8List.fromList([1, 2, 3]),
        transport: () => transport);
    final q = pair.questions.first;
    final clip = IpaBundledCatalog.clipFor(pair, q.id, q.wordA)!;
    var completed = false;
    final result = player.play(clip).then((_) => completed = true);
    await transport.started.future;
    await Future<void>.delayed(Duration.zero);
    expect(completed, isFalse);
    transport.events.add(null);
    await result;
    expect(completed, isTrue);
    expect(transport.disposed, isTrue);
    await player.dispose();
  });

  test('stop cancels the current clip; stale completion cannot unlock another', () async {
    final first = _Transport(), second = _Transport();
    final transports = [first, second];
    final player = IpaBundledPlayback.forTesting(
        bytes: (_) async => Uint8List.fromList([1, 2, 3]),
        transport: () => transports.removeAt(0));
    final q = pair.questions.first;
    final clip = IpaBundledCatalog.clipFor(pair, q.id, q.wordA)!;
    final old = player.play(clip).then((_) => true, onError: (_) => false);
    await first.started.future;
    await player.stop();
    final newPlay = player.play(clip).then((_) => true, onError: (_) => false);
    await second.started.future;
    if (!first.events.isClosed) first.events.add(null);
    expect(await old, isFalse);
    var completed = false;
    unawaited(newPlay.then((_) { completed = true; }));
    await Future<void>.delayed(Duration.zero);
    expect(completed, isFalse);
    second.events.add(null);
    expect(await newPlay, isTrue);
    await player.dispose();
  });
}
