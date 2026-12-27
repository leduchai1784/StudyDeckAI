import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/services/tts_service.dart';
import 'package:studydeck_ai/services/vocabulary_word_audio.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('known word plays exact BytesSource without device voice; UK and unknown remain explicit', () async {
    SharedPreferences.setMockInitialValues({'studydeck_tts_voice_v1':'uk'});
    final messenger=TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final nativeCalls=<MethodCall>[];
    final byteCalls=<MethodCall>[];
    final playerEvents=<String,String>{};
    var available=false;
    messenger.setMockMethodCallHandler(const MethodChannel('flutter_tts'),(call) async {
      nativeCalls.add(call);
      if (call.method=='isLanguageAvailable') return available;
      return 1;
    });
    for (final name in ['xyz.luan/audioplayers.global','xyz.luan/audioplayers.global/events']) {
      messenger.setMockMethodCallHandler(MethodChannel(name),(_) async=>null);
    }
    Future<void> emit(String playerId,String event) async {
      final channel=playerEvents[playerId]!;
      await messenger.handlePlatformMessage(
        channel,
        const StandardMethodCodec().encodeSuccessEnvelope({'event':event,'value':true}),
        null,
      );
    }
    messenger.setMockMethodCallHandler(const MethodChannel('xyz.luan/audioplayers'),(call) async {
      final args=call.arguments;
      if (args is Map && args['playerId'] is String) {
        final id=args['playerId'] as String;
        if (call.method=='create') {
          final channel='xyz.luan/audioplayers/events/$id';
          playerEvents[id]=channel;
          messenger.setMockMethodCallHandler(MethodChannel(channel),(_) async=>null);
        }
        if (call.method=='setSourceBytes') {
          byteCalls.add(call);
          await emit(id,'audio.onPrepared');
        }
        if (call.method=='resume') await emit(id,'audio.onComplete');
      }
      if (call.method=='getDuration') return 1000;
      if (call.method=='getCurrentPosition') return 0;
      return null;
    });

    final tts=TtsService();
    await tts.init();
    // Preserve a pre-existing UK choice until the learner explicitly chooses
    // the separate fixed-US StudyDeck bank. It is never labelled as UK.
    expect(tts.voice,TtsVoice.uk);
    expect(tts.wordSource,VocabularyWordSource.device);
    await expectLater(tts.speakWordAndWait('school'),throwsA(isA<TtsPlaybackException>()));
    expect(byteCalls,isEmpty);
    expect(await tts.speakWordAndWait('school',forceBundled:true),
        WordAudioBank.voiceLabel);
    expect(byteCalls,hasLength(1));
    final args=byteCalls.single.arguments as Map;
    expect(args['bytes'],isA<Uint8List>());
    expect((args['bytes'] as Uint8List).length,greaterThan(1000));
    expect(args['mimeType'],'audio/mpeg');
    expect(nativeCalls.where((call)=>call.method=='speak'),isEmpty);
    expect(tts.voice,TtsVoice.uk);
    expect(tts.wordSource,VocabularyWordSource.device);

    expect(await tts.trySetWordSource(VocabularyWordSource.preferStudyDeck),isTrue);
    expect((await SharedPreferences.getInstance())
        .getString('studydeck_word_audio_source_v1'),'preferStudyDeck');
    expect(await tts.speakWordAndWait('SCHOOL'),WordAudioBank.voiceLabel);
    expect(byteCalls,hasLength(2));
    expect(nativeCalls.where((call)=>call.method=='speak'),isEmpty);
    // The homograph 'read' was deliberately excluded, as were entire phrases.
    await expectLater(tts.speakWordAndWait('read'),throwsA(isA<TtsPlaybackException>()));
    expect(byteCalls,hasLength(2));
    available=true;
    expect(await tts.speakWordAndWait('an ordinary phrase'),
        'Giọng thiết bị · Giọng Anh (UK)');
    expect(nativeCalls.where((call)=>call.method=='speak'),hasLength(1));
    expect(byteCalls,hasLength(2));

    final owner=Object();
    await expectLater(tts.speakWordAndWait('school',
        playbackOwner:owner,isCurrent:()=>false),throwsA(isA<TtsPlaybackException>()));
    expect(byteCalls,hasLength(2));
    await tts.stopOwned(owner);
    await tts.stop();
    expect(tts.isSpeaking,isFalse);
  });
}
