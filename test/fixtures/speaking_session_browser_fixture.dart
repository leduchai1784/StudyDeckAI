// Actual UI browser fixture: media channels are mocked, not a real mic test.
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/skills/speaking/models/speaking_model.dart';
import 'package:studydeck_ai/features/skills/speaking/screens/speaking_practice_screen.dart';

const topic = SpeakingTopic(
  id: 'speaking_p23_t1',
  quarter: 'Q3-2026',
  title: 'Describe a person you only met once recently and want to know more about',
  titleVi: 'Mô tả người mới gặp một lần nhưng muốn kết bạn',
  categoryTag: 'daily_life',
  bandTarget: 'Nội dung tham khảo',
  partNumber: 2,
  questions: [
    SpeakingQuestion(
      id: 'speaking_p23_t1_cue',
      part: SpeakingPart.part2,
      questionText: 'Describe a person you only met once recently and want to know more about',
      cueCardPrompts: [
        'Who he/she is',
        'When you met him/her',
        'Why you want to know more about him/her',
        'And explain how you feel about him/her',
      ],
      ideaHints: ['Giới thiệu chủ đề và phát triển các ý trên cue card.'],
      usefulVocab: [
        SpeakingVocabItem(word: 'recently', ipa: '', meaning: '', example: ''),
        SpeakingVocabItem(word: 'city', ipa: '', meaning: '', example: ''),
        SpeakingVocabItem(word: 'good idea', ipa: '', meaning: '', example: ''),
      ],
      sampleAnswerBand8: '',
      audioDurationSeconds: 120,
    ),
    SpeakingQuestion(
      id: 'speaking_p23_t1_p3_q1',
      part: SpeakingPart.part3,
      questionText: 'What can we do to leave a good impression on people we meet for the first time?',
      ideaHints: ['Trả lời trực tiếp, giải thích và nêu ví dụ thực tế.'],
      usefulVocab: [],
      sampleAnswerBand8: '',
      audioDurationSeconds: 45,
    ),
    SpeakingQuestion(
      id: 'speaking_p23_t1_p3_q2',
      part: SpeakingPart.part3,
      questionText: 'What should we not talk about when we meet a person for the first time?',
      ideaHints: ['Trả lời trực tiếp, giải thích và nêu ví dụ thực tế.'],
      usefulVocab: [],
      sampleAnswerBand8: '',
      audioDurationSeconds: 45,
    ),
    SpeakingQuestion(
      id: 'speaking_p23_t1_p3_q3',
      part: SpeakingPart.part3,
      questionText: 'How do people make friends in your country?',
      ideaHints: ['Trả lời trực tiếp, giải thích và nêu ví dụ thực tế.'],
      usefulVocab: [],
      sampleAnswerBand8: '',
      audioDurationSeconds: 45,
    ),
    SpeakingQuestion(
      id: 'speaking_p23_t1_p3_q4',
      part: SpeakingPart.part3,
      questionText: 'On what occasions do people like to make friends?',
      ideaHints: ['Trả lời trực tiếp, giải thích và nêu ví dụ thực tế.'],
      usefulVocab: [],
      sampleAnswerBand8: '',
      audioDurationSeconds: 45,
    ),
    SpeakingQuestion(
      id: 'speaking_p23_t1_p3_q5',
      part: SpeakingPart.part3,
      questionText: 'Is it important to have the same hobbies and interests when making friends?',
      ideaHints: ['Trả lời trực tiếp, giải thích và nêu ví dụ thực tế.'],
      usefulVocab: [],
      sampleAnswerBand8: '',
      audioDurationSeconds: 45,
    ),
    SpeakingQuestion(
      id: 'speaking_p23_t1_p3_q6',
      part: SpeakingPart.part3,
      questionText: 'What qualities make true friends?',
      ideaHints: ['Trả lời trực tiếp, giải thích và nêu ví dụ thực tế.'],
      usefulVocab: [],
      sampleAnswerBand8: '',
      audioDurationSeconds: 45,
    ),
  ],
);

void main() {
  testWidgets('Web Part 2–3 is typed-only, confirms actual prompt flow and owner',
      (tester) async {
    expect(kIsWeb, isTrue, reason: 'This fixture runs in Chrome only.');
    UserScope.instance.selectForTesting('speaking-browser-fixture');
    addTearDown(() => UserScope.instance.selectForTesting(null));
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    final messenger = tester.binding.defaultBinaryMessenger;
    var micStarts = 0;
    var nativePlayers = 0;
    var picked = 0;

    void handle(String channel, Future<dynamic> Function(MethodCall) fn) {
      messenger.setMockMethodCallHandler(MethodChannel(channel), fn);
      addTearDown(() =>
          messenger.setMockMethodCallHandler(MethodChannel(channel), null));
    }

    handle('flutter_tts', (_) async => 1);
    handle('xyz.luan/audioplayers.global', (_) async => null);
    handle('xyz.luan/audioplayers.global/events', (_) async => null);
    handle('xyz.luan/audioplayers', (call) async {
      if (call.method == 'create') {
        nativePlayers++;
        final id = (call.arguments as Map)['playerId'];
        handle('xyz.luan/audioplayers/events/$id', (_) async => null);
      }
      return null;
    });
    handle('com.llfbandit.record/messages', (call) async {
      if (call.method == 'create') {
        micStarts++;
        final id = (call.arguments as Map)['recorderId'];
        handle('com.llfbandit.record/events/$id', (_) async => null);
      } else if (call.method == 'start' || call.method == 'hasPermission') {
        micStarts++;
      }
      return null;
    });
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.darkTheme,
      home: SpeakingPracticeScreen(
        topic: topic,
        audioPicker: () async {
          picked++;
          return null;
        },
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Part 2 · Cue Card'), findsOneWidget);
    expect(find.text('0/7 câu đã xác nhận'), findsOneWidget);
    expect(find.text('You should say:'), findsOneWidget);
    expect(find.text('Ghi âm'), findsNothing);
    expect(find.text('Chọn tệp âm thanh'), findsNothing);
    expect(find.textContaining('Ghi âm và chọn tệp chỉ có trong ứng dụng'),
        findsOneWidget);
    final submit = find.byKey(const ValueKey('speaking-save-answer'));
    expect(tester.widget<FilledButton>(submit).onPressed, isNull);
    await tester.ensureVisible(find.text('Chuẩn bị · 01:00'));
    await tester.tap(find.text('Chuẩn bị · 01:00'));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Chuẩn bị · 00:59'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'A person I met recently. Tôi học city2. Good. idea.');
    tester.testTextInput.hide();
    await tester.pumpAndSettle();
    expect(find.text('Xác nhận & sang Part 3'), findsOneWidget);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.text('Part 3 · Thảo luận'), findsOneWidget);
    expect(find.text('1/7 câu đã xác nhận'), findsOneWidget);
    expect(find.text('Câu 1/6'), findsOneWidget);
    expect(find.text('Thời gian chuẩn bị'), findsNothing);
    expect(find.text('You should say:'), findsNothing);
    for (var i = 1; i < topic.questions.length; i++) {
      expect(tester.widget<FilledButton>(submit).onPressed, isNull);
      await tester.enterText(find.byType(TextField), 'Typed example $i.');
      tester.testTextInput.hide();
      await tester.pumpAndSettle();
      await tester.tap(submit);
      await tester.pumpAndSettle();
    }
    expect(find.text('Đã hoàn thành 7/7 câu'), findsOneWidget);
    expect(find.text('0 câu có âm thanh · 7 câu có văn bản'), findsOneWidget);
    expect(find.text('Part 2 · Cue Card'), findsOneWidget);
    expect(find.text('Part 3 · 6 câu thảo luận'), findsOneWidget);
    expect(find.text('Không chấm điểm IELTS · Không đồng bộ tài khoản'),
        findsOneWidget);
    await tester.ensureVisible(find.text(topic.questions.first.questionText));
    await tester.tap(find.text(topic.questions.first.questionText));
    await tester.pumpAndSettle();
    expect(find.text('A person I met recently. Tôi học city2. Good. idea.'), findsOneWidget);
    final review = find.text('Tự đánh giá nội dung');
    await tester.ensureVisible(review);
    await tester.pumpAndSettle();
    await tester.tap(review);
    await tester.pumpAndSettle();
    expect(find.text('Văn bản đã nhập: 10 từ (ước lượng)'), findsOneWidget);
    expect(
        find.text('Từ gợi ý xuất hiện: recently. '
            'Chỉ ghi nhận từ xuất hiện, không đánh giá cách dùng.'),
        findsOneWidget);
    UserScope.instance.selectForTesting('different-browser-owner');
    await tester.pumpAndSettle();
    expect(find.text('A person I met recently. Tôi học city2. Good. idea.'), findsNothing);
    expect(find.textContaining('Phiên luyện nói đã kết thúc.'), findsOneWidget);
    expect(micStarts, 0);
    expect(nativePlayers, 0);
    expect(picked, 0);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
}
