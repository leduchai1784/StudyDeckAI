import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/skills/listening/data/listening_original_practice.dart';
import 'package:studydeck_ai/features/skills/listening/models/listening_test_model.dart';
import 'package:studydeck_ai/features/skills/listening/screens/listening_hub_screen.dart';
import 'package:studydeck_ai/features/skills/listening/screens/listening_test_screen.dart';
import 'package:studydeck_ai/services/listening_service.dart';

const _second = ListeningOriginalPractice.secondId;
const _first = ListeningOriginalPractice.id;

class _CatalogFixture extends ListeningService {
  @override
  Future<List<ListeningTest>> fetchTests({bool forceRefresh = false}) async => [];
}

class _SpeechFixture implements ListeningReferenceSpeech {
  final ends = StreamController<void>.broadcast(sync: true);
  final errors = StreamController<void>.broadcast(sync: true);
  final spoken = <String>[];
  @override Stream<void> get completed => ends.stream;
  @override Stream<void> get failed => errors.stream;
  @override Future<void> prepare(String language, double speed) async {}
  @override Future<void> speak(String text) async { spoken.add(text); }
  @override Future<void> stop() async {}
  @override Future<void> dispose() async {}
}

List<ListeningQuestion> _questions(String id) => ListeningOriginalPractice
    .requireSource(id).sections.expand((section) => section.questions).toList();

Map<String, String> _answers(String id) {
  final source = ListeningOriginalPractice.requireSource(id);
  return {
    for (var p=0; p<source.sections.length; p++)
      for (var q=0; q<source.sections[p].questions.length; q++)
        '$p:$q': source.sections[p].questions[q].correctAnswer,
  };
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
      final next = (position.pixels + (up ? -120 : 120))
          .clamp(0,position.maxScrollExtent).toDouble();
      if (next == position.pixels) break;
      position.jumpTo(next);
      await tester.pumpAndSettle();
    }
  }
  expect(target, findsOneWidget, reason: 'Control not present: $target');
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder target, {bool up = false}) async {
  await _seek(tester,target,up:up);
  expect(target.hitTestable(), findsOneWidget, reason: 'Control not tappable: $target');
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ListeningService.overrideForTesting = _CatalogFixture();
  });
  tearDown(() {
    ListeningService.overrideForTesting = null;
    UserScope.instance.selectForTesting(null);
  });

  test('independent authored set, 40 exact numbered keys and original evidence',
      () {
    const expected = ['harbour','Sunday','8:45','Ellis','museum','boots','plastic',
      'sandwiches','16','email','C','A','B','B','C','A','B','C','A','B',
      'B','D','A','C','C','B','D','A','B','C','dusk','moths','ultraviolet','nectar',
      'corridors','timers','amber','canopy','notebook','comparison'];
    final first = _questions(_first);
    final second = _questions(_second);
    expect(ListeningOriginalPractice.sourceTotals, {_first:40,_second:40});
    expect(ListeningOriginalPractice.sourceTitles.keys.toSet(), {_first,_second});
    expect(second.map((q) => q.questionNumber), List.generate(40,(i)=>i+1));
    expect(second.map((q) => q.correctAnswer), expected);
    expect({...first.map((q)=>q.questionText),...second.map((q)=>q.questionText)}.length,80);
    expect({...first.map((q)=>q.transcriptEvidence),...second.map((q)=>q.transcriptEvidence)}.length,80);
    for (final sourceId in [_first,_second]) {
      final source = ListeningOriginalPractice.requireSource(sourceId);
      expect(source.id,sourceId);
      expect(source.totalQuestions,40);
      expect(source.bookSeries,isNull);
      expect(source.bandTarget,isEmpty);
      expect(source.durationMinutes,0);
      expect(source.sections.map((s)=>s.partNumber),[1,2,3,4]);
      for (final part in source.sections) {
        expect(part.questions.length,10);
        expect(part.resolvedAudioUrl,isNull);
        expect(part.fullTranscript.length,lessThanOrEqualTo(3500));
        expect(ListeningOriginalPractice.transcriptsForSource(sourceId)[part.partNumber],
            part.fullTranscript);
        for (final q in part.questions) {
          expect(part.fullTranscript,contains(q.transcriptEvidence));
          if (q.type == QuestionType.gapFill) {
            expect(q.questionText,contains('[${q.questionNumber}]'));
            final evidence = q.transcriptEvidence.toLowerCase();
            expect([q.correctAnswer,...q.alternativeAnswers]
                .any((a) => evidence.contains(a.toLowerCase())),isTrue);
          } else {
            expect(q.options!.where((o)=>o.startsWith('${q.correctAnswer}. ')).length,1);
          }
        }
      }
    }
    expect(()=>ListeningOriginalPractice.requireSource('cam17_test1'),throwsArgumentError);
  });

  test('scores exact second source and rejects accidental receipt source substitution', () {
    final firstItems = ListeningOriginalPractice.grade(_answers(_first));
    final secondItems = ListeningOriginalPractice.grade(_answers(_second),sourceId:_second);
    expect(ListeningOriginalReceipt.fromItems(secondItems,sourceId:_second).correct,40);
    expect(ListeningOriginalReceipt.fromItems(
      ListeningOriginalPractice.grade({},sourceId:_second),sourceId:_second).blank,40);
    expect(()=>ListeningOriginalReceipt.fromItems(firstItems,sourceId:_second),
        throwsFormatException);
    expect(()=>ListeningOriginalReceipt.fromItems(secondItems),throwsFormatException);
    final mixed = ListeningOriginalReceipt.fromItems(ListeningOriginalPractice.grade({
      '0:0':'  HARBOR ', '0:1':'Saturday','0:2':'08:45','0:3':'  ',
      '1:0':'C','2:0':'A','3:0':'dusk','100:0':'ignored'
    },sourceId:_second),sourceId:_second);
    expect(mixed.sourceId,_second);
    expect([mixed.correct,mixed.wrong,mixed.blank],[4,2,34]);
  });

  test('first receipts isolated independently by exact source and authenticated owner', () async {
    final scope = UserScope.forTesting();
    addTearDown(scope.dispose);
    scope.selectForTesting('set-owner-a');
    final a = scope.capture();
    final first = ListeningOriginalReceipt.fromItems(ListeningOriginalPractice.grade({'0:0':'Nora'}));
    final second = ListeningOriginalReceipt.fromItems(ListeningOriginalPractice.grade(
      {'0:0':'harbour','0:1':'Sunday'},sourceId:_second),sourceId:_second);
    expect(await first.saveFirst(a),isTrue);
    expect(await ListeningOriginalReceipt.loadFirst(scope,sourceId:_second),isNull);
    expect(await second.saveFirst(a),isTrue);
    final perfect = ListeningOriginalReceipt.fromItems(
      ListeningOriginalPractice.grade(_answers(_second),sourceId:_second),sourceId:_second);
    expect(await perfect.saveFirst(a),isTrue);
    final savedFirst = (await ListeningOriginalReceipt.loadFirst(scope))!;
    final savedSecond = (await ListeningOriginalReceipt.loadFirst(scope,sourceId:_second))!;
    expect([savedFirst.sourceId,savedFirst.correct],[_first,1]);
    expect([savedSecond.sourceId,savedSecond.correct],[_second,2]);
    scope.selectForTesting('set-owner-b');
    expect(await ListeningOriginalReceipt.loadFirst(scope),isNull);
    expect(await ListeningOriginalReceipt.loadFirst(scope,sourceId:_second),isNull);
    await expectLater(perfect.saveFirst(a),throwsA(isA<UserScopeException>()));
    expect(await perfect.saveFirst(scope.capture()),isTrue);
    expect((await ListeningOriginalReceipt.loadFirst(scope,sourceId:_second))!.correct,40);
    scope.selectForTesting(null);
    expect(await second.saveFirst(scope.capture()),isFalse);
    expect(await ListeningOriginalReceipt.loadFirst(scope,sourceId:_second),isNull);
    scope.selectForTesting('set-owner-a');
    expect((await ListeningOriginalReceipt.loadFirst(scope,sourceId:_second))!.correct,2);
    expect((await ListeningOriginalReceipt.loadFirst(scope))!.correct,1);
    // A payload placed under the wrong set's storage key must fail closed.
    final storage = UserScopedStorage(scope:scope);
    await storage.run(() async {
      final prefs = await storage.open();
      await prefs.setString('listening:$_second:first:v1',
        '{"source":"$_first","correct":1,"wrong":0,"blank":39,"total":40,"submittedAt":"2026-12-27T00:00:00.000Z"}');
    });
    await expectLater(ListeningOriginalReceipt.loadFirst(scope,sourceId:_second),throwsFormatException);
    expect((await ListeningOriginalReceipt.loadFirst(scope))!.correct,1);
  });

  testWidgets('two independent original listening sources have direct catalog entries', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: ListeningHubScreen(archivedFixtureIds: const ['studydeck-listening-original-v1', 'studydeck-listening-original-02-v1'], )));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('listening-studydeck-original')),findsOneWidget);
    final second = find.byKey(const ValueKey('listening-studydeck-original-02'));
    expect(second,findsOneWidget);
    await tester.ensureVisible(second);
    await tester.tap(second);
    await tester.pumpAndSettle();
    expect(find.text('Luyện nghe StudyDeck 2'),findsOneWidget);
    expect(find.text('Đã làm: 0/40'),findsOneWidget);
  });

  for (final width in [320.0,390.0]) {
    for (final dark in [false,true]) {
      testWidgets('second set direct entry, audio, answers and source-specific review $width dark=$dark',
          (tester) async {
        tester.view.devicePixelRatio=1;
        tester.view.physicalSize=Size(width,844);
        addTearDown(tester.view.reset);
        UserScope.instance.selectForTesting('set-widget-owner');
        final speeches=<_SpeechFixture>[];
        final capture = Platform.environment['LISTENING_ORIGINAL_SECOND_CAPTURE_DIR'];
        final shot = GlobalKey();
        if (capture != null) {
          await tester.runAsync(() async {
            final loader = FontLoader('BeVietnamPro');
            for (final weight in ['Regular','Medium','SemiBold','Bold']) {
              loader.addFont(rootBundle.load('assets/fonts/be_vietnam_pro/BeVietnamPro-$weight.ttf'));
            }
            await loader.load();
            await (FontLoader('MaterialIcons')
                ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
          });
        }
        Future<void> frame(String name) async {
          if (capture == null) return;
          await tester.pump();
          final boundary = shot.currentContext!.findRenderObject() as RenderRepaintBoundary;
          await tester.runAsync(() async {
            final image = await boundary.toImage(pixelRatio:2);
            final png = await image.toByteData(format:ui.ImageByteFormat.png);
            final theme = dark ? 'dark' : 'light';
            File('$capture/${width.toInt()}-$theme-$name.png')
                .writeAsBytesSync(png!.buffer.asUint8List());
            image.dispose();
          });
        }
        await tester.pumpWidget(MaterialApp(
          theme:dark ? AppTheme.darkTheme : AppTheme.lightTheme,
          builder:(context,child)=>MediaQuery(
            data:MediaQuery.of(context).copyWith(textScaler:const TextScaler.linear(1.5)),
            child:RepaintBoundary(key:shot,child:child!),
          ),
          home:ListeningHubScreen(archivedFixtureIds: const ['studydeck-listening-original-v1', 'studydeck-listening-original-02-v1'], 
            originalSpeechFactory:(){final speech=_SpeechFixture();speeches.add(speech);return speech;},
          ),
        ));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('listening-studydeck-original')),findsOneWidget);
        final secondCard=find.byKey(const ValueKey('listening-studydeck-original-02'));
        await _seek(tester,secondCard);
        await frame('hub');
        final search=find.byKey(const ValueKey('listening-book-search'));
        await _seek(tester,search,up:true);
        await tester.enterText(search,'studydeck 2');
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('listening-studydeck-original')),findsNothing);
        await _tap(tester,secondCard);
        expect(find.text('Luyện nghe StudyDeck 2'),findsOneWidget);
        expect(find.text('Có chấm'),findsOneWidget);
        await frame('entry');
        await _tap(tester,find.text('Chọn giọng đọc thiết bị'),up:true);
        final firstAnswer=find.byKey(const ValueKey('reference-answer-0:0'));
        await _seek(tester,firstAnswer);
        expect(tester.widget<TextField>(firstAnswer).enabled,isFalse);
        await _tap(tester,find.byTooltip('Nghe bản đọc máy'),up:true);
        expect(speeches.last.spoken.single,ListeningOriginalPractice.secondMachineTranscripts[1]);
        speeches.last.errors.add(null);
        await tester.pumpAndSettle();
        await _tap(tester,find.text('Thử lại'),up:true);
        speeches.last.ends.add(null);
        await tester.pumpAndSettle();
        await _seek(tester,firstAnswer);
        await tester.enterText(firstAnswer,'harbor');
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();
        await _tap(tester,find.byKey(const ValueKey('reference-part-1')),up:true);
        await _tap(tester,find.byTooltip('Nghe bản đọc máy'),up:true);
        expect(speeches.last.spoken.single,ListeningOriginalPractice.secondMachineTranscripts[2]);
        speeches.last.ends.add(null);
        await tester.pumpAndSettle();
        await _tap(tester,find.byKey(const ValueKey('reference-option-1:0-A')));
        await frame('choice');
        await _tap(tester,find.byKey(const ValueKey('reference-part-2')),up:true);
        await _tap(tester,find.byTooltip('Nghe bản đọc máy'),up:true);
        speeches.last.ends.add(null);
        await tester.pumpAndSettle();
        await _tap(tester,find.byKey(const ValueKey('reference-matching-2:0')));
        await _tap(tester,find.text('B. Ravi').last);
        await frame('matching');
        await _tap(tester,find.byKey(const ValueKey('reference-part-3')),up:true);
        final submit=find.byKey(const ValueKey('original-listening-submit'));
        expect(tester.widget<FilledButton>(submit).onPressed,isNull);
        await _tap(tester,find.byTooltip('Nghe bản đọc máy'),up:true);
        speeches.last.ends.add(null);
        await tester.pumpAndSettle();
        await _tap(tester,submit);
        expect(find.text('Còn 37 câu bỏ trống.'),findsOneWidget);
        await _tap(tester,find.widgetWithText(TextButton,'Nộp bài'));
        expect(find.text('2/40'),findsOneWidget);
        expect(find.text('Bài luyện StudyDeck 2'),findsOneWidget);
        await frame('result');
        expect(await ListeningOriginalReceipt.loadFirst(UserScope.instance),isNull);
        final receipt=(await ListeningOriginalReceipt.loadFirst(UserScope.instance,sourceId:_second))!;
        expect([receipt.sourceId,receipt.correct,receipt.wrong,receipt.blank],[_second,2,1,37]);
        await _tap(tester,find.text('Ôn câu sai'));
        expect(find.text('Đáp án: C. The corridors were too crowded'),findsOneWidget);
        await frame('review');
        await _tap(tester,find.byTooltip('Quay lại'));
        await _tap(tester,find.text('Làm lại'));
        expect(find.text('Đã làm: 0/40'),findsOneWidget);
        UserScope.instance.selectForTesting('set-widget-new-owner');
        await tester.pumpAndSettle();
        expect(find.text('Phiên đã đổi. Hãy quay lại danh sách đề.'),findsOneWidget);
        expect(await ListeningOriginalReceipt.loadFirst(UserScope.instance,sourceId:_second),isNull);
        expect(tester.takeException(),isNull);
      });
    }
  }

  testWidgets('all 40 second set answers submitted through visible input controls', (tester) async {
    tester.view.devicePixelRatio=1;
    tester.view.physicalSize=const Size(390,844);
    addTearDown(tester.view.reset);
    final speeches=<_SpeechFixture>[];
    await tester.pumpWidget(MaterialApp(
      theme:AppTheme.lightTheme,
      home:ListeningTestScreen.original(sourceId:_second,
        speechFactory:(){final speech=_SpeechFixture();speeches.add(speech);return speech;}),
    ));
    await tester.pumpAndSettle();
    await _tap(tester,find.text('Chọn giọng đọc thiết bị'),up:true);
    for (var p=0;p<4;p++) {
      if (p>0) {
        await _tap(tester,find.byKey(ValueKey('reference-part-$p')),up:true);
      }
      await _tap(tester,find.byTooltip('Nghe bản đọc máy'),up:true);
      expect(speeches.last.spoken.single,ListeningOriginalPractice.secondMachineTranscripts[p+1]);
      speeches.last.ends.add(null);
      await tester.pumpAndSettle();
      final section=ListeningOriginalPractice.secondTest.sections[p];
      for (var i=0;i<section.questions.length;i++) {
        final q=section.questions[i];
        switch (q.type) {
          case QuestionType.gapFill:
            final field=find.byKey(ValueKey('reference-answer-$p:$i'));
            await _seek(tester,field);
            await tester.enterText(field,q.correctAnswer);
            FocusManager.instance.primaryFocus?.unfocus();
            await tester.pumpAndSettle();
            break;
          case QuestionType.multipleChoice:
            await _tap(tester,find.byKey(ValueKey('reference-option-$p:$i-${q.correctAnswer}')));
            break;
          case QuestionType.matching:
            await _tap(tester,find.byKey(ValueKey('reference-matching-$p:$i')));
            await _tap(tester,find.text(ListeningOriginalPractice.answerText(q,q.correctAnswer)).last);
            break;
        }
      }
    }
    await _tap(tester,find.byKey(const ValueKey('original-listening-submit')));
    expect(find.text('40/40'),findsOneWidget);
    expect(find.text('Bài luyện StudyDeck 2'),findsOneWidget);
    expect(await ListeningOriginalReceipt.loadFirst(UserScope.instance,sourceId:_second),isNull);
    expect(tester.takeException(),isNull);
  });
}
