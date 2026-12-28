import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/shared/widgets/app_back_button.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/ai_tutor/services/ai_gateway.dart';
import 'package:studydeck_ai/features/ai_tutor/services/writing_rubric_adapter.dart';
import 'package:studydeck_ai/features/skills/writing/models/writing_model.dart';
import 'package:studydeck_ai/features/skills/writing/screens/writing_practice_screen.dart';

const prompt = WritingPrompt(
  id: 'task2-fixture', taskType: WritingTaskType.task2,
  category: WritingCategory.opinion, categoryLabel: 'Opinion',
  title: 'Public transport', promptText: 'Should cities invest in public transport?',
  sampleEssayBand8: 'Sample must not be sent.',
);
const imageTask = WritingPrompt(
  id: 'task1-fixture', taskType: WritingTaskType.task1,
  category: WritingCategory.barChart, categoryLabel: 'Chart',
  title: 'Chart', promptText: 'Describe the chart.',
  imageUrl: 'fixture-image', minWords: 150, sampleEssayBand8: '',
);
const excerpt = 'Public transport reduces traffic.';
final essay = List.filled(70, excerpt).join(' ');
Map<String,dynamic> output(Map<String,dynamic> input) => {
  'request_id':input['request_id'],'prompt_id':input['prompt_id'],
  'rubric_version':input['rubric_version'],'task_type':'task2',
  'assessment_kind':'practice_estimate',
  'criteria': [
    for (final id in ['task_response','coherence','lexical','grammar'])
      {'id':id, 'score':6.5,'evidence':excerpt,'feedback':'Nhận xét thử nghiệm.'}
  ],
  'line_corrections': <Map<String,dynamic>>[],
  'general_feedback':'Nhận xét kiểm thử.',
};

void main() {
  final boundary = GlobalKey();
  setUpAll(() async {
    final fonts = FontLoader('BeVietnamPro');
    for (final weight in ['Regular','Medium','SemiBold','Bold']) {
      fonts.addFont(rootBundle.load('assets/fonts/be_vietnam_pro/BeVietnamPro-$weight.ttf'));
    }
    await fonts.load();
    await (FontLoader('MaterialIcons')..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('writer-fixture');
  });
  tearDown(() => UserScope.instance.selectForTesting(null));

  WritingRubricAdapter adapter(AiTransport transport) =>
      WritingRubricAdapter.forTesting(gateway: AiGateway.forTesting(
          transport:transport,userId:()=>UserScope.instance.owner));

  Future<void> mount(WidgetTester t, WritingRubricAdapter a,
      {bool granted=true, WritingPrompt question=prompt,
        String text='', double width=390, bool dark=false, double? scale,
        bool pushEditor=false}) async {
    t.view.devicePixelRatio=1;
    t.view.physicalSize=Size(width, width==320 ? 640 : 844);
    addTearDown(t.view.reset);
    final editor = WritingPracticeScreen(prompt:question, initialDraft:text,
        rubricAdapter:a,rubricAccessCheck:() async=>granted);
    await t.pumpWidget(RepaintBoundary(key:boundary, child:MaterialApp(theme:dark ? AppTheme.darkTheme : AppTheme.lightTheme,
      builder:(context,child)=>MediaQuery(
        data:MediaQuery.of(context).copyWith(
          textScaler:TextScaler.linear(scale ?? (width==320 ? 1.5 : 1))),
        child:child!),
      home:pushEditor ? Builder(builder: (context) => Scaffold(body: Center(
        child: FilledButton(onPressed: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => editor)),
          child: const Text('Mở bài viết fixture')),
      ))) : editor)));
    await t.pumpAndSettle();
    if (pushEditor) {
      await t.tap(find.text('Mở bài viết fixture'));
      await t.pumpAndSettle();
    }
  }
  Future<void> tap(WidgetTester t,String label) async {
    final target=find.text(label);
    await t.ensureVisible(target);
    await t.pumpAndSettle();
    await t.tap(target);
    await t.pump(const Duration(milliseconds:300));
  }

  Future<void> capture(WidgetTester t, double width, String state) async {
    final dir = Platform.environment['WRITING_RUBRIC_CAPTURE_DIR'];
    if (dir == null || dir.isEmpty) return;
    await t.pump();
    await t.runAsync(() async {
      final image = await (boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio:2);
      final bytes = await image.toByteData(format:ui.ImageByteFormat.png);
      await Directory(dir).create(recursive:true);
      await File('$dir/${width.toInt()}-$state.png').writeAsBytes(bytes!.buffer.asUint8List());
      image.dispose();
    });
  }

  for (final width in [320.0,390.0]) {
    testWidgets('Task2 explicit consent, error/retry and evidence at $width',(t) async {
      int calls=0;
      final a=adapter((op,input) async {
        calls++;
        expect(op,WritingRubricAdapter.operation);
        expect(input['essay_text'],essay);
        expect(input['prompt_text'],prompt.promptText);
        return calls==1 ? const AiGatewayReply(429,{})
            : AiGatewayReply(200,{'output':output(input)});
      });
      await mount(t,a,text:essay,width:width);
      await tap(t,'Chấm bài bằng AI');
      await t.pumpAndSettle();
      expect(find.text('Gửi bài viết để AI nhận xét?'),findsOneWidget);
      await capture(t,width,'consent');
      await tap(t,'Hủy');
      await t.pumpAndSettle();
      expect(calls,0);
      await tap(t,'Chấm bài bằng AI');
      await t.pumpAndSettle();
      await tap(t,'Đồng ý và chấm bài');
      await t.pumpAndSettle();
      expect(calls,1);
      expect(find.textContaining('Chưa có điểm AI:'),findsOneWidget);
      await capture(t,width,'retry');
      expect(find.textContaining('Ước tính 6.5/9'),findsNothing);
      expect(t.widget<TextField>(find.byType(TextField)).controller!.text,essay);
      await tap(t,'Thử chấm AI lại');
      await t.pumpAndSettle();
      await tap(t,'Đồng ý và chấm bài');
      await t.pumpAndSettle();
      expect(calls,2);
      expect(find.text('Ước tính 6.5/9'),findsOneWidget);
      expect(find.text(WritingRubricFeedback.notice),findsOneWidget);
      expect(find.text('Trích bài viết: “$excerpt”'),findsNWidgets(4));
      expect(find.text('Grammatical Range & Accuracy · 6.5/9'),findsOneWidget);
      await t.ensureVisible(find.text('Ước tính 6.5/9'));
      await t.pumpAndSettle();
      await capture(t,width,'report');
      expect(t.widget<TextField>(find.byType(TextField)).controller!.text,essay);
      await t.ensureVisible(find.byType(TextField));
      await t.enterText(find.byType(TextField),'New draft');
      await t.pumpAndSettle();
      expect(find.text('Ước tính 6.5/9'),findsNothing);
      expect(calls,2);
      expect(t.takeException(),isNull);
      await t.pumpWidget(const SizedBox());
    });
  }

  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      testWidgets('Local Writing review accurately reports current estimate $width dark=$dark', (t) async {
        var calls = 0;
        final a = adapter((_, input) async {
          calls++;
          return AiGatewayReply(200, {'output': output(input)});
        });
        await mount(t, a, text: essay, width: width, dark: dark, scale: 1.5);
        await tap(t, 'Chấm bài bằng AI');
        await t.pumpAndSettle();
        await tap(t, 'Đồng ý và chấm bài');
        await t.pumpAndSettle();
        expect(find.text('Ước tính 6.5/9'), findsOneWidget);
        expect(calls, 1);

        final dialog = find.byType(AlertDialog);
        Finder within(String label) => find.descendant(of: dialog, matching: find.text(label));
        await tap(t, 'Nộp bài');
        await t.pumpAndSettle();
        expect(within('Xem lại bài viết'), findsOneWidget);
        expect(within('Chưa có chấm điểm hay nhận xét AI.'), findsNothing);
        expect(within('Đã có nhận xét AI cho bản nháp này. Kết quả chỉ để luyện tập, chưa lưu điểm.'), findsOneWidget);
        expect(find.descendant(of: dialog, matching: find.byType(SelectableText)), findsOneWidget);
        expect(calls, 1, reason: 'Local review must not call a model again');
        await capture(t, width, 'review-with-estimate-${dark ? 'dark' : 'light'}');
        await t.ensureVisible(within('Sửa bài'));
        await t.tap(within('Sửa bài'));
        await t.pumpAndSettle();
        expect(find.text('Ước tính 6.5/9'), findsOneWidget);
        expect(t.widget<TextField>(find.byType(TextField)).controller!.text, essay);

        await t.ensureVisible(find.byType(TextField));
        await t.enterText(find.byType(TextField), 'Changed draft.');
        t.testTextInput.hide();
        await t.pumpAndSettle();
        expect(find.text('Ước tính 6.5/9'), findsNothing);
        await tap(t, 'Nộp bài');
        await t.pumpAndSettle();
        expect(within('Chưa có chấm điểm hay nhận xét AI.'), findsOneWidget);
        expect(calls, 1);
        await t.tap(within('Sửa bài'));
        await t.pumpAndSettle();
        expect(t.widget<TextField>(find.byType(TextField)).controller!.text, 'Changed draft.');
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox());
      });
    }
  }

  for (final width in [320.0, 390.0]) {
    testWidgets('Task2 canceled consent ignores queued accept and keeps draft at $width', (t) async {
      var calls = 0;
      final a = adapter((_, input) async {
        calls++;
        return AiGatewayReply(200, {'output': output(input)});
      });
      await mount(t, a, text: essay, width: width, dark: width == 390,
          scale: 1.5, pushEditor: true);
      await tap(t, 'Chấm bài bằng AI');
      await t.pumpAndSettle();
      final cancel = t.widget<TextButton>(
          find.widgetWithText(TextButton, 'Hủy')).onPressed!;
      final accept = t.widget<FilledButton>(
          find.widgetWithText(FilledButton, 'Đồng ý và chấm bài')).onPressed!;
      cancel();
      // A second event tied to the closing dialog must not pop the editor.
      accept();
      await t.pumpAndSettle();
      expect(calls, 0);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('Mở bài viết fixture'), findsNothing);
      expect(t.widget<TextField>(find.byType(TextField)).controller!.text, essay);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    });
    testWidgets('Task2 consent is dispatched once and keeps editor on double confirm at $width', (t) async {
      var calls = 0;
      final a = adapter((_, input) async {
        calls++;
        return AiGatewayReply(200, {'output': output(input)});
      });
      await mount(t, a, text: essay, width: width, dark: width == 390,
          scale: 1.5, pushEditor: true);
      await tap(t, 'Chấm bài bằng AI');
      await t.pumpAndSettle();
      final accept = t.widget<FilledButton>(
          find.widgetWithText(FilledButton, 'Đồng ý và chấm bài')).onPressed!;
      accept();
      accept();
      await t.pumpAndSettle();
      expect(calls, 1);
      expect(find.text('Ước tính 6.5/9'), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('Mở bài viết fixture'), findsNothing);
      expect(t.widget<TextField>(find.byType(TextField)).controller!.text, essay);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    });
  }

  for (final width in [320.0, 390.0]) {
    testWidgets('Punctuation cannot pad rubric target but draft remains usable at $width', (t) async {
      var calls = 0;
      final a = adapter((_, input) async {
        calls++;
        return AiGatewayReply(200, {'output': output(input)});
      });
      final short = '${List.filled(62, excerpt).join(' ')} English';
      final draft = '$short ${List.filled(20, '...').join(' ')}';
      await mount(t, a, text: draft, width: width, pushEditor: true);
      final button = find.ancestor(of:find.text('Chấm bài bằng AI'),
          matching:find.byWidgetPredicate((w)=>w is OutlinedButton));
      expect(t.widget<OutlinedButton>(button).onPressed, isNull);
      expect(find.text('249 / 250 từ'), findsOneWidget);
      final progress = t.widget<LinearProgressIndicator>(
          find.byKey(const ValueKey('writing-word-progress')));
      expect(progress.value, closeTo(249 / 250, 0.0001));
      await tap(t, 'Nộp bài');
      await t.pumpAndSettle();
      expect(find.text('249 từ · Mục tiêu 250 từ'), findsOneWidget);
      await tap(t, 'Sửa bài');
      await t.pumpAndSettle();
      expect(t.widget<TextField>(find.byType(TextField)).controller!.text, draft);
      await t.tap(find.byType(AppBackButton));
      await t.pumpAndSettle();
      expect(find.text('Rời bài viết?'), findsOneWidget);
      await tap(t, 'Viết tiếp');
      await t.pumpAndSettle();
      expect(calls, 0);
      await t.pumpWidget(const SizedBox());
    });
  }

  testWidgets('unavailable or short text never sends AI and local review survives',(t) async {
    var calls=0;
    final a=adapter((_,input) async {
      calls++;return AiGatewayReply(200,{'output':output(input)});
    });
    await mount(t,a,granted:false,text:'My own draft.');
    expect(find.text('Chấm bài bằng AI'),findsNothing);
    await tap(t,'Nộp bài');
    await t.pumpAndSettle();
    expect(find.text('Chưa có chấm điểm hay nhận xét AI.'),findsOneWidget);
    await tap(t,'Sửa bài');
    await t.pumpAndSettle();
    expect(t.widget<TextField>(find.byType(TextField)).controller!.text,'My own draft.');
    expect(calls,0);
    await t.pumpWidget(const SizedBox());
    await mount(t,a,text:'Short draft.');
    final button = find.ancestor(of:find.text('Chấm bài bằng AI'), matching:find.byWidgetPredicate((w)=>w is OutlinedButton));
    expect(t.widget<OutlinedButton>(button).onPressed,isNull);
    expect(calls,0);
    await t.pumpWidget(const SizedBox());
    await mount(t,a,question:imageTask,text:essay);
    expect(find.text('Chấm bài bằng AI'),findsNothing);
    expect(calls,0);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('same owner relogin never renders late old estimate',(t) async {
    final pending=Completer<AiGatewayReply>();
    late Map<String,dynamic> request;
    final a=adapter((_,input) {request=input;return pending.future;});
    await mount(t,a,text:essay);
    await tap(t,'Chấm bài bằng AI');
    await t.pumpAndSettle();
    await tap(t,'Đồng ý và chấm bài');
    UserScope.instance.selectForTesting('B');
    UserScope.instance.selectForTesting('writer-fixture');
    await t.pump();
    pending.complete(AiGatewayReply(200,{'output':output(request)}));
    await t.pumpAndSettle();
    expect(find.text('Phiên viết đã kết thúc vì tài khoản thay đổi.'),findsOneWidget);
    expect(find.text('Ước tính 6.5/9'),findsNothing);
    expect(find.byType(TextField),findsNothing);
    await t.pumpWidget(const SizedBox());
  });
}
