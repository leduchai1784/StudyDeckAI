import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
// Exercise real scoped storage against a failing platform write.
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/app/routes/study_time_tracking.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/skills/writing/data/writing_catalog_repository.dart';
import 'package:studydeck_ai/features/skills/writing/data/writing_task2_completion.dart';
import 'package:studydeck_ai/features/skills/writing/data/writing_translation_repository.dart';
import 'package:studydeck_ai/features/profile/screens/learning_progress_screen.dart';
import 'package:studydeck_ai/features/skills/writing/models/writing_model.dart';
import 'package:studydeck_ai/features/skills/writing/screens/writing_practice_screen.dart';
import 'package:studydeck_ai/features/skills/writing/screens/writing_tests_list_screen.dart';

const _owner = 'cloud-task2-owner-a';
const _receiptKey = 'writing.cloud_task2_completion.v1';
const _id = 'cloud-task2-fixture';
const _title = 'Cloud Task 2 fixture';

Map<String, dynamic> _prompt(String sourceText) => {
      'id': _id,
      'taskType': 'task2',
      'category': 'opinion',
      'categoryLabel': 'Opinion',
      'title': _title,
      'promptText': sourceText,
      'minWords': 250,
      'timeMinutes': 40,
      'sampleEssayBand8': '',
      'usefulVocab': [],
    };

Future<List<dynamic>> _receipts() async {
  final storage = UserScopedStorage();
  return storage.run(() async {
    final prefs = await storage.open();
    final raw = prefs.getString(_receiptKey);
    return raw == null ? <dynamic>[] : jsonDecode(raw) as List<dynamic>;
  });
}

class _FailFirstCompletionWrite extends InMemorySharedPreferencesStore {
  _FailFirstCompletionWrite() : super.empty();
  int writes = 0;

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    if (key.contains('private:v1')) {
      writes++;
      if (writes == 1) throw StateError('Storage unavailable');
    }
    return super.setValue(valueType, key, value);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  var sourceText = 'Discuss education in cities.';
  var offline = false;
  var releaseReady = true;
  var providerRequests = 0;
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://writing-task2-fixture.invalid',
      publishableKey: 'test-public',
      authOptions: const FlutterAuthClientOptions(
          autoRefreshToken: false, detectSessionInUri: false),
      httpClient: MockClient((request) async {
        if (request.url.path.contains('/functions/')) {
          providerRequests++;
          return http.Response('{}', 503, request: request);
        }
        if (offline) {
          return http.Response('{"message":"offline"}', 503,
              request: request, headers: {'content-type': 'application/json'});
        }
        final payload = _prompt(sourceText);
        final Object body;
        if (request.url.path.endsWith('/courses')) {
          body = [{
            'id': 'course-fixture',
            'description': jsonEncode({
              'format': 'studydeck.catalog.release.v1',
              'state': releaseReady ? 'ready' : 'revoked',
              'usage': 'reference_study',
              'lesson_count': 1,
            }),
          }];
        } else if (request.url.path.endsWith('/lessons')) {
          body = [{
            'id': 'row-fixture',
            'order_index': 0,
            'content': jsonEncode({
              'format': 'studydeck.catalog.lesson.v1',
              'kind': 'writing_prompts',
              'external_id': _id,
              'payload': payload,
            }),
          }];
        } else {
          return http.Response('{}', 404, request: request);
        }
        return http.Response(jsonEncode(body), 200, request: request,
            headers: {'content-type': 'application/json'});
      }),
    );
  });
  tearDownAll(() => Supabase.instance.dispose());
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting(_owner);
    offline = false;
    releaseReady = true;
    sourceText = 'Discuss education in cities.';
    providerRequests = 0;
    WritingCatalogRepository.instance.clearCache();
  });
  tearDown(() {
    UserScope.instance.selectForTesting(null);
    WritingCatalogRepository.instance.clearCache();
  });

  Future<void> mount(WidgetTester t, Widget child, double width) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = Size(width, width == 320 ? 640 : 844);
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      theme: width == 390 ? AppTheme.darkTheme : AppTheme.lightTheme,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
            textScaler: const TextScaler.linear(1.5)),
        child: child!,
      ),
      home: child,
    ));
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, String label) async {
    final finder = find.text(label);
    await t.ensureVisible(finder);
    await t.pumpAndSettle();
    await t.tap(finder);
    await t.pumpAndSettle();
  }

  Future<void> enter(WidgetTester t, String value) async {
    final editor = find.byType(TextField);
    await t.ensureVisible(editor);
    await t.enterText(editor, value);
    t.testTextInput.hide();
    await t.pumpAndSettle();
  }

  final essay = List.filled(250, 'English').join(' ');


  for (final width in [320.0, 390.0]) {
    testWidgets('Profile shows exact current Task 2 coverage and distinct translation at $width',
        (t) async {
      final owner = UserScope.instance.capture();
      final writing = WritingTask2CompletionRepository(lease: owner);
      await t.runAsync(() async {
        await WritingTranslationRepository.instance
            .markSentenceCompleted('profile-translation-fixture', 0);
        await writing.confirm(WritingPrompt.fromJson(_prompt(sourceText)), essay: essay);
      });

      Future<Finder> profile({required String key}) async {
        // Real Profile progress repository (no precomputed coverage snapshot).
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = Size(width, 844);
        await t.pumpWidget(MaterialApp(
          theme: width == 390 ? AppTheme.darkTheme : AppTheme.lightTheme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.5)),
            child: child!,
          ),
          home: LearningProgressScreen(key: ValueKey(key)),
        ));
        final row = find.byKey(const ValueKey('learning-progress-Writing'));
        final elapsed = Stopwatch()..start();
        while (row.evaluate().isEmpty &&
            elapsed.elapsed < const Duration(seconds: 8)) {
          await t.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 25)));
          await t.pump(const Duration(milliseconds: 100));
        }
        expect(row, findsOneWidget);
        await t.ensureVisible(row);
        await t.pumpAndSettle();
        return row;
      }

      addTearDown(t.view.reset);
      var row = await profile(key: 'confirmed');
      expect(find.descendant(of: row, matching: find.text(
          '1/1 đề Task 2 đã xác nhận hoàn thành')), findsOneWidget);
      expect(find.descendant(of: row, matching: find.text('100%')), findsOneWidget);
      final translation = find.byKey(
          const ValueKey('learning-progress-Luyện dịch câu'));
      await t.ensureVisible(translation);
      await t.pumpAndSettle();
      expect(find.descendant(of: translation, matching: find.text(
          '1 câu hoàn thành · Chưa xác định tổng')), findsOneWidget);
      expect(await t.runAsync(_receipts), hasLength(1));

      sourceText = 'Revised current prompt.';
      row = await profile(key: 'revised');
      expect(find.descendant(of: row, matching: find.text(
          '0/1 đề Task 2 đã xác nhận hoàn thành')), findsOneWidget);
      expect(await t.runAsync(_receipts), hasLength(1));

      releaseReady = false;
      row = await profile(key: 'revoked');
      expect(find.descendant(of: row, matching: find.text('Chưa đọc được dữ liệu')),
          findsOneWidget);
      expect(find.descendant(of: row, matching: find.text('0%')), findsNothing);
      expect(await t.runAsync(_receipts), hasLength(1));
      expect(providerRequests, 0);
      expect(t.takeException(), isNull);
    });
  }

  for (final width in [320.0, 390.0]) {
    testWidgets('Published Task 2 completion requires genuine words and remains first receipt at $width', (t) async {
      await mount(t, const WritingTestsListScreen(), width);
      expect(find.text(_title), findsOneWidget);
      await tap(t, 'Vào viết bài');
      expect(find.byType(WritingPracticeScreen), findsOneWidget);
      await enter(t, List.filled(260, '!...').join(' '));
      await tap(t, 'Nộp bài');
      expect(find.text('Xác nhận hoàn thành'), findsNothing);
      expect(await _receipts(), isEmpty);
      await tap(t, 'Sửa bài');
      await enter(t, essay);
      await tap(t, 'Nộp bài');
      expect(find.text('Xác nhận hoàn thành'), findsOneWidget);
      await tap(t, 'Xác nhận hoàn thành');
      expect(find.byType(WritingPracticeScreen), findsOneWidget);
      final first = (await _receipts()).single as Map<String, dynamic>;
      expect(first.keys.toSet(), {
        'origin', 'promptId', 'contentFingerprint', 'confirmedAt',
      });
      expect(first['origin'], 'cloud_task2_local_completion_v1');
      expect(first['promptId'], _id);
      expect(first['contentFingerprint'], matches(RegExp(r'^[a-f0-9]{64}$')));
      expect(DateTime.parse(first['confirmedAt'] as String).isUtc, isTrue);
      expect(jsonEncode(first), isNot(contains(essay)));
      await t.pump(const Duration(seconds: 5));
      await tap(t, 'Sửa bản nháp');
      await tap(t, 'Xem lại bài viết');
      expect(find.text('Xác nhận hoàn thành'), findsNothing);
      expect(find.textContaining('Đề này đã có xác nhận hoàn thành'), findsOneWidget);
      await tap(t, 'Sửa bài');
      expect(await _receipts(), [first]);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      await tap(t, 'Rời bài');
      expect(find.text('Đã xác nhận trên thiết bị'), findsOneWidget);
      UserScope.instance.selectForTesting('cloud-task2-owner-b');
      await t.pumpAndSettle();
      expect(find.text('Đã xác nhận trên thiết bị'), findsNothing);
      UserScope.instance.selectForTesting(_owner);
      await t.pumpAndSettle();
      expect(find.text('Đã xác nhận trên thiết bị'), findsOneWidget);
      expect(await _receipts(), [first]);
      expect(providerRequests, 0);
      expect(find.textContaining('Ước tính'), findsNothing);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    });
    testWidgets('Task 2 stale owner cannot confirm previous account at $width', (t) async {
      await mount(t, const WritingTestsListScreen(), width);
      await tap(t, 'Vào viết bài');
      await enter(t, essay);
      await tap(t, 'Nộp bài');
      final confirm = t.widget<FilledButton>(
          find.widgetWithText(FilledButton, 'Xác nhận hoàn thành')).onPressed!;
      UserScope.instance.selectForTesting('cloud-task2-owner-b');
      confirm();
      await t.pumpAndSettle();
      expect(await _receipts(), isEmpty);
      UserScope.instance.selectForTesting(_owner);
      await t.pumpAndSettle();
      expect(await _receipts(), isEmpty);
      expect(providerRequests, 0);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    });
  }

  for (final width in [320.0, 390.0]) {
    testWidgets('Task 2 confirmed summary stops time and lets user edit or reopen at $width',
        (t) async {
      final draft = List.filled(253, 'English').join(' ');
      final timer = find.byKey(const ValueKey('writing-elapsed-time'));
      final status = find.byKey(const ValueKey('writing-task2-confirmed'));
      final editor = find.byType(TextField);
      bool active() => t.widget<StudyTimeRoutePhase>(
          find.descendant(of: find.byType(WritingPracticeScreen),
              matching: find.byType(StudyTimeRoutePhase))).active;
      await mount(t, const WritingTestsListScreen(), width);
      await tap(t, 'Vào viết bài');
      await enter(t, draft);
      expect(active(), isTrue);
      await t.pump(const Duration(seconds: 3));
      expect(timer, findsOneWidget);
      final staleSubmit = t.widget<ElevatedButton>(
          find.widgetWithText(ElevatedButton, 'Nộp bài')).onPressed!;
      await tap(t, 'Nộp bài');
      await tap(t, 'Xác nhận hoàn thành');
      final first = (await _receipts()).single;
      expect(active(), isFalse,
          reason: 'A confirmed receipt must not leave the live editor measuring study.');
      expect(timer, findsNothing);
      expect(find.text('Nộp bài'), findsNothing);
      expect(status, findsOneWidget);
      expect(find.text('Đã xác nhận hoàn thành'), findsOneWidget);
      expect(find.text('Bản nháp hiện tại · 253 từ'), findsOneWidget);
      expect(find.textContaining('không phải điểm IELTS'), findsOneWidget);
      expect(editor, findsNothing);
      expect(t.testTextInput.isVisible, isFalse);
      staleSubmit();
      await t.pump(const Duration(seconds: 5));
      expect(active(), isFalse);
      expect(timer, findsNothing);
      expect(find.text('Xác nhận hoàn thành'), findsNothing);
      expect(await _receipts(), [first]);

      await tap(t, 'Sửa bản nháp');
      expect(active(), isTrue);
      expect(timer, findsOneWidget);
      expect(t.widget<TextField>(editor).controller!.text, draft);
      expect(find.textContaining('Xác nhận trước đó không thay đổi'), findsOneWidget);
      final updated = '$draft revised';
      await t.ensureVisible(editor);
      await t.enterText(editor, updated);
      await t.pumpAndSettle();
      expect(t.testTextInput.isVisible, isTrue);
      await t.pump(const Duration(seconds: 2));
      expect(t.widget<Text>(timer).data, isNot('00:00'));
      t.testTextInput.hide();
      await t.pumpAndSettle();
      await tap(t, 'Xem lại bài viết');
      expect(find.text('Xác nhận hoàn thành'), findsNothing);
      await tap(t, 'Sửa bài');
      await tap(t, 'Dừng chỉnh sửa');
      expect(active(), isFalse);
      expect(timer, findsNothing);
      expect(editor, findsNothing);
      expect(find.text('Bản nháp hiện tại · 254 từ'), findsOneWidget);
      expect(await _receipts(), [first]);

      // Back/primary CTA both preserve the pre-existing draft-loss warning.
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.text('Rời bài viết?'), findsOneWidget);
      await tap(t, 'Viết tiếp');
      expect(status, findsOneWidget);
      await tap(t, 'Về danh sách đề');
      expect(find.text('Rời bài viết?'), findsOneWidget);
      await tap(t, 'Rời bài');
      expect(find.text('Đã xác nhận trên thiết bị'), findsOneWidget);
      await tap(t, 'Xem lại');
      expect(status, findsOneWidget);
      expect(active(), isFalse);
      expect(timer, findsNothing);
      expect(find.text('Bản nháp hiện tại · 254 từ'), findsOneWidget);
      // A new catalog session has no saved essay, only the same receipt.
      await t.pumpWidget(const SizedBox());
      await mount(t, const WritingTestsListScreen(), width);
      await tap(t, 'Xem lại');
      expect(status, findsOneWidget);
      expect(find.text('Không có bản nháp trong phiên này.'), findsOneWidget);
      expect(active(), isFalse);
      expect(editor, findsNothing);
      expect(await _receipts(), [first]);
      expect(providerRequests, 0);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    });
  }

  testWidgets('confirmed Task 2 leave warning is single-shot and reopens after cancel',
      (t) async {
    await mount(t, const WritingTestsListScreen(), 390);
    await tap(t, 'Vào viết bài');
    await enter(t, essay);
    await tap(t, 'Nộp bài');
    await tap(t, 'Xác nhận hoàn thành');
    await t.pump(const Duration(seconds: 5));
    final first = (await _receipts()).single;
    final leave = find.widgetWithText(FilledButton, 'Về danh sách đề');
    final callback = t.widget<FilledButton>(leave).onPressed!;
    callback();
    callback();
    await t.pumpAndSettle();
    expect(find.byType(AlertDialog, skipOffstage: false), findsOneWidget);
    final cancel = t.widget<TextButton>(
        find.widgetWithText(TextButton, 'Viết tiếp')).onPressed!;
    cancel();
    cancel();
    await t.pumpAndSettle();
    expect(find.byType(AlertDialog, skipOffstage: false), findsNothing);
    expect(find.byType(WritingPracticeScreen), findsOneWidget);

    await tap(t, 'Về danh sách đề');
    expect(find.byType(AlertDialog, skipOffstage: false), findsOneWidget);
    final confirm = t.widget<TextButton>(
        find.widgetWithText(TextButton, 'Rời bài')).onPressed!;
    confirm();
    confirm();
    await t.pumpAndSettle();
    expect(find.byType(AlertDialog, skipOffstage: false), findsNothing);
    expect(find.byType(WritingPracticeScreen), findsNothing);
    expect(find.text('Đã xác nhận trên thiết bị'), findsOneWidget);
    expect(await _receipts(), [first]);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });

  for (final change in ['prompt', 'release']) {
    testWidgets('Task 2 cannot confirm a $change changed after review was opened', (t) async {
      try {
        await mount(t, const WritingTestsListScreen(), 390);
        await tap(t, 'Vào viết bài');
        await enter(t, essay);
        await tap(t, 'Nộp bài');
        expect(find.text('Xác nhận hoàn thành'), findsOneWidget);
        // The screen's initial catalog cache still holds the old source. A fresh
        // confirmation-time lookup must detect the authoritative change.
        if (change == 'prompt') {
          sourceText = 'A revised published prompt.';
        } else {
          releaseReady = false;
        }
        await tap(t, 'Xác nhận hoàn thành');
        expect(await _receipts(), isEmpty);
        expect(find.textContaining('Chưa xác minh được học liệu hiện tại'), findsOneWidget);
        expect(t.widget<TextField>(find.byType(TextField)).controller!.text, essay);
        expect(find.byType(WritingPracticeScreen), findsOneWidget);
        expect(providerRequests, 0);
        await t.pump(const Duration(seconds: 5));
        await tap(t, 'Nộp bài');
        expect(find.text('Xem lại bài viết'), findsOneWidget);
        expect(find.text('Xác nhận hoàn thành'), findsNothing);
        expect(t.takeException(), isNull);
      } finally {
        await t.pumpWidget(const SizedBox());
        await t.pumpAndSettle();
      }
    });
  }

  testWidgets('Task 2 failed local save keeps draft and does not claim completion until retry', (t) async {
    final original = SharedPreferencesStorePlatform.instance;
    final store = _FailFirstCompletionWrite();
    SharedPreferencesStorePlatform.instance = store;
    addTearDown(() => SharedPreferencesStorePlatform.instance = original);
    await mount(t, const WritingTestsListScreen(), 390);
    await tap(t, 'Vào viết bài');
    await enter(t, essay);
    await tap(t, 'Nộp bài');
    await tap(t, 'Xác nhận hoàn thành');
    expect(store.writes, 1);
    expect(await _receipts(), isEmpty);
    expect(find.textContaining('Chưa lưu được xác nhận hoàn thành'), findsOneWidget);
    expect(t.widget<TextField>(find.byType(TextField)).controller!.text, essay);
    await t.pump(const Duration(seconds: 5));
    await tap(t, 'Nộp bài');
    await tap(t, 'Xác nhận hoàn thành');
    expect(store.writes, 2);
    expect(await _receipts(), hasLength(1));
    expect(providerRequests, 0);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('Forged route with matching ID but different prompt cannot confirm', (t) async {
    await mount(t, WritingPracticeScreen(
        prompt: WritingPrompt.fromJson(_prompt('Different prompt.')),
        initialDraft: essay), 390);
    await tap(t, 'Nộp bài');
    expect(find.text('Xác nhận hoàn thành'), findsNothing);
    expect(await _receipts(), isEmpty);
    expect(providerRequests, 0);
    await t.pumpWidget(const SizedBox());
  });
  testWidgets('Offline unattested Task 2 cannot confirm', (t) async {
    offline = true;
    await mount(t, WritingPracticeScreen(
        prompt: WritingPrompt.fromJson(_prompt(sourceText)),
        initialDraft: essay), 390);
    await tap(t, 'Nộp bài');
    // Local review opens even though real SDK retries are still pending.
    expect(find.text('Xem lại bài viết'), findsOneWidget);
    expect(find.text('Sửa bài'), findsOneWidget);
    expect(find.text('Xác nhận hoàn thành'), findsNothing);
    // Drain the real PostgREST retry delays against the mock 503 fixture;
    // do not replace the failing source with an eligible fallback.
    for (var i = 0; i < 4; i++) {
      await t.pump(const Duration(seconds: 4));
    }
    await t.pumpAndSettle();
    expect(find.text('Xem lại bài viết'), findsOneWidget);
    expect(find.text('Xác nhận hoàn thành'), findsNothing);
    expect(await _receipts(), isEmpty);
    expect(providerRequests, 0);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });
}
