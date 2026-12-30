import 'dart:io';
import 'dart:ui' as ui;
import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/ai_tutor/screens/ai_tutor_chat_screen.dart';
import 'package:studydeck_ai/features/ai_tutor/models/chat_message_model.dart';
import 'package:studydeck_ai/features/ai_tutor/screens/ai_history_screen.dart';
import 'package:studydeck_ai/features/ai_tutor/widgets/tutor_citation_tile.dart';
import 'package:studydeck_ai/features/ai_tutor/services/ai_error.dart';
import 'package:studydeck_ai/features/ai_tutor/services/ai_gateway.dart';
import 'package:studydeck_ai/features/ai_tutor/services/gemini_ai_tutor_service.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('chat-layout-fixture');
  });
  tearDown(() => UserScope.instance.selectForTesting(null));

  Future<void> render(WidgetTester tester,
      {bool dark = false, double scale = 1, double? keyboard,
        Future<bool> Function()? ragAccessCheck,
        AiGateway? testGateway,
        String? initialPrompt}) async {
    final router = GoRouter(routes: [
      GoRoute(
          path: '/',
          builder: (_, __) => AiTutorChatScreen(
              ragAccessCheck: ragAccessCheck,
              testGateway: testGateway,
              initialPrompt: initialPrompt))
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(
      theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
      routerConfig: router,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(scale),
            viewInsets:
                keyboard == null ? null : EdgeInsets.only(bottom: keyboard)),
        child: child!,
      ),
    ));
    await tester.pumpAndSettle();
  }


  // Diagnostic: ordinary pointer events only, through GoRouter and the real
  // suggestion bottom sheet. No retained callback or model calls.
  for (final width in [320.0, 390.0]) {
    testWidgets('Suggestion sheet rapid gestures keep Tutor route at ${width}dp',
        (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      var calls = 0;
      final gateway = AiGateway.forTesting(
        userId: () => UserScope.instance.owner,
        transport: (_, __) async {
          calls++;
          return const AiGatewayReply(200, {
            'output': {'text': 'Unexpected diagnostic transport'}
          });
        },
      );
      final router = GoRouter(routes: [
        GoRoute(
          path: '/',
          builder: (context, _) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => context.push('/tutor'),
                child: const Text('Open Tutor'),
              ),
            ),
          ),
        ),
        GoRoute(
          path: '/tutor',
          builder: (_, __) => AiTutorChatScreen(testGateway: gateway),
        ),
      ]);
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(
        theme: AppTheme.lightTheme,
        routerConfig: router,
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Open Tutor'));
      await tester.pumpAndSettle();

      final sheet = find.byType(FractionallySizedBox);
      final chip = find.descendant(
        of: sheet,
        matching: find.widgetWithText(ActionChip, 'Giải thích ngữ pháp'),
      );
      Future<void> openSheet() async {
        await tester.tap(find.byTooltip('Gợi ý câu hỏi'));
        await tester.pumpAndSettle();
        expect(chip, findsOneWidget);
        await tester.ensureVisible(chip);
      }
      void expectTutor() {
        expect(find.byType(AiTutorChatScreen), findsOneWidget);
        final tutorContext = tester.element(find.byType(AiTutorChatScreen));
        expect(ModalRoute.of(tutorContext)?.isCurrent, isTrue);
        expect(Navigator.of(tutorContext).canPop(), isTrue);
        expect(tester.takeException(), isNull);
        expect(calls, 0);
      }
      for (final gap in [0, 30, 100]) {
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();
        await openSheet();
        final point = tester.getCenter(chip);
        await tester.tapAt(point);
        // Second real pointer tap while the bottom sheet is exiting.
        await tester.pump(Duration(milliseconds: gap));
        await tester.tapAt(point);
        await tester.pumpAndSettle();
        expectTutor();
        expect(chip, findsNothing);
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller!.text,
          'Phân biệt Present Perfect và Past Simple giúp tôi.',
          reason: 'A second tap at ${gap}ms must not replace the sheet choice.',
        );
      }
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await openSheet();
      final point = tester.getCenter(chip);
      // Dismiss by a real barrier tap, then tap the exiting sheet's former
      // location. Do not invoke any retained callback.
      await tester.tapAt(const Offset(10, 10));
      await tester.pump(const Duration(milliseconds: 30));
      await tester.tapAt(point);
      await tester.pumpAndSettle();
      expectTutor();
      expect(chip, findsNothing);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Phân biệt Present Perfect và Past Simple giúp tôi.',
      );

      // Tutor remains usable after the rapid/dismiss sequence.
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await openSheet();
      await tester.tap(chip);
      await tester.pumpAndSettle();
      expectTutor();
      expect(chip, findsNothing);
      // A fresh tap on an inline suggestion after exit is intentional and
      // must work immediately; the dismissal guard is not a time debounce.
      final inline = find.widgetWithText(ActionChip, 'Sửa câu tiếng Anh');
      await tester.ensureVisible(inline);
      await tester.tap(inline);
      await tester.pumpAndSettle();
      expectTutor();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Giúp tôi sửa câu này và giải thích lỗi: ',
      );
      await tester.enterText(find.byType(TextField), 'Edited by learner');
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Edited by learner',
      );
      expectTutor();
    });
  }

  const historyKey = 'studydeck_ai_tutor_chat_history_v1';
  final invalidRows = jsonEncode([
    {
      'id': 'retained',
      'text': 'An earlier valid message.',
      'isUser': true,
      'timestamp': '2026-12-16T01:00:01Z',
    },
    {'id': 'broken', 'isUser': true, 'text': 42},
  ]);

  test('History retains only genuine ISO civil timestamps', () {
    ChatMessageModel from(Object? timestamp) => ChatMessageModel.fromJson({
          'id': 'fixture',
          'text': 'Readable message',
          'isUser': true,
          'timestamp': timestamp,
        });

    expect(from('2024-02-29T12:05:06.123456Z').timestamp,
        DateTime.utc(2024, 2, 29, 12, 5, 6, 123, 456));
    expect(from('2026-12-16T08:00:00+07:00').timestamp,
        DateTime.utc(2026, 12, 16, 1));
    expect(from('2026-12-16T08:00:00-0730').timestamp,
        DateTime.utc(2026, 12, 16, 15, 30));
    expect(from('2026-12-16T08:00:00.000').timestamp,
        DateTime(2026, 12, 16, 8));
    for (final bad in [
      null,
      123,
      false,
      {},
      '',
      'not-a-date',
      '2026-02-29T12:00:00Z',
      '2026-04-31T12:00:00Z',
      '2026-13-01T00:00:00Z',
      '2026-12-00T00:00:00Z',
      '2026-12-16T24:00:00Z',
      '2026-12-16T23:60:00Z',
      '2026-12-16T23:59:60Z',
      '2026-12-16T08:00:00+24:00',
      '2026-12-16T08:00:00+07:60',
      '2026-12-16',
      '2026-12-16T08:00:00Z\n',
    ]) {
      expect(from(bad).timestamp, isNull, reason: '$bad');
    }
  });

  test('Appending chat preserves unknown timestamp fields and stored order',
      () async {
    final rows = [
      {'id': 'missing', 'text': 'First', 'isUser': true},
      {
        'id': 'invalid',
        'text': 'Second',
        'isUser': false,
        'timestamp': '2026-02-30T00:00:00Z',
      },
      {
        'id': 'typed',
        'text': 'Third',
        'isUser': true,
        'timestamp': 123,
      },
      {
        'id': 'known',
        'text': 'Last',
        'isUser': false,
        'timestamp': '2026-12-16T08:00:00+07:00',
      },
    ];
    final storage = UserScopedStorage();
    final raw = jsonEncode(rows);
    await storage.run(
        () async => (await storage.open()).setString(historyKey, raw));
    Future<String?> read() => storage
        .run(() async => (await storage.open()).getString(historyKey));
    var calls = 0;
    final gateway = AiGateway.forTesting(
      userId: () => UserScope.instance.owner,
      transport: (operation, input) async {
        calls++;
        expect(operation, 'chat');
        expect(input['history'], [
          for (final row in rows)
            {
              'role': row['isUser'] == true ? 'user' : 'assistant',
              'text': row['text'],
            },
        ]);
        return const AiGatewayReply(200, {'output': {'text': 'Fixture reply'}});
      },
    );
    final tutor = GeminiAiTutorService.forTesting(gateway);
    await tutor.loadHistory();
    expect(tutor.messages.map((message) => message.id),
        rows.map((row) => row['id']));
    expect(tutor.messages.take(3).every((m) => m.timestamp == null), isTrue);
    expect(calls, 0);
    expect(await read(), raw);
    final before = DateTime.now();
    await tutor.sendMessage(userText: 'Fixture question');
    final after = DateTime.now();
    final appended = jsonDecode((await read())!) as List;
    expect(calls, 1);
    expect(appended.length, rows.length + 2);
    for (var i = 0; i < rows.length; i++) {
      expect(appended[i]['id'], rows[i]['id']);
      expect(appended[i].containsKey('timestamp'),
          rows[i].containsKey('timestamp'));
      expect(appended[i]['timestamp'], rows[i]['timestamp']);
    }
    for (final row in appended.skip(rows.length)) {
      final stamp = DateTime.parse(row['timestamp'] as String);
      expect(stamp.isBefore(before), isFalse);
      expect(stamp.isAfter(after), isFalse);
    }
    final reopened = GeminiAiTutorService.forTesting(gateway);
    await reopened.loadHistory();
    expect(reopened.messages.take(3).every((m) => m.timestamp == null), isTrue);
    expect(reopened.messages.skip(3).every((m) => m.timestamp != null), isTrue);
    expect(calls, 1);
  });

  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      testWidgets('History unknown time stays honest at $width dark=$dark',
          (tester) async {
        await tester.binding.setSurfaceSize(Size(width, 800));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final storage = UserScopedStorage();
        final raw = jsonEncode([
          {
            'id': 'valid',
            'text': 'Earlier message',
            'isUser': true,
            'timestamp': '2024-02-29T12:00:00',
          },
          {
            'id': 'invalid',
            'text': 'Newer readable message',
            'isUser': false,
            'timestamp': '2026-12-32T00:00:00Z',
          },
        ]);
        await storage.run(
            () async => (await storage.open()).setString(historyKey, raw));
        final router = GoRouter(initialLocation: '/ai/history', routes: [
          GoRoute(
              path: '/ai/history', builder: (_, __) => const AiHistoryScreen()),
        ]);
        addTearDown(router.dispose);
        final shotKey = GlobalKey();
        await tester.pumpWidget(MaterialApp.router(
          theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
          routerConfig: router,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
                textScaler: const TextScaler.linear(1.5)),
            child: RepaintBoundary(key: shotKey, child: child!),
          ),
        ));
        await tester.pumpAndSettle();
        expect(find.text('Chưa rõ thời gian'), findsOneWidget);
        expect(find.text('29/02/2024 · 12:00'), findsOneWidget);
        expect(tester.getTopLeft(find.text('Newer readable message')).dy,
            lessThan(tester.getTopLeft(find.text('Earlier message')).dy));
        expect(
            await storage.run(
                () async => (await storage.open()).getString(historyKey)),
            raw);
        final captureDir = Platform.environment['AI_HISTORY_CAPTURE_DIR'];
        if (captureDir != null) {
          final layer =
              shotKey.currentContext!.findRenderObject() as RenderRepaintBoundary;
          await tester.runAsync(() async {
            final img = await layer.toImage(pixelRatio: 2);
            final png = await img.toByteData(format: ui.ImageByteFormat.png);
            final theme = dark ? 'dark' : 'light';
            File('$captureDir/${width.toInt()}-$theme.png')
                .writeAsBytesSync(png!.buffer.asUint8List());
            img.dispose();
          });
        }
        UserScope.instance.selectForTesting('unknown-time-other-account');
        await tester.pumpAndSettle();
        expect(find.text('Newer readable message'), findsNothing);
        expect(find.text('Chưa rõ thời gian'), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }
  }


  // Ordinary Tutor history should use the same inert formatting and selectable
  // body as chat; never rewrite a stored response or interpret learner input.
  const historyMarkdown = '## Mạo từ a/an\n'
      'Dùng **a** trước âm phụ âm và *an* trước âm nguyên âm.\n'
      '* *Ví dụ:* `an egg`\n'
      '[Nguồn thử](https://example.invalid/test)\n'
      'Đoạn cuối để kiểm tra cuộn.';
  const historyUserLiteral = 'Em hỏi **a** và *an*.';
  final historyMarkupFixture = jsonEncode([
    {
      'id': 'history-user-markup',
      'text': historyUserLiteral,
      'isUser': true,
      'timestamp': '2026-12-16T01:00:00Z',
    },
    {
      'id': 'history-ai-markup',
      'text': historyMarkdown,
      'isUser': false,
      'timestamp': '2026-12-16T01:00:01Z',
      'modeTag': 'general',
    },
  ]);

  Future<void> seedHistoryMarkup(UserScopedStorage storage) async {
    await storage.run(() async =>
        (await storage.open()).setString(historyKey, historyMarkupFixture));
  }

  Future<void> verifyHistoryMarkup(WidgetTester tester, Finder root) async {
    Finder within(Finder child) =>
        find.descendant(of: root, matching: child);
    final heading = within(find.text('Mạo từ a/an'));
    final paragraph = within(find.byWidgetPredicate((widget) =>
        widget is Text &&
        widget.textSpan?.toPlainText() ==
            'Dùng a trước âm phụ âm và an trước âm nguyên âm.'));
    expect(within(find.text(historyMarkdown)), findsNothing,
        reason: 'Do not expose raw Markdown as a single history text block.');
    expect(heading, findsOneWidget);
    expect(paragraph, findsOneWidget);
    final spans = (tester.widget<Text>(paragraph).textSpan! as TextSpan)
        .children!
        .cast<TextSpan>();
    expect(spans.singleWhere((span) => span.text == 'a').style!.fontWeight,
        FontWeight.w600);
    expect(spans.singleWhere((span) => span.text == 'an').style!.fontStyle,
        FontStyle.italic);
    expect(find.ancestor(of: paragraph, matching: find.byType(SelectionArea)),
        findsOneWidget);
    final bullet = within(find.byWidgetPredicate((widget) =>
        widget is Text && widget.textSpan?.toPlainText() == 'Ví dụ: an egg'));
    expect(bullet, findsOneWidget);
    final bulletSpans = (tester.widget<Text>(bullet).textSpan! as TextSpan)
        .children!
        .cast<TextSpan>();
    expect(bulletSpans.singleWhere((span) => span.text == 'an egg')
        .style!.backgroundColor, isNotNull);
    final link = within(find.byWidgetPredicate((widget) =>
        widget is Text &&
        widget.textSpan?.toPlainText() ==
            '[Nguồn thử](https://example.invalid/test)'));
    expect(link, findsOneWidget);
    final linkSpan = tester.widget<Text>(link).textSpan! as TextSpan;
    expect(linkSpan.children!.cast<TextSpan>().every(
        (span) => span.recognizer == null), isTrue);
    final user = within(find.byWidgetPredicate(
        (widget) => widget is SelectableText &&
            widget.data == historyUserLiteral));
    expect(user, findsOneWidget);
    final end = within(find.text('Đoạn cuối để kiểm tra cuộn.'));
    expect(end, findsOneWidget);
    await tester.ensureVisible(end);
    await tester.pumpAndSettle();
    expect(tester.getRect(root).overlaps(tester.getRect(end)), isTrue);
    expect(tester.takeException(), isNull);
  }

  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      testWidgets('Quick history formats AI markup at $width dark=$dark',
          (tester) async {
        await tester.binding.setSurfaceSize(Size(width, 800));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final storage = UserScopedStorage();
        await seedHistoryMarkup(storage);
        await render(tester, dark: dark, scale: 1.5,
            testGateway: const AiGateway.disabled());
        await tester.tap(find.byTooltip('Lịch sử hội thoại'));
        await tester.pumpAndSettle();
        final root = find.byType(DraggableScrollableSheet);
        expect(root, findsOneWidget);
        await verifyHistoryMarkup(tester, root);
        // Dismiss the real sheet, not a callback or synthetic route.
        await tester.tapAt(const Offset(8, 8));
        await tester.pumpAndSettle();
        expect(root, findsNothing);
        expect(find.byType(AiTutorChatScreen), findsOneWidget);
        expect(await storage.run(
            () async => (await storage.open()).getString(historyKey)),
            historyMarkupFixture);
      });

      testWidgets('Standalone history formats AI markup at $width dark=$dark',
          (tester) async {
        await tester.binding.setSurfaceSize(Size(width, 800));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final storage = UserScopedStorage();
        await seedHistoryMarkup(storage);
        final router = GoRouter(initialLocation: '/ai/history', routes: [
          GoRoute(path: '/ai/history',
              builder: (_, __) => const AiHistoryScreen()),
        ]);
        addTearDown(router.dispose);
        await tester.pumpWidget(MaterialApp.router(
          theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
          routerConfig: router,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
                textScaler: const TextScaler.linear(1.5)),
            child: child!,
          ),
        ));
        await tester.pumpAndSettle();
        await verifyHistoryMarkup(tester, find.byType(AiHistoryScreen));
        expect(await storage.run(
            () async => (await storage.open()).getString(historyKey)),
            historyMarkupFixture);
      });
    }
  }

  test('Malformed history blocks both providers and preserves original rows',
      () async {
    final storage = UserScopedStorage();
    var calls = 0;
    final gateway = AiGateway.forTesting(
      userId: () => UserScope.instance.owner,
      transport: (_, __) async {
        calls++;
        return const AiGatewayReply(200, {'output': {'text': 'Not expected'}});
      },
    );
    for (final raw in ['{invalid', invalidRows]) {
      await storage.run(
          () async => (await storage.open()).setString(historyKey, raw));
      final tutor = GeminiAiTutorService.forTesting(gateway);
      await expectLater(
          tutor.loadHistory(), throwsA(isA<AiHistoryReadException>()));
      for (final mode in ['general', 'studydeck_materials']) {
        await expectLater(
          tutor.sendMessage(userText: 'Do not replace', modeTag: mode),
          throwsA(isA<AiHistoryReadException>()),
        );
        expect(
          await storage
              .run(() async => (await storage.open()).getString(historyKey)),
          raw,
        );
      }
      expect(calls, 0);
    }
  });

  for (final width in [320.0, 390.0]) {
    testWidgets(
      'Corrupt chat can only recover by an explicit clear at $width dp',
      (tester) async {
        await tester.binding.setSurfaceSize(Size(width, 800));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final storage = UserScopedStorage();
        await storage.run(() async =>
            (await storage.open()).setString(historyKey, invalidRows));
        Future<String?> read() => storage
            .run(() async => (await storage.open()).getString(historyKey));
        var calls = 0;
        final gateway = AiGateway.forTesting(
          userId: () => UserScope.instance.owner,
          transport: (operation, input) async {
            calls++;
            expect(operation, 'chat');
            expect(input['history'], isEmpty);
            return const AiGatewayReply(200, {'output': {'text': 'New reply'}});
          },
        );
        await render(tester,
            scale: width == 320 ? 1.5 : 1,
            ragAccessCheck: () async => false, testGateway: gateway);
        final error = find.text(const AiHistoryReadException().message);
        expect(error, findsOneWidget);
        await tester.enterText(find.byType(TextField), 'A new question');
        await tester.pump();
        final send = find.byKey(const ValueKey('ai-chat-submit'));
        expect(tester.widget<IconButton>(send).onPressed, isNull);
        final retry = find.text('Thử lại');
        await tester.ensureVisible(retry);
        await tester.tap(retry);
        await tester.pumpAndSettle();
        expect(error, findsOneWidget);
        expect(await read(), invalidRows);
        expect(calls, 0);

        await tester.tap(find.byTooltip('Xóa lịch sử hội thoại'));
        await tester.pumpAndSettle();
        expect(find.text('Xóa toàn bộ lịch sử hội thoại?'), findsOneWidget);
        await tester.tap(find.text('Huỷ'));
        await tester.pumpAndSettle();
        expect(await read(), invalidRows);
        expect(error, findsOneWidget);

        await tester.tap(find.byTooltip('Xóa lịch sử hội thoại'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Xóa lịch sử'));
        await tester.pumpAndSettle();
        expect(await read(), isNull);
        expect(error, findsNothing);
        expect(find.text('Bạn muốn hỏi gì?'), findsOneWidget);
        // The learner's unsent draft is not silently deleted by the clear.
        expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
            'A new question');
        await tester.tap(send);
        await tester.pumpAndSettle();
        expect(calls, 1);
        expect(jsonDecode((await read())!) as List, hasLength(2));
        expect(tester.takeException(), isNull);
      },
    );
  }


  for (final dark in [false, true]) {
    for (final width in [320.0, 390.0]) {
      testWidgets('Clear history dialog has readable action dark=$dark width=$width',
          (tester) async {
        await tester.binding.setSurfaceSize(Size(width, 800));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final storage = UserScopedStorage();
        await storage.run(() async =>
            (await storage.open()).setString(historyKey, invalidRows));
        var calls = 0;
        final gateway = AiGateway.forTesting(
          userId: () => UserScope.instance.owner,
          transport: (_, __) async {
            calls++;
            return const AiGatewayReply(500, {});
          },
        );
        await render(tester,
            dark: dark, scale: width == 320 ? 1.5 : 1,
            ragAccessCheck: () async => false, testGateway: gateway);
        await tester.tap(find.byTooltip('Xóa lịch sử hội thoại'));
        await tester.pumpAndSettle();
        final label = find.text('Xóa lịch sử');
        final button = find.ancestor(
            of: label, matching: find.byType(ElevatedButton));
        final material = tester.widget<Material>(
            find.descendant(of: button, matching: find.byType(Material)));
        final rich = tester.widget<RichText>(
            find.descendant(of: label, matching: find.byType(RichText)));
        final colors = dark
            ? AppTheme.darkTheme.colorScheme
            : AppTheme.lightTheme.colorScheme;
        final foreground = rich.text.style!.color!;
        final background = material.color!;
        expect(foreground, colors.onPrimary);
        expect(background, colors.primary);
        final a = foreground.computeLuminance();
        final b = background.computeLuminance();
        final contrast = a > b ? (a + .05) / (b + .05) : (b + .05) / (a + .05);
        expect(contrast, greaterThanOrEqualTo(4.5));
        await tester.tap(find.text('Huỷ'));
        await tester.pumpAndSettle();
        expect(await storage.run(() async =>
            (await storage.open()).getString(historyKey)), invalidRows);
        expect(calls, 0);
        expect(tester.takeException(), isNull);
      });
    }
  }

  test('Both Tutor modes reject oversized prompts before storage or transport',
      () async {
    final calls = <(String, String)>[];
    final gateway = AiGateway.forTesting(
      userId: () => UserScope.instance.owner,
      transport: (operation, input) async {
        calls.add((operation, input['text'] as String));
        return const AiGatewayReply(200, {'output': {'text': 'Reply'}});
      },
    );
    final tutor = GeminiAiTutorService.forTesting(gateway);
    // Emoji occupy two UTF-16 code units; the exact boundary is the gateway
    // limit, not the number of displayed graphemes.
    final exact = List.filled(1000, '🙂').join();
    final tooLong = '${exact}x';
    final preferences = await SharedPreferences.getInstance();
    final keys = preferences.getKeys().toSet();
    for (final mode in ['general', 'studydeck_materials']) {
      await expectLater(
          tutor.sendMessage(userText: tooLong, modeTag: mode),
          throwsA(isA<AiChatPromptTooLongException>()));
      expect(calls, isEmpty);
      expect(tutor.messages, isEmpty);
      expect(preferences.getKeys(), unorderedEquals(keys));
    }
    await tutor.sendMessage(userText: '  $exact\n');
    await tutor.sendMessage(
        userText: exact, modeTag: 'studydeck_materials');
    expect(calls, [('chat', exact), ('rag_chat', exact)]);
    expect(tutor.messages, hasLength(4));
  });

  for (final width in [320.0, 390.0]) {
    testWidgets('Long Tutor draft is preserved and can be shortened at $width dp',
        (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final exact = List.filled(2000, 'x').join();
      final tooLong = '${exact}x';
      var calls = 0;
      final gateway = AiGateway.forTesting(
        userId: () => UserScope.instance.owner,
        transport: (operation, input) async {
          calls++;
          expect(operation, 'chat');
          expect(input['text'], exact);
          return const AiGatewayReply(200, {'output': {'text': 'Reply'}});
        },
      );
      await render(tester,
          scale: width == 320 ? 1.5 : 1,
          ragAccessCheck: () async => false,
          testGateway: gateway,
          initialPrompt: tooLong);
      final field = find.byType(TextField);
      final submit = find.byKey(const ValueKey('ai-chat-submit'));
      final warning = find.text(AiChatPromptTooLongException.limitMessage);
      expect(warning, findsOneWidget);
      expect(calls, 0);
      expect(tester.widget<TextField>(field).controller!.text, tooLong);
      expect(tester.widget<IconButton>(submit).onPressed, isNull);
      await tester.enterText(field, '  $exact\n');
      await tester.pumpAndSettle();
      expect(warning, findsNothing);
      expect(tester.widget<IconButton>(submit).onPressed, isNotNull);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(calls, 1);
      expect(find.text('Reply'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Three prompt chips prefill editable text without sending',
      (tester) async {
    var calls = 0;
    final gateway = AiGateway.forTesting(
      userId: () => UserScope.instance.owner,
      transport: (_, __) async {
        calls++;
        return const AiGatewayReply(200, {'output': {'text': 'Wrong'}});
      },
    );
    await render(tester, ragAccessCheck: () async => false, testGateway: gateway);
    expect(find.text('Bạn muốn hỏi gì?'), findsOneWidget);
    expect(find.byType(ActionChip), findsNWidgets(3));
    expect(find.byKey(const ValueKey('ai-tutor-mode-chat')), findsOneWidget);
    expect(find.byKey(const ValueKey('ai-tutor-mode-materials')), findsOneWidget);
    expect(find.text('Từ vựng theo chủ đề'), findsOneWidget);
    await tester.ensureVisible(find.text('Giải thích ngữ pháp'));
    await tester.tap(find.text('Giải thích ngữ pháp'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Phân biệt Present Perfect và Past Simple giúp tôi.');
    expect(calls, 0);
    expect(find.text('StudyDeck AI'), findsNothing);
  });

  for (final dark in [false, true]) {
    for (final keyboard in [0.0, 260.0]) {
      testWidgets('Chat empty 320dp 2x dark=$dark keyboard=$keyboard',
          (tester) async {
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await render(tester, dark: dark, scale: 2, keyboard: keyboard);
        await tester.enterText(
            find.byType(TextField), 'A long question\nSecond line\nThird line');
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byKey(const ValueKey('ai-chat-submit')).hitTestable(),
            findsOneWidget);
      });
    }
  }


  testWidgets('Materials composer fits 320dp 2x with keyboard open',
      (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await render(tester, scale: 2, ragAccessCheck: () async => true);
    final mode = find.byKey(const ValueKey('ai-tutor-mode-materials'));
    await tester.tap(mode);
    await tester.pumpAndSettle();
    final input = find.byType(TextField);
    tester.view.viewInsets = const FakeViewPadding(bottom: 260);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    expect(mode, findsNothing);
    expect(tester.widget<TextField>(input).decoration!.hintText,
        'Viết câu hỏi theo học liệu…');
    await tester.enterText(input, 'Một câu hỏi về học liệu');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('ai-chat-submit')).hitTestable(),
        findsOneWidget);
    expect(tester.takeException(), isNull);
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    expect(mode, findsOneWidget);
    expect(tester.widget<TextField>(input).controller!.text,
        'Một câu hỏi về học liệu');
    expect(tester.widget<TextField>(input).decoration!.hintText,
        'Viết câu hỏi theo học liệu…');
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Stored chat renders themed answer without copy or pronunciation actions',
      (tester) async {
    final storage = UserScopedStorage();
    await storage.run(() async => (await storage.open()).setString(
        'studydeck_ai_tutor_chat_history_v1',
        jsonEncode([
          {
            'id': 'user-fixture',
            'text': 'Explain this tense.',
            'isUser': true,
            'timestamp': '2026-12-16T01:00:00Z'
          },
          {
            'id': 'ai-fixture',
            'text':
                '## Present simple\nUse it for **habits**, *routines* and `facts`.\n- I study every day.',
            'isUser': false,
            'timestamp': '2026-12-16T01:00:01Z'
          },
        ])));
    await render(tester, dark: true);
    expect(find.text('Bạn'), findsOneWidget);
    expect(find.text('Present simple'), findsOneWidget);
    expect(find.text('Sao chép'), findsNothing);
    expect(find.text('Phát âm'), findsNothing);
    expect(find.byIcon(Icons.copy_outlined), findsNothing);
    expect(find.byIcon(Icons.volume_up_outlined), findsNothing);
    final answer = tester.widget<Text>(find.byWidgetPredicate((widget) =>
        widget is Text &&
        widget.textSpan?.toPlainText() ==
            'Use it for habits, routines and facts.'));
    final paragraph = answer.textSpan! as TextSpan;
    expect(paragraph.style!.fontFamily, 'BeVietnamPro');
    expect(paragraph.style!.fontSize,
        AppTheme.darkTheme.textTheme.bodyLarge!.fontSize);
    expect(paragraph.style!.color, AppTheme.darkTheme.colorScheme.onSurface);
    final spans = paragraph.children!.cast<TextSpan>();
    for (final span in spans.where((span) => span.style != null)) {
      expect(span.style!.fontSize, isNull,
          reason: 'Emphasis must inherit body size rather than shrink text.');
      expect(span.style!.fontFamily, isNull,
          reason: 'Vietnamese examples must retain the shared app font.');
    }
    final code = spans.singleWhere((span) => span.text == 'facts');
    expect(code.style!.backgroundColor,
        AppTheme.darkTheme.colorScheme.primaryContainer);
    expect(
        code.style!.color, AppTheme.darkTheme.colorScheme.onPrimaryContainer);
    await tester.tap(find.byTooltip('Gợi ý câu hỏi'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Từ vựng theo chủ đề'));
    await tester.tap(find.text('Từ vựng theo chủ đề'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Hướng dẫn tôi học từ vựng IELTS theo chủ đề.');
    expect(find.text('Present simple'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('RAG history stays local when ordinary chat is reopened', () async {
    final calls = <(String, Map<String, dynamic>)>[];
    final gateway = AiGateway.forTesting(
      userId: () => UserScope.instance.owner,
      transport: (operation, input) async {
        calls.add((operation, input));
        return const AiGatewayReply(200, {'output': {'text': 'Reply'}});
      },
    );
    final tutor = GeminiAiTutorService.forTesting(gateway);
    await tutor.sendMessage(userText: 'Ordinary first');
    await tutor.sendMessage(
      userText: 'Materials question',
      modeTag: 'studydeck_materials',
    );
    expect(calls[1].$1, 'rag_chat');
    expect(calls[1].$2['history'], isEmpty);

    final reopened = GeminiAiTutorService.forTesting(gateway);
    await reopened.sendMessage(userText: 'Ordinary next');
    expect(calls[2].$1, 'chat');
    expect(calls[2].$2['history'], [
      {'role': 'user', 'text': 'Ordinary first'},
      {'role': 'assistant', 'text': 'Reply'},
    ]);
    expect(reopened.messages.map((m) => m.text), contains('Materials question'));
  });


  test('Materials accepts only verifiable extract or related-source notice',
      () async {
    var output = <String, dynamic>{};
    final gateway = AiGateway.forTesting(
      userId: () => UserScope.instance.owner,
      transport: (_, __) async => AiGatewayReply(200, {'output': output}),
    );
    final tutor = GeminiAiTutorService.forTesting(gateway);
    const excerpt = 'I visited my aunt yesterday.';
    const other = 'Do not use Present Perfect with yesterday.';
    const prefix = 'Trích nguyên văn từ học liệu StudyDeck:\n\n';
    const notice =
        'Đây là đoạn học liệu liên quan. Đoạn này không xác nhận toàn bộ câu hỏi; bấm nguồn bên dưới để đọc nguyên văn.';
    const source = {
      'id': 'sd-grammar-tense-01',
      'title': 'Present Perfect và Past Simple',
      'revision': 1,
      'excerpt': excerpt,
    };
    Future<String> send() => tutor.sendMessage(
        userText: 'Past Simple?', modeTag: 'studydeck_materials');
    for (final fields in <Map<String, dynamic>>[
      {},
      {'grounding': 'unsupported', 'citations': [source]},
      {'grounding': 'insufficient_evidence', 'citations': [source]},
      {'grounding': 'reference_used'},
      {'grounding': 'reference_used', 'citations': [source]},
      {'grounding': 'reference_used', 'citations': [source, source]},
      {'grounding': 'reference_used', 'citations': [{...source, 'excerpt': ''}]},
      {
        'grounding': 'reference_used',
        'citations': [source],
        'text': '${prefix}Invented quote.',
      },
    ]) {
      output = {'text': 'Invented answer', ...fields};
      expect(await send(), startsWith('Mình chưa tìm thấy'));
      expect(tutor.messages.last.citations, isEmpty);
    }

    // New server returns the exact citation; older pilot returns a whole note.
    for (final citation in [
      source,
      {...source, 'excerpt': '$excerpt $other'},
    ]) {
      output = {
        'text': '$prefix$excerpt',
        'grounding': 'reference_used',
        'citations': [citation],
      };
      expect(await send(), '$prefix$excerpt');
      expect(tutor.messages.last.citations.single.excerpt, excerpt);
    }
    output = {
      'text': '$prefix$excerpt\n\n$other',
      'grounding': 'reference_used',
      'citations': [{...source, 'excerpt': '$excerpt $other'}],
    };
    expect(await send(), output['text']);
    expect(tutor.messages.last.citations.single.excerpt, '$excerpt\n\n$other');

    output = {
      'text': notice,
      'grounding': 'reference_used',
      'citations': [{...source, 'excerpt': '$excerpt $other'}],
    };
    expect(await send(), notice);
    expect(tutor.messages.last.citations.single.excerpt, '$excerpt $other');

    // Ordinary Gemini responses are not subject to the pilot's extract-only
    // contract and do not display a materials citation.
    output = {
      'text': 'Ordinary explanation',
      'grounding': 'reference_used',
      'citations': [source],
    };
    expect(await tutor.sendMessage(userText: 'Ordinary question'),
        'Ordinary explanation');
    expect(tutor.messages.last.citations, isEmpty);

    final reopened = GeminiAiTutorService.forTesting(gateway);
    await reopened.loadHistory();
    expect(reopened.messages.map((m) => m.text).join(' '),
        isNot(contains('Invented')));
    expect(reopened.messages.last.text, 'Ordinary explanation');
    expect(
        reopened.messages.where((m) => m.citations.isNotEmpty).first
            .citations.single.excerpt,
        excerpt);
  });

  for (final width in [320.0, 390.0]) {
    for (final supported in [true, false]) {
      testWidgets('Materials source on send at ${width}dp supported=$supported',
          (tester) async {
        await tester.binding.setSurfaceSize(Size(width, 800));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        const excerpt = 'I visited my aunt yesterday.';
        const unrelated = 'Do not use Present Perfect with yesterday.';
        var calls = 0;
        final gateway = AiGateway.forTesting(
          userId: () => UserScope.instance.owner,
          transport: (operation, input) async {
            calls++;
            expect(operation, 'rag_chat');
            expect(input['history'], isEmpty);
            return AiGatewayReply(200, {
              'output': {
                'text': supported
                    ? 'Trích nguyên văn từ học liệu StudyDeck:\n\n$excerpt'
                    : 'Invented answer',
                'grounding':
                    supported ? 'reference_used' : 'insufficient_evidence',
                'citations': [
                  {
                    'id': 'sd-grammar-tense-01',
                    'title': 'Present Perfect và Past Simple',
                    'revision': 1,
                    'excerpt': '$excerpt $unrelated',
                  },
                ],
              },
            });
          },
        );
        await render(tester,
            ragAccessCheck: () async => true, testGateway: gateway);
        await tester.ensureVisible(find.byKey(const ValueKey('ai-tutor-mode-materials')));
        await tester.tap(find.byKey(const ValueKey('ai-tutor-mode-materials')));
        await tester.pumpAndSettle();
        expect(find.byType(ActionChip), findsNWidgets(3));
        for (final suggestion in [
          ('Dùng mạo từ a/an', 'Khi nào dùng mạo từ a và an?'),
          ('Phân biệt borrow/lend', 'Phân biệt borrow và lend.'),
        ]) {
          await tester.ensureVisible(find.text(suggestion.$1));
          await tester.tap(find.text(suggestion.$1));
          await tester.pumpAndSettle();
          expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
              suggestion.$2);
          expect(calls, 0);
        }
        await tester.ensureVisible(find.text('Giải thích ngữ pháp'));
        await tester.tap(find.text('Giải thích ngữ pháp'));
        await tester.pumpAndSettle();
        expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
            'Phân biệt Present Perfect và Past Simple.');
        expect(find.text('Đang hỏi theo học liệu StudyDeck'), findsOneWidget);
        expect(calls, 0);
        await tester.enterText(find.byType(TextField),
            supported ? 'Khi nào dùng Past Simple?' : 'Ngoài học liệu?');
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('ai-chat-submit')));
        await tester.pumpAndSettle();
        expect(calls, 1);
        final source = find.text('Present Perfect và Past Simple');
        Finder expandedSource(String value) => find.byWidgetPredicate(
            (widget) => widget is SelectableText && widget.data == value);
        if (supported) {
          expect(source, findsOneWidget);
          expect(expandedSource(excerpt), findsNothing);
          await tester.ensureVisible(source);
          await tester.tap(source);
          await tester.pumpAndSettle();
          expect(expandedSource(excerpt), findsOneWidget);
          expect(expandedSource('$excerpt $unrelated'), findsNothing);
          expect(find.text(unrelated), findsNothing);
        } else {
          expect(find.text('Mình chưa tìm thấy học liệu StudyDeck đủ để trả lời câu này.'),
              findsOneWidget);
          expect(find.text('Invented answer'), findsNothing);
          expect(source, findsNothing);
          expect(find.byType(ExpansionTile), findsNothing);
        }
      });
    }
  }

  testWidgets('Học liệu mode has a visible status and can be turned off', (
    tester,
  ) async {
    await render(tester, ragAccessCheck: () async => true);
    final suggestion = find.byKey(const ValueKey('ai-tutor-mode-materials'));
    final preferences = await SharedPreferences.getInstance();
    final keysBefore = preferences.getKeys().toSet();
    await tester.ensureVisible(suggestion);
    await tester.tap(suggestion);
    await tester.pumpAndSettle();
    expect(find.text('Đang hỏi theo học liệu StudyDeck'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('ai-tutor-mode-chat')));
    await tester.pumpAndSettle();
    expect(find.text('Đang hỏi theo học liệu StudyDeck'), findsNothing);
    expect(preferences.getKeys(), unorderedEquals(keysBefore));
  });

  testWidgets('Materials mode is visibly locked when access is denied',
      (tester) async {
    await render(tester, ragAccessCheck: () async => false);
    final mode = find.byKey(const ValueKey('ai-tutor-mode-materials'));
    expect(mode, findsOneWidget);
    expect(tester.widget<OutlinedButton>(mode).onPressed, isNull);
    expect(find.byIcon(Icons.lock_outline_rounded), findsOneWidget);
    expect(find.text('Theo học liệu chưa khả dụng.'), findsOneWidget);
    expect(find.text('Giải thích ngữ pháp'), findsOneWidget);
  });

  testWidgets('Stored RAG only opens a validated exact source excerpt', (
    tester,
  ) async {
    const excerpt = 'I visited my aunt yesterday.';
    const unrelated = 'A second sentence should not be shown.';
    const prefix = 'Trích nguyên văn từ học liệu StudyDeck:\n\n';
    const source = {
      'id': 'sd-grammar-tense-01',
      'title': 'Present Perfect và Past Simple',
      'revision': 1,
      'excerpt': '$excerpt $unrelated',
    };
    final storage = UserScopedStorage();
    final raw = jsonEncode([
      {
        'id': 'ai-grounded',
        'text': '$prefix$excerpt',
        'isUser': false,
        'timestamp': '2026-12-16T01:00:01Z',
        'modeTag': 'studydeck_materials',
        'citations': [source],
      },
      {
        'id': 'legacy-unsupported',
        'text': 'Invented answer should not reopen.',
        'isUser': false,
        'timestamp': '2026-12-16T01:00:02Z',
        'modeTag': 'studydeck_materials',
        'citations': [source, {
          'id': 'bad-source', 'title': 'Không hiển thị',
          'revision': 1, 'excerpt': 'Unknown source.',
        }],
      },
    ]);
    await storage.run(
      () async => (await storage.open()).setString(
        'studydeck_ai_tutor_chat_history_v1', raw),
    );
    await render(tester);
    expect(find.text('Không hiển thị'), findsNothing);
    expect(find.text('Invented answer should not reopen.'), findsNothing);
    expect(find.text('Mình chưa tìm thấy học liệu StudyDeck đủ để trả lời câu này.'),
        findsOneWidget);
    final retainedExcerpt = find.descendant(
      of: find.byType(TutorCitationTile),
      matching: find.byWidgetPredicate(
          (widget) => widget is SelectableText && widget.data == excerpt),
    );
    expect(retainedExcerpt, findsNothing);
    await tester.ensureVisible(find.text('Present Perfect và Past Simple'));
    await tester.tap(find.text('Present Perfect và Past Simple'));
    await tester.pumpAndSettle();
    expect(retainedExcerpt, findsOneWidget);
    expect(find.text('$excerpt $unrelated'), findsNothing);
    expect(await storage.run(() async => (await storage.open())
        .getString('studydeck_ai_tutor_chat_history_v1')), raw);
  });

  test('Reopened legacy history is validated without rewriting saved rows', () async {
    const prefix = 'Trích nguyên văn từ học liệu StudyDeck:\n\n';
    const source = {
      'id': 'sd-grammar-test',
      'title': 'Fixture source',
      'revision': 2,
      'excerpt': 'A verified fixture sentence.',
    };
    final rows = [
      {
        'id': 'ordinary',
        'text': 'Ordinary answer',
        'isUser': false,
        'timestamp': '2026-12-16T01:00:01Z',
        'modeTag': 'general',
        'citations': [source],
      },
      for (final entry in <(Object?, Object?)>[
        ('Unsupported legacy prose', [source]),
        ('${prefix}Invented quote.', [source]),
        ('${prefix}A verified fixture sentence.', [source, source]),
        ('${prefix}A verified fixture sentence.', [{...source, 'id': 'sd-grammar-test\n'}]),
        (false, [source]),
      ].indexed)
        {
          'id': 'bad-${entry.$1}',
          'text': entry.$2.$1,
          'isUser': false,
          'timestamp': '2026-12-16T01:00:02Z',
          'modeTag': 'studydeck_materials',
          'citations': entry.$2.$2,
        },
    ];
    final storage = UserScopedStorage();
    const key = 'studydeck_ai_tutor_chat_history_v1';
    final raw = jsonEncode(rows);
    await storage.run(() async => (await storage.open()).setString(key, raw));
    Future<String?> read() =>
        storage.run(() async => (await storage.open()).getString(key));
    var calls = 0;
    final gateway = AiGateway.forTesting(
      userId: () => UserScope.instance.owner,
      transport: (operation, input) async {
        calls++;
        expect(operation, 'chat');
        expect(input['history'], [
          {'role': 'assistant', 'text': 'Ordinary answer'}
        ]);
        return const AiGatewayReply(200, {'output': {'text': 'Ordinary reply'}});
      },
    );
    final tutor = GeminiAiTutorService.forTesting(gateway);
    await tutor.loadHistory();
    expect(tutor.messages.first.text, 'Ordinary answer');
    expect(tutor.messages.first.citations, isEmpty);
    expect(tutor.messages.skip(1).length, 5);
    for (final message in tutor.messages.skip(1)) {
      expect(message.text, startsWith('Mình chưa tìm thấy'));
      expect(message.citations, isEmpty);
    }
    expect(calls, 0);
    expect(await read(), raw);
    expect(await tutor.sendMessage(userText: 'Ordinary next'), 'Ordinary reply');
    expect(calls, 1);
    final appended = jsonDecode((await read())!) as List;
    expect(appended.sublist(1, rows.length), rows.sublist(1));
    expect(appended.length, rows.length + 2);
    final reopened = GeminiAiTutorService.forTesting(gateway);
    await reopened.loadHistory();
    expect(reopened.messages.skip(1).take(5).every(
        (m) => m.text.startsWith('Mình chưa tìm thấy') && m.citations.isEmpty),
        isTrue);
  });

  for (final width in [320.0, 390.0]) {
    testWidgets('Standalone AI history opens only validated sources at ${width}dp',
        (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      const key = 'studydeck_ai_tutor_chat_history_v1';
      const prefix = 'Trích nguyên văn từ học liệu StudyDeck:\n\n';
      const excerpt = 'Retained exact **literal** synthetic sentence.';
      const source = {
        'id': 'sd-vocab-fixture-01',
        'title': 'Retained synthetic source',
        'revision': 2,
        'excerpt': '$excerpt Broader note should stay hidden.',
      };
      final raw = jsonEncode([
        {
          'id': 'unsupported',
          'text': 'Unsupported legacy explanation.',
          'isUser': false,
          'timestamp': '2026-12-16T01:00:01Z',
          'modeTag': 'studydeck_materials',
          'citations': [source],
        },
        {
          'id': 'validated',
          'text': '$prefix$excerpt',
          'isUser': false,
          'timestamp': '2026-12-16T01:00:02Z',
          'modeTag': 'studydeck_materials',
          'citations': [source],
        },
      ]);
      final storage = UserScopedStorage();
      await storage.run(() async => (await storage.open()).setString(key, raw));
      final router = GoRouter(initialLocation: '/ai/history', routes: [
        GoRoute(path: '/ai/history', builder: (_, __) => const AiHistoryScreen()),
        GoRoute(
            path: '/ai-tutor/chat',
            builder: (_, __) => const AiTutorChatScreen(
                testGateway: AiGateway.disabled())),
      ]);
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(
          theme: AppTheme.lightTheme, routerConfig: router));
      await tester.pumpAndSettle();

      final sourceTitle = find.text('Retained synthetic source');
      expect(find.byType(AiHistoryScreen), findsOneWidget);
      expect(sourceTitle, findsOneWidget);
      // Verified source quotations are literal, not Markdown.
      expect(find.byWidgetPredicate((widget) =>
          widget is SelectableText && widget.data == '$prefix$excerpt'),
          findsOneWidget);
      expect(find.text('Unsupported legacy explanation.'), findsNothing);
      expect(find.text('Mình chưa tìm thấy học liệu StudyDeck đủ để trả lời câu này.'),
          findsOneWidget);
      await tester.ensureVisible(sourceTitle);
      await tester.tap(sourceTitle);
      await tester.pumpAndSettle();
      expect(find.text(excerpt), findsOneWidget);
      expect(find.text(source['excerpt'] as String), findsNothing);

      final continueChat = find.text('Tiếp tục hội thoại');
      await tester.ensureVisible(continueChat);
      await tester.tap(continueChat);
      await tester.pumpAndSettle();
      expect(find.byType(AiTutorChatScreen), findsOneWidget);
      await tester.tap(find.byTooltip('Quay lại'));
      await tester.pumpAndSettle();
      expect(find.byType(AiHistoryScreen), findsOneWidget);
      expect(sourceTitle, findsOneWidget);
      expect(await storage.run(() async => (await storage.open()).getString(key)),
          raw);
      // Reopen an expanded historical source, then switch the account.
      if (find.text(excerpt).evaluate().isEmpty) {
        await tester.ensureVisible(sourceTitle);
        await tester.tap(sourceTitle);
        await tester.pumpAndSettle();
      }
      expect(find.text(excerpt), findsOneWidget);
      UserScope.instance.selectForTesting('history-other-account');
      await tester.pumpAndSettle();
      expect(sourceTitle, findsNothing);
      expect(find.text(excerpt), findsNothing);
      expect(find.text('$prefix$excerpt'), findsNothing);
      expect(find.text('Chưa có tin nhắn đã lưu'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  for (final dark in [false, true]) {
    testWidgets('Delete history icon inherits disabled state in dark=$dark',
        (tester) async {
      final pending = Completer<AiGatewayReply>();
      addTearDown(() {
        if (!pending.isCompleted) {
          pending.complete(const AiGatewayReply(500, {}));
        }
      });
      var calls = 0;
      final gateway = AiGateway.forTesting(
        userId: () => UserScope.instance.owner,
        transport: (_, __) {
          calls++;
          return pending.future;
        },
      );
      await render(tester, dark: dark, ragAccessCheck: () async => false,
          testGateway: gateway);
      final button = find.byWidgetPredicate((widget) =>
          widget is IconButton && widget.tooltip == 'Xóa lịch sử hội thoại');
      final icon = find.byIcon(Icons.delete_outline_rounded);
      final colors = (dark ? AppTheme.darkTheme : AppTheme.lightTheme)
          .colorScheme;
      final active = colors.primary;
      expect(IconTheme.of(tester.element(icon)).color, colors.onSurfaceVariant);
      expect(tester.widget<IconButton>(button).onPressed, isNull);
      final field = find.byType(TextField);
      await tester.enterText(field, 'A fixture question');
      await tester.pump();
      expect(tester.widget<IconButton>(button).onPressed, isNull);
      await tester.tap(button, warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(field).controller!.text, 'A fixture question');
      expect(calls, 0);
      await tester.tap(find.byKey(const ValueKey('ai-chat-submit')));
      for (var index = 0; index < 20 && calls == 0; index++) {
        await tester.pump(const Duration(milliseconds: 25));
      }
      expect(calls, 1);
      await tester.pump(const Duration(milliseconds: 250));
      expect(tester.widget<IconButton>(button).onPressed, isNull);
      expect(IconTheme.of(tester.element(icon)).color,
          (dark ? AppTheme.darkTheme : AppTheme.lightTheme).colorScheme.onSurfaceVariant);
      expect(IconTheme.of(tester.element(icon)).color, isNot(active));
      pending.complete(const AiGatewayReply(200, {'output': {'text': 'Reply'}}));
      await tester.pumpAndSettle();
      expect(tester.widget<IconButton>(button).onPressed, isNotNull);
      expect(IconTheme.of(tester.element(icon)).color, active);
      expect(calls, 1);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
      'Vietnamese IME composition, diacritics and newlines survive rebuilds',
      (tester) async {
    await render(tester);
    final input = find.byType(TextField);
    await tester.tap(input);
    await tester.showKeyboard(input);
    final field = tester.widget<TextField>(input);
    expect(field.hintLocales, const [Locale('vi'), Locale('en')]);
    expect(field.inputFormatters, isNull);
    expect(field.textInputAction, TextInputAction.newline);
    const composing = TextEditingValue(
      text: 'Mình muốn hỏi tiếng Vie',
      selection: TextSelection.collapsed(offset: 22),
      composing: TextRange(start: 19, end: 22),
    );
    tester.testTextInput.updateEditingValue(composing);
    await tester.pump();
    expect(field.controller!.value, composing);
    const committed =
        'Mình muốn hỏi tiếng Việt.\nSửa câu “I’m learning English” giúp mình nhé!';
    tester.testTextInput.updateEditingValue(const TextEditingValue(
      text: committed,
      selection: TextSelection.collapsed(offset: committed.length),
    ));
    await tester.pump();
    expect(field.controller!.text, committed);
    expect(field.controller!.value.composing, TextRange.empty);
    await tester.tap(find.byKey(const ValueKey('ai-chat-submit')));
    await tester.pumpAndSettle();
    expect(field.controller!.text, committed,
        reason: 'Failed send must preserve Vietnamese text for retry.');
    expect(tester.takeException(), isNull);
  });
}
