import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/app/routes/study_time_tracking.dart';
import 'package:studydeck_ai/features/learning/widgets/learning_overview.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/features/skills/listening/screens/dictation_library_screen.dart';
import 'package:studydeck_ai/features/skills/listening/screens/listening_hub_screen.dart';
import 'package:studydeck_ai/features/skills/listening/screens/listening_test_screen.dart';
import 'package:studydeck_ai/features/skills/listening/screens/cambridge_tests_list_screen.dart';
import 'package:studydeck_ai/features/skills/listening/models/listening_test_model.dart';
import 'package:studydeck_ai/features/skills/listening/screens/listening_ipa_screen.dart';
import 'package:studydeck_ai/services/listening_service.dart';
import 'package:studydeck_ai/services/dictation_score_repository.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';

class _DeferredCatalogParts extends ListeningService {
  final pending = <Completer<Map<String, List<int>>>>[];

  @override
  Future<Map<String, List<int>>> fetchCatalogParts(List<String> ids) {
    final completer = Completer<Map<String, List<int>>>();
    pending.add(completer);
    return completer.future;
  }
}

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
      {bool fail = false, bool twoSentences = false,
      List<Map<String, dynamic>>? catalogRows,
      List<Map<String, dynamic>>? catalogParts,
      void Function()? onCatalogParts,
      void Function(String)? onDetail,
      String? listeningAudioUrl, bool fourParts = false}) {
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
          body = catalogRows ?? [
            {
              'id': 'cam10_test1',
              'title': 'Cambridge 10 Test 1',
              'subtitle': 'Part 1 - 4',
              'book_series': 10,
              'band_target': 'Band 6.0 - 7.5',
              'duration_minutes': 30,
              'total_questions': fourParts ? 40 : 2,
              'is_published': true,
            },
          ];
        } else if (req.url.path.endsWith('/listening_sections') &&
            req.url.queryParameters['select'] == 'test_id,part_number') {
          onCatalogParts?.call();
          body = catalogParts ?? [];
        } else if (req.url.path.endsWith('/listening_sections')) {
          onDetail?.call('listening');
          body = fourParts ? [
            for (var part = 1; part <= 4; part++) {
              'id': 'cam10_test1_part$part',
              'test_id': 'cam10_test1',
              'part_number': part,
              'section_title': 'Fixture Part $part',
              'section_instruction': 'Choose a letter',
            },
          ] : [
            {
              'id': 'cam10_test1_part1',
              'test_id': 'cam10_test1',
              'part_number': 1,
              'section_title': 'Part 1: Booking',
              'section_instruction': 'Write ONE WORD',
              'audio_url': listeningAudioUrl,
              'full_transcript': 'Customer name is Miller.',
            },
          ];
        } else if (req.url.path.endsWith('/listening_questions')) {
          body = fourParts ? [
            for (var part = 1; part <= 4; part++)
              for (var index = 1; index <= 10; index++) {
                'id': 'cam10_test1_part${part}_q$index',
                'section_id': 'cam10_test1_part$part',
                'question_number': (part - 1) * 10 + index,
                'question_type': 'matching',
                'question_text': 'Fixture choice $part/$index',
                'options': ['A. option $part/$index', 'B. option $part/$index'],
              },
          ] : [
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
          onDetail?.call('dictation');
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


  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      for (final dictation in [false, true]) {
        final label = dictation ? 'Dictation' : 'Listening reference';
        testWidgets('$label launch retains owner before mount ($width dark:$dark)',
            (tester) async {
          tester.view.physicalSize = Size(width, 844);
          tester.view.devicePixelRatio = 1;
          tester.platformDispatcher.textScaleFactorTestValue = 1.5;
          addTearDown(tester.view.reset);
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          UserScope.instance.selectForTesting('launch-owner-a');
          addTearDown(() => UserScope.instance.selectForTesting(null));
          final details = <String>[];
          final ttsCalls = <String>[];
          final messenger =
              TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
          messenger.setMockMethodCallHandler(const MethodChannel('flutter_tts'),
              (call) async {
            ttsCalls.add(call.method);
            return 1;
          });
          ListeningService.overrideForTesting =
              buildFixtureService(onDetail: details.add);
          final path = dictation ? '/dictation' : '/listening';
          final router = GoRouter(initialLocation: path, routes: [
            GoRoute(path: '/', builder: (_, __) => const Scaffold()),
            userRoutes.whereType<GoRoute>().singleWhere((r) => r.path == path),
          ]);
          addTearDown(router.dispose);
          await tester.pumpWidget(MaterialApp.router(
            theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
            routerConfig: router,
          ));
          await tester.pumpAndSettle();
          if (!dictation) {
            await tester.tap(find.text('Cambridge IELTS 10'));
            await tester.pumpAndSettle();
          }
          final entry = find.byKey(ValueKey(dictation
              ? 'dictation-start-dict_ielts_01'
              : 'listening-practice-cam10_test1'));
          await tester.ensureVisible(entry);
          await tester.pumpAndSettle();
          await tester.tap(entry);
          UserScope.instance.selectForTesting('launch-owner-b');
          await tester.pumpAndSettle();
          expect(find.text(dictation
              ? 'Phiên luyện đã kết thúc vì tài khoản thay đổi.'
              : 'Phiên đã đổi. Hãy quay lại danh sách đề.'), findsOneWidget);
          expect(details, isEmpty);
          expect(ttsCalls, isEmpty);
          expect(tester.widget<StudyTimeRoutePhase>(
              find.byType(StudyTimeRoutePhase)).active, isFalse);
          expect(find.byType(TextField), findsNothing);
          expect(await tester.runAsync(() =>
              DictationScoreRepository().readHistory()), isEmpty);
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          await tester.ensureVisible(entry);
          await tester.pumpAndSettle();
          await tester.tap(entry);
          await tester.pumpAndSettle();
          expect(details, [dictation ? 'dictation' : 'listening']);
          expect(find.text(dictation
              ? 'Phiên luyện đã kết thúc vì tài khoản thay đổi.'
              : 'Phiên đã đổi. Hãy quay lại danh sách đề.'), findsNothing);
          expect(find.byType(TextField), findsWidgets);
          expect(find.text('Nộp bài & Xem điểm'), findsNothing);
          expect(await tester.runAsync(() =>
              DictationScoreRepository().readHistory()), isEmpty);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pumpAndSettle();
        });
      }
    }
  }

  testWidgets(
      'ListeningHubScreen loads Cambridge volume and test detail from DB',
      (tester) async {
    ListeningService.overrideForTesting = buildFixtureService(catalogRows: [
      for (var n = 2; n <= 9; n++)
        {
          'id': 'cam10_test$n', 'title': 'Cambridge 10 Test $n',
          'book_series': 10, 'total_questions': 40,
        },
      {
        'id': 'cam10_test1', 'title': 'Cambridge 10 Test 1',
        'book_series': 10, 'total_questions': 2,
      },
    ]);
    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.lightTheme, home: const ListeningHubScreen()),
    );
    await tester.pumpAndSettle();

    expect(find.text('Cambridge IELTS 10'), findsOneWidget);
    await tester.tap(find.text('Cambridge IELTS 10'));
    await tester.pumpAndSettle();

    expect(find.text('Test 1'), findsOneWidget);
    final practice = find.byKey(const ValueKey('listening-practice-cam10_test1'));
    await tester.ensureVisible(practice);
    await tester.pumpAndSettle();
    final position = tester.state<ScrollableState>(
        find.byType(Scrollable).first).position.pixels;
    expect(position, greaterThan(0));
    await tester.tap(practice);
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
    await tester.tap(find.byTooltip('Đóng'));
    await tester.pumpAndSettle();
    expect(find.text('Rời bài nghe?'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Rời bài'));
    await tester.pumpAndSettle();
    expect(tester.state<ScrollableState>(find.byType(Scrollable).first)
        .position.pixels, closeTo(position, 1));
    expect(practice.hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      testWidgets('ListeningHubScreen loads Cambridge volume and test detail - Part 3 discard confirmation $width dark=$dark',
          (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 844);
        addTearDown(tester.view.reset);
        UserScope.instance.selectForTesting('reference-owner-a');
        addTearDown(() => UserScope.instance.selectForTesting(null));
        ListeningService.overrideForTesting = buildFixtureService(fourParts: true);
        await tester.pumpWidget(MaterialApp(
          theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.5)),
            child: child!,
          ),
          home: const ListeningHubScreen(),
        ));
        await tester.pumpAndSettle();
        Future<void> tap(Finder target) async {
          await tester.ensureVisible(target);
          await tester.tap(target);
          await tester.pumpAndSettle();
        }
        await tap(find.text('Cambridge IELTS 10'));
        final entry = find.byKey(const ValueKey('listening-practice-cam10_test1'));
        await tap(entry);
        await tap(find.byKey(const ValueKey('reference-part-2')));
        final matching = find.byKey(const ValueKey('reference-matching-2:0'));
        final scrollable = find.byType(Scrollable).first;
        if (matching.evaluate().isEmpty) {
          await tester.scrollUntilVisible(matching, 100, scrollable: scrollable);
        }
        await Scrollable.ensureVisible(tester.element(matching), alignment: .35);
        await tester.pumpAndSettle();
        expect(matching.hitTestable(), findsOneWidget);
        await tester.tap(matching.hitTestable());
        await tester.pumpAndSettle();
        await tester.tap(find.text('B. option 3/1').hitTestable().last);
        await tester.pumpAndSettle();
        // The large-text layout scrolls its entire header, so return to the
        // top before asserting the actual global and Part counters.
        tester.state<ScrollableState>(scrollable).position.jumpTo(0);
        await tester.pumpAndSettle();
        expect(find.text('Đã làm: 1/40'), findsOneWidget);
        expect(find.text('Chỉ xem'), findsOneWidget);
        final close = tester.widget<IconButton>(find.byWidgetPredicate(
            (widget) => widget is IconButton && widget.tooltip == 'Đóng')).onPressed!;
        close();
        close();
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsOneWidget);
        expect(find.text('Rời bài nghe?'), findsOneWidget);
        final keep = tester.widget<TextButton>(
          find.widgetWithText(TextButton, 'Làm tiếp')).onPressed!;
        keep();
        keep();
        await tester.pumpAndSettle();
        expect(find.text('Đã làm: 1/40'), findsOneWidget);
        if (matching.evaluate().isEmpty) {
          await tester.scrollUntilVisible(matching, 100, scrollable: scrollable);
        }
        await Scrollable.ensureVisible(tester.element(matching), alignment: .35);
        await tester.pumpAndSettle();
        expect(find.text('B. option 3/1').hitTestable(), findsOneWidget);
        tester.state<ScrollableState>(scrollable).position.jumpTo(0);
        await tester.pumpAndSettle();
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('Rời bài nghe?'), findsOneWidget);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('Đã làm: 1/40'), findsOneWidget);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        await tap(find.widgetWithText(TextButton, 'Rời bài'));
        expect(find.byType(CambridgeTestsListScreen), findsOneWidget);
        expect(find.byType(ListeningTestScreen), findsNothing);
        await tap(entry);
        await tap(find.byKey(const ValueKey('reference-part-2')));
        expect(find.text('Đã làm: 0/40'), findsOneWidget);
        expect(find.text('Nộp bài'), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('ListeningHubScreen loads Cambridge volume and test detail - owner change during discard',
      (tester) async {
    UserScope.instance.selectForTesting('reference-owner-a');
    addTearDown(() => UserScope.instance.selectForTesting(null));
    ListeningService.overrideForTesting = buildFixtureService();
    await tester.pumpWidget(const MaterialApp(home: ListeningHubScreen()));
    await tester.pumpAndSettle();
    Future<void> tap(Finder target) async {
      await tester.ensureVisible(target);
      await tester.tap(target);
      await tester.pumpAndSettle();
    }
    await tap(find.text('Cambridge IELTS 10'));
    await tap(find.byKey(const ValueKey('listening-practice-cam10_test1')));
    final input = find.byType(TextField).first;
    await tester.ensureVisible(input);
    await tester.enterText(input, 'reference only');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Rời bài nghe?'), findsOneWidget);
    UserScope.instance.selectForTesting('reference-owner-b');
    await tester.pumpAndSettle();
    await tap(find.widgetWithText(TextButton, 'Làm tiếp'));
    expect(find.text('Phiên đã đổi. Hãy quay lại danh sách đề.'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(ListeningTestScreen), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
    final themeName = dark ? 'dark' : 'light';
    testWidgets('Learning to Listening preserves search and never invents metadata at $width $themeName',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 844);
      addTearDown(tester.view.reset);
      final capture = Platform.environment['LISTENING_CATALOG_CAPTURE_DIR'];
      final shot = GlobalKey();
      if (capture != null) {
        await tester.runAsync(() async {
          final font = FontLoader('BeVietnamPro');
          for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
            font.addFont(rootBundle.load('assets/fonts/be_vietnam_pro/BeVietnamPro-$weight.ttf'));
          }
          await font.load();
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
          File('$capture/${width.toInt()}-$themeName-$name.png').writeAsBytesSync(png!.buffer.asUint8List());
          image.dispose();
        });
      }
      SharedPreferences.setMockInitialValues({'studydeck_listening_accent': 'en-US'});
      var partReads = 0;
      ListeningService.overrideForTesting = buildFixtureService(catalogRows: [
        {
          'id': 'cam15_test1', 'title': 'Cambridge 15 Test 1',
          'book_series': 15, 'total_questions': 40,
        },
        {
          'id': 'cam17_test2', 'title': 'Cambridge 17 Test 2',
          'book_series': 17, 'total_questions': 39,
        },
        {
          'id': 'cam17_test4', 'title': 'Cambridge 17 Test 4',
          'book_series': 17,
        },
        {'id': 'general-fixture', 'title': 'Supplemental fixture'},
      ], catalogParts: [
        for (var n = 1; n <= 3; n++)
          {'test_id': 'cam17_test2', 'part_number': n},
        // Duplicate identities cannot become a verified range.
        {'test_id': 'cam17_test4', 'part_number': 1},
        {'test_id': 'cam17_test4', 'part_number': 1},
      ], onCatalogParts: () => partReads++);
      final router = GoRouter(routes: [
        GoRoute(path: '/', builder: (_, __) =>
            const Scaffold(body: LearningOverview())),
        userRoutes.whereType<GoRoute>().singleWhere((r) => r.path == '/listening'),
      ]);
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(
        theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
        routerConfig: router,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.5)),
          child: RepaintBoundary(key: shot, child: child!),
        ),
      ));
      await tester.pumpAndSettle();

      Future<void> tap(Finder finder) async {
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      await tap(find.text('Listening'));
      expect(find.byType(ListeningHubScreen), findsOneWidget);
      expect(find.text('Cambridge IELTS 15'), findsOneWidget);
      expect(find.text('Cambridge IELTS 17'), findsOneWidget);
      expect(find.text('2 đề'), findsOneWidget);
      expect(find.textContaining('Bài Nghe Bổ Trợ'), findsNothing);
      expect(find.text('Supplemental fixture'), findsNothing);
      expect(find.textContaining('UK'), findsNothing);
      expect(find.textContaining('US'), findsNothing);
      expect(partReads, 0);
      await frame('books');
      final search = find.byKey(const ValueKey('listening-book-search'));
      await tester.enterText(search, 'Cam 17');
      await tester.pumpAndSettle();
      tester.testTextInput.hide();
      expect(find.text('Cambridge IELTS 15'), findsNothing);
      await tap(find.text('Cambridge IELTS 17'));
      expect(find.text('Test 2'), findsOneWidget);
      expect(find.text('Test 4'), findsOneWidget);
      expect(find.text('39 câu hỏi'), findsOneWidget);
      expect(find.text('Số câu chưa xác minh'), findsOneWidget);
      expect(find.text('Part 1–3'), findsOneWidget);
      expect(find.text('Số Part chưa xác minh'), findsOneWidget);
      expect(partReads, 1);
      expect(find.text('Luyện nghe'), findsNWidgets(2));
      double contrast(Color first, Color second) {
        final a = first.computeLuminance();
        final b = second.computeLuminance();
        return a > b ? (a + .05) / (b + .05) : (b + .05) / (a + .05);
      }
      final entry = find.byKey(const ValueKey('listening-practice-cam17_test2'));
      final style = FilledButtonTheme.of(tester.element(entry)).style!;
      expect(contrast(style.foregroundColor!.resolve({})!,
          style.backgroundColor!.resolve({})!), greaterThanOrEqualTo(4.5));
      final badgeColor = tester.widget<Text>(find.text('Test 2')).style!.color!;
      expect(contrast(badgeColor, AppColors.sky), greaterThanOrEqualTo(4.5));
      expect(find.text('Làm bài chấm điểm (40 câu)'), findsNothing);
      expect(find.textContaining('40 câu'), findsNothing);
      await frame('tests');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(search).controller!.text, 'Cam 17');
      expect(find.text('Cambridge IELTS 15'), findsNothing);
      await tester.enterText(search, 'not a book');
      await tester.pumpAndSettle();
      expect(find.text('Không tìm thấy bộ đề phù hợp.'), findsOneWidget);
      await tap(find.byTooltip('Xóa từ khóa'));
      expect(find.text('Cambridge IELTS 15'), findsOneWidget);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('studydeck_listening_accent'), 'en-US');
      expect(tester.takeException(), isNull);
    });
    }
  }


  testWidgets('catalog part metadata rejects stale owner and volume completions',
      (tester) async {
    UserScope.instance.selectForTesting('catalog-owner-a');
    addTearDown(() => UserScope.instance.selectForTesting(null));
    final service = _DeferredCatalogParts();
    ListeningService.overrideForTesting = service;
    Future<void> open(int volume) => tester.pumpWidget(MaterialApp(
      theme: AppTheme.lightTheme,
      home: CambridgeTestsListScreen(
        volume: volume,
        loadCatalogParts: true,
        tests: [
          ListeningTest(
            id: 'cam${volume}_test1', title: 'Synthetic test',
            subtitle: '', bookSeries: volume, bandTarget: '',
            durationMinutes: 30, sections: const [],
          ),
        ],
      ),
    ));
    await open(15);
    expect(find.text('Số Part chưa xác minh'), findsOneWidget);
    UserScope.instance.selectForTesting('catalog-owner-b');
    await tester.pump();
    service.pending[0].complete({'cam15_test1': [1, 2, 3, 4]});
    await tester.pumpAndSettle();
    expect(find.text('Part 1–4'), findsNothing);

    await open(16);
    await open(19);
    service.pending[1].complete({'cam16_test1': [1, 2, 3, 4]});
    await tester.pumpAndSettle();
    expect(find.text('Part 1–4'), findsNothing);
    service.pending[2].complete({'cam19_test1': [1, 2]});
    await tester.pumpAndSettle();
    expect(find.text('Part 1–2'), findsOneWidget);
    expect(tester.takeException(), isNull);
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
      expect(find.text('Từ đáp án khớp: 33%'), findsOneWidget);
      expect(find.byWidgetPredicate((widget) =>
          widget is Icon && widget.semanticLabel == 'Câu chưa đúng' &&
              widget.color == AppTheme.lightTheme.colorScheme.error),
          findsOneWidget);
      await tap(find.text('Câu tiếp theo'));
      await tap(find.text('Trước'));
      // Even a low-accuracy checked answer restores its feedback on return.
      expect(find.text('Từ đáp án khớp: 33%'), findsOneWidget);
      await tap(find.text('Đáp án'));
      await tap(find.text('Điền vào ô'));
      expect(find.textContaining('không đổi kết quả lần kiểm tra đầu tiên'),
          findsOneWidget);
      expect(find.text('Từ đáp án khớp: 100%'), findsNothing);
      await tap(find.text('Câu tiếp theo'));
      await type('People build robots.');
      // Correct-looking draft was never checked.
      await tap(find.text('Kết thúc'));
      await tap(find.text('Xem kết quả'));
      expect(find.text('Từ đáp án khớp'), findsOneWidget);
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
      final originalStats = find.text('Từ đáp án khớp');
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
    expect(find.text('Từ đáp án khớp: 100%'), findsOneWidget);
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

  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      for (final repeatLaunch in [false, true]) {
        testWidgets(
            'ListeningHubScreen loads Cambridge volume and test detail - bounded settings callback $width dark=$dark launch=$repeatLaunch',
            (tester) async {
          ListeningService.overrideForTesting = buildFixtureService(
              listeningAudioUrl: 'https://fixture.invalid/reference.mp3');
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = Size(width, 844);
          addTearDown(tester.view.reset);
          await tester.pumpWidget(MaterialApp(
            theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(1.5)),
              child: child!,
            ),
            home: const ListeningHubScreen(),
          ));
          await tester.pumpAndSettle();

          Future<void> tap(Finder target) async {
            await tester.ensureVisible(target);
            await tester.pumpAndSettle();
            await tester.tap(target);
            await tester.pumpAndSettle();
          }

          await tap(find.text('Cambridge IELTS 10'));
          await tap(find.byKey(
              const ValueKey('listening-practice-cam10_test1')));
          expect(find.byType(ListeningTestScreen), findsOneWidget);
          final field = find.byType(TextField).first;
          await tester.ensureVisible(field);
          await tester.enterText(field, 'Reference draft');
          await tester.pumpAndSettle();
          final settings = find.byWidgetPredicate((widget) =>
              widget is IconButton && widget.tooltip == 'Cài đặt âm thanh');
          await tester.ensureVisible(settings);
          await tester.pumpAndSettle();
          if (repeatLaunch) {
            final open = tester.widget<IconButton>(settings).onPressed!;
            open();
            open();
            await tester.pumpAndSettle();
          } else {
            await tap(settings);
          }
          expect(find.text('Cài đặt âm thanh'), findsOneWidget);
          expect(find.text('Giọng đọc máy'), findsNothing,
              reason: 'an original recording does not offer machine accent');
          final speed = find.widgetWithText(ChoiceChip, '1.25x');
          await tap(speed);
          expect(tester.widget<ChoiceChip>(speed).selected, isTrue);
          final close = find.byWidgetPredicate((widget) =>
              widget is IconButton && widget.tooltip == 'Đóng cài đặt');
          if (repeatLaunch) {
            await tap(close);
          } else {
            final dismiss = tester.widget<IconButton>(close).onPressed!;
            dismiss();
            dismiss();
            await tester.pumpAndSettle();
          }
          expect(find.text('Cài đặt âm thanh'), findsNothing);
          expect(find.byType(ListeningTestScreen), findsOneWidget,
              reason: 'closing settings must not pop the reference exercise');
          expect(tester.widget<TextField>(field).controller!.text,
              'Reference draft');
          expect(find.text('Đã làm: 1/2'), findsOneWidget);
          expect(find.text('Chỉ xem'), findsOneWidget);
          expect(find.text('Nộp bài & Xem điểm'), findsNothing);
          await tap(settings);
          expect(tester.widget<ChoiceChip>(speed).selected, isTrue);
          await tap(close);
          expect(find.byType(ListeningTestScreen), findsOneWidget);
          await tap(find.byTooltip('Đóng'));
          expect(find.text('Rời bài nghe?'), findsOneWidget);
          await tap(find.widgetWithText(TextButton, 'Rời bài'));
          expect(find.byType(CambridgeTestsListScreen), findsOneWidget);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pumpAndSettle();
        });
      }
    }
  }
}
