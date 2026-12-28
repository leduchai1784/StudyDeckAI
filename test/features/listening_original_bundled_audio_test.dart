import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/skills/listening/data/listening_original_audio.dart';
import 'package:studydeck_ai/features/skills/listening/data/listening_original_practice.dart';
import 'package:studydeck_ai/features/skills/listening/models/listening_test_model.dart';
import 'package:studydeck_ai/features/skills/listening/screens/listening_hub_screen.dart';
import 'package:studydeck_ai/features/skills/listening/screens/listening_test_screen.dart';
import 'package:studydeck_ai/services/listening_service.dart';

class _CatalogFixture extends ListeningService {
  @override
  Future<List<ListeningTest>> fetchTests({bool forceRefresh = false}) async => [];
}

class _AssetAudio implements ListeningReferenceAudio {
  final durations = StreamController<Duration>.broadcast(sync: true);
  final positions = StreamController<Duration>.broadcast(sync: true);
  final ends = StreamController<void>.broadcast(sync: true);
  final sources = <String>[];
  final rates = <double>[];
  final seeks = <Duration>[];
  bool failPrepare = false;
  Completer<void>? pendingResume;
  int resumed = 0, paused = 0, stopped = 0;
  @override Stream<Duration> get duration => durations.stream;
  @override Stream<Duration> get position => positions.stream;
  @override Stream<void> get completed => ends.stream;
  @override Future<void> prepare(String url) async {
    sources.add(url);
    if (failPrepare) throw StateError('fixture asset unavailable');
    durations.add(const Duration(seconds:50));
  }
  @override Future<void> resume() async {
    resumed++;
    await pendingResume?.future;
  }
  @override Future<void> pause() async { paused++; }
  @override Future<void> seek(Duration duration) async { seeks.add(duration); }
  @override Future<void> setRate(double rate) async { rates.add(rate); }
  @override Future<void> stop() async { stopped++; }
  @override Future<void> dispose() async {}
}

Future<void> _seek(WidgetTester tester, Finder target, {bool up = false}) async {
  if (target.evaluate().isEmpty) {
    final list = find.byType(ListView).first;
    final scrollable = find.descendant(
      of: list, matching: find.byType(Scrollable),
    ).first;
    final position = tester.state<ScrollableState>(scrollable).position;
    position.jumpTo(up ? position.maxScrollExtent : 0);
    await tester.pumpAndSettle();
    for (var step=0; step<300 && target.evaluate().isEmpty; step++) {
      final next=(position.pixels + (up ? -120 : 120))
          .clamp(0,position.maxScrollExtent).toDouble();
      if (position.pixels == next) break;
      position.jumpTo(next);
      await tester.pumpAndSettle();
    }
  }
  expect(target,findsOneWidget,reason:'Missing visible control: $target');
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder target, {bool up = false}) async {
  await _seek(tester,target,up:up);
  expect(target.hitTestable(),findsOneWidget);
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ListeningService.overrideForTesting = _CatalogFixture();
  });
  tearDown(() {
    ListeningService.overrideForTesting = null;
    UserScope.instance.selectForTesting(null);
  });

  test('eight actual bundled MP3 assets match original script and audio hashes', () async {
    final manifest=jsonDecode(File('assets/audio/listening_original/manifest.json').readAsStringSync());
    final map=manifest as Map<String,dynamic>;
    expect(map['schema'],1);
    expect(map['voice_label'],ListeningOriginalAudio.voiceLabel);
    expect(map['engine'],contains('libflite'));
    expect(map['format'],contains('MP3 mono'));
    final clips=(map['clips'] as List).cast<Map<String,dynamic>>();
    expect(clips.length,8);
    final identities=<String>{};
    for (final clip in clips) {
      final id=clip['source_id'] as String;
      final part=clip['part'] as int;
      expect(identities.add('$id:$part'),isTrue);
      final source=ListeningOriginalPractice.requireSource(id);
      final section=source.sections.singleWhere((s)=>s.partNumber==part);
      final relative=ListeningOriginalAudio.assetFor(id,part)!;
      final file='assets/$relative';
      expect(clip['asset'],file);
      expect(ListeningOriginalPractice.bundledAudioDigest(id, part), clip['audio_sha256']);
      expect(clip['voice'],'slt');
      expect(clip['duration_seconds'],greaterThan(40));
      expect(sha256.convert(utf8.encode(section.fullTranscript)).toString(),
          clip['transcript_sha256']);
      // rootBundle validates the actual app package asset paths, not just
      // the repository files. Digest and byte count must match the render.
      final data=await rootBundle.load(file);
      final bytes=data.buffer.asUint8List(data.offsetInBytes,data.lengthInBytes);
      expect(bytes.length,clip['bytes']);
      expect(sha256.convert(bytes).toString(),clip['audio_sha256']);
    }
    for (final id in ListeningOriginalPractice.sourceTotals.keys) {
      for (var part=1;part<=4;part++) {
        expect(identities,contains('$id:$part'));
      }
    }
    expect(ListeningOriginalAudio.assetFor('cam17_test1',1),isNull);
    expect(ListeningOriginalAudio.assetFor(ListeningOriginalPractice.id,0),isNull);
  });

  for (final width in [320.0,390.0]) {
    for (final dark in [false,true]) {
      testWidgets('real default bundled asset path, speed, retry and completion $width dark=$dark',
          (tester) async {
        tester.view.devicePixelRatio=1;
        tester.view.physicalSize=Size(width,844);
        addTearDown(tester.view.reset);
        UserScope.instance.selectForTesting('bundle-owner-a');
        final sourceId=dark ? ListeningOriginalPractice.secondId : ListeningOriginalPractice.id;
        final assets=<_AssetAudio>[];
        var speechCalls=0;
        await tester.pumpWidget(MaterialApp(
          theme:dark ? AppTheme.darkTheme : AppTheme.lightTheme,
          builder:(context,child)=>MediaQuery(
            data:MediaQuery.of(context).copyWith(textScaler:const TextScaler.linear(1.5)),
            child:child!,
          ),
          home:ListeningHubScreen(archivedFixtureIds: const ['studydeck-listening-original-v1', 'studydeck-listening-original-02-v1'], 
            originalAudioFactory:(){
              final audio=_AssetAudio();
              if (assets.isEmpty) audio.failPrepare=true;
              if (assets.length==1) audio.pendingResume=Completer<void>();
              assets.add(audio);
              return audio;
            },
            originalSpeechFactory:(){
              speechCalls++;
              throw StateError('Do not use device speech automatically');
            },
          ),
        ));
        await tester.pumpAndSettle();
        final card=find.byKey(ValueKey(dark
            ? 'listening-studydeck-original-02' : 'listening-studydeck-original'));
        await _tap(tester,card);
        expect(find.text('Bản đọc máy có sẵn'),findsOneWidget);
        expect(find.text(ListeningOriginalAudio.voiceLabel),findsOneWidget);
        expect(speechCalls,0);
        await _tap(tester,find.byTooltip('Cài đặt âm thanh'),up:true);
        expect(find.text('UK'),findsNothing);
        expect(find.text('US'),findsNothing);
        await _tap(tester,find.text('1.25x'));
        await _tap(tester,find.byTooltip('Đóng cài đặt'));
        final field=find.byKey(const ValueKey('reference-answer-0:0'));
        await _seek(tester,field);
        expect(tester.widget<TextField>(field).enabled,isFalse);
        await _tap(tester,find.byTooltip('Nghe bản đọc có sẵn'),up:true);
        expect(assets.single.sources.single,'asset:${ListeningOriginalAudio.assetFor(sourceId,1)}');
        expect(find.text('Không phát được bản đọc có sẵn.'),findsOneWidget);
        expect(speechCalls,0);
        await _tap(tester,find.text('Thử lại'),up:true);
        expect(assets.length,2);
        final player=assets.last;
        expect(player.sources.single,'asset:${ListeningOriginalAudio.assetFor(sourceId,1)}');
        expect(player.rates.single,1.25);
        final heard=find.text('Đã nghe trọn vẹn 0/4 Part');
        player.ends.add(null); // rejected: resume still pending
        await tester.pumpAndSettle();
        await _seek(tester,heard,up:true);
        expect(heard,findsOneWidget);
        player.pendingResume!.complete();
        await tester.pumpAndSettle();
        player.positions.add(const Duration(seconds:50)); // not completion evidence
        await tester.pumpAndSettle();
        await _seek(tester,heard,up:true);
        expect(heard,findsOneWidget);
        expect(find.byTooltip('Tiến 5s'),findsNothing);
        expect(find.byTooltip('Lùi 5s'),findsNothing);
        await _tap(tester,find.byTooltip('Tạm dừng'),up:true);
        player.ends.add(null); // rejected: paused
        await tester.pumpAndSettle();
        await _seek(tester,heard,up:true);
        expect(heard,findsOneWidget);
        await _tap(tester,find.byTooltip('Nghe bản đọc có sẵn'),up:true);
        player.ends.add(null);
        await tester.pumpAndSettle();
        final one=find.text('Đã nghe trọn vẹn 1/4 Part');
        await _seek(tester,one,up:true);
        expect(one,findsOneWidget);
        expect(player.seeks,isEmpty);
        await _seek(tester,field);
        expect(tester.widget<TextField>(field).enabled,isTrue);
        final source=ListeningOriginalPractice.requireSource(sourceId);
        await tester.enterText(field,source.sections.first.questions.first.correctAnswer);
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();
        for (var part=1;part<4;part++) {
          await _tap(tester,find.byKey(ValueKey('reference-part-$part')),up:true);
          if (part==1) {
            await _tap(tester,find.text('Chọn giọng đọc thiết bị'),up:true);
            expect(speechCalls,0); // selecting is not playing
            await _tap(tester,find.text('Chọn bản đọc có sẵn'),up:true);
            expect(speechCalls,0);
          }
          final submit=find.byKey(const ValueKey('original-listening-submit'));
          if (part==3) expect(tester.widget<FilledButton>(submit).onPressed,isNull);
          await _tap(tester,find.byTooltip('Nghe bản đọc có sẵn'),up:true);
          final current=assets.last;
          expect(current.sources.single,'asset:${ListeningOriginalAudio.assetFor(sourceId,part+1)}');
          current.ends.add(null);
          await tester.pumpAndSettle();
        }
        await _tap(tester,find.byKey(const ValueKey('original-listening-submit')));
        expect(find.text('Còn 39 câu bỏ trống.'),findsOneWidget);
        await _tap(tester,find.widgetWithText(TextButton,'Nộp bài'));
        expect(find.text('1/40'),findsOneWidget);
        final receipt=(await ListeningOriginalReceipt.loadFirst(
          UserScope.instance,sourceId:sourceId))!;
        expect([receipt.sourceId,receipt.correct,receipt.wrong,receipt.blank],
            [sourceId,1,0,39]);
        expect(speechCalls,0);
        expect(tester.takeException(),isNull);
      });
    }
  }

  testWidgets('late bundled completion from prior Part or owner cannot unlock new scope', (tester) async {
    UserScope.instance.selectForTesting('bundle-a');
    final players=<_AssetAudio>[];
    await tester.pumpWidget(MaterialApp(
      theme:AppTheme.lightTheme,
      home:ListeningTestScreen.original(
        audioFactory:(){
          final a=_AssetAudio();
          if (players.isEmpty) a.pendingResume=Completer<void>();
          players.add(a);
          return a;
        },
      ),
    ));
    await tester.pumpAndSettle();
    await _tap(tester,find.byTooltip('Nghe bản đọc có sẵn'));
    final old=players.single;
    await _tap(tester,find.byKey(const ValueKey('reference-part-1')),up:true);
    old.pendingResume!.complete();
    old.ends.add(null);
    await tester.pumpAndSettle();
    expect(old.stopped,greaterThan(0));
    expect(find.text('Đã nghe trọn vẹn 0/4 Part'),findsOneWidget);
    await _tap(tester,find.byTooltip('Nghe bản đọc có sẵn'));
    final latest=players.last;
    UserScope.instance.selectForTesting('bundle-b');
    latest.ends.add(null);
    await tester.pumpAndSettle();
    expect(find.text('Phiên đã đổi. Hãy quay lại danh sách đề.'),findsOneWidget);
    expect(await ListeningOriginalReceipt.loadFirst(UserScope.instance),isNull);
    expect(latest.stopped,greaterThan(0));
    expect(tester.takeException(),isNull);
  });
  for (final width in [320.0,390.0]) {
    for (final dark in [false,true]) {
      testWidgets('original Listening confirmation retires duplicate and older dialog actions $width dark=$dark',
          (tester) async {
        tester.view.devicePixelRatio=1;
        tester.view.physicalSize=Size(width,844);
        addTearDown(tester.view.reset);
        UserScope.instance.selectForTesting('listening-confirmation-owner');
        final sourceId=dark ? ListeningOriginalPractice.secondId : ListeningOriginalPractice.id;
        final players=<_AssetAudio>[];
        await tester.pumpWidget(MaterialApp(
          theme:dark ? AppTheme.darkTheme : AppTheme.lightTheme,
          builder:(context,child)=>MediaQuery(
            data:MediaQuery.of(context).copyWith(textScaler:const TextScaler.linear(1.5)),
            child:child!,
          ),
          home:ListeningHubScreen(archivedFixtureIds: const ['studydeck-listening-original-v1', 'studydeck-listening-original-02-v1'], 
            originalAudioFactory:(){
              final audio=_AssetAudio();
              players.add(audio);
              return audio;
            },
            originalSpeechFactory:()=>throw StateError('Unexpected device speech'),
          ),
        ));
        await tester.pumpAndSettle();
        await _tap(tester,find.byKey(ValueKey(dark
            ? 'listening-studydeck-original-02' : 'listening-studydeck-original')));
        for (var part=0;part<4;part++) {
          if (part>0) {
            await _tap(tester,find.byKey(ValueKey('reference-part-$part')),up:true);
          }
          await _tap(tester,find.byTooltip('Nghe bản đọc có sẵn'),up:true);
          players.last.ends.add(null);
          await tester.pumpAndSettle();
          if (part==0) {
            final field=find.byKey(const ValueKey('reference-answer-0:0'));
            await _seek(tester,field);
            final source=ListeningOriginalPractice.requireSource(sourceId);
            await tester.enterText(field,source.sections.first.questions.first.correctAnswer);
            FocusManager.instance.primaryFocus?.unfocus();
            await tester.pumpAndSettle();
          }
        }
        final submit=find.byKey(const ValueKey('original-listening-submit'));
        await _tap(tester,submit);
        expect(find.text('Còn 39 câu bỏ trống.'),findsOneWidget);
        final oldCancel=tester.widget<TextButton>(
            find.widgetWithText(TextButton,'Làm tiếp')).onPressed!;
        final oldConfirm=tester.widget<TextButton>(
            find.widgetWithText(TextButton,'Nộp bài')).onPressed!;
        oldCancel();
        oldCancel(); // second pointer callback captured before dialog redraw
        await tester.pumpAndSettle();
        expect(submit,findsOneWidget,reason:'Duplicate cancel must not close exercise');
        expect(await ListeningOriginalReceipt.loadFirst(
          UserScope.instance,sourceId:sourceId),isNull);
        await _seek(tester,find.text('Đã nghe trọn vẹn 4/4 Part'),up:true);
        expect(find.text('Đã làm: 1/40'),findsOneWidget);

        await _tap(tester,submit);
        expect(find.text('Còn 39 câu bỏ trống.'),findsOneWidget);
        oldConfirm(); // a callback from the already dismissed first dialog
        await tester.pumpAndSettle();
        expect(find.text('Còn 39 câu bỏ trống.'),findsOneWidget,
            reason:'Old confirm must not dismiss or submit a newer dialog');
        expect(await ListeningOriginalReceipt.loadFirst(
          UserScope.instance,sourceId:sourceId),isNull);

        final currentConfirm=tester.widget<TextButton>(
            find.widgetWithText(TextButton,'Nộp bài')).onPressed!;
        currentConfirm();
        currentConfirm();
        await tester.pumpAndSettle();
        expect(find.text('1/40'),findsOneWidget);
        final receipt=(await ListeningOriginalReceipt.loadFirst(
          UserScope.instance,sourceId:sourceId))!;
        expect([receipt.sourceId,receipt.correct,receipt.wrong,receipt.blank],
            [sourceId,1,0,39]);
        expect(tester.takeException(),isNull);
      });
    }
  }

  for (final width in [320.0,390.0]) {
    for (final dark in [false,true]) {
      for (final scale in [1.0,1.5]) {
        testWidgets('compact original Listening retains all controls at $width x640 dark=$dark scale=$scale',
            (tester) async {
          tester.view.devicePixelRatio=1;
          tester.view.physicalSize=Size(width,640);
          addTearDown(tester.view.reset);
          UserScope.instance.selectForTesting('compact-listening-owner');
          final sourceId=dark ? ListeningOriginalPractice.secondId : ListeningOriginalPractice.id;
          final source=ListeningOriginalPractice.requireSource(sourceId);
          final players=<_AssetAudio>[];
          await tester.pumpWidget(MaterialApp(
            theme:dark ? AppTheme.darkTheme : AppTheme.lightTheme,
            builder:(context,child)=>MediaQuery(
              data:MediaQuery.of(context).copyWith(textScaler:TextScaler.linear(scale)),
              child:child!,
            ),
            home:ListeningHubScreen(archivedFixtureIds: const ['studydeck-listening-original-v1', 'studydeck-listening-original-02-v1'], 
              originalAudioFactory:(){
                final audio=_AssetAudio();
                players.add(audio);
                return audio;
              },
              originalSpeechFactory:()=>throw StateError('Unexpected device speech'),
            ),
          ));
          await tester.pumpAndSettle();
          await _tap(tester,find.byKey(ValueKey(dark
              ? 'listening-studydeck-original-02' : 'listening-studydeck-original')));
          expect(tester.takeException(),isNull,
              reason:'Compact practice must not overflow before any interaction');
          await _tap(tester,find.byTooltip('Cài đặt âm thanh'),up:true);
          await _tap(tester,find.byTooltip('Đóng cài đặt'));
          expect(tester.takeException(),isNull);

          for (var part=0;part<4;part++) {
            if (part>0) {
              await _tap(tester,find.byKey(ValueKey('reference-part-$part')),up:true);
            }
            await _tap(tester,find.byTooltip('Nghe bản đọc có sẵn'),up:true);
            final latest=players.last;
            expect(latest.sources.single,'asset:${ListeningOriginalAudio.assetFor(sourceId,part+1)}');
            latest.ends.add(null);
            await tester.pumpAndSettle();
            final question=source.sections[part].questions.first;
            switch (question.type) {
              case QuestionType.gapFill:
                final field=find.byKey(ValueKey('reference-answer-$part:0'));
                await _seek(tester,field);
                expect(tester.widget<TextField>(field).enabled,isTrue);
                await tester.enterText(field,question.correctAnswer);
                FocusManager.instance.primaryFocus?.unfocus();
                await tester.pumpAndSettle();
                break;
              case QuestionType.multipleChoice:
                await _tap(tester,find.byKey(ValueKey(
                    'reference-option-$part:0-${question.correctAnswer}')));
                break;
              case QuestionType.matching:
                await _tap(tester,find.byKey(ValueKey('reference-matching-$part:0')));
                final label=ListeningOriginalPractice.answerText(question,question.correctAnswer);
                await _tap(tester,find.text(label).last);
                break;
            }
            expect(tester.takeException(),isNull,
                reason:'Question controls must stay usable on compact viewport');
          }
          await _seek(tester,find.text('Đã nghe trọn vẹn 4/4 Part'),up:true);
          expect(find.text('Đã làm: 4/40'),findsOneWidget);
          final submit=find.byKey(const ValueKey('original-listening-submit'));
          expect(tester.widget<FilledButton>(submit).onPressed,isNotNull);
          await _tap(tester,submit);
          expect(find.text('Còn 36 câu bỏ trống.'),findsOneWidget);
          await _tap(tester,find.widgetWithText(TextButton,'Nộp bài'));
          expect(find.text('4/40'),findsOneWidget);
          final receipt=(await ListeningOriginalReceipt.loadFirst(
            UserScope.instance,sourceId:sourceId))!;
          expect([receipt.sourceId,receipt.correct,receipt.wrong,receipt.blank],
              [sourceId,4,0,36]);
          expect(tester.takeException(),isNull);
        });
      }
    }
  }

}
