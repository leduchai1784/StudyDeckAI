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

class _CatalogFixture extends ListeningService {
  _CatalogFixture({this.fail = false});
  final bool fail;
  @override
  Future<List<ListeningTest>> fetchTests({bool forceRefresh = false}) async {
    if (fail) throw StateError('offline');
    return [];
  }
}

class _SpeechFixture implements ListeningReferenceSpeech {
  final ends = StreamController<void>.broadcast(sync: true);
  final errors = StreamController<void>.broadcast(sync: true);
  final spoken = <String>[];
  Completer<void>? pendingPrepare, pendingSpeak;
  bool completeDuringSpeak = false;
  @override Stream<void> get completed => ends.stream;
  @override Stream<void> get failed => errors.stream;
  @override Future<void> prepare(String language, double speed) async {
    await pendingPrepare?.future;
  }
  @override Future<void> speak(String text) async {
    spoken.add(text);
    if (completeDuringSpeak) ends.add(null);
    await pendingSpeak?.future;
  }
  @override Future<void> stop() async {}
  @override Future<void> dispose() async {}
}

final _all = <String, String>{
  for (var p = 0; p < ListeningOriginalPractice.test.sections.length; p++)
    for (var i = 0; i < ListeningOriginalPractice.test.sections[p].questions.length; i++)
      '$p:$i': ListeningOriginalPractice.test.sections[p].questions[i].correctAnswer,
};

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ListeningService.overrideForTesting = _CatalogFixture();
  });
  tearDown(() {
    ListeningService.overrideForTesting = null;
    UserScope.instance.selectForTesting(null);
  });


  for (final failure in [false, true]) {
    testWidgets('Default Listening fails closed with no local set (error=$failure)', (tester) async {
      ListeningService.overrideForTesting = _CatalogFixture(fail: failure);
      await tester.pumpWidget(const MaterialApp(home: ListeningHubScreen()));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('listening-studydeck-original')), findsNothing);
      expect(find.byKey(const ValueKey('listening-studydeck-original-02')), findsNothing);
      expect(find.text(failure ? 'Không thể tải danh sách bài nghe từ máy chủ.' : 'Chưa có bộ đề Cambridge.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  test('40 unique original keys with per-item evidence present in bounded scripts', () {
    const test = ListeningOriginalPractice.test;
    expect(test.totalQuestions, 40);
    expect(test.bookSeries, isNull);
    expect(test.bandTarget, isEmpty);
    expect(test.sections.map((s) => s.partNumber), [1,2,3,4]);
    final questions = test.sections.expand((s) => s.questions).toList();
    expect(questions.map((q) => q.questionNumber), List.generate(40,(i)=>i+1));
    const explicitlyReviewed = ['Nora','Saturday','10:30','12','8','gloves',
      'puncture','garden','24','guide','B','C','A','B','C','A','C','B','A','C',
      'C','A','D','B','D','C','A','B','C','D','shelter','pollinators','mulch',
      'nests','drought','matter','gravel','bias','temperature','community'];
    expect(questions.map((q) => q.correctAnswer), explicitlyReviewed);
    for (final section in test.sections) {
      expect(section.questions.length, 10);
      expect(section.resolvedAudioUrl, isNull);
      expect(section.fullTranscript.length, lessThanOrEqualTo(3500));
      expect(section.fullTranscript, isNot(contains('Cambridge')));
      expect(ListeningOriginalPractice.machineTranscripts[section.partNumber],
          section.fullTranscript);
      for (final q in section.questions) {
        expect(section.fullTranscript, contains(q.transcriptEvidence));
        expect(q.transcriptEvidence, isNotEmpty);
        if (q.type == QuestionType.gapFill) {
          final evidence = q.transcriptEvidence.toLowerCase();
          expect([q.correctAnswer,...q.alternativeAnswers]
              .any((answer) => evidence.contains(answer.toLowerCase())), isTrue);
          expect(q.questionText, contains('[${q.questionNumber}]'));
        } else {
          final option = q.options!.singleWhere((o) => o.startsWith('${q.correctAnswer}. '));
          expect(option.length, greaterThan(3));
        }
      }
    }
  });

  test('grade exact 0/40, 40/40, mixed, alternative spellings and unknown IDs', () {
    var receipt = ListeningOriginalReceipt.fromItems(ListeningOriginalPractice.grade({}));
    expect([receipt.correct,receipt.wrong,receipt.blank], [0,0,40]);
    receipt = ListeningOriginalReceipt.fromItems(ListeningOriginalPractice.grade(_all));
    expect([receipt.correct,receipt.wrong,receipt.blank], [40,0,0]);
    receipt = ListeningOriginalReceipt.fromItems(ListeningOriginalPractice.grade({
      '0:0':'  nOrA ', '0:1':'Monday', '0:2':'ten thirty', '0:3':'  ',
      '1:0':'B', '2:0':'A', '3:0':'shelter','99:0':'ignored',
    }));
    expect([receipt.correct,receipt.wrong,receipt.blank], [4,2,34]);
  });

  test('first receipt immutable by owner; guest and stale lease cannot write', () async {
    final scope = UserScope.forTesting();
    addTearDown(scope.dispose);
    scope.selectForTesting('original-A');
    final a = scope.capture();
    final mixed = ListeningOriginalReceipt.fromItems(ListeningOriginalPractice.grade({'0:0':'Nora'}));
    expect(await mixed.saveFirst(a), isTrue);
    final perfect = ListeningOriginalReceipt.fromItems(ListeningOriginalPractice.grade(_all));
    expect(await perfect.saveFirst(a), isTrue);
    expect((await ListeningOriginalReceipt.loadFirst(scope))!.correct, 1);
    scope.selectForTesting('original-B');
    expect(await ListeningOriginalReceipt.loadFirst(scope), isNull);
    await expectLater(perfect.saveFirst(a), throwsA(isA<UserScopeException>()));
    expect(await perfect.saveFirst(scope.capture()), isTrue);
    expect((await ListeningOriginalReceipt.loadFirst(scope))!.correct, 40);
    scope.selectForTesting(null);
    expect(await mixed.saveFirst(scope.capture()), isFalse);
    expect(await ListeningOriginalReceipt.loadFirst(scope), isNull);
    scope.selectForTesting('original-A');
    final first = (await ListeningOriginalReceipt.loadFirst(scope))!;
    expect(first.correct, 1);
    expect(first.submittedAt, mixed.submittedAt);
  });

  test('malformed receipt fails closed rather than displaying zero progress', () async {
    final scope = UserScope.forTesting();
    addTearDown(scope.dispose);
    scope.selectForTesting('malformed');
    final storage = UserScopedStorage(scope: scope);
    await storage.run(() async {
      final prefs = await storage.open();
      await prefs.setString('listening:studydeck-listening-original-v1:first:v1',
          '{"source":"studydeck-listening-original-v1","correct":40,"wrong":0,"blank":1,"total":40,"submittedAt":"2026-12-27T00:00:00.000Z"}');
    });
    await expectLater(ListeningOriginalReceipt.loadFirst(scope),
        throwsA(isA<FormatException>()));
  });

  testWidgets('original forty-question practice available directly from Listening',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(home: ListeningHubScreen(archivedFixtureIds: const ['studydeck-listening-original-v1', 'studydeck-listening-original-02-v1'], )));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('listening-studydeck-original')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('listening-studydeck-original')));
    await tester.pumpAndSettle();
    expect(find.text('Đã làm: 0/40'), findsOneWidget);
    expect(find.text('Bản đọc máy có sẵn'), findsOneWidget);
    expect(find.text('Giọng tổng hợp Mỹ (StudyDeck)'), findsOneWidget);
    expect(find.text('Có chấm'), findsOneWidget);
    expect(find.text('Chỉ xem'), findsNothing);
  });

  Future<void> show(WidgetTester tester, Finder target, {bool up = false}) async {
    if (target.evaluate().isEmpty) {
      await tester.scrollUntilVisible(target, up ? -200 : 200,
          scrollable: find.byType(Scrollable).first);
    }
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder target, {bool up = false}) async {
    await show(tester, target, up: up);
    expect(target.hitTestable(), findsOneWidget);
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  for (final width in [320.0,390.0]) {
    for (final dark in [false,true]) {
      testWidgets('mixed real entry, forms, audio and review $width dark=$dark', (tester) async {
        tester.view.devicePixelRatio=1;
        tester.view.physicalSize = Size(width,844);
        addTearDown(tester.view.reset);
        UserScope.instance.selectForTesting('learner-A');
        final speeches = <_SpeechFixture>[];
        final capture = Platform.environment['LISTENING_ORIGINAL_CAPTURE_DIR'];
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
            final image = await boundary.toImage(pixelRatio: 2);
            final png = await image.toByteData(format: ui.ImageByteFormat.png);
            final theme = dark ? 'dark' : 'light';
            File('$capture/${width.toInt()}-$theme-$name.png')
                .writeAsBytesSync(png!.buffer.asUint8List());
            image.dispose();
          });
        }
        await tester.pumpWidget(MaterialApp(
          theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.5)),
            child: RepaintBoundary(key: shot, child: child!),
          ),
          home: ListeningHubScreen(archivedFixtureIds: const ['studydeck-listening-original-v1', 'studydeck-listening-original-02-v1'], 
            originalSpeechFactory: () { final s = _SpeechFixture(); speeches.add(s); return s; },
          ),
        ));
        await tester.pumpAndSettle();
        await frame('hub');
        await tap(tester,find.byKey(const ValueKey('listening-studydeck-original')));
        await frame('entry');
        await tap(tester,find.text('Chọn giọng đọc thiết bị'),up:true);
        final field = find.byKey(const ValueKey('reference-answer-0:0'));
        await show(tester,field);
        expect(tester.widget<TextField>(field).enabled,isFalse);
        await tap(tester,find.byTooltip('Nghe bản đọc máy'),up:true);
        expect(speeches.single.spoken.single, ListeningOriginalPractice.machineTranscripts[1]);
        speeches.single.errors.add(null);
        await tester.pumpAndSettle();
        await tap(tester,find.text('Thử lại'),up:true);
        expect(speeches.length,2);
        // Score must not unlock merely because speak returned a successful start.
        expect(find.text('Đã nghe trọn vẹn 0/4 Part'),findsOneWidget);
        speeches.last.ends.add(null);
        await tester.pumpAndSettle();
        await show(tester,field);
        expect(tester.widget<TextField>(field).enabled,isTrue);
        await tester.enterText(field,'Nora');
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();
        await tap(tester,find.byKey(const ValueKey('reference-part-1')),up:true);
        await tap(tester,find.byTooltip('Nghe bản đọc máy'),up:true);
        speeches.last.ends.add(null);
        await tester.pumpAndSettle();
        await tap(tester,find.byKey(const ValueKey('reference-option-1:0-A')));
        await frame('choice');
        await tap(tester,find.byKey(const ValueKey('reference-part-2')),up:true);
        await tap(tester,find.byTooltip('Nghe bản đọc máy'),up:true);
        speeches.last.ends.add(null);
        await tester.pumpAndSettle();
        final matching = find.byKey(const ValueKey('reference-matching-2:0'));
        await tap(tester,matching);
        await tap(tester,find.text('C. Priya').last);
        await frame('matching');
        await tap(tester,find.byKey(const ValueKey('reference-part-3')),up:true);
        final submit = find.byKey(const ValueKey('original-listening-submit'));
        expect(tester.widget<FilledButton>(submit).onPressed,isNull);
        await tap(tester,find.byTooltip('Nghe bản đọc máy'),up:true);
        // Cancelled speech cannot satisfy Part4's completion requirement.
        await tap(tester,find.byTooltip('Tạm dừng'));
        speeches.last.ends.add(null);
        await tester.pumpAndSettle();
        expect(tester.widget<FilledButton>(submit).onPressed,isNull);
        await tap(tester,find.byTooltip('Nghe bản đọc máy'),up:true);
        speeches.last.ends.add(null);
        await tester.pumpAndSettle();
        await tap(tester,find.byKey(const ValueKey('reference-part-0')),up:true);
        await show(tester,field);
        expect(tester.widget<TextField>(field).controller!.text,'Nora');
        await tap(tester,find.byKey(const ValueKey('reference-part-3')),up:true);
        await tap(tester,submit);
        expect(find.text('Còn 37 câu bỏ trống.'),findsOneWidget);
        await tap(tester,find.text('Làm tiếp'));
        expect(find.byKey(const ValueKey('original-listening-score')),findsNothing);
        await tap(tester,submit);
        await tap(tester,find.widgetWithText(TextButton,'Nộp bài'));
        expect(find.text('2/40'),findsOneWidget);
        expect(find.text('Bản đọc máy · Không phải điểm IELTS'),findsOneWidget);
        await frame('result');
        final receipt = (await ListeningOriginalReceipt.loadFirst(UserScope.instance))!;
        expect([receipt.correct,receipt.wrong,receipt.blank],[2,1,37]);
        final latest = (await ListeningOriginalReceipt.loadLatest(UserScope.instance))!;
        expect(ListeningOriginalReceipt.same(latest, receipt), isTrue);
        await tap(tester,find.text('Ôn câu sai'));
        expect(find.byKey(const ValueKey('original-listening-review-11')),findsOneWidget);
        expect(find.text('Đáp án: B. To store fruit'),findsOneWidget);
        await frame('review');
        await tap(tester,find.text('Bỏ trống'));
        expect(find.byKey(const ValueKey('original-listening-review-2')),findsOneWidget);
        await tap(tester,find.byTooltip('Quay lại'));
        expect(find.text('2/40'),findsOneWidget);
        await tap(tester,find.text('Làm lại'));
        expect(find.text('Đã làm: 0/40'),findsOneWidget);
        expect((await ListeningOriginalReceipt.loadFirst(UserScope.instance))!.correct,2);
        UserScope.instance.selectForTesting('learner-B');
        await tester.pumpAndSettle();
        expect(find.text('Phiên đã đổi. Hãy quay lại danh sách đề.'),findsOneWidget);
        expect(await ListeningOriginalReceipt.loadFirst(UserScope.instance),isNull);
        expect(tester.takeException(),isNull);
      });
    }
  }
  testWidgets('submit all forty original questions through the actual input forms',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390,844);
    addTearDown(tester.view.reset);
    final speeches = <_SpeechFixture>[];
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.lightTheme,
      home: ListeningTestScreen.original(
        speechFactory: () { final s = _SpeechFixture(); speeches.add(s); return s; },
      ),
    ));
    await tester.pumpAndSettle();
    await tap(tester,find.text('Chọn giọng đọc thiết bị'),up:true);
    // Seek the actual lazy question list without depending on fling physics,
    // loaded fonts, or the timing of the rest of the full test suite. Keep all
    // 40 answers going through visible TextField/InkWell/Dropdown controls.
    Future<void> seekQuestion(Finder target) async {
      if (target.evaluate().isEmpty) {
        final list = find.byType(ListView).first;
        final scrollable = find.descendant(
          of: list, matching: find.byType(Scrollable),
        ).first;
        final position = tester.state<ScrollableState>(scrollable).position;
        position.jumpTo(0);
        await tester.pumpAndSettle();
        for (var step=0; step<300 && target.evaluate().isEmpty; step++) {
          final next = (position.pixels + 120).clamp(0,position.maxScrollExtent).toDouble();
          if (next == position.pixels) break;
          position.jumpTo(next);
          await tester.pumpAndSettle();
        }
      }
      expect(target, findsOneWidget, reason: 'Question control not present: $target');
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
    }
    for (var part = 0; part < 4; part++) {
      if (part > 0) {
        await tap(tester,find.byKey(ValueKey('reference-part-$part')),up:true);
      }
      await tap(tester,find.byTooltip('Nghe bản đọc máy'),up:true);
      speeches.last.ends.add(null);
      await tester.pumpAndSettle();
      final section=ListeningOriginalPractice.test.sections[part];
      for (var i=0;i<section.questions.length;i++) {
        final q=section.questions[i];
        if (q.type==QuestionType.gapFill) {
          final field = find.byKey(ValueKey('reference-answer-$part:$i'));
          await seekQuestion(field);
          await tester.enterText(field,q.correctAnswer);
          FocusManager.instance.primaryFocus?.unfocus();
          await tester.pumpAndSettle();
        } else if (q.type==QuestionType.matching) {
          final field = find.byKey(ValueKey('reference-matching-$part:$i'));
          await seekQuestion(field);
          await tap(tester,field);
          await tap(tester,find.text(ListeningOriginalPractice.answerText(q,q.correctAnswer)).last);
        } else {
          final option = find.byKey(ValueKey('reference-option-$part:$i-${q.correctAnswer}'));
          await seekQuestion(option);
          await tap(tester,option);
        }
      }
    }
    await tap(tester,find.byKey(const ValueKey('original-listening-submit')));
    expect(find.text('40/40'),findsOneWidget);
    expect(find.text('Ôn câu sai'),findsNothing);
    final guestText = find.text('Khách: không lưu kết quả sau khi rời bài.');
    await show(tester,guestText);
    expect(guestText,findsOneWidget);
    expect(await ListeningOriginalReceipt.loadFirst(UserScope.instance),isNull);
    expect(await ListeningOriginalReceipt.loadLatestAll(UserScope.instance),isEmpty);
    expect(tester.takeException(),isNull);
  });
  for (final width in [320.0,390.0]) {
    for (final dark in [false,true]) {
      testWidgets('device speech completion must follow actual utterance dispatch $width dark=$dark',
          (tester) async {
        tester.view.devicePixelRatio=1;
        tester.view.physicalSize=Size(width,844);
        addTearDown(tester.view.reset);
        UserScope.instance.selectForTesting('listening-speech-gate-owner');
        final speeches=<_SpeechFixture>[];
        await tester.pumpWidget(MaterialApp(
          theme:dark ? AppTheme.darkTheme : AppTheme.lightTheme,
          builder:(context,child)=>MediaQuery(
            data:MediaQuery.of(context).copyWith(textScaler:const TextScaler.linear(1.5)),
            child:child!,
          ),
          home:ListeningHubScreen(archivedFixtureIds: const ['studydeck-listening-original-v1', 'studydeck-listening-original-02-v1'], 
            originalSpeechFactory:(){
              final speech=_SpeechFixture();
              if (speeches.isEmpty) {
                speech.pendingPrepare=Completer<void>();
              } else if (speeches.length==1 || speeches.length==2) {
                speech.pendingSpeak=Completer<void>();
                speech.completeDuringSpeak=true;
              }
              speeches.add(speech);
              return speech;
            },
            originalAudioFactory:()=>throw StateError('Unexpected bundled playback'),
          ),
        ));
        await tester.pumpAndSettle();
        await tap(tester,find.byKey(ValueKey(dark
            ? 'listening-studydeck-original-02' : 'listening-studydeck-original')));
        await tap(tester,find.text('Chọn giọng đọc thiết bị'),up:true);
        final play=find.byTooltip('Nghe bản đọc máy');
        Future<void> heard(int parts) async {
          await show(tester,find.byKey(const ValueKey('original-listening-heard')),up:true);
          expect(find.text('Đã nghe trọn vẹn $parts/4 Part'),findsOneWidget);
        }

        await tap(tester,play,up:true);
        final first=speeches.single;
        expect(first.spoken,isEmpty);
        first.ends.add(null); // stray completion before the request to speak
        await tester.pumpAndSettle();
        await heard(0);
        first.pendingPrepare!.complete();
        await tester.pumpAndSettle();
        expect(first.spoken,hasLength(1));
        // Accepting dispatch does not turn an earlier, unrelated end into
        // evidence. Real speech is active; completion is still required.
        await heard(0);
        expect(find.byTooltip('Tạm dừng'),findsOneWidget);

        await tap(tester,find.byKey(const ValueKey('reference-part-1')),up:true);
        await tap(tester,play,up:true);
        final second=speeches.last;
        expect(second.spoken,hasLength(1));
        // Synchronous end during an issued speak is buffered until it succeeds.
        await heard(0);
        second.pendingSpeak!.complete();
        await tester.pumpAndSettle();
        await heard(1);

        await tap(tester,find.byKey(const ValueKey('reference-part-2')),up:true);
        await tap(tester,play,up:true);
        final rejected=speeches.last;
        expect(rejected.spoken,hasLength(1));
        rejected.pendingSpeak!.completeError(StateError('fixture dispatch rejected'));
        await tester.pumpAndSettle();
        await heard(1); // even an end during speak cannot rescue a rejected request
        await tap(tester,find.text('Thử lại'),up:true);
        speeches.last.ends.add(null);
        await tester.pumpAndSettle();
        await heard(2);

        await tap(tester,find.byKey(const ValueKey('reference-part-3')),up:true);
        await tap(tester,play,up:true);
        speeches.last.ends.add(null);
        await tester.pumpAndSettle();
        await heard(3);
        final submit=find.byKey(const ValueKey('original-listening-submit'));
        expect(tester.widget<FilledButton>(submit).onPressed,isNull,
            reason:'First Part had no accepted actual end, so no submission');

        await tap(tester,find.byKey(const ValueKey('reference-part-0')),up:true);
        await tap(tester,play,up:true);
        speeches.last.ends.add(null);
        await tester.pumpAndSettle();
        await heard(4);
        await tap(tester,find.byKey(const ValueKey('reference-part-3')),up:true);
        expect(tester.widget<FilledButton>(submit).onPressed,isNotNull);
        expect(await ListeningOriginalReceipt.loadFirst(
          UserScope.instance,sourceId:dark ? ListeningOriginalPractice.secondId : ListeningOriginalPractice.id),
          isNull); // this gate exercise does not submit or write a score
        expect(tester.takeException(),isNull);
      });
    }
  }

}
