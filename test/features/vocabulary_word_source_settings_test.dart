import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/learning/screens/ielts_topic_screen.dart';
import 'package:studydeck_ai/features/profile/screens/audio_settings_screen.dart';
import 'package:studydeck_ai/services/tts_service.dart';

Map<String,dynamic> _topic({required bool preview}) => {
  'id':'fixture-topic',
  'title':'Fixture approved topic',
  'subtitle':'Original word fixture',
  'catalog_preview':preview,
  'words':[
    {'id':101,'title':'school','viword':'trường học',
      if (preview) 'review_status':'pending'},
  ],
};

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('flutter_tts'),(_) async=>1);
  });
  tearDown(() {
    UserScope.instance.selectForTesting(null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('flutter_tts'),null);
  });

  for (final width in [320.0,390.0]) {
    for (final dark in [false,true]) {
      testWidgets('word source choice is explicit, preserves device UK and saves $width dark=$dark', (tester) async {
        tester.view.devicePixelRatio=1;
        tester.view.physicalSize=Size(width,844);
        addTearDown(tester.view.reset);
        final tts=TtsService();
        await tts.init();
        await tts.trySetVoice(TtsVoice.uk);
        await tts.trySetWordSource(VocabularyWordSource.device);
        await tester.pumpWidget(MaterialApp(
          theme:dark ? AppTheme.darkTheme : AppTheme.lightTheme,
          builder:(context,child)=>MediaQuery(
            data:MediaQuery.of(context).copyWith(textScaler:const TextScaler.linear(1.5)),
            child:child!,
          ),
          home:const AudioSettingsScreen(),
        ));
        await tester.pumpAndSettle();
        final device=find.widgetWithText(ChoiceChip,'Giọng đọc thiết bị');
        final bundled=find.widgetWithText(ChoiceChip,'Ưu tiên bản đọc StudyDeck');
        await tester.ensureVisible(device);
        await tester.pumpAndSettle();
        expect(tester.widget<ChoiceChip>(device).selected,isTrue);
        await tester.ensureVisible(bundled);
        await tester.tap(bundled);
        await tester.pumpAndSettle();
        expect(tester.widget<ChoiceChip>(bundled).selected,isTrue);
        expect(tts.voice,TtsVoice.uk);
        expect(tts.wordSource,VocabularyWordSource.preferStudyDeck);
        final prefs=await SharedPreferences.getInstance();
        expect(prefs.getString('studydeck_word_audio_source_v1'),'preferStudyDeck');
        expect(prefs.getString('studydeck_tts_voice_v1'),'uk');
        expect(find.textContaining('UK/US không đổi bản đọc có sẵn'),findsOneWidget);
        await tester.ensureVisible(device);
        await tester.tap(device);
        await tester.pumpAndSettle();
        expect(prefs.getString('studydeck_word_audio_source_v1'),'device');
        expect(tester.widget<ChoiceChip>(device).selected,isTrue);
        expect(tester.takeException(),isNull);
      });
    }
  }

  testWidgets('IELTS word-list audio is approved-topic only and stale owner disabled', (tester) async {
    UserScope.instance.selectForTesting('audio-topic-a');
    await tester.pumpWidget(MaterialApp(home:IeltsTopicScreen(topic:_topic(preview:true))));
    await tester.pumpAndSettle();
    final button=find.byKey(const ValueKey('ielts-topic-audio-101'));
    expect(button,findsNothing);
    await tester.pumpWidget(MaterialApp(home:IeltsTopicScreen(topic:_topic(preview:false))));
    await tester.pumpAndSettle();
    expect(button,findsOneWidget);
    expect(tester.widget<IconButton>(button).onPressed,isNotNull);
    UserScope.instance.selectForTesting('audio-topic-b');
    await tester.pumpAndSettle();
    expect(tester.widget<IconButton>(button).onPressed,isNull);
    expect(tester.takeException(),isNull);
  });
  for (final width in [320.0,390.0]) {
    for (final dark in [false,true]) {
      testWidgets('IELTS word retry cannot override a newer word $width dark=$dark', (tester) async {
        tester.view.devicePixelRatio=1;
        tester.view.physicalSize=Size(width,844);
        addTearDown(tester.view.reset);
        final messenger=TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        final nativeCalls=<MethodCall>[];
        final byteCalls=<MethodCall>[];
        final playerEvents=<String,String>{};
        messenger.setMockMethodCallHandler(const MethodChannel('flutter_tts'),(call) async {
          nativeCalls.add(call);
          if (call.method=='isLanguageAvailable') return false;
          return 1;
        });
        const global='xyz.luan/audioplayers.global';
        const players='xyz.luan/audioplayers';
        for (final name in [global,'$global/events']) {
          messenger.setMockMethodCallHandler(MethodChannel(name),(_) async=>null);
        }
        Future<void> emit(String id,String event) async {
          await messenger.handlePlatformMessage(
            playerEvents[id]!,
            const StandardMethodCodec().encodeSuccessEnvelope({'event':event,'value':true}),
            null,
          );
        }
        messenger.setMockMethodCallHandler(const MethodChannel(players),(call) async {
          final args=call.arguments;
          if (args is Map && args['playerId'] is String) {
            final id=args['playerId'] as String;
            if (call.method=='create') {
              final channel='$players/events/$id';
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
        addTearDown(() {
          for (final channel in [global,'$global/events',players,...playerEvents.values]) {
            messenger.setMockMethodCallHandler(MethodChannel(channel),null);
          }
        });

        final tts=TtsService();
        await tester.runAsync(() async {
          expect(await tts.trySetVoice(TtsVoice.uk),isTrue);
          expect(await tts.trySetWordSource(VocabularyWordSource.device),isTrue);
        });
        UserScope.instance.selectForTesting('vocabulary-audio-retry-owner');
        final topic=_topic(preview:false);
        (topic['words'] as List).add({'id':102,'title':'book','viword':'quyển sách'});
        await tester.pumpWidget(MaterialApp(
          theme:dark ? AppTheme.darkTheme : AppTheme.lightTheme,
          builder:(context,child)=>MediaQuery(
            data:MediaQuery.of(context).copyWith(textScaler:const TextScaler.linear(1.5)),
            child:child!,
          ),
          home:IeltsTopicScreen(topic:topic),
        ));
        await tester.pumpAndSettle();

        Future<void> advance() async {
          await tester.runAsync(() async {
            await Future<void>.delayed(const Duration(milliseconds:25));
          });
          await tester.pump(const Duration(milliseconds:50));
        }
        Future<SnackBarAction> request(int id,{SnackBarAction? previous}) async {
          final button=find.byKey(ValueKey('ielts-topic-audio-$id'));
          await tester.ensureVisible(button);
          await tester.tap(button);
          for (var i=0;i<60;i++) {
            await advance();
            final actions=tester.widgetList<SnackBarAction>(
              find.widgetWithText(SnackBarAction,'Nghe Mỹ'));
            for (final action in actions) {
              if (!identical(action,previous)) return action;
            }
          }
          throw StateError('Expected checked device failure with explicit alternative');
        }

        try {
          final old=await request(101);
          final latest=await request(102,previous:old);
          expect(find.textContaining('Có bản Mỹ lưu sẵn của StudyDeck.'),findsOneWidget);
          final stops=nativeCalls.where((call)=>call.method=='stop').length;
          old.onPressed(); // delayed tap from the retired school feedback
          for (var i=0;i<5;i++) { await advance(); }
          expect(nativeCalls.where((call)=>call.method=='stop'),hasLength(stops));
          expect(byteCalls,isEmpty);
  
          // The current action is an explicit, deliberate one-time US retry;
          // let the real async plugin fixture settle outside fake timer time.
          await tester.runAsync(() async {
            latest.onPressed();
            await Future<void>.delayed(const Duration(milliseconds:100));
          });
          for (var i=0;i<100 && byteCalls.isEmpty;i++) { await advance(); }
          expect(byteCalls,hasLength(1),reason:'Native calls: ${nativeCalls.map((call)=>call.method).toList()}; visible messages: ${tester.widgetList<Text>(find.byType(Text)).map((text)=>text.data).whereType<String>().toList()}');
          final args=byteCalls.single.arguments as Map;
          expect(sha256.convert(args['bytes'] as Uint8List).toString(),
              '4764b7098485e866582fbca7601eab0c630f85ec743faaa495f8d663b6ac45e0');
          for (var i=0;i<60 && find.text('Giọng tổng hợp Mỹ (StudyDeck)').evaluate().isEmpty;i++) {
            await advance();
          }
          expect(find.text('Giọng tổng hợp Mỹ (StudyDeck)'),findsOneWidget);
          expect(tts.voice,TtsVoice.uk);
          expect(tts.wordSource,VocabularyWordSource.device);
          expect(tester.takeException(),isNull);
        } finally {
          await tester.runAsync(tts.stop);
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.runAsync(tts.stop);
        }
      });
    }
  }

}
