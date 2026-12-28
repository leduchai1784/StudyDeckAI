import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/routes/study_time_tracking.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/flashcard/screens/cefr_vocabulary_practice_screen.dart';
import 'package:studydeck_ai/features/flashcard/screens/flashcard_review_screen.dart';
import 'package:studydeck_ai/features/flashcard/screens/ielts_vocabulary_practice_screen.dart';
import 'package:studydeck_ai/models/edu_word.dart';
import 'package:studydeck_ai/features/learning/topic_flashcard_entry.dart';
import 'package:studydeck_ai/services/flashcard_progress_service.dart';
import 'package:studydeck_ai/services/study_time_service.dart';
import 'package:studydeck_ai/services/vocabulary_practice_score_repository.dart';

class _Clock {
  DateTime now = DateTime(2026, 12, 28, 14);
  int elapsed = 0;

  Future<void> advance(WidgetTester tester, int seconds) async {
    elapsed += seconds * 1000;
    now = now.add(Duration(seconds: seconds));
    await tester.pump(Duration(seconds: seconds));
    await tester.pump();
  }
}

EduWord _word(int id, String title, String meaning) => EduWord(
  id: id,
  title: title,
  viword: meaning,
  description: '',
  videscription: '',
  transcription: '',
  example: '',
  level: 'A1',
);

final _words = [
  _word(1001, 'House', 'Ngôi nhà'),
  _word(1002, 'Book', 'Quyển sách'),
];

class _Harness {
  _Harness(this.kind, this.clock)
      : ledger = StudyTimeLedger(now: () => clock.now),
        meter = StudyTimeMeter(
          elapsedMilliseconds: () => clock.elapsed,
          wallNow: () => clock.now,
        );

  final VocabularyPracticeKind kind;
  final _Clock clock;
  final StudyTimeNavigatorObserver observer = StudyTimeNavigatorObserver();
  final StudyTimeLedger ledger;
  final StudyTimeMeter meter;
  bool get cefr => kind == VocabularyPracticeKind.cefr;
  String get deckId => cefr ? 'A1' : 'IELTS_FIXTURE';
  String get mode => cefr ? 'Luyện từ' : 'Quiz trắc nghiệm';
  Finder get practice => cefr
      ? find.byType(CefrVocabularyPracticeScreen)
      : find.byType(IeltsVocabularyPracticeScreen);
  late final GoRouter router;

  Map<String, Object> reviewedFixture(bool sparse) {
    final lease = UserScope.instance.capture();
    final words = sparse ? [_words.first] : _words;
    // Exercise the same immutable source-bound launch as the catalog/roadmap
    // producer. Test data stays local to this fixture.
    final launch = bindReviewedVocabularyTopic({
      'id': deckId,
      'catalog_preview': false,
      'catalog_collection': cefr ? 'cefr' : 'ieltsLegacy',
      'catalog_course_id': 'fixture-course-${kind.name}',
      'catalog_lesson_id': 'fixture-lesson-${kind.name}',
      'words': words.map((word) => word.toJson()).toList(),
    }, lease);
    return {
      'customWords': words,
      'sourceLease': lease,
      'reviewedVocabularyLaunch': launch,
    };
  }

  Future<void> mount(WidgetTester tester, double width) async {
    tester.view.physicalSize = Size(width, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final actual = userRoutes.whereType<GoRoute>().singleWhere(
        (route) => route.path == '/flashcard-review');
    router = GoRouter(
      initialLocation: '/',
      observers: [observer],
      routes: [
        GoRoute(path: '/', builder: (context, _) => Scaffold(
          body: Column(children: [
            for (final sparse in [false, true])
              TextButton(
                onPressed: () => context.push('/flashcard-review', extra: {
                  'level': deckId,
                  'levelTitle': 'Fixture vocabulary',
                  ...reviewedFixture(sparse),
                  'cefrPractice': cefr,
                  'ieltsPractice': !cefr,
                }),
                child: Text(sparse ? 'Open sparse deck' : 'Open full deck'),
              ),
          ]),
        )),
        actual,
      ],
    );
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      router.dispose();
      observer.active.dispose();
      observer.revision.dispose();
    });
    await tester.pumpWidget(MaterialApp.router(
      routerConfig: router,
      theme: AppTheme.lightTheme,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
            textScaler: const TextScaler.linear(1.5)),
        child: StudyTimeTracking(
          active: observer.active,
          observer: observer,
          ledger: ledger,
          meter: meter,
          child: child!,
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  Future<void> open(WidgetTester tester, {bool sparse = false,
      bool timeModal = false}) async {
    await tap(tester, find.text(sparse ? 'Open sparse deck' : 'Open full deck'));
    expect(find.byType(FlashcardReviewScreen), findsOneWidget);
    expect(observer.active.value, isTrue);
    await tap(tester, find.text('Đổi chế độ'));
    expect(observer.active.value, isFalse);
    if (timeModal) await clock.advance(tester, 8);
    await tap(tester, find.text(mode));
    await tap(tester, find.text('Bắt đầu với $mode'));
    expect(practice, findsOneWidget);
  }

  Future<void> choose(WidgetTester tester, {required bool correct}) async {
    final house = find.text('House').evaluate().isNotEmpty;
    expect(find.text(house ? 'House' : 'Book'), findsOneWidget);
    final meaning = (house == correct) ? 'Ngôi nhà' : 'Quyển sách';
    final option = cefr ? find.textContaining(meaning) : find.text(meaning);
    if (option.evaluate().isEmpty) {
      // At 320dp with large text, a later actual option may be lazily
      // built only on scroll, not absent from the question.
      await tester.scrollUntilVisible(option, 180,
          scrollable: find.descendant(of: practice,
              matching: find.byType(Scrollable)).first);
    }
    expect(option, findsOneWidget);
    await tap(tester, option);
    await tap(tester, find.text(cefr ? 'Kiểm tra' : 'Nộp đáp án'));
  }

  Finder get finish => find.text(cefr ? 'Xem kết quả' : 'Tổng kết');
  Future<int> today(WidgetTester tester) async =>
      (await tester.runAsync(() => ledger.today()))!.milliseconds;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({'studydeck_word_audio_source_v1': 'device'});
    UserScope.instance.selectForTesting('vocab-time-owner');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('flutter_tts'), (call) async {
      if (call.method == 'getEngines') return ['com.google.android.tts'];
      if (call.method == 'getDefaultEngine') return 'com.google.android.tts';
      return 1;
    });
  });
  tearDown(() {
    UserScope.instance.selectForTesting(null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('flutter_tts'), null);
  });

  for (final kind in VocabularyPracticeKind.values) {
    final width = kind == VocabularyPracticeKind.cefr ? 320.0 : 390.0;
    testWidgets('${kind.name} actual quiz excludes blocked receipt save and score overview',
        (tester) async {
      final clock = _Clock();
      final h = _Harness(kind, clock);
      await h.mount(tester, width);
      await h.open(tester, timeModal: true);
      expect(h.observer.active.value, isTrue);
      final scores = VocabularyPracticeScoreRepository();
      expect(await scores.readHistory(kind), isEmpty);

      await clock.advance(tester, 5);
      await h.choose(tester, correct: false);
      await h.tap(tester, find.text('Tiếp tục'));
      await clock.advance(tester, 5);
      await h.choose(tester, correct: true);

      // Hold the real account storage transaction. The first-round receipt
      // remains pending after the user explicitly reaches the result.
      final entered = Completer<void>();
      final release = Completer<void>();
      final blocked = UserScopedStorage().run(() async {
        entered.complete();
        await release.future;
      });
      try {
        for (var i = 0; i < 40 && !entered.isCompleted; i++) {
          await tester.pump(const Duration(milliseconds: 10));
        }
        expect(entered.isCompleted, isTrue);
        await h.tap(tester, h.finish);
        expect(find.text('Đang lưu điểm lượt đầu...'), findsOneWidget);
        expect(h.observer.active.value, isFalse);
        await clock.advance(tester, 20);
      } finally {
        release.complete();
        await blocked;
      }
      await tester.pumpAndSettle();
      expect(find.text('Đã lưu điểm lượt đầu trên thiết bị.'), findsOneWidget);
      expect(find.textContaining('Từ cần ôn lại'), findsOneWidget);
      // The actual missed-word review content is now ready (not save-only).
      expect(h.observer.active.value, isTrue);
      expect(await h.today(tester), 10000);
      final first = (await scores.readHistory(kind)).single;
      expect(first.total, 2);
      expect(first.correct, 1);
      expect(first.deckId, h.deckId);

      await clock.advance(tester, 5);
      await h.tap(tester, find.text(h.cefr ? 'Luyện lại từ sai' : 'Ôn sai (1)'));
      expect(h.observer.active.value, isTrue);
      await clock.advance(tester, 3);
      await h.choose(tester, correct: true);
      await h.tap(tester, h.finish);
      expect(find.text('Không có từ cần ôn lại.'), findsOneWidget);
      // Only a score overview remains; no question or missed word material.
      expect(h.observer.active.value, isFalse);
      await clock.advance(tester, 15);
      expect(await h.today(tester), 18000);
      final after = (await scores.readHistory(kind)).single;
      expect(after.attemptId, first.attemptId);
      expect(after.correct, 1);
      expect(after.total, 2);
      expect(await FlashcardProgressService().getCardStats(h.deckId), isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets('${kind.name} actual quiz excludes insufficient questions and stale owner',
        (tester) async {
      final clock = _Clock();
      final h = _Harness(kind, clock);
      await h.mount(tester, width);
      await h.open(tester, sparse: true);
      expect(find.textContaining('chưa có đủ'), findsOneWidget);
      expect(h.observer.active.value, isFalse);
      await clock.advance(tester, 20);
      expect(await h.today(tester), 0);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(FlashcardReviewScreen), findsOneWidget);
      expect(h.observer.active.value, isTrue);
      h.router.pop();
      await tester.pumpAndSettle();
      expect(h.observer.active.value, isFalse);

      await h.open(tester);
      expect(h.observer.active.value, isTrue);
      await clock.advance(tester, 10);
      expect(await h.today(tester), 10000);
      UserScope.instance.selectForTesting('vocab-time-other');
      await tester.pumpAndSettle();
      expect(h.observer.active.value, isFalse);
      expect(find.text('Chọn nghĩa tiếng Việt'), findsNothing);
      await clock.advance(tester, 20);
      expect((await StudyTimeLedger(now: () => clock.now).today()).milliseconds, 0);
      expect(await VocabularyPracticeScoreRepository().readHistory(kind), isEmpty);
      UserScope.instance.selectForTesting('vocab-time-owner');
      await tester.pumpAndSettle();
      expect(h.observer.active.value, isFalse);
      expect((await StudyTimeLedger(now: () => clock.now).today()).milliseconds,
          10000);
      expect(await VocabularyPracticeScoreRepository().readHistory(kind), isEmpty);
      expect(tester.takeException(), isNull);
    });
  }
}
