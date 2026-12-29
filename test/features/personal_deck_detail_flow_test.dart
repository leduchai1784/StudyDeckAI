import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/models/user_deck_progress.dart';
import 'package:studydeck_ai/models/user_custom_deck.dart';
import 'package:studydeck_ai/services/flashcard_progress_service.dart';

const _wordsKey = 'studydeck_custom_flashcards_v1';
const _ownerKey = 'user:private-detail-owner:private:v1';

Future<String> _seed({String name = 'Fixture private deck'}) async {
  final service = FlashcardProgressService();
  final deck = await service.createCustomDeck(name: name);
  await service.addCustomWord(
      title: 'Alpha', viword: 'Nghĩa Alpha', example: 'Alpha example.',
      transcription: '/ælfə/', customDeckId: deck.id);
  await service.addCustomWord(
      title: 'Beta', viword: 'Nghĩa Beta', customDeckId: deck.id);
  return deck.id;
}

Future<GlobalKey> _mount(WidgetTester tester, double width, bool dark) async {
  tester.view.physicalSize = Size(width, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    initialLocation: '/personal-decks',
    routes: userRoutes.whereType<GoRoute>().where((route) =>
        ['/personal-decks', '/personal-decks/detail', '/create-flashcard',
         '/deck-quiz', '/flashcard-review'].contains(route.path)).toList(),
  );
  addTearDown(router.dispose);
  final key = GlobalKey();
  await tester.pumpWidget(RepaintBoundary(
    key: key,
    child: MaterialApp.router(
      routerConfig: router,
      debugShowCheckedModeBanner: false,
      theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.5)),
        child: child!,
      ),
    ),
  ));
  await tester.pumpAndSettle();
  return key;
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _capture(WidgetTester tester, GlobalKey surface, String label) async {
  const path = String.fromEnvironment('PERSONAL_DECK_CAPTURE_DIR');
  if (path.isEmpty) return;
  await tester.runAsync(() async {
    final boundary = surface.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 1.5);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    await File('$path/$label.png').writeAsBytes(png!.buffer.asUint8List());
    image.dispose();
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final fonts = FontLoader('BeVietnamPro');
    for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      fonts.addFont(rootBundle.load(
        'assets/fonts/be_vietnam_pro/BeVietnamPro-$weight.ttf'));
    }
    await fonts.load();
    await (FontLoader('MaterialIcons')
        ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('private-detail-owner');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('flutter_tts'), (_) async => 1);
  });
  tearDown(() {
    UserScope.instance.selectForTesting(null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('flutter_tts'), null);
  });

  test('exact edit and retire retain original identity, unrelated bytes and receipts', () async {
    final deck = await _seed();
    final service = FlashcardProgressService();
    final storage = UserScopedStorage();
    await storage.run(() async {
      final prefs = await storage.open();
      final rows = jsonDecode(prefs.getString(_wordsKey)!) as List;
      (rows.first as Map)['future_metadata'] = {'keep': 42};
      await prefs.setString(_wordsKey, jsonEncode(rows));
    });
    final beforeEdit = (await service.getWordsForCustomDeck(deck)).first;
    await service.updateCustomWord(
        deckId: deck, expected: beforeEdit, title: beforeEdit.title,
        viword: 'Edited meaning', transcription: '', description: '',
        videscription: '', example: '');
    final edited = (await service.getWordsForCustomDeck(deck)).first;
    expect(edited.id, beforeEdit.id);
    expect(edited.viword, 'Edited meaning');
    await expectLater(service.updateCustomWord(
        deckId: deck, expected: beforeEdit, title: 'Stale', viword: 'stale',
        transcription: '', description: '', videscription: '', example: ''),
        throwsStateError);
    final current = await service.getPersonalQuizWords(deck);
    final answers = [
      (word: current.first, correct: false),
      (word: current.last, correct: true),
    ];
    final session = QuizSession(
        id: 'fixture-private-round', deckId: deck, totalQuestions: 2,
        correctAnswers: 1, score: 50, completedAt: DateTime.utc(2026));
    await service.recordPersonalQuizResult(session, answers);
    final prefs = await SharedPreferences.getInstance();
    final receiptBytes = prefs.getString(_ownerKey);
    await service.recordPersonalQuizResult(session, answers);
    expect(prefs.getString(_ownerKey), receiptBytes);
    expect((await service.getQuizSessions(deck)).single.score, 50);
    final stats = (await service.getCardStats(deck)).map((id, stat) => MapEntry(id, stat.toJson()));
    await service.toggleFavoriteWordId(edited.id);
    await service.saveDeckCheckpoint('PERSONAL', wordIds: current.map((w) => w.id).toList(),
        personalDeckId: deck, index: 0);
    expect(await service.getPersonalResume(deck), current.first.id);
    await service.removeCustomWordFromDeck(deck, edited);
    expect(await service.getPersonalResume(deck), isNull);
    expect((await service.getWordsForCustomDeck(deck)).single.id, current.last.id);
    expect((await service.getCustomWords()).map((w) => w.id), contains(edited.id));
    expect(await service.getFavoriteWordIds(), contains(edited.id));
    expect((await service.getQuizSessions(deck)).single.id, session.id);
    expect((await service.getCardStats(deck)).map((id, stat) => MapEntry(id, stat.toJson())), stats);
    final rows = await storage.run(() async =>
        jsonDecode((await storage.open()).getString(_wordsKey)!) as List);
    expect((rows.first as Map)['future_metadata'], {'keep': 42});
    expect(await service.getPersonalQuizWords(deck), isEmpty);
  });

  test('legacy arbitrary IDs and case aliases cannot enter private quiz history', () async {
    final deck = await _seed();
    final service = FlashcardProgressService();
    final decks = await service.getCustomDecks();
    final unsafe = UserCustomDeck(id: 'IELTS_EDUCATION', name: 'Legacy',
        createdAt: DateTime.utc(2026));
    await service.saveCustomDecks([...decks, unsafe]);
    await service.addCustomWord(title: 'One', viword: 'Một',
        customDeckId: unsafe.id);
    await service.addCustomWord(title: 'Two', viword: 'Hai',
        customDeckId: unsafe.id);
    final prefs = await SharedPreferences.getInstance();
    final before = prefs.getString(_ownerKey);
    expect(await service.getWordsForCustomDeck(unsafe.id), hasLength(2));
    await expectLater(service.getPersonalQuizWords(unsafe.id), throwsStateError);
    expect(prefs.getString(_ownerKey), before);
    await service.saveCustomDecks([...decks, unsafe, UserCustomDeck(
        id: deck.toUpperCase(), name: 'Alias', createdAt: DateTime.utc(2026))]);
    await expectLater(service.getPersonalQuizWords(deck), throwsStateError);
    expect(await service.getAllQuizSessions(), isEmpty);
  });

  test('private quiz requires case-insensitive distinct actual meanings', () async {
    final service = FlashcardProgressService();
    final deck = await service.createCustomDeck(name: 'Case fixture');
    await service.addCustomWord(title: 'One', viword: 'Một', customDeckId: deck.id);
    await service.addCustomWord(title: 'Single', viword: 'một', customDeckId: deck.id);
    expect(await service.getPersonalQuizWords(deck.id), isEmpty);
    await service.addCustomWord(title: 'Two', viword: 'Hai', customDeckId: deck.id);
    expect(await service.getPersonalQuizWords(deck.id), hasLength(3));
    expect(await service.getQuizSessions(deck.id), isEmpty);
  });

  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      final label = '${width.toInt()}-${dark ? 'dark' : 'light'}';
      testWidgets('Empty deck, cancel and save from filtered detail $label',
          (tester) async {
        final service = FlashcardProgressService();
        final deck = await service.createCustomDeck(name: 'Practice');
        final surface = await _mount(tester, width, dark);
        await _tap(tester, find.byKey(ValueKey('personal-open-${deck.id}')));
        expect(find.text('Học bộ này'), findsNothing);
        await _capture(tester, surface, 'empty-$label');
        await _tap(tester, find.text('Thêm từ đầu tiên'));

        Future<void> save(String title) async {
          await tester.enterText(find.byType(TextField).first, title);
          await tester.ensureVisible(find.byType(TextField).at(1));
          await tester.enterText(find.byType(TextField).at(1), 'Nghĩa $title');
          FocusManager.instance.primaryFocus?.unfocus();
          await tester.pumpAndSettle();
          await _tap(tester, find.byKey(const ValueKey('personal-word-save')));
          await tester.pump(const Duration(seconds: 5));
          await tester.pumpAndSettle();
        }

        await save('Alpha');
        await tester.enterText(find.byType(TextField), 'alpha');
        await tester.pumpAndSettle();
        await _tap(tester, find.byTooltip('Thêm từ'));
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('alpha'), findsOneWidget);
        await _tap(tester, find.byTooltip('Thêm từ'));
        await save('Beta');
        expect(find.byTooltip('Xóa tìm kiếm'), findsNothing);
        expect(find.text('Beta'), findsOneWidget);
        final words = await service.getWordsForCustomDeck(deck.id);
        expect(words, hasLength(2));
        // Inventory can change after the detail screen enables the quiz.
        await service.removeCustomWordFromDeck(deck.id, words.last);
        await _tap(tester, find.text('Kiểm tra'));
        expect(find.text('1 thẻ từ vựng'), findsOneWidget);
        expect(find.text('Kiểm tra cần ít nhất hai từ có nghĩa khác nhau.'),
            findsOneWidget);
        expect(await service.getQuizSessions(deck.id), isEmpty);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('private detail, edit, real quiz receipt, wrong review and retirement', (tester) async {
    final deck = await _seed();
    final service = FlashcardProgressService();
    final surface = await _mount(tester, 320, false);
    await _tap(tester, find.byKey(ValueKey('personal-open-$deck')));
    expect(find.text('2 thẻ từ vựng'), findsOneWidget,
        reason: 'Visible labels: ${tester.widgetList<Text>(find.byType(Text)).map((text) => text.data).toList()}');
    expect(find.text('Học bộ này'), findsOneWidget);
    expect(tester.getBottomRight(find.text('2 thẻ từ vựng')).dy,
        lessThan(tester.getTopLeft(find.text('Học bộ này')).dy));
    await tester.enterText(find.byType(TextField), 'alpha');
    await tester.pumpAndSettle();
    expect(find.text('Alpha'), findsOneWidget);
    expect(find.text('Beta'), findsNothing);
    await _tap(tester, find.byTooltip('Xóa tìm kiếm'));
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    final alpha = (await service.getWordsForCustomDeck(deck))
        .singleWhere((word) => word.title == 'Alpha');
    await _tap(tester, find.byKey(ValueKey('personal-word-detail-${alpha.id}')));
    expect(find.text('Alpha example.'), findsOneWidget);
    expect(find.byTooltip('Nghe phát âm'), findsOneWidget);
    await _tap(tester, find.byTooltip('Đóng'));
    await _tap(tester, find.byTooltip('Quản lý Alpha'));
    await _tap(tester, find.text('Sửa từ'));
    expect(tester.widget<TextField>(find.byType(TextField).first).controller!.text, 'Alpha');
    await tester.ensureVisible(find.byType(TextField).at(1));
    await tester.enterText(find.byType(TextField).at(1), 'Nghĩa Alpha mới');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await _capture(tester, surface, 'edit-320-light');
    await _tap(tester, find.byKey(const ValueKey('personal-word-save')));
    expect(find.text('Nghĩa Alpha mới'), findsOneWidget);
    expect((await service.getWordsForCustomDeck(deck))
        .singleWhere((word) => word.title == 'Alpha').id, alpha.id);
    await _capture(tester, surface, 'detail-320-light');

    // Starting and leaving a partial round never creates a score/receipt.
    await _tap(tester, find.text('Kiểm tra'));
    expect(find.text('Câu 1 / 2'), findsOneWidget);
    await _tap(tester, find.text('Nghĩa Beta'));
    expect(await service.getQuizSessions(deck), isEmpty);
    expect(await service.getCardStats(deck), isEmpty);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('2 thẻ từ vựng'), findsOneWidget);
    expect(await service.getQuizSessions(deck), isEmpty);

    await _tap(tester, find.text('Kiểm tra'));
    String current() => find.text('Alpha').evaluate().isNotEmpty ? 'Alpha' : 'Beta';
    String meaning(String word) => word == 'Alpha' ? 'Nghĩa Alpha mới' : 'Nghĩa Beta';
    final first = current();
    final correct = meaning(first);
    final wrong = meaning(first == 'Alpha' ? 'Beta' : 'Alpha');
    await _tap(tester, find.text(wrong));
    expect(find.text('Đã trả lời 1/2'), findsOneWidget);
    expect(await service.getQuizSessions(deck), isEmpty);
    await _capture(tester, surface, 'quiz-320-light');
    expect(find.text('Câu tiếp theo'), findsOneWidget);
    final confirm = find.byKey(const ValueKey('personal-quiz-confirm'));
    expect(confirm.hitTestable(), findsOneWidget);
    await _tap(tester, confirm);
    expect(find.text('Câu 2 / 2'), findsOneWidget);
    await _tap(tester, find.text(meaning(current())));
    expect(find.text('Xem kết quả kiểm tra'), findsOneWidget);
    expect(confirm.hitTestable(), findsOneWidget);
    await _tap(tester, confirm);
    expect(find.text('Điểm số / 100'), findsOneWidget);
    expect((await service.getQuizSessions(deck)).single.score, 50);
    await _capture(tester, surface, 'summary-320-light');
    await _tap(tester, find.text('Ôn câu sai'));
    expect(find.text('Bạn chọn: $wrong'), findsOneWidget);
    expect(find.text('Đáp án: $correct'), findsOneWidget);
    await _capture(tester, surface, 'review-320-light');
    await _tap(tester, find.byTooltip('Đóng'));
    expect(await service.getQuizSessions(deck), hasLength(1));
    await _tap(tester, find.text('Quay về bộ thẻ'));
    expect(find.text('Nghĩa Alpha mới'), findsOneWidget);
    await _tap(tester, find.byTooltip('Quản lý Alpha'));
    await _tap(tester, find.text('Bỏ khỏi bộ thẻ'));
    expect(find.textContaining('kết quả học cũ vẫn được giữ'), findsOneWidget);
    await _tap(tester, find.text('Bỏ khỏi bộ thẻ'));
    expect(find.text('Alpha'), findsNothing);
    expect(find.text('1 thẻ từ vựng'), findsOneWidget);
    expect(tester.widget<OutlinedButton>(
        find.widgetWithText(OutlinedButton, 'Kiểm tra')).onPressed, isNull);
    expect(await service.getQuizSessions(deck), hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('dark detail and stale private quiz/account switch', (tester) async {
    final deck = await _seed();
    final surface = await _mount(tester, 390, true);
    await _tap(tester, find.byKey(ValueKey('personal-open-$deck')));
    expect(find.text('2 thẻ từ vựng'), findsOneWidget);
    expect(tester.getBottomRight(find.text('2 thẻ từ vựng')).dy,
        lessThan(tester.getTopLeft(find.text('Học bộ này')).dy));
    await _capture(tester, surface, 'detail-390-dark');
    await _tap(tester, find.text('Kiểm tra'));
    await _tap(tester, find.text('Nghĩa Alpha'));
    await _capture(tester, surface, 'quiz-390-dark');
    UserScope.instance.selectForTesting('another-owner');
    await tester.pumpAndSettle();
    expect(find.text('Tài khoản đã thay đổi'), findsOneWidget);
    expect(find.text('Nghĩa Alpha'), findsNothing);
    expect(find.text('Câu tiếp theo'), findsNothing);
    expect(await FlashcardProgressService().getAllQuizSessions(), isEmpty);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Cần đăng nhập'), findsOneWidget);
    expect(find.text('Alpha'), findsNothing);
    UserScope.instance.selectForTesting('private-detail-owner');
    await tester.pumpAndSettle();
    expect(find.text('Cần đăng nhập'), findsOneWidget);
    expect(await FlashcardProgressService().getQuizSessions(deck), isEmpty);
    expect(tester.takeException(), isNull);
  });
  for (final (width, dark) in [(320.0, false), (390.0, true)]) {
    testWidgets('Full long private deck name and balanced score at $width',
        (tester) async {
      const name = 'Bộ từ vựng cá nhân dùng trong các chuyến đi dài ngày';
      final deck = await _seed(name: name);
      final service = FlashcardProgressService();
      final surface = await _mount(tester, width, dark);
      final label = dark ? '390-dark' : '320-light';
      final heading = find.byKey(const ValueKey('personal-deck-full-name'));
      await _tap(tester, find.byKey(ValueKey('personal-open-$deck')));
      expect(find.text('Bộ thẻ'), findsOneWidget);
      expect(find.text(name), findsOneWidget);
      final headingWidget = tester.widget<Text>(heading);
      expect(headingWidget.maxLines, isNull);
      expect(headingWidget.overflow, isNot(TextOverflow.ellipsis));
      expect(tester.getSize(heading).height, greaterThan(40));
      expect(tester.takeException(), isNull);
      await _capture(tester, surface, 'long-detail-$label');

      await _tap(tester, find.text('Kiểm tra'));
      final quizHeading = find.byKey(const ValueKey('personal-quiz-full-name'));
      expect(find.text(name), findsOneWidget);
      expect(tester.widget<Text>(quizHeading).maxLines, isNull);
      expect(tester.getSize(quizHeading).height, greaterThan(32));
      await _capture(tester, surface, 'long-quiz-$label');

      String current() => find.text('Alpha').evaluate().isNotEmpty ? 'Alpha' : 'Beta';
      String meaning(String word) => word == 'Alpha' ? 'Nghĩa Alpha' : 'Nghĩa Beta';
      final first = current();
      await _tap(tester, find.text(meaning(first == 'Alpha' ? 'Beta' : 'Alpha')));
      await _tap(tester, find.byKey(const ValueKey('personal-quiz-confirm')));
      await _tap(tester, find.text(meaning(current())));
      await _tap(tester, find.byKey(const ValueKey('personal-quiz-confirm')));
      expect(find.text(name), findsOneWidget);
      expect(find.byKey(const ValueKey('personal-quiz-completed-deck')), findsOneWidget);
      final score = find.byKey(const ValueKey('personal-quiz-score'));
      final correct = find.byKey(const ValueKey('personal-quiz-correct'));
      final wrong = find.byKey(const ValueKey('personal-quiz-wrong'));
      expect(tester.getTopLeft(score).dy, lessThan(tester.getTopLeft(correct).dy));
      expect(tester.getTopLeft(correct).dy, tester.getTopLeft(wrong).dy);
      expect(tester.getSize(correct).width, tester.getSize(wrong).width);
      expect((await service.getQuizSessions(deck)).single.score, 50);
      expect(tester.takeException(), isNull);
      await _capture(tester, surface, 'long-summary-$label');
    });
  }


  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      testWidgets('A nonempty deck opens and exposes independent progress and menu ${width.toInt()} ${dark ? 'dark' : 'light'}',
          (tester) async {
        const name = 'Fixture nonempty deck';
        final service = FlashcardProgressService();
        final deck = await service.createCustomDeck(name: name);
        await service.addCustomWord(
            title: 'Alpha', viword: 'Nghĩa Alpha', customDeckId: deck.id);
        final semantics = tester.ensureSemantics();
        try {
          await _mount(tester, width, dark);
          final row = find.byKey(ValueKey('personal-open-${deck.id}'));
          final empty = find.byKey(const ValueKey('personal-open-default_personal'));

          // Compare actual pointer gestures on the exact production routes.
          await _tap(tester, find.text(name));
          expect(find.text('Bộ thẻ'), findsOneWidget);
          expect(find.text('Alpha'), findsOneWidget);
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          final chevron = find.descendant(
              of: row, matching: find.byIcon(Icons.chevron_right));
          await _tap(tester, chevron);
          expect(find.text('Bộ thẻ'), findsOneWidget);
          expect(find.text('Alpha'), findsOneWidget);
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          await _tap(tester, empty);
          expect(find.text('Bộ thẻ'), findsOneWidget);
          expect(find.text('Chưa có từ trong bộ thẻ'), findsOneWidget);
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();

          // A browser/screen reader must not see the entire actionable row as
          // a progress indicator. The progress label must be its own node.
          expect(find.text('0/1 thẻ đã xác nhận'), findsOneWidget);
          final semanticNodes = <SemanticsNode>[];
          void walk(SemanticsNode node) {
            semanticNodes.add(node);
            node.visitChildren((child) {
              walk(child);
              return true;
            });
          }
          final owner = tester.binding.renderViews.single.owner!.semanticsOwner!;
          walk(owner.rootSemanticsNode!);
          final nodes = semanticNodes.map((node) => node.getSemanticsData());
          final progress = nodes.where(
              (node) => node.label.contains('Tiến độ thẻ đã xác nhận'));
          expect(progress, hasLength(1));
          expect(progress.single.label, isNot(contains(name)),
              reason: 'Progress must not swallow the actionable deck label');
          expect(progress.single.hasAction(ui.SemanticsAction.tap), isFalse);
          expect(progress.single.role, ui.SemanticsRole.progressBar);
          final open = nodes.where((node) =>
              node.label.contains(name) &&
              node.hasAction(ui.SemanticsAction.tap));
          expect(open, hasLength(1));
          expect(open.single.role, isNot(ui.SemanticsRole.progressBar));
          expect(open.single.flagsCollection.isButton, isTrue,
              reason: 'A deck row is an actionable button, not a progress bar');
          final openNode = semanticNodes.singleWhere((node) {
            final data = node.getSemanticsData();
            return data.label.contains(name) &&
                data.hasAction(ui.SemanticsAction.tap);
          });
          owner.performAction(openNode.id, ui.SemanticsAction.tap);
          await tester.pumpAndSettle();
          expect(find.text('Bộ thẻ'), findsOneWidget);
          expect(find.text('Alpha'), findsOneWidget);
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();

          // Its independent menu still opens without navigating.
          final menu = find.descendant(
              of: row, matching: find.byType(PopupMenuButton<String>));
          await _tap(tester, menu);
          expect(find.text('Đổi tên & mô tả'), findsOneWidget);
          expect(find.text('Bộ thẻ'), findsNothing);
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          expect(await service.getWordsForCustomDeck(deck.id), hasLength(1));
          expect(tester.takeException(), isNull);
        } finally {
          semantics.dispose();
        }
      });
    }
  }
}
