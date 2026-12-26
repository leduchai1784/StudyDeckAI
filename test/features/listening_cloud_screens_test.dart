import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/features/learning/widgets/learning_overview.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/features/skills/listening/screens/dictation_library_screen.dart';
import 'package:studydeck_ai/features/skills/listening/screens/listening_hub_screen.dart';
import 'package:studydeck_ai/features/skills/listening/screens/listening_ipa_screen.dart';
import 'package:studydeck_ai/services/listening_service.dart';
import 'package:studydeck_ai/services/dictation_score_repository.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('flutter_tts'), (_) async => 1);
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel('xyz.luan/audioplayers.global'),
      (_) async => null,
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('xyz.luan/audioplayers.global/events'),
      (_) async => null,
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('xyz.luan/audioplayers'),
      (call) async {
        if (call.method == 'create') {
          final id = (call.arguments as Map)['playerId'];
          messenger.setMockMethodCallHandler(
            MethodChannel('xyz.luan/audioplayers/events/$id'),
            (_) async => null,
          );
        }
        return null;
      },
    );
  });

  tearDown(() {
    ListeningService.overrideForTesting = null;
  });

  ListeningService buildFixtureService(
      {bool fail = false, bool twoSentences = false}) {
    final client = SupabaseClient(
      'https://listening-ui-fixture.invalid',
      'public-fixture-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((req) async {
        if (fail) {
          return http.Response('{"message":"unavailable"}', 503, request: req);
        }
        Object body = const [];
        if (req.url.path.endsWith('/listening_tests')) {
          body = [
            {
              'id': 'cam10_test1',
              'title': 'Cambridge 10 Test 1',
              'subtitle': 'Part 1 - 4',
              'book_series': 10,
              'band_target': 'Band 6.0 - 7.5',
              'duration_minutes': 30,
              'total_questions': 2,
              'is_published': true,
            },
          ];
        } else if (req.url.path.endsWith('/listening_sections')) {
          body = [
            {
              'id': 'cam10_test1_part1',
              'test_id': 'cam10_test1',
              'part_number': 1,
              'section_title': 'Part 1: Booking',
              'section_instruction': 'Write ONE WORD',
              'audio_url': null,
              'full_transcript': 'Customer name is Miller.',
            },
          ];
        } else if (req.url.path.endsWith('/listening_questions')) {
          body = [
            {
              'id': 'cam10_test1_part1_q1',
              'section_id': 'cam10_test1_part1',
              'question_number': 1,
              'question_type': 'gapFill',
              'question_text': 'Customer Name: [1]',
              'options': null,
              'correct_answer': 'Miller',
              'alternative_answers': ['miller'],
              'explanation': 'Evidence in transcript.',
              'audio_timestamp_seconds': 5,
              'transcript_evidence': 'Customer name is Miller.',
            },
            {
              'id': 'cam10_test1_part1_q2',
              'section_id': 'cam10_test1_part1',
              'question_number': 2,
              'question_type': 'matching',
              'question_text': 'Match feature: Asia',
              'options': ['A. ancient forts', 'B. local animals'],
              'correct_answer': 'B',
              'alternative_answers': [],
              'explanation': 'Local animals.',
              'audio_timestamp_seconds': 15,
              'transcript_evidence': 'models of local animals.',
            },
          ];
        } else if (req.url.path.endsWith('/dictation_exercises')) {
          body = [
            {
              'id': 'dict_ielts_01',
              'title': 'IELTS: Robots & AI',
              'band_level': 'Band 6.5 - 7.5',
              'source_topic': 'Technology',
              'category': 'ielts_speaking',
              'description': 'Robots dictation',
              'duration_minutes': 3,
              'total_sentences': twoSentences ? 2 : 1,
              'difficulty_tier': 'Dễ',
            },
            {
              'id': 'dict_fixture_02',
              'title': 'IELTS: Campus tour',
              'band_level': 'Band 5.0 - 6.0',
              'source_topic': 'Campus',
              'category': 'ielts_speaking',
              'description': '',
              'duration_minutes': 5,
              'total_sentences': 1,
              'difficulty_tier': 'Vừa',
            },
          ];
        } else if (req.url.path.endsWith('/dictation_sentences')) {
          body = [
            {
              'id': 1,
              'exercise_id': 'dict_ielts_01',
              'sentence_number': 1,
              'target_text': 'Robots assist humans.',
              'hint': 'R_____ a_____ h_____.',
              'translation_vi': 'Robot hỗ trợ con người.',
              'audio_url': null,
              'time_start': null,
              'time_end': null,
            },
            if (twoSentences)
              {
                'id': 2,
                'exercise_id': 'dict_ielts_01',
                'sentence_number': 2,
                'target_text': 'People build robots.',
                'hint': 'R_____ a_____ h_____.',
                'translation_vi': 'Robot hỗ trợ con người.',
                'audio_url': null,
                'time_start': null,
                'time_end': null,
              },
          ];
        } else if (req.url.path.endsWith('/ipa_categories')) {
          body = [
            {
              'id': 'ipa_01',
              'sound_pair_title': '/iː/ – /ɪ/',
              'word_pair_label': 'sheep / ship',
              'sound_type': 'vowel',
              'description': 'Vowel contrast',
              'total_questions': 1,
            },
          ];
        } else if (req.url.path.endsWith('/ipa_questions')) {
          body = [
            {
              'id': 'ipa_01_q1',
              'category_id': 'ipa_01',
              'word_a': 'sheep',
              'ipa_a': '/ʃiːp/',
              'meaning_a': 'con cừu',
              'word_b': 'ship',
              'ipa_b': '/ʃɪp/',
              'meaning_b': 'con tàu',
              'target_word': 'sheep',
              'example_sentence': 'White sheep.',
            },
          ];
        }
        return http.Response(
          jsonEncode(body),
          200,
          request: req,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );
    return ListeningService(client: client);
  }

  testWidgets(
      'ListeningHubScreen loads Cambridge volume and test detail from DB',
      (tester) async {
    ListeningService.overrideForTesting = buildFixtureService();
    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.lightTheme, home: const ListeningHubScreen()),
    );
    await tester.pumpAndSettle();

    expect(find.text('Cambridge IELTS 10'), findsOneWidget);
    await tester.tap(find.text('Cambridge IELTS 10'));
    await tester.pumpAndSettle();

    expect(find.text('Cambridge 10 Test 1'), findsOneWidget);
    await tester.tap(find.text('Luyện tập'));
    await tester.pumpAndSettle();

    expect(find.text('Part 1: Booking'), findsOneWidget);
    expect(find.text('Customer Name:'), findsOneWidget);
    final matching = find.byKey(const ValueKey('reference-matching-0:1'));
    await tester.ensureVisible(matching);
    await tester.pumpAndSettle();
    await tester.tap(matching);
    await tester.pumpAndSettle();
    expect(find.text('B. local animals'), findsWidgets);
    await tester.tap(find.text('B. local animals').last);
    await tester.pumpAndSettle();
    expect(find.text('Chưa mở chấm bài'), findsNothing);
    final status = find.text('Chỉ xem');
    final progress = find.text('Đã làm: 1/2');
    expect(status, findsOneWidget);
    expect(progress, findsOneWidget);
    expect(find.text('Chưa có âm thanh'), findsOneWidget);
    expect(find.byTooltip('Cài đặt âm thanh'), findsNothing);
    expect(find.text('Nộp bài & Xem điểm'), findsNothing);
  });

  for (final width in [320.0, 390.0]) {
    testWidgets('Dictation rapid navigation at ${width}dp', (tester) async {
      tester.view.physicalSize = Size(width, width == 320 ? 640 : 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final router = GoRouter(routes: [
        GoRoute(
          path: '/',
          builder: (_, __) => const Scaffold(body: LearningOverview()),
        ),
        userRoutes
            .whereType<GoRoute>()
            .singleWhere((r) => r.path == '/dictation'),
      ]);
      addTearDown(router.dispose);
      await tester.pumpWidget(
        MaterialApp.router(
            theme: AppTheme.lightTheme,
            routerConfig: router,
            builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: const TextScaler.linear(1.5)),
                child: child!)),
      );
      await tester.pumpAndSettle();

      Future<void> tap(Finder finder) async {
        await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      ListeningService.overrideForTesting = buildFixtureService(fail: true);
      await tap(find.text('Chép chính tả'));
      ListeningService.overrideForTesting =
          buildFixtureService(twoSentences: true);
      await tap(find.text('Thử lại'));
      await tap(find.text('Robots & AI'));
      final answer = find.byType(TextField).last;
      tester.view.viewInsets = const FakeViewPadding(bottom: 240);
      await tester.enterText(answer, 'Robots');
      await tester.pumpAndSettle();
      Future<void> twice(String label) async {
        final finder = find.text(label);
        await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
        await tester.pumpAndSettle();
        final point = tester.getCenter(finder.hitTestable());
        await tester.tapAt(point);
        await tester.tapAt(point);
        await tester.pumpAndSettle();
      }

      double? checkedProgress() => tester
          .widget<LinearProgressIndicator>(find.byWidgetPredicate(
              (widget) => widget is LinearProgressIndicator &&
                  widget.semanticsLabel == 'Tiến độ kiểm tra câu'))
          .value;

      await twice('Sau');
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.textContaining('Câu 2/2'), findsOneWidget);
      expect(find.text('Đã kiểm tra: 0/2'), findsOneWidget);
      expect(checkedProgress(), 0);
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      await tap(find.text('Trước'));
      expect(tester.widget<TextField>(answer).controller!.text, 'Robots');
      await tester.enterText(answer, 'Robots assist humans.');
      await twice('Kiểm tra câu trả lời');
      expect(find.text('Đã kiểm tra: 1/2'), findsOneWidget);
      expect(checkedProgress(), .5);
      await twice('Câu tiếp theo');
      expect(find.byType(AlertDialog), findsNothing);
      await tester.enterText(answer, 'People build robots.');
      await tap(find.text('Kiểm tra câu trả lời'));
      expect(find.text('Đã kiểm tra: 2/2'), findsOneWidget);
      expect(checkedProgress(), 1);
      await twice('Hoàn thành bài tập');
      await tap(find.text('Xem kết quả'));
      expect(find.textContaining('Không phải điểm đánh giá chính thức'),
          findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tap(find.text('Robots & AI'));
      expect(find.text('Đã kiểm tra: 0/2'), findsOneWidget);
      expect(checkedProgress(), 0);
      expect(tester.takeException(), isNull);
    });
  }
  for (final width in [320.0, 390.0]) {
    testWidgets('Dictation first-check result survives copy and wrong review at $width',
        (tester) async {
      UserScope.instance.selectForTesting('dictation-score');
      addTearDown(() => UserScope.instance.selectForTesting(null));
      tester.view.physicalSize = Size(width, width == 320 ? 720 : 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      ListeningService.overrideForTesting = buildFixtureService(twoSentences: true);
      final router = GoRouter(routes: [
        GoRoute(path: '/', builder: (_, __) => const Scaffold(body: LearningOverview())),
        userRoutes.whereType<GoRoute>().singleWhere((r) => r.path == '/dictation'),
      ]);
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(
          theme: AppTheme.lightTheme, routerConfig: router));
      await tester.pumpAndSettle();

      Future<void> tap(Finder target) async {
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pumpAndSettle();
      }
      Future<void> type(String text) async {
        final field = find.byType(TextField).last;
        await tester.ensureVisible(field);
        await tester.enterText(field, text);
        await tester.pumpAndSettle();
      }
      await tap(find.text('Chép chính tả'));
      await tap(find.text('Robots & AI'));
      await type('Robots');
      await tap(find.text('Kiểm tra câu trả lời'));
      expect(find.text('Đã kiểm tra: 1/2'), findsOneWidget);
      expect(find.text('Độ khớp từ: 33%'), findsOneWidget);
      expect(find.byWidgetPredicate((widget) =>
          widget is Icon && widget.semanticLabel == 'Câu chưa đúng' &&
              widget.color == AppTheme.lightTheme.colorScheme.error),
          findsOneWidget);
      await tap(find.text('Câu tiếp theo'));
      await tap(find.text('Trước'));
      // Even a low-accuracy checked answer restores its feedback on return.
      expect(find.text('Độ khớp từ: 33%'), findsOneWidget);
      await tap(find.text('Đáp án'));
      await tap(find.text('Điền vào ô'));
      expect(find.textContaining('không đổi kết quả lần kiểm tra đầu tiên'),
          findsOneWidget);
      expect(find.text('Độ khớp từ: 100%'), findsNothing);
      await tap(find.text('Câu tiếp theo'));
      await type('People build robots.');
      // Correct-looking draft was never checked.
      await tap(find.text('Kết thúc'));
      await tap(find.text('Xem kết quả'));
      expect(find.text('Độ khớp từ'), findsOneWidget);
      expect(find.text('33%'), findsOneWidget);
      expect(find.text('1/2'), findsOneWidget);
      expect(find.text('0 câu'), findsOneWidget);
      final originalReceipt = await tester.runAsync(() =>
          DictationScoreRepository().readHistory());
      expect(originalReceipt!.single.wordMatchPercent, 33);
      expect(originalReceipt.single.exactCount, 0);
      expect(originalReceipt.single.checkedCount, 1);
      expect(originalReceipt.single.totalCount, 2);
      final review = find.textContaining('Luyện lại 2 câu cần ôn');
      if (review.evaluate().isEmpty) {
        await tester.scrollUntilVisible(review, 160,
            scrollable: find.byType(Scrollable).last);
      }
      final reviewButton = find.ancestor(of: review, matching: find.byType(ElevatedButton));
      await tester.ensureVisible(reviewButton);
      await tester.pumpAndSettle();
      expect(reviewButton.hitTestable(), findsOneWidget);
      await tester.tap(reviewButton);
      // Mock audio teardown may settle on the real event loop before the
      // separate retry route is pushed.
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(() =>
            Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump(const Duration(milliseconds: 100));
        if (find.textContaining('(Luyện câu cần ôn)').evaluate().isNotEmpty) break;
      }
      await tester.pumpAndSettle();
      expect(find.textContaining('(Luyện câu cần ôn)'), findsOneWidget);
      expect(find.text('Đã kiểm tra: 0/2'), findsOneWidget);
      await type('Robots assist humans.');
      await tap(find.text('Kiểm tra câu trả lời'));
      await tap(find.text('Câu tiếp theo'));
      await type('People build robots.');
      await tap(find.text('Kiểm tra câu trả lời'));
      await tap(find.text('Hoàn thành bài tập'));
      await tap(find.text('Xem kết quả'));
      expect(find.text('100%'), findsOneWidget);
      expect(find.text('2/2'), findsOneWidget);
      final afterReview = await tester.runAsync(() =>
          DictationScoreRepository().readHistory());
      expect(afterReview!.single.attemptId, originalReceipt.single.attemptId);
      expect(afterReview.single.wordMatchPercent, 33);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      final originalStats = find.text('Độ khớp từ');
      if (originalStats.evaluate().isEmpty) {
        await tester.scrollUntilVisible(originalStats, -160,
            scrollable: find.byType(Scrollable).last);
      }
      expect(find.text('33%'), findsOneWidget);
      expect(find.text('1/2'), findsOneWidget);
      expect(find.text('0 câu'), findsOneWidget);
      if (review.evaluate().isEmpty) {
        await tester.scrollUntilVisible(review, 160,
            scrollable: find.byType(Scrollable).last);
      }
      expect(review, findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Dictation unchecked text produces no score, not 0%', (tester) async {
    UserScope.instance.selectForTesting('dictation-score');
    addTearDown(() => UserScope.instance.selectForTesting(null));
    ListeningService.overrideForTesting = buildFixtureService(twoSentences: true);
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, __) => const Scaffold(body: LearningOverview())),
      userRoutes.whereType<GoRoute>().singleWhere((r) => r.path == '/dictation'),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(
        theme: AppTheme.lightTheme, routerConfig: router));
    await tester.pumpAndSettle();
    Future<void> tap(Finder target) async {
      await tester.ensureVisible(target);
      await tester.tap(target);
      await tester.pumpAndSettle();
    }
    await tap(find.text('Chép chính tả'));
    await tap(find.text('Robots & AI'));
    final field = find.byType(TextField).last;
    await tester.ensureVisible(field);
    await tester.enterText(field, 'Robots assist humans.');
    await tester.pumpAndSettle();
    await tap(find.text('Kết thúc'));
    await tap(find.text('Xem kết quả'));
    expect(find.text('Chưa kiểm tra câu nào'), findsOneWidget);
    expect(find.text('—'), findsNWidgets(2));
    expect(find.text('0/2'), findsOneWidget);
    expect(find.text('0%'), findsNothing);
    expect(await tester.runAsync(() => DictationScoreRepository().readHistory()), isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      '390dp Dictation: catalog filter, icon hint, local check and result',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    ListeningService.overrideForTesting = buildFixtureService();
    final router = GoRouter(routes: [
      GoRoute(
        path: '/',
        builder: (_, __) => const Scaffold(body: LearningOverview()),
      ),
      userRoutes
          .whereType<GoRoute>()
          .singleWhere((r) => r.path == '/dictation'),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(theme: AppTheme.lightTheme, routerConfig: router),
    );
    await tester.pumpAndSettle();

    Future<void> tap(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    await tap(find.text('Chép chính tả'));
    expect(find.text('Robots & AI'), findsOneWidget);
    expect(find.text('Campus tour'), findsOneWidget);
    await tap(find.byTooltip('Lọc bài chính tả'));
    final dropdowns = find.byType(DropdownButton<String>);
    await tap(dropdowns.first);
    await tap(find.text('Dễ').last);
    await tap(dropdowns.last);
    await tap(find.text('Band 6.5 - 7.5').last);
    expect(find.text('Campus tour'), findsOneWidget); // draft isn't applied yet
    await tap(find.text('Áp dụng'));
    expect(find.text('Robots & AI'), findsOneWidget);
    expect(find.text('Campus tour'), findsNothing);

    await tap(find.text('Robots & AI'));
    expect(find.byTooltip('Gợi ý'), findsOneWidget);
    expect(find.text('Gợi ý'), findsNothing);
    await tap(find.byTooltip('Gợi ý'));
    expect(find.text('R_____ a_____ h_____.'), findsOneWidget);
    await tap(find.byTooltip('Ẩn gợi ý'));
    final answer = find.byType(TextField).last;
    await tester.ensureVisible(answer);
    await tester.enterText(answer, 'Robots assist humans.');
    await tester.pumpAndSettle();
    expect(find.byTooltip('Gợi ý'), findsOneWidget);
    expect(find.text('Gợi ý'), findsNothing);
    await tap(find.text('Kiểm tra câu trả lời'));
    expect(find.text('Đã kiểm tra: 1/1'), findsOneWidget);
    expect(find.text('Độ khớp từ: 100%'), findsOneWidget);
    expect(find.textContaining('Chẩn đoán lỗi nghe'), findsNothing);
    await tap(find.text('Hoàn thành bài tập'));
    await tap(find.text('Xem kết quả'));
    expect(find.textContaining('Không phải điểm đánh giá chính thức'),
        findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ListeningHubScreen surfaces DB error and retries cleanly',
      (tester) async {
    ListeningService.overrideForTesting = buildFixtureService(fail: true);
    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.lightTheme, home: const ListeningHubScreen()),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('Không thể tải danh sách bài nghe từ máy chủ.'),
      findsOneWidget,
    );

    ListeningService.overrideForTesting = buildFixtureService(fail: false);
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();

    expect(find.text('Cambridge IELTS 10'), findsOneWidget);
  });

  testWidgets('DictationLibraryScreen and ListeningIpaScreen load from DB',
      (tester) async {
    ListeningService.overrideForTesting = buildFixtureService();
    await tester.pumpWidget(
      MaterialApp(
          theme: AppTheme.lightTheme, home: const DictationLibraryScreen()),
    );
    await tester.pumpAndSettle();

    expect(find.text('Robots & AI'), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.lightTheme, home: const ListeningIpaScreen()),
    );
    await tester.pumpAndSettle();

    expect(find.text('sheep / ship'), findsOneWidget);
    await tester.tap(find.text('Phụ âm'));
    await tester.pumpAndSettle();
    expect(find.text('0 cặp âm'), findsOneWidget);
    expect(find.text('sheep / ship'), findsNothing);

    await tester.tap(find.text('Nguyên âm'));
    await tester.pumpAndSettle();
    expect(find.text('1 cặp âm'), findsOneWidget);
    expect(find.text('sheep / ship'), findsOneWidget);
  });
}
