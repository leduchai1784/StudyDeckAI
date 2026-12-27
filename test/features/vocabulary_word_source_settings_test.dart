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
}
