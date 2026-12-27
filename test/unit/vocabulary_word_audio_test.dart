import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/services/vocabulary_word_audio.dart';

Future<Uint8List> _asset(String asset) async {
  final data = await rootBundle.load(asset);
  return data.buffer.asUint8List(data.offsetInBytes,data.lengthInBytes);
}

class _Transport implements WordAudioTransport {
  final ends=StreamController<void>.broadcast(sync:true);
  final prepareStarted=Completer<void>();
  final resumeStarted=Completer<void>();
  Completer<void>? prepareHold, resumeHold;
  bool failResume=false;
  final rates=<double>[];
  final sources=<Uint8List>[];
  int stopped=0,disposed=0;
  @override Stream<void> get completed=>ends.stream;
  @override Future<void> prepare(Uint8List bytes) async {
    sources.add(bytes);
    if (!prepareStarted.isCompleted) prepareStarted.complete();
    await prepareHold?.future;
  }
  @override Future<void> setRate(double rate) async {rates.add(rate);}
  @override Future<void> resume() async {
    if (!resumeStarted.isCompleted) resumeStarted.complete();
    await resumeHold?.future;
    if (failResume) throw StateError('fixture resume failed');
  }
  @override Future<void> stop() async {stopped++;}
  @override Future<void> dispose() async {disposed++;}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('413 actual bundled ordinary-word clips are exact authorized seed titles and pinned digests', () async {
    final edu=jsonDecode(await rootBundle.loadString('assets/data/eduwords.json')) as Map;
    final ielts=jsonDecode(await rootBundle.loadString('assets/data/ielts_topics.json')) as List;
    final titles=[
      for (final row in edu['data'] as List) row['title'] as String,
      for (final topic in ielts)
        for (final row in topic['words'] as List) row['title'] as String,
    ];
    const excluded={'aggregate','appropriate','contract','export','house','import',
      'produce','progress','read','research','capitulate'};
    final eligible = titles.map(WordAudioBank.normalizeWord).whereType<String>()
        .where((word)=>!excluded.contains(word)).toSet();
    final manifestBytes=await _asset(WordAudioBank.manifestAsset);
    expect(sha256.convert(manifestBytes).toString(),WordAudioBank.manifestSha256);
    final manifest=jsonDecode(utf8.decode(manifestBytes)) as Map;
    final entries=(manifest['entries'] as List).cast<Map<String,dynamic>>();
    expect(eligible.length,413);
    expect(entries.map((entry)=>entry['word']).toSet(),eligible);
    expect((manifest['shards'] as List).length,11);
    expect(manifest['voice_label'],WordAudioBank.voiceLabel);
    final bank=WordAudioBank();
    for (final entry in entries) {
      final clip=(await bank.lookup(entry['word'] as String))!;
      expect(clip.durationMs,entry['duration_ms']);
      expect(clip.bytes.length,entry['bytes']);
      expect(sha256.convert(clip.bytes).toString(),entry['audio_sha256']);
    }
    expect((await bank.lookup('  ScHoOl  '))!.bytes,isNotEmpty);
    for (final word in excluded) {
      expect(await bank.lookup(word),isNull);
    }
    expect(await bank.lookup('unknown_private_phrase'),isNull);
    expect(await bank.lookup('a useful phrase'),isNull);
    expect(await bank.lookup('school!'),isNull);
  });

  test('phrase lookup never loads any asset; corrupt manifest and shard fail closed', () async {
    var reads=0;
    final noPhrase=WordAudioBank(reader:(asset) async {
      reads++;
      return _asset(asset);
    });
    expect(await noPhrase.lookup('my private example'),isNull);
    expect(reads,0);
    final brokenManifest=WordAudioBank(reader:(asset) async {
      final bytes=Uint8List.fromList(await _asset(asset));
      bytes[0]=bytes[0]^1;
      return bytes;
    });
    await expectLater(brokenManifest.lookup('school'),throwsA(isA<WordAudioException>()));
    final brokenShard=WordAudioBank(reader:(asset) async {
      final bytes=Uint8List.fromList(await _asset(asset));
      if (asset!=WordAudioBank.manifestAsset) bytes[0]=bytes[0]^1;
      return bytes;
    });
    await expectLater(brokenShard.lookup('school'),throwsA(isA<WordAudioException>()));
  });

  test('decoded clip hash is independently checked even after a valid shard hash', () async {
    final manifest=jsonDecode(utf8.decode(await _asset(WordAudioBank.manifestAsset))) as Map;
    final entries=(manifest['entries'] as List).cast<Map<String,dynamic>>();
    final target=entries.first;
    final shard=target['shard'] as String;
    final shardJson=jsonDecode(utf8.decode(await _asset(shard))) as Map;
    final clips=shardJson['clips'] as Map;
    final changed=base64Decode(clips[target['word']] as String);
    changed[0]=changed[0]^1;
    clips[target['word']]=base64Encode(changed);
    final shardBytes=Uint8List.fromList(utf8.encode(jsonEncode(shardJson)));
    final descriptor=(manifest['shards'] as List).cast<Map>()
        .singleWhere((entry)=>entry['asset']==shard);
    descriptor['bytes']=shardBytes.length;
    descriptor['sha256']=sha256.convert(shardBytes).toString();
    final manifestBytes=Uint8List.fromList(utf8.encode(jsonEncode(manifest)));
    final bank=WordAudioBank(
      expectedManifestDigest:sha256.convert(manifestBytes).toString(),
      reader:(asset) async {
        if (asset==WordAudioBank.manifestAsset) return manifestBytes;
        if (asset==shard) return shardBytes;
        return _asset(asset);
      },
    );
    await expectLater(bank.lookup(target['word'] as String),throwsA(isA<WordAudioException>()));
  });

  test('real completion is required; duration and pre-resume events are not success', () async {
    final media=_Transport()..prepareHold=Completer<void>();
    final playback=BundledWordPlayback(transport:media);
    var finished=false, started=false;
    final clip=(await WordAudioBank().lookup('school'))!;
    final result=playback.playAndWait(clip,.75,()=>true,
      onStarted:()=>started=true).then((_)=>finished=true);
    await media.prepareStarted.future;
    media.ends.add(null); // not a requested resume
    media.prepareHold!.complete();
    await media.resumeStarted.future;
    await Future<void>.delayed(Duration.zero);
    expect(started,isTrue);
    expect(finished,isFalse);
    expect(media.rates,[.75]);
    media.ends.add(null);
    await result;
    expect(finished,isTrue);
    await playback.cancel();
    expect([media.stopped,media.disposed],[1,1]);
  });

  test('short actual completion buffered until resume ack; rejected resume cannot succeed', () async {
    final clip=(await WordAudioBank().lookup('school'))!;
    final media=_Transport()..resumeHold=Completer<void>();
    final playback=BundledWordPlayback(transport:media);
    var finished=false;
    final result=playback.playAndWait(clip,1,()=>true).then((_)=>finished=true);
    await media.resumeStarted.future;
    media.ends.add(null);
    expect(finished,isFalse);
    media.resumeHold!.complete();
    await result;
    expect(finished,isTrue);
    await playback.cancel();

    final failed=_Transport()..resumeHold=Completer<void>()..failResume=true;
    final failure=BundledWordPlayback(transport:failed);
    final rejected=expectLater(failure.playAndWait(clip,1,()=>true),throwsStateError);
    await failed.resumeStarted.future;
    failed.ends.add(null);
    failed.resumeHold!.complete();
    await rejected;
    await failure.cancel();
  });

  test('cancel during pending prepare retires immediately without waiting for timeout', () async {
    final clip=(await WordAudioBank().lookup('school'))!;
    final media=_Transport()..prepareHold=Completer<void>();
    final playback=BundledWordPlayback(transport:media);
    final pending=expectLater(playback.playAndWait(clip,1,()=>true),
        throwsA(isA<WordAudioException>()));
    await media.prepareStarted.future;
    await playback.cancel();
    await pending;
    expect(media.resumeStarted.isCompleted,isFalse);
    media.prepareHold!.complete();
    expect([media.stopped,media.disposed],[1,1]);
  });

  test('owner cancellation retires bundled audio and stale media cannot complete', () async {
    final clip=(await WordAudioBank().lookup('school'))!;
    final media=_Transport();
    final playback=BundledWordPlayback(transport:media);
    var current=true;
    final result=expectLater(playback.playAndWait(clip,1,()=>current),
        throwsA(isA<WordAudioException>()));
    await media.resumeStarted.future;
    await Future<void>.delayed(Duration.zero);
    current=false;
    media.ends.add(null);
    await playback.cancel();
    await result;
    expect([media.stopped,media.disposed],[1,1]);
  });
}
