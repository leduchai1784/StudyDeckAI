import '../support/open_profile_more.dart';
import 'package:studydeck_ai/features/learning/screens/course_list_screen.dart';

import 'dart:convert';
import 'dart:async';

import 'catalog_fixture.dart' show publicCatalogContent;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/shared/widgets/learn_hub.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/grammar/data/grammar_lessons_repository.dart';
import 'package:studydeck_ai/services/cloud_learning_catalog.dart';
import 'package:studydeck_ai/services/grammar_study_checkpoint_repository.dart';
import 'package:studydeck_ai/services/grammar_score_repository.dart';
import 'package:studydeck_ai/services/grammar_original_receipts.dart';
import 'package:studydeck_ai/services/skill_evidence_service.dart';
import 'package:studydeck_ai/features/profile/screens/material_roadmap_screen.dart';
import 'package:studydeck_ai/services/material_progress_repository.dart';
import 'package:studydeck_ai/models/material_progress.dart';
import 'package:studydeck_ai/models/roadmap_section_progress.dart';
import 'package:studydeck_ai/services/survey_service.dart';
import 'package:studydeck_ai/services/study_time_service.dart';

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:studydeck_ai/features/grammar/screens/grammar_lesson_detail_screen.dart';
import 'package:studydeck_ai/features/grammar/widgets/grammar_answer_option.dart';
import 'package:studydeck_ai/services/roadmap_progress_service.dart';

class _FailGrammarReceiptOnce extends InMemorySharedPreferencesStore {
  _FailGrammarReceiptOnce({required this.throwOnFailure}) : super.empty();
  final bool throwOnFailure;
  final receiptWrites = <String>[];

  @override
  Future<bool> setValue(String type, String key, Object value) async {
    if (key.startsWith('flutter.user:') && value is String) {
      final envelope = jsonDecode(value);
      final receipt = (envelope['values'] as Map?)?[GrammarScoreRepository.key];
      if (receipt is String) {
        receiptWrites.add(receipt);
        if (receiptWrites.length == 1) {
          if (throwOnFailure) throw StateError('Fixture receipt write failed');
          return false;
        }
      }
    }
    return super.setValue(type, key, value);
  }
}

class _FailGrammarCompletionOnce extends InMemorySharedPreferencesStore {
  _FailGrammarCompletionOnce({required this.throwOnFailure}) : super.empty();
  final bool throwOnFailure;
  int completionWrites = 0;

  @override
  Future<bool> setValue(String type, String key, Object value) async {
    if (key.startsWith('flutter.user:') && value is String) {
      final values = (jsonDecode(value) as Map)['values'] as Map;
      final completed = values['studydeck_all_completed_lessons_v1'];
      if (completed is List && completed.contains('grm_test')) {
        completionWrites++;
        if (completionWrites == 1) {
          if (throwOnFailure) throw StateError('Fixture completion write failed');
          return false;
        }
      }
    }
    return super.setValue(type, key, value);
  }
}

class _RejectGrammarSubmissionDraft extends InMemorySharedPreferencesStore {
  _RejectGrammarSubmissionDraft({
    required this.lessonId,
    required this.sectionId,
    required this.afterBegin,
  }) : super.empty();
  final String lessonId, sectionId;
  final bool afterBegin;
  bool rejecting = true;
  final rejectedKeys = <String>[];

  @override
  Future<bool> setValue(String type, String key, Object value) async {
    if (rejecting && key.startsWith('flutter.user:') && value is String) {
      final values = (jsonDecode(value) as Map)['values'] as Map;
      final raw = values[GrammarStudyCheckpointRepository.draftKey(lessonId)];
      if (raw is String) {
        final section = (jsonDecode(raw) as Map)[sectionId];
        if (section is Map && section['submissionKey'] is String &&
            (section['attemptId'] is String) == afterBegin) {
          rejectedKeys.add(section['submissionKey'] as String);
          if (afterBegin) throw StateError('Fixture attempt checkpoint rejected');
          return false;
        }
      }
    }
    return super.setValue(type, key, value);
  }
}

class _TimeboxPlanRepo extends MaterialProgressRepository {
  _TimeboxPlanRepo(this.dueCards) : super(loadIpa: false);
  final int dueCards;
  @override
  Future<MaterialProgressSnapshot> load() async => MaterialProgressSnapshot(
      modules: const [MaterialModuleProgress(MaterialModule.grammar, [])],
      dueCards: dueCards, reviewedToday: 0, completedDecks: 0);

  @override
  Future<RoadmapProgressSnapshot> loadRoadmapProgress() async =>
      RoadmapProgressSnapshot({});
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  var offline = false, failReview = false, allCorrect = false;
  var zeroCorrect = false;
  var failSubmit = false, mismatchBegin = false;
  Completer<void>? submitGate;
  Completer<void>? releaseCheckGate;
  var releaseTransportFails = false;
  var nounsReleased = false, nounsMismatch = false;
  String? nounWrongQuestionId;
  var remainingReleased = false, remainingMismatch = false;
  final remainingSubmitted = <String, Map<String, dynamic>>{};
  const nounAttempt = '10000000-0000-0000-0000-000000000003';
  final beginRequests = <Map<String, dynamic>>[];
  var testCase = 0;
  var owner = 'navigation-owner';
  final calls = <String>[];
  const captureKey = ValueKey('audit-capture');
  final topics = <String, List<Map<String, dynamic>>>{
    'grammar': [
      {
        'id': 'grm_empty',
        'slug': 'grammar-empty',
        'title': 'Mục lý thuyết',
        'titleEn': 'Theory only',
        'titleVi': 'Mục lý thuyết',
        'category': 'reference',
        'partNumber': 1,
        'questionCount': 0,
        'theorySections': [],
        'questions': [],
        'subtopics': [
          {
            'id': 'theory-only',
            'title': 'Lý thuyết',
            'orderIndex': 0,
            'theoryContent': ['Không có bài tập.'],
            'questions': [],
          },
        ],
      },
      {
        'id': 'grm_test',
        'slug': 'g-test',
        'title': 'So sánh hơn',
        'titleEn': 'Comparative adjectives',
        'titleVi': 'So sánh hơn',
        'category': 'reference',
        'partNumber': 1,
        'questionCount': 3,
        'durationMinutes': 120,
        'theorySections': [],
        'questions': [],
        'subtopics': [
          {
            'id': 'test-sub',
            'title': 'So sánh hai địa điểm',
            'orderIndex': 0,
            'theoryContent': ['Dùng than để nối hai đối tượng.'],
            'theoryTables': [],
            'questions': [
              {
                'id': 'q1',
                'questionText':
                    'The library is ___ on Tuesdays than on Saturdays.',
                'options': ['quieter', 'quietest', 'more quieter', 'quiet'],
                'correctIndex': 0,
              },
              {
                'id': 'q2',
                'questionText': 'The new library is ___ than the old one.',
                'options': [
                  'moderner',
                  'more modern',
                  'most modern',
                  'modernest',
                ],
                'correctIndex': 1,
              },
              {
                'id': 'q3',
                'questionText': 'The path in East Park is longer ___ the path in Hill Park.',
                'options': ['then', 'as', 'than', 'that'],
                'correctIndex': 2,
              },
            ],
          },
        ],
      },
    ],
  };
  final basic = topics['grammar']!.last;
  final first = (basic['subtopics'] as List).first as Map<String, dynamic>;
  final originalQuestions = first['questions'] as List;
  topics['grammar']!.add({
    ...basic,
    'id': 'grm_multiple_sections',
    'slug': 'g-multiple',
    'title': 'Ngữ pháp nhiều phần',
    'titleVi': 'Ngữ pháp nhiều phần',
    'titleEn': 'Grammar practice sections',
    'questionCount': 5,
    'subtopics': [
      {
        ...first,
        'id': 'progress-first',
        'title': 'Phần luyện thứ nhất',
        'theoryTables': [
          {
            'heading': 'Bảng kiểm tra nguồn',
            'headers': ['Cột đầu', 'Cột cuối'],
            'rows': [['Ô đầu nguồn', 'Ô cuối nguồn']],
          },
        ],
        'examTips': ['Mẹo nguồn cuối'],
        'theoryRows': [
          for (final count in [1, 2, 3])
            {'title': 'Quy tắc $count', 'example': 'Ví dụ số $count'},
        ],
      },
      {
        'id': 'progress-second',
        'title': 'Phần luyện thứ hai',
        'orderIndex': 1,
        'theoryContent': ['Nội dung phần hai.'],
        'questions': [
          for (final (index, question) in originalQuestions.take(2).indexed)
            {...(question as Map<String, dynamic>), 'id': 'progress-q$index'},
        ],
      },
    ],
  });

  // Actual authorized, pinned source; the HTTP transport remains a local
  // fixture, not evidence that the secure production release is enabled.
  final sourceLessons = (jsonDecode(File('assets/data/grammar_lessons.json')
          .readAsStringSync()) as List).cast<Map<String, dynamic>>();
  final nouns = sourceLessons.singleWhere((row) => row['id'] == 'grm_02_nouns');
  final nounSections = (nouns['subtopics'] as List).cast<Map<String, dynamic>>();
  final nounQuestions =
      (nounSections.first['questions'] as List).cast<Map<String, dynamic>>();
  String expectedNounAnswer(Map<String, dynamic> question) {
    final correct = question['correctIndex'] as int;
    return question['id'] == nounWrongQuestionId
        ? (correct == 0 ? 1 : 0).toString()
        : correct.toString();
  }
  topics['grammar']!.add(nouns);
  final remainingLessons = {
    for(final id in ['grm_01_word_forms', 'b11_prepositions'])
      id: sourceLessons.singleWhere((l) => l['id'] == id),
  };
  topics['grammar']!.addAll(remainingLessons.values);
  final remainingSections = {
    for(final entry in remainingLessons.entries)
      entry.key: (entry.value['subtopics'] as List).first as Map<String, dynamic>,
  };
  final remainingQuestions = {
    for(final entry in remainingSections.entries)
      entry.key: (entry.value['questions'] as List).cast<Map<String, dynamic>>(),
  };
  const remainingAttemptIds = {
    'grm_01_word_forms': '10000000-0000-0000-0000-000000000004',
    'b11_prepositions': '10000000-0000-0000-0000-000000000005',
  };

  setUpAll(() async {
    // Synthetic preview inventory matches the existing production namespaces;
    // these counts are test fixtures, never claims about the real catalog.
    SharedPreferences.setMockInitialValues({});
    // Match app startup: initialize the shared draft future outside widget fake time.
    await SurveyService().loadSurveyData();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('flutter_tts'),
          (_) async => 1,
        );
    await Supabase.initialize(
      url: 'https://catalog.invalid',
      publishableKey: 'test-public',
      authOptions: const FlutterAuthClientOptions(
        autoRefreshToken: false,
        detectSessionInUri: false,
      ),
      httpClient: MockClient((request) async {
        expect(
          request.method == 'GET' ||
              request.url.path == '/auth/v1/logout' ||
              request.url.path.contains('/rpc/'),
          isTrue,
        );
        calls.add(request.url.path);
        Object result = [];
        if (offline) {
          return http.Response(
            '{"message":"Simulated unavailable Cloud transport"}',
            400,
            request: request,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.url.path == '/auth/v1/user') {
          result = {
            'id': owner,
            'aud': 'authenticated',
            'role': 'authenticated',
            'email': 'navigation@example.test',
            'created_at': '2026-01-01T00:00:00Z',
            'app_metadata': {},
            'user_metadata': {'full_name': 'Test learner'},
          };
        } else if (request.url.path.endsWith('/rpc/get_grammar_remaining_section')) {
          await releaseCheckGate?.future;
          if (releaseTransportFails) {
            return http.Response('{"code":"08006","message":"Fixture transport failure"}', 503,
                request: request, headers: {'content-type': 'application/json'});
          }
          if (!remainingReleased) {
            return http.Response('{"code":"42501","message":"Release unavailable"}', 403,
                request: request, headers: {'content-type': 'application/json'});
          }
          final body = jsonDecode(request.body) as Map;
          final section = remainingSections[body['p_external']]!;
          expect(body['p_section'], section['id']);
          final projection = publicCatalogContent(section) as Map;
          if (remainingMismatch) {
            final question = (projection['questions'] as List).first as Map;
            question['questionText'] = 'Mismatched fixture revision';
          }
          result = projection;
        } else if (request.url.path.endsWith('/rpc/begin_grammar_remaining_attempt')) {
          final body = jsonDecode(request.body) as Map;
          final external = body['p_external'] as String;
          expect(body['p_section'], remainingSections[external]!['id']);
          expect(body['p_submission_key'], isA<String>());
          beginRequests.add(Map<String, dynamic>.from(body));
          result = {
            'attempt_id': remainingAttemptIds[external],
            'total_questions': remainingQuestions[external]!.length,
          };
        } else if (request.url.path.endsWith('/rpc/submit_grammar_remaining_answers')) {
          final body = jsonDecode(request.body) as Map;
          final attempt = body['p_attempt_id'] as String;
          final external = remainingAttemptIds.entries.singleWhere((x) => x.value == attempt).key;
          final questions = remainingQuestions[external]!;
          final submitted = Map<String, dynamic>.from(body['p_answers'] as Map);
          expect(submitted.length, questions.length);
          expect(questions.every((q) => submitted.containsKey(q['id'])), isTrue);
          remainingSubmitted[attempt] = submitted;
          result = {
            'result_id': attempt,
            'score': questions.where((q) => submitted[q['id']] == q['correctIndex'].toString()).length,
            'total_questions': questions.length,
            'band_score': null,
            'score_origin': 'server_exact_v1',
          };
        } else if (request.url.path.endsWith('/rpc/get_grammar_remaining_review')) {
          if (failReview) {
            return http.Response('{"message":"review unavailable"}', 503,
                request: request, headers: {'content-type': 'application/json'});
          }
          final body = jsonDecode(request.body) as Map;
          final attempt = body['p_attempt_id'] as String;
          final external = remainingAttemptIds.entries.singleWhere((x) => x.value == attempt).key;
          final questions = remainingQuestions[external]!;
          result = {
            'attempt_id': attempt,
            'transcripts': {},
            'submitted_answers': remainingSubmitted[attempt],
            'questions': {
              for (final q in questions)
                q['id'] as String: {
                  'answer': q['correctIndex'].toString(),
                  'explanation': q['explanation'],
                },
            },
          };
        } else if (request.url.path.endsWith('/rpc/get_grammar_nouns_section')) {
          await releaseCheckGate?.future;
          if (releaseTransportFails) {
            return http.Response('{"code":"08006","message":"Fixture transport failure"}', 503,
                request: request, headers: {'content-type': 'application/json'});
          }
          if (!nounsReleased) {
            return http.Response('{"code":"42501","message":"Release unavailable"}', 403,
                request: request, headers: {'content-type': 'application/json'});
          }
          final body = jsonDecode(request.body) as Map;
          final section = nounSections.singleWhere((s) => s['id'] == body['p_section']);
          final projection = publicCatalogContent(section) as Map;
          if (nounsMismatch) {
            final question = (projection['questions'] as List).first as Map;
            question['questionText'] = 'Changed fixture question';
          }
          result = projection;
        } else if (request.url.path.endsWith('/rpc/begin_grammar_nouns_attempt')) {
          final body = jsonDecode(request.body) as Map;
          expect(body['p_section'], nounSections.first['id']);
          expect(body['p_submission_key'], isA<String>());
          beginRequests.add(Map<String, dynamic>.from(body));
          result = {'attempt_id': nounAttempt, 'total_questions': nounQuestions.length};
        } else if (request.url.path.endsWith('/rpc/submit_grammar_nouns_answers')) {
          final body = jsonDecode(request.body) as Map;
          expect(body['p_attempt_id'], nounAttempt);
          final submitted = body['p_answers'] as Map;
          expect(submitted.length, nounQuestions.length);
          expect(nounQuestions.every((q) => submitted[q['id']] == expectedNounAnswer(q)), isTrue);
          await submitGate?.future;
          result = {
            'result_id': nounAttempt,
            'score': nounQuestions.where((q) =>
                submitted[q['id']] == q['correctIndex'].toString()).length,
            'total_questions': nounQuestions.length,
            'band_score': null,
            'score_origin': 'server_exact_v1',
          };
        } else if (request.url.path.endsWith('/rpc/get_grammar_nouns_review')) {
          if (failReview) {
            return http.Response('{"message":"review unavailable"}', 503,
                request: request, headers: {'content-type': 'application/json'});
          }
          result = {
            'attempt_id': nounAttempt,
            'transcripts': {},
            'submitted_answers': {for (final q in nounQuestions) q['id'] as String: expectedNounAnswer(q)},
            'questions': {
              for (final q in nounQuestions)
                q['id'] as String: {
                  'answer': q['correctIndex'].toString(),
                  'explanation': q['explanation'],
                },
            },
          };
        } else if (request.url.path.endsWith('/rpc/begin_assessment_attempt')) {
          beginRequests.add(Map<String, dynamic>.from(jsonDecode(request.body) as Map));
          result = mismatchBegin ? 'attempt-other' : 'attempt-fixture';
        } else if (request.url.path.endsWith(
          '/rpc/submit_assessment_answers',
        )) {
          if (failSubmit) {
            return http.Response('{"message":"fixture submit unavailable"}', 503,
                request: request, headers: {'content-type': 'application/json'});
          }
          final requestJson = jsonDecode(request.body) as Map;
          expect(requestJson['p_answers'], {
            'q1': allCorrect ? '0' : '2',
            'q2': zeroCorrect ? '0' : '1',
            'q3': zeroCorrect ? '0' : '2',
          });
          await submitGate?.future;
          result = {
            'result_id': 'attempt-fixture',
            'score': zeroCorrect ? 0 : allCorrect ? 3 : 2,
            'total_questions': 3,
            'band_score': null,
            'score_origin': 'server_exact_v1',
          };
        } else if (request.url.path.endsWith('/rpc/get_assessment_review')) {
          if (failReview) {
            return http.Response(
              '{"message":"fixture review unavailable"}',
              400,
              request: request,
              headers: {'content-type': 'application/json'},
            );
          }
          result = {
            'attempt_id': 'attempt-fixture',
            'transcripts': {},
            'submitted_answers': {
              'q1': allCorrect ? '0' : '2',
              'q2': zeroCorrect ? '0' : '1',
              'q3': zeroCorrect ? '0' : '2',
            },
            'questions': {
              'q1': {'answer': '0', 'explanation': 'Dùng quieter than.'},
              'q2': {'answer': '1', 'explanation': 'Dùng more modern than.'},
              'q3': {'answer': '2', 'explanation': 'Dùng longer than.'},
            },
          };
        } else if (request.url.path.endsWith('/courses')) {
          final ns = request.url.queryParameters['topic']!.split('.').last;
          result = [
            {
              'id': ns,
              'description': jsonEncode({
                'format': 'studydeck.catalog.release.v1',
                'state': ns.startsWith('expanded_')
                    ? 'pending_review'
                    : 'ready',
                'lesson_count': topics[ns]!.length,
              }),
            },
          ];
        } else if (request.url.path.endsWith('/rpc/get_catalog_lessons') ||
            request.url.path.endsWith('/lessons')) {
          final isGet = request.method == 'GET';
          final params = isGet
              ? request.url.queryParameters
              : jsonDecode(request.body) as Map<String, dynamic>;
          final ns = isGet
              ? (params['course_id'] as String).replaceFirst('eq.', '')
              : params['p_course_id'] as String;
          final rows = topics[ns]!;
          var offset = isGet
              ? int.parse(params['offset'] as String? ?? '0')
              : params['p_offset'] as int;
          var limit = isGet
              ? int.parse(params['limit'] as String)
              : params['p_limit'] as int;
          if (isGet && params['id'] != null) {
            offset = int.parse((params['id'] as String).split('-').last);
            limit = 1;
          }
          result = [
            for (var i = offset; i < rows.length && i < offset + limit; i++)
              {
                'id': '$ns-$i',
                'course_id': ns,
                'title': rows[i]['title'],
                'order_index': i,
                'content': jsonEncode({
                  'format': 'studydeck.catalog.lesson.v1',
                  'kind': ns == 'grammar'
                      ? 'grammar_lesson'
                      : 'vocabulary_topic',
                  'external_id': rows[i]['id'],
                  'payload': publicCatalogContent(rows[i]),
                }),
              },
          ];
        }
        return http.Response(
          jsonEncode(result),
          200,
          request: request,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );
  });
  tearDownAll(() => Supabase.instance.dispose());
  setUp(() async {
    offline = false;
    failReview = false;
    failSubmit = false;
    submitGate = null;
    releaseCheckGate = null;
    releaseTransportFails = false;
    mismatchBegin = false;
    nounsReleased = false;
    nounsMismatch = false;
    nounWrongQuestionId = null;
    remainingReleased = false;
    remainingMismatch = false;
    remainingSubmitted.clear();
    allCorrect = false;
    zeroCorrect = false;
    calls.clear();
    beginRequests.clear();
    SharedPreferences.setMockInitialValues({});
    owner = 'navigation-owner-${++testCase}';
    // No expiry timer in this local fixture; production auth is unchanged.
    final payload = base64Url.encode(utf8.encode(jsonEncode({'sub': owner})));
    await Supabase.instance.client.auth.setInitialSession(
      jsonEncode({
        'access_token': 'e30.$payload.test',
        'refresh_token': 'test-refresh',
        'token_type': 'bearer',
        'expires_in': 3600,
        'user': {
          'id': owner,
          'aud': 'authenticated',
          'role': 'authenticated',
          'email': 'navigation@example.test',
          'created_at': '2026-01-01T00:00:00Z',
          'app_metadata': {},
          'user_metadata': {'full_name': 'Test learner'},
        },
      }),
    );
    UserScope.instance.attach(Supabase.instance.client);
    GrammarLessonsRepository.instance.clearCache();
    CloudLearningCatalog.instance.clearCache();
  });
  tearDown(() async {
    offline = false;
    await Supabase.instance.client.auth.signOut(scope: SignOutScope.local);
  });

  Future<void> settle(WidgetTester tester) async {
    // SDK JSON decoding and Home's sequential reads also use the real event loop.
    for (var attempt = 0; attempt < 20; attempt++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 15)),
      );
      await tester.pump(const Duration(milliseconds: 100));
      if (attempt >= 4 &&
          find.byType(CircularProgressIndicator).evaluate().isEmpty &&
          !tester.binding.hasScheduledFrame) {
        break;
      }
    }
    await tester.pumpAndSettle();
  }

  Future<GoRouter> open(
    WidgetTester tester,
    String path,
    Size size,
    double scale, {
    List<RouteBase>? routes,
    ThemeData? theme,
  }) async {
    await tester.runAsync(() async {
      final fonts = FontLoader('BeVietnamPro');
      for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
        fonts.addFont(
          rootBundle.load('assets/fonts/be_vietnam_pro/BeVietnamPro-$w.ttf'),
        );
      }
      await fonts.load();
      final icons = FontLoader('MaterialIcons')
        ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
      await icons.load();
    });
    tester.view.resetPhysicalSize();
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final router = GoRouter(initialLocation: path, routes: routes ?? userRoutes);
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(
        theme: theme ?? AppTheme.lightTheme,
        routerConfig: router,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: RepaintBoundary(key: captureKey, child: child!),
        ),
      ),
    );
    await settle(tester);
    return router;
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await settle(tester);
  }

  Future<void> rapidTaps(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    final point = tester.getCenter(finder.hitTestable());
    await tester.tapAt(point);
    await tester.tapAt(point);
    await settle(tester);
    expect(tester.takeException(), isNull);
  }

  Future<void> capture(WidgetTester tester, String name) async {
    if (!const bool.fromEnvironment('AUDIT_CAPTURE')) return;
    await tester.runAsync(() async {
      const revision = String.fromEnvironment(
        'AUDIT_REV',
        defaultValue: 'grammar',
      );
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(captureKey),
      );
      final image = await boundary.toImage(pixelRatio: 2);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      final directory = await Directory('/tmp/one-grammar-flow')
          .create(recursive: true);
      await File('${directory.path}/$revision-$name.png')
          .writeAsBytes(bytes!.buffer.asUint8List());
      image.dispose();
    });
  }

  Future<void> toPractice(WidgetTester tester) async {
    await tap(tester, find.text('Bài tập'));
  }

  if (CloudLearningCatalog.enabled) {
    for (final width in [320.0, 390.0]) {
      testWidgets('Open real long Grammar timebox and resume draft at $width',
          (tester) async {
        // Use the existing pinned, assessment-capable Nouns fixture for this
        // full route regression. The arbitrary grm_test legacy mock has no
        // current read-only exact capability and must not authorize an Agent
        // resume. Keep the timeline, draft and score assertions unchanged.
        final rows = topics['grammar']!;
        final before = List<Map<String, dynamic>>.of(rows);
        rows.remove(nouns);
        rows.insert(0, nouns);
        nounsReleased = true;
        addTearDown(() {
          rows
            ..clear()
            ..addAll(before);
          GrammarLessonsRepository.instance.clearCache();
        });
        final due = width == 320 ? 2 : 0;
        final budget = width == 320 ? 10 : 15;
        final remaining = width == 320 ? 5 : 15;
        final storage = UserScopedStorage();
        await storage.run(() async {
          final prefs = await storage.open();
          await prefs.setInt('roadmap.minutes', budget);
          await prefs.setStringList('roadmap.skills', ['grammar']);
        });
        final grammarRoute = userRoutes.whereType<GoRoute>()
            .singleWhere((r) => r.path == '/grammar/lesson');
        final router = await open(
            tester, '/profile/roadmap', Size(width, 844), 1,
            routes: [
              GoRoute(path: '/profile/roadmap', builder: (_, __) =>
                  MaterialRoadmapScreen(repository: _TimeboxPlanRepo(due))),
              grammarRoute,
            ]);
        await tap(tester, find.text('Xem gợi ý hôm nay'));
        expect(find.text('Học trong $remaining phút'), findsOneWidget);
        expect(find.textContaining('không phải ước tính hoàn thành bài'),
            findsOneWidget);
        expect(find.text('Ôn thẻ đến hạn'), due == 2 ? findsOneWidget : findsNothing);
        // Proposed session time includes optional Grammar practice; it is
        // not a completion estimate or a claim of already studied minutes.
        expect(find.text('$budget/$budget phút đề xuất'), findsOneWidget);
        expect(find.text('5/10 phút đề xuất'), findsNothing);
        expect(find.textContaining('Bài Ngữ pháp mới ngắn nhất'), findsNothing);
        expect(find.textContaining('Thời gian học thực được ghi riêng.'),
            findsOneWidget);
        await tap(tester, find.text('Học trong $remaining phút'));
        final opened = tester.widget<GrammarLessonDetailScreen>(
            find.byType(GrammarLessonDetailScreen));
        expect(router.state.uri.path, '/grammar/lesson');
        expect(opened.lessonId, 'grm_02_nouns');
        expect(opened.startSubtopicId, nounSections.first['id']);
        expect(opened.resumeSubtopicId, isNull);
        expect(opened.sessionMinutes, remaining);
        expect(find.textContaining('Phiên học · Còn'), findsOneWidget);
        expect(find.text('CÂU 1 / ${nounQuestions.length}'), findsOneWidget);
        expect(await GrammarStudyCheckpointRepository().load(), isNull);
        expect((await GrammarScoreRepository().readEvidence()).correct, isNull);
        await tap(tester, find.byType(GrammarAnswerOption).first);
        await tap(tester, find.text('Câu tiếp theo'));
        expect(find.text('CÂU 2 / ${nounQuestions.length}'), findsOneWidget);
        await tester.pump(Duration(minutes: remaining));
        await tester.pumpAndSettle();
        expect(find.text('Đã hết giờ phiên học'), findsOneWidget);
        await tap(tester, find.text('Dừng và giữ tiến độ'));
        expect(router.state.uri.path, '/profile/roadmap');
        expect((await RoadmapProgressService().getAllCompletedLessonIds())
            .contains('grm_02_nouns'), isFalse);
        expect((await GrammarScoreRepository().readEvidence()).correct, isNull);
        expect(beginRequests, isEmpty);
        await tap(tester, find.text('Xem gợi ý hôm nay'));
        expect(find.text('Học trong $remaining phút'), findsNothing);
        expect(find.text('$budget/$budget phút đề xuất'), findsOneWidget);
        expect(find.text('5/10 phút đề xuất'), findsNothing);
        await tap(tester, find.text('Dành $remaining phút học tiếp'));
        final resumed = tester.widget<GrammarLessonDetailScreen>(
            find.byType(GrammarLessonDetailScreen));
        expect(resumed.resumeSubtopicId, nounSections.first['id']);
        expect(find.text('CÂU 2 / ${nounQuestions.length}'), findsOneWidget);
        expect(find.textContaining('Phiên học · Còn'), findsOneWidget);
        expect(beginRequests, isEmpty);
        expect(tester.takeException(), isNull);
      });
    }


    for (final width in [320.0, 390.0]) {
      for (final revoked in [false, true]) {
      testWidgets('Agent Word Forms timebox opens real theory when score check fails at $width revoked=$revoked',
          (tester) async {
        final rows = topics['grammar']!;
        final before = List<Map<String, dynamic>>.of(rows);
        final wordForms = remainingLessons['grm_01_word_forms']!;
        rows.remove(wordForms);
        rows.insert(0, wordForms);
        remainingReleased = revoked;
        releaseTransportFails = !revoked; // same unverified transport as live
        addTearDown(() {
          rows..clear()..addAll(before);
          GrammarLessonsRepository.instance.clearCache();
          CloudLearningCatalog.instance.clearCache();
        });
        final storage = UserScopedStorage();
        await storage.run(() async {
          final prefs = await storage.open();
          await prefs.setInt('roadmap.minutes', 30);
          await prefs.setStringList('roadmap.skills', ['grammar']);
        });
        final ledger = StudyTimeLedger();
        await ledger.add({ledger.currentDateKey: 7 * Duration.millisecondsPerMinute});
        final grammarRoute = userRoutes.whereType<GoRoute>()
            .singleWhere((r) => r.path == '/grammar/lesson');
        final router = await open(tester, '/ai/tools/agent', Size(width, 844),
            1.5, theme: width == 320 ? AppTheme.lightTheme : AppTheme.darkTheme,
            routes: [
              GoRoute(path: '/ai/tools/agent', builder: (_, __) =>
                  MaterialRoadmapScreen(agentFocused: true, repository: _TimeboxPlanRepo(0))),
              grammarRoute,
            ]);
        await tap(tester, find.text('Xem gợi ý hôm nay'));
        final labelledTheory = find.textContaining('Ngữ pháp · Lý thuyết ·')
            .evaluate().length == 1;
        if (revoked) releaseTransportFails = true;
        await tap(tester, find.text('Học trong 23 phút'));
        final opened = tester.widget<GrammarLessonDetailScreen>(
            find.byType(GrammarLessonDetailScreen));
        expect(router.state.uri.path, '/grammar/lesson');
        expect(opened.lessonId, 'grm_01_word_forms');
        expect(opened.startSubtopicId, remainingSections['grm_01_word_forms']!['id']);
        expect(opened.sessionMinutes, 23);
        expect(find.textContaining('Phiên học · Còn'), findsOneWidget);
        expect(tester.widget<TabBar>(find.byType(TabBar)).controller!.index, 0,
            reason: 'Agent must not open blocked exercise; failed scoring banner: '
                '${find.textContaining('Chưa xác minh được khả năng chấm điểm.').evaluate().length}');
        expect(labelledTheory, !revoked);
        expect(find.textContaining('Mở lý thuyết của phần này.'),
            revoked ? findsOneWidget : findsNothing);
        expect(find.textContaining('Chưa xác minh được khả năng chấm điểm.'), findsNothing);
        expect(find.byType(GrammarAnswerOption), findsNothing);
        expect(beginRequests, isEmpty);
        expect(await GrammarStudyCheckpointRepository().load(), isNull);
        expect((await GrammarScoreRepository().readEvidence()).correct, isNull);
        expect((await RoadmapProgressService().getAllCompletedLessonIds())
            .contains('grm_01_word_forms'), isFalse);
        // Explicitly choosing practice still respects exact scoring and retry.
        await toPractice(tester);
        final failed = find.textContaining('Chưa xác minh được khả năng chấm điểm.');
        expect(failed, findsOneWidget);
        expect(tester.widget<GrammarAnswerOption>(
            find.byType(GrammarAnswerOption).first).onTap, isNull);
        await tap(tester, find.text('Thử lại kiểm tra chấm điểm'));
        expect(failed, findsOneWidget);
        expect(beginRequests, isEmpty);
        expect(tester.takeException(), isNull);
      });
      }
    }

    testWidgets('Roadmap Grammar timebox cannot mount under a different owner',
        (tester) async {
      final storage = UserScopedStorage();
      await storage.run(() async {
        final prefs = await storage.open();
        await prefs.setInt('roadmap.minutes', 10);
        await prefs.setStringList('roadmap.skills', ['grammar']);
      });
      final grammarRoute = userRoutes.whereType<GoRoute>()
          .singleWhere((r) => r.path == '/grammar/lesson');
      final router = await open(tester, '/profile/roadmap',
          const Size(390, 844), 1.5, routes: [
        GoRoute(path: '/profile/roadmap', builder: (_, __) =>
            MaterialRoadmapScreen(repository: _TimeboxPlanRepo(0))),
        grammarRoute,
      ]);
      await tap(tester, find.text('Xem gợi ý hôm nay'));
      final action = find.text('Học trong 10 phút');
      await tester.ensureVisible(action);
      await tester.tap(action);
      // This fixture scopes users through its real local Supabase auth stream,
      // rather than selectForTesting (which is rejected for attached scopes).
      // Change auth without pumping the queued lesson route's first frame.
      owner = '$owner-timebox-b';
      final payload = base64Url.encode(utf8.encode(jsonEncode({'sub': owner})));
      await tester.runAsync(() async {
        await Supabase.instance.client.auth.setInitialSession(jsonEncode({
          'access_token': 'e30.$payload.test',
          'refresh_token': 'test-refresh',
          'token_type': 'bearer',
          'expires_in': 3600,
          'user': {
            'id': owner, 'aud': 'authenticated', 'role': 'authenticated',
            'email': 'navigation@example.test', 'created_at': '2026-01-01T00:00:00Z',
            'app_metadata': {}, 'user_metadata': {'full_name': 'Test learner'},
          },
        }));
        for (var i = 0; i < 20 && UserScope.instance.owner != owner; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 5));
        }
      });
      expect(UserScope.instance.owner, owner);
      await settle(tester);
      expect(router.state.uri.path, '/grammar/lesson');
      expect(find.text('Phiên đăng nhập đã thay đổi.'), findsOneWidget);
      expect(find.textContaining('Phiên học · Còn'), findsNothing);
      expect(await GrammarStudyCheckpointRepository().load(), isNull);
      expect(await GrammarScoreRepository().readHistory(), isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Invalid fresh timebox target cannot start a timer', (tester) async {
      final router = await open(tester, '/learning', const Size(390, 844), 1);
      router.push('/grammar/lesson', extra: {
        'lessonId': 'grm_empty',
        'startSubtopicId': 'theory-only',
        'sessionMinutes': 10,
      });
      await settle(tester);
      expect(find.textContaining('Không mở được phiên học đã chọn'), findsOneWidget);
      expect(find.textContaining('Phiên học · Còn'), findsNothing);
      expect(await GrammarStudyCheckpointRepository().load(), isNull);
    });
  }

  testWidgets('Tap real Learning, Grammar catalog, and exact sample subtopic', (
    tester,
  ) async {
    if (!CloudLearningCatalog.enabled) return;
    await open(tester, '/learning', const Size(390, 844), 1);
    final grammar = find.text('Ngữ pháp').first;
    await capture(tester, '01-learning');
    await tap(tester, grammar);
    expect(find.byType(CourseListScreen), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'so sanh hon');
    FocusManager.instance.primaryFocus?.unfocus();
    await settle(tester);
    await capture(tester, '02-catalog');
    final lesson = find.byKey(const ValueKey('grammar-lesson-grm_test'));
    await tester.ensureVisible(lesson);
    await tester.pumpAndSettle();
    await tester.tap(lesson);
    await settle(tester);
    expect(
      tester
          .widget<GrammarLessonDetailScreen>(
            find.byType(GrammarLessonDetailScreen),
          )
          .lessonId,
      'grm_test',
    );
    await capture(tester, '03-theory');
    await toPractice(tester);
    expect(find.text('CÂU 1 / 3'), findsOneWidget);
    await tap(tester, find.byTooltip('Quay lại').last);
    expect(find.byType(CourseListScreen), findsOneWidget);
  });

  if (CloudLearningCatalog.enabled) {
    for (final (width, height, scale) in const [
      (320.0, 568.0, 1.5),
      (390.0, 844.0, 2.0),
    ]) {
      testWidgets('Rapid next stays in the selected Grammar section at $width',
          (tester) async {
        await open(tester, '/learning', Size(width, height), scale);
        await tap(tester, find.text('Ngữ pháp').first);
        await tester.enterText(
            find.byType(TextField).first, 'ngu phap nhieu phan');
        FocusManager.instance.primaryFocus?.unfocus();
        await settle(tester);
        Future<void> enterLesson() async {
          await tap(tester, find.byKey(const ValueKey('grammar-lesson-grm_multiple_sections')));
          expect(find.text('Lý thuyết'), findsWidgets);
          await toPractice(tester);
        }

        await enterLesson();
        final choices = find.byType(GrammarAnswerOption);
        final sections = find.textContaining('Các phần bài tập');
        final next = find.text('Câu tiếp theo');
        final second = find.byKey(
          const ValueKey('grammar-practice-progress-second'),
        );
        await tap(tester, choices.first);
        await tap(tester, next);
        expect(find.text('CÂU 2 / 3'), findsOneWidget);
        await rapidTaps(tester, next);
        expect(find.text('CÂU 3 / 3'), findsOneWidget);
        await tap(tester, sections);
        await tap(tester, second);
        await tap(tester, choices.at(1));
        await rapidTaps(tester, next);
        expect(find.text('CÂU 2 / 2'), findsOneWidget);
        await capture(tester, '${width.toInt()}-second');
        for (final label in ['Ngữ pháp nhiều phần', 'Xem tất cả']) {
          final text = find.descendant(
            of: find.byType(NavigationToolbar),
            matching: find.text(label),
          );
          final paragraph = tester.renderObject<RenderParagraph>(text);
          final height = paragraph.getMaxIntrinsicHeight(paragraph.size.width);
          expect(paragraph.size.height, greaterThanOrEqualTo(height - 0.5));
          final toolbar = tester.getRect(find.byType(NavigationToolbar).last);
          expect(tester.getTopLeft(text).dy, greaterThanOrEqualTo(toolbar.top));
          expect(
            tester.getBottomLeft(text).dy,
            lessThanOrEqualTo(toolbar.bottom),
          );
        }
        await tester.binding.handlePopRoute();
        await settle(tester);
        expect(find.byType(CourseListScreen), findsOneWidget);
        await enterLesson();
        expect(find.text('CÂU 3 / 3'), findsOneWidget);
        await tap(tester, sections);
        expect(find.text('Đã làm 1/3 câu'), findsOneWidget);
        expect(find.text('Đã làm 1/2 câu'), findsOneWidget);
        await tap(tester, second);
        expect(find.text('CÂU 2 / 2'), findsOneWidget);
        expect(calls.where((path) => path.contains('assessment')), isEmpty);
      });
    }
  }

  if (CloudLearningCatalog.enabled) {
    for (final (width, height, scale) in const [
      (320.0, 568.0, 1.5),
      (390.0, 844.0, 1.0),
    ]) {
      testWidgets('Question navigator distinguishes selected and reviewed answers at $width',
          (tester) async {
        final router = await open(
          tester, '/learning', Size(width, height), scale,
        );
        router.push('/grammar/lesson', extra: {'lessonId': 'grm_test'});
        await settle(tester);
        await toPractice(tester);
        final option = find.byType(GrammarAnswerOption);
        Finder tile(int number, {bool grid = false}) {
          final finder = find.byWidgetPredicate((widget) {
            if (widget is! InkWell) return false;
            final child = widget.child;
            if (child is! Container || child.child is! Center) return false;
            final text = (child.child as Center).child;
            return text is Text && text.data == '$number';
          });
          return grid
              ? find.descendant(of: find.byType(GridView), matching: finder)
              : finder;
        }

        Color? fill(Finder finder) {
          final cell = tester.widget<InkWell>(finder).child! as Container;
          return (cell.decoration! as BoxDecoration).color;
        }

        void expectStatus(Finder finder, String label) {
          final status = find.ancestor(
            of: finder,
            matching: find.byWidgetPredicate(
              (widget) => widget is Semantics && widget.properties.label == label,
            ),
          );
          expect(status, findsOneWidget);
        }

        await tap(tester, option.at(2)); // Wrong, but still ungraded.
        await tap(tester, find.text('Câu tiếp theo'));
        expect(find.text('CÂU 2 / 3'), findsOneWidget);
        expect(fill(tile(1)), AppColors.sky,
            reason: 'A previous selected answer is not an unanswered question.');
        expect(fill(tile(3)), isNot(AppColors.sky));
        expectStatus(tile(1), 'Câu 1: Đã chọn');
        expectStatus(tile(3), 'Câu 3: Chưa làm');
        await tap(tester, find.text('Xem tất cả'));
        expect(fill(tile(1, grid: true)), AppColors.sky);
        expect(fill(tile(3, grid: true)), isNot(AppColors.sky));
        expectStatus(tile(1, grid: true), 'Câu 1: Đã chọn');
        expect(find.text('Đã chọn'), findsOneWidget);
        expect(find.descendant(of: find.byType(BottomSheet), matching: find.text('Sai')),
            findsNothing);
        expect(calls.where((p) => p.contains('submit_assessment_answers')), isEmpty);
        await tap(tester, tile(2, grid: true));

        await tap(tester, option.at(1));
        await tap(tester, find.text('Câu tiếp theo'));
        await tap(tester, option.at(2));
        await tap(tester, find.text('Nộp bài để kiểm tra'));
        const wrongFill = Color(0xFFFDE7E5);
        // The current question is still wrong: focus must not hide the result.
        expect(find.text('CÂU 1 / 3'), findsOneWidget);
        expect(fill(tile(1)), wrongFill);
        expect(fill(tile(2)), AppTheme.successContainer);
        expectStatus(tile(1), 'Câu 1: Sai, đang xem');
        expectStatus(tile(2), 'Câu 2: Đúng');
        await tap(tester, find.text('Xem tất cả'));
        expect(fill(tile(1, grid: true)), wrongFill);
        expect(fill(tile(2, grid: true)), AppTheme.successContainer);
        expectStatus(tile(1, grid: true), 'Câu 1: Sai, đang xem');
        expect(find.descendant(of: find.byType(BottomSheet), matching: find.text('Sai')),
            findsOneWidget);
        await tap(tester, tile(2, grid: true));
        expect(find.text('CÂU 2 / 3'), findsOneWidget);
        expect(fill(tile(1)), wrongFill);
        expect(fill(tile(2)), AppTheme.successContainer);
        expectStatus(tile(2), 'Câu 2: Đúng, đang xem');
        expect(calls.where((p) => p.contains('submit_assessment_answers')), hasLength(1));
        final receipt = await GrammarScoreRepository().readEvidence();
        expect((receipt.correct, receipt.total, receipt.count), (2, 3, 1));
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final (width, height, scale) in const [
    (390.0, 844.0, 1.0),
    (320.0, 568.0, 1.5),
    (390.0, 844.0, 2.0),
  ]) {
    testWidgets('Cloud flow: actual routes / mock RPC $width x $scale', (
      tester,
    ) async {
      if (!CloudLearningCatalog.enabled) return;
      final router = await open(
        tester,
        '/learning',
        Size(width, height),
        scale,
      );
      await tap(tester, find.text('Ngữ pháp').first);
      router.push('/grammar/lesson', extra: {'lessonId': 'grm_test'});
      await settle(tester);
      await toPractice(tester);
      expect(
        tester
            .widget<GrammarLessonDetailScreen>(
              find.byType(GrammarLessonDetailScreen),
            )
            .lessonId,
        'grm_test',
      );
      expect(find.text('CÂU 1 / 3'), findsOneWidget);
      final option = find.byType(GrammarAnswerOption);
      final submit = find.text('Nộp bài để kiểm tra');
      await capture(tester, '${width.toInt()}dp-${scale}x-04-question');
      await tap(tester, option.first);
      await tap(tester, option.at(2));
      expect(tester.widget<GrammarAnswerOption>(option.at(2)).selected, isTrue);
      expect(
        tester.widget<GrammarAnswerOption>(option.at(2)).answered,
        isFalse,
      );
      Color? optionColor(Finder item) => tester
          .widget<Material>(
            find.descendant(of: item, matching: find.byType(Material)),
          )
          .color;
      expect(optionColor(option.at(2)), AppColors.sky);
      Color? statusColor() => (tester.widget<Container>(find.byKey(
          const ValueKey('grammar-attempt-status'))).decoration as BoxDecoration).color;
      expect(statusColor(), LearnHub.sky);
      expect(submit, findsNothing);
      await capture(tester, '${width.toInt()}dp-${scale}x-05-selected');
      expect(find.widgetWithText(AppBar, 'Xem tất cả'), findsOneWidget);
      await tap(tester, find.text('Xem tất cả'));
      final sheet = find.byType(GridView);
      await tap(tester, find.descendant(of: sheet, matching: find.text('2')));
      await tap(tester, option.at(1));
      expect(find.byTooltip('Câu trước'), findsNothing);
      await tap(tester, find.text('Câu tiếp theo'));
      await tap(tester, option.at(2));
      expect((await GrammarScoreRepository().readEvidence()).correct, isNull);
      if (scale == 1.0) {
        failReview = true;
        await tap(tester, submit);
        expect(
          find.textContaining('Chưa thể xác nhận kết quả'),
          findsOneWidget,
        );
        expect(
          tester.widget<GrammarAnswerOption>(option.at(2)).selected,
          isTrue,
        );
        // The scored attempt exists even though the review cannot be opened.
        final receipt = await GrammarScoreRepository().readEvidence();
        expect(receipt.correct, 2);
        expect(receipt.count, 1);
        final sectionReceipt = await GrammarScoreRepository().readEvidenceForLesson(
            'grm_test', subtopicId: 'test-sub');
        expect(sectionReceipt.correct, 2);
        failReview = false;
      }
      await rapidTaps(tester, scale == 1 ? find.text('Thử lại') : submit);
      expect(tester.widget<GrammarAnswerOption>(option.at(2)).answered, isTrue);
      expect(optionColor(option.at(2)), const Color(0xFFFDE7E5));
      expect(optionColor(option.first), AppTheme.successContainer);
      expect(statusColor(), AppTheme.successContainer);
      expect(find.text('Dùng quieter than.'), findsOneWidget);
      expect(
        await RoadmapProgressService().getAllCompletedLessonIds(),
        contains('grm_test'),
      );
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Dùng quieter than.'));
      await tester.pumpAndSettle();
      await capture(tester, '${width.toInt()}dp-${scale}x-06-wrong');
      await tap(tester, find.text('Câu tiếp theo'));
      expect(find.textContaining('Chính xác!'), findsNothing);
      await tester.ensureVisible(find.text('Dùng more modern than.'));
      await tester.pumpAndSettle();
      await capture(tester, '${width.toInt()}dp-${scale}x-07-correct');
      await tap(tester, find.text('Câu tiếp theo'));
      await tap(tester, find.text('Xem kết quả'));
      final summary = find.byKey(const ValueKey('grammar-summary-screen'));
      final retryPage = find.byKey(
        const ValueKey('grammar-wrong-review-screen'),
      );
      expect(tester.getSize(summary), Size(width, height));
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.text('Đúng 2/3 câu'), findsOneWidget);
      expect(find.text('66,7% đúng'), findsOneWidget);
      expect(find.text('Đã trả lời 3/3 câu'), findsOneWidget);
      expect(tester.widget<LinearProgressIndicator>(find.byKey(
          const ValueKey('grammar-result-accuracy'))).value, closeTo(2 / 3, .0001));
      await capture(tester, '${width.toInt()}dp-${scale}x-08-result');
      expect(find.text('Tổng kết bài tập'), findsOneWidget);
      final beforePractice = List.of(calls);
      await tap(tester, find.text('Ôn câu sai'));
      expect(find.byType(BottomSheet), findsNothing);
      expect(tester.getSize(retryPage), Size(width, height));
      expect(summary, findsNothing);
      await tap(
        tester,
        find.descendant(of: retryPage, matching: find.byTooltip('Quay lại')),
      );
      expect(find.text('Đúng 2/3 câu'), findsOneWidget);
      await tap(tester, find.text('Ôn câu sai'));
      final retry = option;
      expect(retry, findsNWidgets(4));
      await tap(tester, retry.at(1));
      await tap(tester, retry.first);
      expect(tester.widget<GrammarAnswerOption>(retry.first).answered, isFalse);
      expect(optionColor(retry.first), AppColors.sky);
      await capture(tester, '${width.toInt()}dp-${scale}x-09-retry');
      await rapidTaps(tester, find.text('Kiểm tra'));
      expect(retryPage, findsOneWidget);
      expect(tester.widget<GrammarAnswerOption>(retry.first).answered, isTrue);
      expect(find.text('Dùng quieter than.'), findsOneWidget);
      await tester.ensureVisible(find.text('Dùng quieter than.'));
      await tester.pumpAndSettle();
      await capture(tester, '${width.toInt()}dp-${scale}x-10-rechecked');
      await rapidTaps(tester, find.text('Về kết quả'));
      expect(summary, findsOneWidget);
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.text('Đúng 2/3 câu'), findsOneWidget);
      expect(calls, beforePractice);
      expect(
        calls.where((p) => p.endsWith('/rpc/submit_assessment_answers')),
        hasLength(1),
      );
      expect(
        calls.where((p) => p.endsWith('/rpc/begin_assessment_attempt')),
        hasLength(1),
      );
      await tap(tester, find.text('Về tab Bài tập'));
      await tap(tester, find.byTooltip('Quay lại').last);
      expect(find.byType(GrammarLessonDetailScreen), findsNothing);
      expect(find.byType(CourseListScreen), findsOneWidget);
      final receipt = await GrammarScoreRepository().readEvidence();
      expect(receipt.correct, 2);
      expect(receipt.total, 3);
      expect(receipt.count, 1);
      final lesson = await GrammarLessonsRepository.instance.getLessonById('grm_test');
      final hash = grammarSectionFingerprint(lesson!.subtopics.single);
      final exact = await GrammarScoreRepository().readEvidenceForLesson(
          'grm_test', subtopicId: 'test-sub', contentFingerprint: hash);
      expect((exact.correct, exact.total, exact.count), (2, 3, 1));
      expect(await GrammarScoreRepository().readRecentScoredSubtopicsByLesson(),
          {'grm_test': {'test-sub'}});
      expect((await GrammarScoreRepository().readEvidenceForLesson('other')).correct,
          isNull);
      expect(beginRequests.single['p_kind'], 'grammar');
      expect(beginRequests.single['p_resource_id'], 'grm_test');
      expect(beginRequests.single['p_unit_id'], 'test-sub');
      final storage = UserScopedStorage();
      await storage.run(() async {
        await (await storage.open()).setString('user_name', 'Test learner');
      });
      // The actual Profile route consumes the receipt, not draft completion.
      router.go('/profile');
      await settle(tester);
      await openProfileSkillHistory(tester);
      expect(find.text('2/3 câu đúng'), findsOneWidget);
      expect(find.text('Lượt chấm máy chủ đã lưu trên máy'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('All-correct summary returns to the lesson with no retry', (
    tester,
  ) async {
    if (!CloudLearningCatalog.enabled) return;
    allCorrect = true;
    final router = await open(tester, '/learning', const Size(390, 844), 1);
    await tap(tester, find.text('Ngữ pháp').first);
    router.push('/grammar/lesson', extra: {'lessonId': 'grm_test'});
    await settle(tester);
    await toPractice(tester);
    final options = find.byType(GrammarAnswerOption);
    for (final (i, choice) in [0, 1, 2].indexed) {
      await tap(tester, options.at(choice));
      if (i < 2) await tap(tester, find.text('Câu tiếp theo'));
    }
    await tap(tester, find.text('Nộp bài để kiểm tra'));
    await tester.pump(const Duration(seconds: 5));
    await settle(tester);
    await tap(tester, find.text('Câu tiếp theo'));
    await tap(tester, find.text('Câu tiếp theo'));
    await tap(tester, find.text('Xem kết quả'));
    expect(
      find.byKey(const ValueKey('grammar-summary-screen')),
      findsOneWidget,
    );
    expect(find.text('Đúng 3/3 câu'), findsOneWidget);
    expect(find.text('100% đúng'), findsOneWidget);
    expect(tester.widget<LinearProgressIndicator>(find.byKey(
        const ValueKey('grammar-result-accuracy'))).value, 1);
    expect(find.text('Ôn câu sai'), findsNothing);
    await tap(tester, find.text('Về tab Bài tập'));
    expect(find.byType(GrammarLessonDetailScreen), findsOneWidget);
    expect(find.text('Bài tập'), findsOneWidget);
    expect(
      calls.where((p) => p.endsWith('/rpc/submit_assessment_answers')),
      hasLength(1),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Zero correct summary remains zero despite all answers submitted',
      (tester) async {
    if (!CloudLearningCatalog.enabled) return;
    zeroCorrect = true;
    final router = await open(tester, '/learning', const Size(320, 568), 1.5);
    router.push('/grammar/lesson', extra: {'lessonId': 'grm_test'});
    await settle(tester);
    await toPractice(tester);
    final options = find.byType(GrammarAnswerOption);
    for (final (i, choice) in [2, 0, 0].indexed) {
      await tap(tester, options.at(choice));
      if (i < 2) await tap(tester, find.text('Câu tiếp theo'));
    }
    await tap(tester, find.text('Nộp bài để kiểm tra'));
    await tester.pump(const Duration(seconds: 5));
    await settle(tester);
    await tap(tester, find.text('Câu tiếp theo'));
    await tap(tester, find.text('Câu tiếp theo'));
    await tap(tester, find.text('Xem kết quả'));
    expect(find.text('Đúng 0/3 câu'), findsOneWidget);
    expect(find.text('0% đúng'), findsOneWidget);
    expect(find.text('Đã trả lời 3/3 câu'), findsOneWidget);
    expect(tester.widget<LinearProgressIndicator>(find.byKey(
        const ValueKey('grammar-result-accuracy'))).value, 0);
    final receipt = await GrammarScoreRepository().readEvidenceForLesson(
        'grm_test', subtopicId: 'test-sub');
    expect((receipt.correct, receipt.total, receipt.count), (0, 3, 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Open wrong review and summary hide prior owner without rewriting score',
      (tester) async {
    if (!CloudLearningCatalog.enabled) return;
    final router = await open(tester, '/learning', const Size(390, 844), 1.5);
    router.push('/grammar/lesson', extra: {'lessonId': 'grm_test'});
    await settle(tester);
    await toPractice(tester);
    final options = find.byType(GrammarAnswerOption);
    for (final (i, choice) in [2, 1, 2].indexed) {
      await tap(tester, options.at(choice));
      if (i < 2) await tap(tester, find.text('Câu tiếp theo'));
    }
    await tap(tester, find.text('Nộp bài để kiểm tra'));
    await tester.pump(const Duration(seconds: 5));
    await settle(tester);
    await tap(tester, find.text('Câu tiếp theo'));
    await tap(tester, find.text('Câu tiếp theo'));
    await tap(tester, find.text('Xem kết quả'));
    expect(find.text('66,7% đúng'), findsOneWidget);
    final prior = await GrammarScoreRepository().readEvidenceForLesson(
        'grm_test', subtopicId: 'test-sub');
    expect((prior.correct, prior.total, prior.count), (2, 3, 1));
    await tap(tester, find.text('Ôn câu sai'));
    await tap(tester, options.first);
    final firstOwner = owner;
    Future<void> selectOwner(String next) async {
      owner = next;
      final payload = base64Url.encode(utf8.encode(jsonEncode({'sub': owner})));
      await tester.runAsync(() => Supabase.instance.client.auth.setInitialSession(
        jsonEncode({
          'access_token': 'e30.$payload.test', 'refresh_token': 'test-refresh',
          'token_type': 'bearer', 'expires_in': 3600,
          'user': {
            'id': owner, 'aud': 'authenticated', 'role': 'authenticated',
            'email': 'navigation@example.test', 'created_at': '2026-01-01T00:00:00Z',
            'app_metadata': {}, 'user_metadata': {'full_name': 'Test learner'},
          },
        }),
      ));
      await settle(tester);
      expect(UserScope.instance.owner, next);
    }
    await selectOwner('$firstOwner-b');
    expect(find.byKey(const ValueKey('grammar-wrong-review-screen')), findsNothing);
    expect(options, findsNothing);
    expect(find.text('Kiểm tra'), findsNothing);
    expect(find.text('Phiên đăng nhập đã thay đổi.'), findsOneWidget);
    await tap(tester, find.byTooltip('Quay lại').last);
    expect(find.byKey(const ValueKey('grammar-summary-screen')), findsNothing);
    expect(find.text('Đúng 2/3 câu'), findsNothing);
    expect(find.text('66,7% đúng'), findsNothing);
    expect((await GrammarScoreRepository().readEvidence()).count, 0);
    await tap(tester, find.byTooltip('Quay lại').last);
    await selectOwner(firstOwner);
    final retained = await GrammarScoreRepository().readEvidenceForLesson(
        'grm_test', subtopicId: 'test-sub');
    expect((retained.correct, retained.total, retained.count), (2, 3, 1));
    expect(calls.where((p) => p.endsWith('/rpc/submit_assessment_answers')), hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Selected retry text on sky stays ink in dark theme', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: Scaffold(
          body: GrammarAnswerOption(
            label: 'A',
            answer: 'quieter',
            answered: false,
            selected: true,
            correct: false,
            reviewPractice: true,
            onTap: () {},
          ),
        ),
      ),
    );
    final choice = find.byType(GrammarAnswerOption);
    final material = tester.widget<Material>(
      find.descendant(of: choice, matching: find.byType(Material)),
    );
    expect(material.color, AppColors.sky);
    expect(
      tester.widget<Text>(find.text('quieter')).style?.color,
      AppColors.ink,
    );
  });

  testWidgets('Final CTA cannot complete an unsubmitted Cloud subtopic', (
    tester,
  ) async {
    if (!CloudLearningCatalog.enabled) return;
    final router = await open(
      tester,
      '/learning/grammar',
      const Size(390, 844),
      1,
    );
    router.push('/grammar/lesson', extra: {'lessonId': 'grm_test'});
    await settle(tester);
    await toPractice(tester);
    await tap(tester, find.text('Câu tiếp theo'));
    await tap(tester, find.text('Câu tiếp theo'));
    await tap(tester, find.text('Câu chưa làm (1)'));
    expect(find.text('CÂU 1 / 3'), findsOneWidget);
    expect(calls.where((p) => p.contains('assessment')), isEmpty);
    expect(
      await RoadmapProgressService().getAllCompletedLessonIds(),
      isNot(contains('grm_test')),
    );
  });
  testWidgets(
    'Progress and question position stay independent across sections and reopen',
    (tester) async {
      if (!CloudLearningCatalog.enabled) return;
      final router = await open(tester, '/learning', const Size(390, 844), 1);
      void openLesson() => router.push(
        '/grammar/lesson',
        extra: {'lessonId': 'grm_multiple_sections'},
      );
      final selector = find.textContaining('Các phần bài tập');
      final first = find.byKey(
        const ValueKey('grammar-practice-progress-first'),
      );
      final second = find.byKey(
        const ValueKey('grammar-practice-progress-second'),
      );
      final choices = find.byType(GrammarAnswerOption);
      Finder inCard(Finder card, String label) =>
          find.descendant(of: card, matching: find.text(label));

      openLesson();
      await settle(tester);
      expect(find.text('Ví dụ số 3'), findsOneWidget);
      expect(find.text('Ô cuối nguồn'), findsOneWidget);
      expect(find.text('Mẹo nguồn cuối'), findsOneWidget);
      expect(find.text('Xem thêm ví dụ'), findsNothing);
      expect(find.text('Đánh dấu đã đọc'), findsNothing);
      await toPractice(tester);
      await tap(tester, choices.first);
      await tap(tester, find.text('Câu tiếp theo'));
      await tap(tester, selector);
      expect(inCard(first, 'Đã làm 1/3 câu'), findsOneWidget);
      expect(inCard(second, 'Đã làm 0/2 câu'), findsOneWidget);
      await tap(tester, second);
      expect(find.text('CÂU 1 / 2'), findsOneWidget);
      await tap(tester, choices.at(1));
      await tap(tester, selector);
      expect(inCard(first, 'Đã làm 1/3 câu'), findsOneWidget);
      expect(inCard(second, 'Đã làm 1/2 câu'), findsOneWidget);
      await tap(tester, first);
      expect(find.text('CÂU 2 / 3'), findsOneWidget);
      router.pop();
      await settle(tester);
      openLesson();
      await settle(tester);
      await toPractice(tester);
      expect(find.text('CÂU 2 / 3'), findsOneWidget);
      await tap(tester, selector);
      expect(inCard(first, 'Đã làm 1/3 câu'), findsOneWidget);
      expect(inCard(second, 'Đã làm 1/2 câu'), findsOneWidget);
      expect(calls.where((path) => path.contains('assessment')), isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  if (CloudLearningCatalog.enabled) {
    for (final (width, height, scale) in const [
      (320.0, 568.0, 1.5),
      (390.0, 844.0, 2.0),
    ]) {
      for (final brightness in Brightness.values) {
      testWidgets('Theory displays all source and checkpoint needs end + transition at $width $brightness',
          (tester) async {
        final router = await open(tester, '/learning', Size(width, height), scale,
            theme: brightness == Brightness.dark ? AppTheme.darkTheme : AppTheme.lightTheme);
        void readableProgress(String label) {
          final finder = find.byWidgetPredicate((widget) =>
              widget is LinearProgressIndicator && widget.semanticsLabel == label);
          expect(finder, findsOneWidget);
          final indicator = tester.widget<LinearProgressIndicator>(finder);
          final foreground = indicator.color ?? indicator.valueColor!.value!;
          final values = [foreground.computeLuminance(),
              indicator.backgroundColor!.computeLuminance()]..sort();
          expect((values.last + 0.05) / (values.first + 0.05),
              greaterThanOrEqualTo(3));
        }
        void openLesson() => router.push('/grammar/lesson',
            extra: {'lessonId': 'grm_multiple_sections'});
        Future<bool> viewed(String id) async {
          final storage = UserScopedStorage();
          final raw = await storage.run(() async => (await storage.open())
              .getString(GrammarStudyCheckpointRepository.draftKey('grm_multiple_sections')));
          if (raw == null) return false;
          return (jsonDecode(raw) as Map)[id]?['read'] == true;
        }
        openLesson();
        await settle(tester);
        expect(find.text('Ví dụ số 3'), findsOneWidget);
        readableProgress('Tiến độ xem lý thuyết');
        expect(find.text('Ô cuối nguồn'), findsOneWidget);
        expect(find.text('Mẹo nguồn cuối'), findsOneWidget);
        expect(find.text('Nội dung phần hai.'), findsNothing);
        expect(await viewed('progress-first'), isFalse);
        final firstScroll = find.byKey(const ValueKey('grammar-theory-scroll-progress-first'));
        final controller = tester.widget<SingleChildScrollView>(firstScroll).controller!;
        expect(controller.position.extentAfter, greaterThan(0));
        if (brightness == Brightness.light) await capture(tester, 'theory-${width.toInt()}-${scale}x-section');

        // Moving before seeing the end must not award a viewed checkpoint.
        await tap(tester, find.text('Mục tiếp'));
        expect(find.text('Nội dung phần hai.'), findsOneWidget);
        expect(await viewed('progress-first'), isFalse);
        await tap(tester, find.text('Mục trước'));
        expect(controller.position.pixels, 0);

        // Actual scroll reaches the final source content. It is not a score,
        // and scrolling alone never persists the viewed flag.
        for (var i = 0; i < 20 && controller.position.extentAfter > .5; i++) {
          await tester.drag(firstScroll, const Offset(0, -500));
          await tester.pumpAndSettle();
        }
        expect(controller.position.extentAfter, lessThanOrEqualTo(.5));
        expect(await viewed('progress-first'), isFalse);
        expect((await GrammarScoreRepository().readEvidence()).count, 0);

        final selector = find.byKey(const ValueKey('grammar-theory-selector'));
        await tap(tester, selector);
        expect(find.text('Chọn mục lý thuyết'), findsOneWidget);
        if (brightness == Brightness.light) await capture(tester, 'theory-${width.toInt()}-${scale}x-selector');
        await tap(tester, find.byTooltip('Đóng'));
        expect(await viewed('progress-first'), isFalse);
        await tap(tester, selector);
        await tap(tester, find.byKey(const ValueKey('grammar-theory-progress-second')));
        expect(find.text('Nội dung phần hai.'), findsOneWidget);
        expect(await viewed('progress-first'), isTrue);
        expect(find.text('Ví dụ số 3'), findsNothing);
        expect(find.text('Sang bài tập'), findsOneWidget);
        if (brightness == Brightness.light) await capture(tester, 'theory-${width.toInt()}-${scale}x-next');

        // Reopening preserves the actual viewed checkpoint; questions retain
        // their own navigation and no assessment submission occurred.
        router.pop();
        await settle(tester);
        openLesson();
        await settle(tester);
        expect(await viewed('progress-first'), isTrue);
        expect(find.textContaining('Đã xem 1/2'), findsOneWidget);
        await toPractice(tester);
        expect(find.text('CÂU 1 / 3'), findsOneWidget);
        readableProgress('Tiến độ trả lời');
        expect(calls.where((path) => path.contains('assessment')), isEmpty);
        expect(tester.takeException(), isNull);
      });
      }
    }
  }

  testWidgets('Theory selector hides old owner progress and cannot persist after switch',
      (tester) async {
    if (!CloudLearningCatalog.enabled) return;
    final router = await open(tester, '/learning', const Size(390, 844), 1.5);
    router.push('/grammar/lesson', extra: {'lessonId': 'grm_multiple_sections'});
    await settle(tester);
    final firstOwner = owner;
    final scroll = find.byKey(const ValueKey('grammar-theory-scroll-progress-first'));
    final controller = tester.widget<SingleChildScrollView>(scroll).controller!;
    for (var i = 0; i < 20 && controller.position.extentAfter > .5; i++) {
      await tester.drag(scroll, const Offset(0, -500));
      await tester.pumpAndSettle();
    }
    expect(controller.position.extentAfter, lessThanOrEqualTo(.5));
    await tap(tester, find.byKey(const ValueKey('grammar-theory-selector')));
    expect(find.text('Phần luyện thứ hai'), findsOneWidget);
    Future<void> selectOwner(String next) async {
      owner = next;
      final payload = base64Url.encode(utf8.encode(jsonEncode({'sub': owner})));
      await tester.runAsync(() => Supabase.instance.client.auth.setInitialSession(
        jsonEncode({
          'access_token': 'e30.$payload.test', 'refresh_token': 'test-refresh',
          'token_type': 'bearer', 'expires_in': 3600,
          'user': {
            'id': owner, 'aud': 'authenticated', 'role': 'authenticated',
            'email': 'navigation@example.test', 'created_at': '2026-01-01T00:00:00Z',
            'app_metadata': {}, 'user_metadata': {'full_name': 'Test learner'},
          },
        }),
      ));
      await settle(tester);
      expect(UserScope.instance.owner, next);
    }
    await selectOwner('$firstOwner-b');
    expect(find.text('Phần luyện thứ hai'), findsNothing);
    expect(find.byKey(const ValueKey('grammar-theory-progress-second')), findsNothing);
    await tap(tester, find.byTooltip('Đóng'));
    expect(find.text('Phiên đăng nhập đã thay đổi.'), findsOneWidget);
    expect((await GrammarScoreRepository().readEvidence()).count, 0);
    router.pop();
    await settle(tester);
    await selectOwner(firstOwner);
    router.push('/grammar/lesson', extra: {'lessonId': 'grm_multiple_sections'});
    await settle(tester);
    expect(find.textContaining('Đã xem 0/2'), findsOneWidget);
    expect((await GrammarScoreRepository().readEvidence()).count, 0);
    expect(tester.takeException(), isNull);
  });

  for (final scenario in [(false, false, 320.0, false), (true, false, 390.0, false),
      (true, false, 320.0, false), (false, true, 390.0, false),
      (false, false, 390.0, true)]) {
    final (nouns, switchOwner, width, zero) = scenario;
    testWidgets('Delayed Grammar score after Back (nouns=$nouns switch=$switchOwner zero=$zero width=$width)',
        (tester) async {
      if (!CloudLearningCatalog.enabled) return;
      nounsReleased = nouns;
      zeroCorrect = zero;
      final lessonId = nouns ? 'grm_02_nouns' : 'grm_test';
      final sectionId = nouns ? 'grm-nouns_sub_1' : 'test-sub';
      final originalStore = SharedPreferencesStorePlatform.instance;
      final store = _RejectGrammarSubmissionDraft(
        lessonId: lessonId, sectionId: sectionId, afterBegin: true,
      )..rejecting = false;
      if (nouns) {
        SharedPreferencesStorePlatform.instance = store;
        addTearDown(() => SharedPreferencesStorePlatform.instance = originalStore);
      }
      final rpc = nouns ? '/rpc/submit_grammar_nouns_answers'
          : '/rpc/submit_assessment_answers';
      final beginRpc = nouns ? '/rpc/begin_grammar_nouns_attempt'
          : '/rpc/begin_assessment_attempt';
      final router = await open(tester, '/learning', Size(width, 844), 1);
      void openLesson() => router.push('/grammar/lesson', extra: {'lessonId': lessonId});
      openLesson();
      await settle(tester);
      await toPractice(tester);
      final options = find.byType(GrammarAnswerOption);
      if (nouns) {
        for (var i=0; i<nounQuestions.length; i++) {
          await tap(tester, options.at(nounQuestions[i]['correctIndex'] as int));
          if (i+1<nounQuestions.length) await tap(tester, find.text('Câu tiếp theo'));
        }
      } else {
        await tap(tester, options.at(2));
        await tap(tester, find.text('Câu tiếp theo'));
        await tap(tester, options.at(zero ? 0 : 1));
        await tap(tester, find.text('Câu tiếp theo'));
        await tap(tester, options.at(zero ? 0 : 2));
      }
      final gate = submitGate = Completer<void>();
      final submit = find.text('Nộp bài để kiểm tra');
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      for (var i=0; i<100 && !calls.any((p)=>p.endsWith(rpc)); i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump(const Duration(milliseconds:100));
      }
      expect(calls.where((p)=>p.endsWith(rpc)), hasLength(1));
      router.pop();
      await settle(tester);
      expect(find.byType(GrammarLessonDetailScreen), findsNothing);
      final firstOwner = owner;
      Future<void> selectOwner(String next) async {
        owner = next;
        final payload = base64Url.encode(utf8.encode(jsonEncode({'sub': owner})));
        await tester.runAsync(() => Supabase.instance.client.auth.setInitialSession(
          jsonEncode({
            'access_token':'e30.$payload.test', 'refresh_token':'test-refresh',
            'token_type':'bearer', 'expires_in':3600,
            'user':{'id':owner,'aud':'authenticated','role':'authenticated',
               'email':'navigation@example.test','created_at':'2026-01-01T00:00:00Z',
               'app_metadata':{},'user_metadata':{'full_name':'Test learner'}},
          }),
        ));
        await settle(tester);
        expect(UserScope.instance.owner, next);
      }
      if (switchOwner) await selectOwner('$firstOwner-b');
      gate.complete();
      for (var i=0;i<20;i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
        await tester.pump(const Duration(milliseconds:100));
      }
      Future<PracticeEvidence?> readReceipt() => tester.runAsync(() =>
          GrammarScoreRepository().readEvidenceForLesson(lessonId,subtopicId:sectionId));
      final receipt = (await readReceipt())!;
      if (switchOwner) {
        expect(receipt.count, 0);
        await selectOwner(firstOwner);
        expect((await readReceipt())!.count, 0);
        return;
      }
      final expected = nouns ? 49 : zero ? 0 : 2;
      expect((receipt.correct, receipt.total, receipt.count), (expected,nouns ? 49 : 3,1));
      expect(calls.where((p)=>p.endsWith(rpc)), hasLength(1));
      openLesson();
      await settle(tester);
      await toPractice(tester);
      final reviewAction = find.text(nouns ? 'Xem lại lời giải' : 'Thử lại');
      if (nouns) {
        expect(find.text('Thử lại'), findsNothing);
        expect(find.textContaining('Đã có kết quả'), findsOneWidget);
        // The explicit receipt-backed path is read-only: even a storage
        // implementation rejecting any rewrite of that attempt draft must
        // not be invoked by opening the already acknowledged review.
        final storage = UserScopedStorage();
        final originalReceipt = await tester.runAsync(() => storage.run(() async {
          final prefs = await storage.open();
          final raw = prefs.getString(GrammarScoreRepository.key)!;
          await prefs.remove(GrammarScoreRepository.key);
          return raw;
        }));
        final before = List<String>.of(calls);
        store.rejecting = true;
        await tap(tester, reviewAction);
        expect(find.textContaining('Chưa xác minh được lượt đã lưu'), findsOneWidget);
        expect(find.text('Xem lại lời giải'), findsOneWidget);
        expect(find.text('Thử lại'), findsNothing);
        expect(calls, before);
        expect(store.rejectedKeys, isEmpty);
        store.rejecting = false;
        await tester.runAsync(() => storage.run(() async {
          final prefs = await storage.open();
          await prefs.setString(GrammarScoreRepository.key, originalReceipt!);
        }));
        store.rejecting = true;
      }
      final staleReviewAction = nouns
          ? tester.widget<HubAction>(find.byWidgetPredicate((widget) =>
              widget is HubAction && widget.label == 'Xem lại lời giải')).onPressed
          : null;
      final reviewCount = calls.where((p) =>
          p.endsWith('/rpc/get_grammar_nouns_review')).length;
      await tap(tester, reviewAction);
      expect(calls.where((p)=>p.endsWith(beginRpc)), hasLength(1));
      expect(calls.where((p)=>p.endsWith(rpc)), hasLength(1));
      expect(tester.widget<GrammarAnswerOption>(options.first).answered, isTrue);
      expect((await readReceipt())!.count, 1);
      if (nouns) {
        expect(store.rejectedKeys, isEmpty);
        expect(calls.where((p) => p.endsWith('/rpc/get_grammar_nouns_review')),
            hasLength(reviewCount + 1));
        expect(await RoadmapProgressService().getAllCompletedLessonIds(),
            isNot(contains(lessonId)));
        store.rejecting = false;
        router.pop();
        await settle(tester);
        await selectOwner('$firstOwner-review-other');
        openLesson();
        await settle(tester);
        await toPractice(tester);
        expect(find.text('Xem lại lời giải'), findsNothing);
        staleReviewAction!();
        await settle(tester);
        expect((await readReceipt())!.count, 0);
        expect(calls.where((p) => p.endsWith('/rpc/get_grammar_nouns_review')),
            hasLength(reviewCount + 1));
        expect(calls.where((p)=>p.endsWith(rpc)), hasLength(1));
      }
    });
  }

  for (final throwOnFailure in [false, true]) {
    testWidgets('Grammar retries original receipt after write failure ($throwOnFailure)',
        (tester) async {
      if (!CloudLearningCatalog.enabled) return;
      final originalStore = SharedPreferencesStorePlatform.instance;
      final store = _FailGrammarReceiptOnce(throwOnFailure: throwOnFailure);
      SharedPreferencesStorePlatform.instance = store;
      addTearDown(() => SharedPreferencesStorePlatform.instance = originalStore);
      final router = await open(tester, '/learning',
          Size(throwOnFailure ? 390 : 320, 844), 1);
      router.push('/grammar/lesson', extra: {'lessonId': 'grm_test'});
      await settle(tester);
      await toPractice(tester);
      final options = find.byType(GrammarAnswerOption);
      await tap(tester, options.at(2));
      await tap(tester, find.text('Câu tiếp theo'));
      await tap(tester, options.at(1));
      await tap(tester, find.text('Câu tiếp theo'));
      await tap(tester, options.at(2));
      failReview = true;
      await tap(tester, find.text('Nộp bài để kiểm tra'));
      expect(find.textContaining('Chưa thể xác nhận kết quả'), findsOneWidget);
      expect((await GrammarScoreRepository().readEvidence()).count, 0);
      expect(store.receiptWrites, hasLength(1));
      failReview = false;
      await tap(tester, find.text('Thử lại'));
      final receipt = await GrammarScoreRepository().readEvidenceForLesson(
          'grm_test', subtopicId: 'test-sub');
      expect((receipt.correct, receipt.total, receipt.count), (2, 3, 1));
      expect(beginRequests, hasLength(1));
      expect(calls.where((p) => p.endsWith('/rpc/submit_assessment_answers')),
          hasLength(1));
      expect(store.receiptWrites.length, greaterThanOrEqualTo(2));
      expect(store.receiptWrites.toSet(), hasLength(1));
    });
  }

  for (final (width, height, scale, throwOnFailure) in const [
    (320.0, 568.0, 1.5, false),
    (390.0, 844.0, 1.0, true),
  ]) {
    testWidgets('Grammar completion retry preserves graded review at $width',
        (tester) async {
      if (!CloudLearningCatalog.enabled) return;
      final originalStore = SharedPreferencesStorePlatform.instance;
      final store = _FailGrammarCompletionOnce(throwOnFailure: throwOnFailure);
      SharedPreferencesStorePlatform.instance = store;
      addTearDown(() => SharedPreferencesStorePlatform.instance = originalStore);
      final router = await open(tester, '/learning', Size(width, height), scale,
          theme: width == 320 ? AppTheme.darkTheme : AppTheme.lightTheme);
      router.push('/grammar/lesson', extra: {'lessonId': 'grm_test'});
      await settle(tester);
      await toPractice(tester);

      final options = find.byType(GrammarAnswerOption);
      await tap(tester, options.at(2));
      await tap(tester, find.text('Câu tiếp theo'));
      await tap(tester, options.at(1));
      await tap(tester, find.text('Câu tiếp theo'));
      await tap(tester, options.at(2));
      await tap(tester, find.text('Nộp bài để kiểm tra'));

      // Server score and review already succeeded; only the owner envelope
      // carrying lesson completion was rejected (no speculative cache value).
      expect(tester.takeException(), isNull);
      expect(store.completionWrites, 1);
      expect(find.text('Chưa lưu được tiến độ bài học.'), findsOneWidget);
      expect(find.textContaining('Tiến độ đã được ghi nhận'), findsNothing);
      expect(tester.widget<GrammarAnswerOption>(options.at(2)).answered, isTrue);
      final receipt = await GrammarScoreRepository().readEvidenceForLesson(
          'grm_test', subtopicId: 'test-sub');
      expect((receipt.correct, receipt.total, receipt.count), (2, 3, 1));
      expect(await RoadmapProgressService().getAllCompletedLessonIds(),
          isNot(contains('grm_test')));
      expect(await RoadmapProgressService().getTodayCompletedLessonIds(),
          isNot(contains('grm_test')));

      await tap(tester, find.text('Câu tiếp theo'));
      await tap(tester, find.text('Câu tiếp theo'));
      await tap(tester, find.text('Xem kết quả'));
      expect(find.text('Đúng 2/3 câu'), findsOneWidget);
      await tap(tester, find.text('Về tab Bài tập'));
      expect(find.text('Chưa lưu được tiến độ bài học.'), findsOneWidget);

      final beforeRetry = List.of(calls);
      await rapidTaps(tester, find.text('Thử lại lưu tiến độ'));
      expect(find.text('Chưa lưu được tiến độ bài học.'), findsNothing);
      final message = find.textContaining('Tiến độ đã được ghi nhận');
      expect(message, findsOneWidget);
      final snack = find.ancestor(of: message, matching: find.byType(SnackBar));
      final background = tester.widget<SnackBar>(snack).backgroundColor!;
      final icon = tester.widget<Icon>(find.descendant(of: snack,
          matching: find.byIcon(Icons.check_circle_rounded)));
      for (final (foreground, minimum) in [
        (tester.widget<Text>(message).style!.color!, 4.5),
        (icon.color!, 3.0),
      ]) {
        final values = [foreground.computeLuminance(), background.computeLuminance()]..sort();
        expect((values.last + 0.05) / (values.first + 0.05),
            greaterThanOrEqualTo(minimum));
      }
      expect(await RoadmapProgressService().getAllCompletedLessonIds(),
          contains('grm_test'));
      expect(await RoadmapProgressService().getTodayCompletedLessonIds(),
          ['grm_test']);
      expect(store.completionWrites, 2);
      expect(calls, beforeRetry);
      expect(calls.where((p) => p.endsWith('/rpc/submit_assessment_answers')),
          hasLength(1));
      expect(calls.where((p) => p.endsWith('/rpc/get_assessment_review')),
          hasLength(1));
      final after = await GrammarScoreRepository().readEvidenceForLesson(
          'grm_test', subtopicId: 'test-sub');
      expect((after.correct, after.total, after.count), (2, 3, 1));
      expect(tester.takeException(), isNull);
    });
  }

  for (final (width, height, scale, afterBegin) in const [
    (320.0, 568.0, 1.5, false),
    (390.0, 844.0, 1.0, true),
  ]) {
    testWidgets('Grammar waits for durable submission identity at $width',
        (tester) async {
      if (!CloudLearningCatalog.enabled) return;
      // The first case uses the exact Nouns transport, the second the
      // compatible legacy transport and restores the same key after Back.
      final nouns = !afterBegin;
      nounsReleased = nouns;
      final lessonId = nouns ? 'grm_02_nouns' : 'grm_test';
      final sectionId = nouns ? 'grm-nouns_sub_1' : 'test-sub';
      final total = nouns ? nounQuestions.length : 3;
      final beginRpc = nouns ? '/rpc/begin_grammar_nouns_attempt'
          : '/rpc/begin_assessment_attempt';
      final submitRpc = nouns ? '/rpc/submit_grammar_nouns_answers'
          : '/rpc/submit_assessment_answers';
      final reviewRpc = nouns ? '/rpc/get_grammar_nouns_review'
          : '/rpc/get_assessment_review';
      final originalStore = SharedPreferencesStorePlatform.instance;
      final store = _RejectGrammarSubmissionDraft(
        lessonId: lessonId, sectionId: sectionId, afterBegin: afterBegin,
      );
      SharedPreferencesStorePlatform.instance = store;
      addTearDown(() => SharedPreferencesStorePlatform.instance = originalStore);

      final router = await open(tester, '/learning', Size(width, height), scale);
      Future<void> openLesson() async {
        router.push('/grammar/lesson', extra: {'lessonId': lessonId});
        await settle(tester);
        await toPractice(tester);
      }

      Future<Map> committedSection() async {
        final storage = UserScopedStorage();
        final raw = await storage.run(() async => (await storage.open())
            .getString(GrammarStudyCheckpointRepository.draftKey(lessonId)));
        return (jsonDecode(raw!) as Map)[sectionId] as Map;
      }

      await openLesson();
      final options = find.byType(GrammarAnswerOption);
      for (var i = 0; i < total; i++) {
        final choice = nouns ? nounQuestions[i]['correctIndex'] as int : [2, 1, 2][i];
        await tap(tester, options.at(choice));
        if (i + 1 < total) await tap(tester, find.text('Câu tiếp theo'));
      }
      final releaseChecks = calls.where((p) => p.endsWith('/rpc/get_grammar_nouns_section')).length;
      await tap(tester, find.text('Nộp bài để kiểm tra'));
      expect(store.rejectedKeys, isNotEmpty);
      expect(calls.where((p) => p.endsWith(beginRpc)), hasLength(afterBegin ? 1 : 0),
          reason: 'Do not begin before the submission key is durable.');
      expect(calls.where((p) => p.endsWith(submitRpc)), isEmpty,
          reason: 'Do not submit before the attempt checkpoint is durable.');
      expect(calls.where((p) => p.endsWith(reviewRpc)), isEmpty);
      expect((await GrammarScoreRepository().readEvidence()).count, 0);
      expect(find.textContaining('Chưa lưu được lượt làm'), findsOneWidget);
      expect(find.text('Đã chọn: $total/$total'), findsOneWidget);
      final committed = await committedSection();
      expect((committed['answers'] as Map).length, total);
      expect(committed['attemptId'], isNull);
      final originalKey = store.rejectedKeys.first;
      expect(committed['submissionKey'], afterBegin ? originalKey : isNull);

      if (afterBegin) {
        // The key was committed before begin; the attempt checkpoint was not.
        // Back/reopen must use the same key, and another owner sees no draft.
        final firstOwner = owner;
        router.pop();
        await settle(tester);
        Future<void> selectOwner(String next) async {
          owner = next;
          final payload = base64Url.encode(utf8.encode(jsonEncode({'sub': owner})));
          await tester.runAsync(() => Supabase.instance.client.auth.setInitialSession(
            jsonEncode({
              'access_token': 'e30.$payload.test',
              'refresh_token': 'test-refresh', 'token_type': 'bearer', 'expires_in': 3600,
              'user': {
                'id': owner, 'aud': 'authenticated', 'role': 'authenticated',
                'email': 'navigation@example.test', 'created_at': '2026-01-01T00:00:00Z',
                'app_metadata': {}, 'user_metadata': {'full_name': 'Test learner'},
              },
            }),
          ));
          await settle(tester);
          expect(UserScope.instance.owner, next);
        }
        await selectOwner('$firstOwner-other');
        await openLesson();
        expect(find.text('Đã chọn: 0/$total'), findsOneWidget);
        expect(find.text('Nộp bài để kiểm tra'), findsNothing);
        expect((await GrammarScoreRepository().readEvidence()).count, 0);
        router.pop();
        await settle(tester);
        await selectOwner(firstOwner);
        await openLesson();
        expect(find.text('Đã chọn: $total/$total'), findsOneWidget);
        expect((await committedSection())['submissionKey'], originalKey);
      }

      // No network gate change or new key is needed after local repair.
      store.rejecting = false;
      await tap(tester, find.text('Nộp bài để kiểm tra'));
      expect(find.textContaining('Chưa lưu được lượt làm'), findsNothing);
      expect(tester.widget<GrammarAnswerOption>(options.first).answered, isTrue);
      expect(calls.where((p) => p.endsWith(beginRpc)), hasLength(afterBegin ? 2 : 1));
      expect(beginRequests.map((row) => row['p_submission_key']).toSet(), {originalKey});
      expect(calls.where((p) => p.endsWith(submitRpc)), hasLength(1));
      expect(calls.where((p) => p.endsWith(reviewRpc)), hasLength(1));
      if (nouns) {
        expect(calls.where((p) => p.endsWith('/rpc/get_grammar_nouns_section')),
            hasLength(releaseChecks));
      }
      final receipt = await GrammarScoreRepository().readEvidenceForLesson(
          lessonId, subtopicId: sectionId);
      expect((receipt.correct, receipt.total, receipt.count),
          (nouns ? total : 2, total, 1));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Acknowledged Grammar score still opens review while draft writes fail',
      (tester) async {
    if (!CloudLearningCatalog.enabled) return;
    final originalStore = SharedPreferencesStorePlatform.instance;
    final store = _RejectGrammarSubmissionDraft(
      lessonId: 'grm_test', sectionId: 'test-sub', afterBegin: true,
    )..rejecting = false;
    SharedPreferencesStorePlatform.instance = store;
    addTearDown(() => SharedPreferencesStorePlatform.instance = originalStore);
    final router = await open(tester, '/learning', const Size(390, 844), 1);
    router.push('/grammar/lesson', extra: {'lessonId': 'grm_test'});
    await settle(tester);
    await toPractice(tester);
    final options = find.byType(GrammarAnswerOption);
    await tap(tester, options.at(2));
    await tap(tester, find.text('Câu tiếp theo'));
    await tap(tester, options.at(1));
    await tap(tester, find.text('Câu tiếp theo'));
    await tap(tester, options.at(2));
    failReview = true;
    await tap(tester, find.text('Nộp bài để kiểm tra'));
    final original = await GrammarScoreRepository().readEvidenceForLesson(
        'grm_test', subtopicId: 'test-sub');
    expect((original.correct, original.total, original.count), (2, 3, 1));
    // The server has acknowledged the score. Local draft failure must not
    // block a review-only retry or cause the original attempt to be submitted.
    store.rejecting = true;
    failReview = false;
    await tap(tester, find.text('Thử lại'));
    expect(store.rejectedKeys, isNotEmpty);
    expect(tester.widget<GrammarAnswerOption>(options.at(2)).answered, isTrue);
    expect(calls.where((p) => p.endsWith('/rpc/begin_assessment_attempt')), hasLength(1));
    expect(calls.where((p) => p.endsWith('/rpc/submit_assessment_answers')), hasLength(1));
    expect(calls.where((p) => p.endsWith('/rpc/get_assessment_review')), hasLength(2));
    final receipt = await GrammarScoreRepository().readEvidenceForLesson(
        'grm_test', subtopicId: 'test-sub');
    expect((receipt.correct, receipt.total, receipt.count), (2, 3, 1));
    await tap(tester, find.text('Câu tiếp theo'));
    await tap(tester, find.text('Câu tiếp theo'));
    await tap(tester, find.text('Xem kết quả'));
    expect(find.text('Đúng 2/3 câu'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('restored unsubmitted Grammar attempt rebinds the same key before scoring',
      (tester) async {
    if (!CloudLearningCatalog.enabled) return;
    final router = await open(tester, '/learning', const Size(390, 844), 1);
    void openLesson() =>
        router.push('/grammar/lesson', extra: {'lessonId': 'grm_test'});
    openLesson();
    await settle(tester);
    await toPractice(tester);
    final options = find.byType(GrammarAnswerOption);
    await tap(tester, options.at(2));
    await tap(tester, find.text('Câu tiếp theo'));
    await tap(tester, options.at(1));
    await tap(tester, find.text('Câu tiếp theo'));
    await tap(tester, options.at(2));
    failSubmit = true;
    await tap(tester, find.text('Nộp bài để kiểm tra'));
    expect(find.textContaining('Chưa thể xác nhận kết quả'), findsOneWidget);
    expect((await GrammarScoreRepository().readEvidence()).correct, isNull);
    expect(beginRequests, hasLength(1));
    expect(calls.where((p) => p.endsWith('/rpc/submit_assessment_answers')),
        hasLength(1));
    router.pop();
    await settle(tester);
    openLesson();
    await settle(tester);
    await toPractice(tester);
    mismatchBegin = true;
    // The persisted attempt is resumed through the retry action.
    await tap(tester, find.text('Thử lại'));
    expect(find.textContaining('Chưa thể xác nhận kết quả'), findsOneWidget);
    expect(beginRequests, hasLength(2));
    expect(calls.where((p) => p.endsWith('/rpc/submit_assessment_answers')),
        hasLength(1));
    expect((await GrammarScoreRepository().readEvidence()).correct, isNull);
    mismatchBegin = false;
    failSubmit = false;
    await tap(tester, find.text('Thử lại'));
    expect(beginRequests, hasLength(3));
    expect(beginRequests.map((row) => row['p_submission_key']).toSet(), hasLength(1));
    expect(beginRequests.every((row) => row['p_resource_id'] == 'grm_test' &&
        row['p_unit_id'] == 'test-sub'), isTrue);
    expect(calls.where((p) => p.endsWith('/rpc/submit_assessment_answers')),
        hasLength(2));
    final receipt = await GrammarScoreRepository().readEvidenceForLesson(
        'grm_test', subtopicId: 'test-sub');
    expect((receipt.correct, receipt.total, receipt.count), (2, 3, 1));
    expect(tester.takeException(), isNull);
  });

  test('Grammar label projection preserves ambiguous and plain source text', () {
    const prefixed = ['A. a', 'B. an', 'C. some', 'D. many'];
    expect(GrammarAnswerOption.displayAnswers(prefixed),
        ['a', 'an', 'some', 'many']);
    expect(prefixed, ['A. a', 'B. an', 'C. some', 'D. many']);
    expect(
      GrammarAnswerOption.displayAnswers(['A. A. Milne', 'B. J. Austen']),
      ['A. Milne', 'J. Austen'],
    );
    expect(
      GrammarAnswerOption.displayAnswers(['A.\tword', 'B.  phrase']),
      ['word', 'phrase'],
    );
    for (final source in [
      <String>[],
      ['A. single'],
      ['ordinary', 'answer'],
      ['A. Smith', 'Jones'],
      ['A. Smith', 'A. Jones'],
      ['B. answer', 'A. answer'],
      ['A) answer', 'B) answer'],
      ['a. answer', 'b. answer'],
      ['A. ', 'B. answer'],
      ['A.answer', 'B.answer'],
      [' A. answer', 'B. answer'],
    ]) {
      expect(GrammarAnswerOption.displayAnswers(source), source);
    }
  });

  if (CloudLearningCatalog.enabled) {
    for (final width in [320.0, 390.0]) {
      for (final brightness in [Brightness.light, Brightness.dark]) {
        testWidgets(
          'Exact Nouns question 2 shows one label per option at $width $brightness',
          (tester) async {
            nounsReleased = true;
            final router = await open(
              tester,
              '/learning',
              Size(width, 844),
              1.5,
              theme: brightness == Brightness.dark
                  ? AppTheme.darkTheme
                  : AppTheme.lightTheme,
            );
            router.push('/grammar/lesson', extra: {'lessonId': 'grm_02_nouns'});
            await settle(tester);
            await toPractice(tester);
            final choices = find.byType(GrammarAnswerOption);
            await tap(tester, choices.first);
            await tap(tester, find.text('Câu tiếp theo'));
            expect(find.text('CÂU 2 / ${nounQuestions.length}'), findsOneWidget);

            // The pinned source has the same already-labelled option shape as
            // the signed-in Supabase question observed on the current Web.
            const raw = ['A. a', 'B. an', 'C. some', 'D. many'];
            const display = ['a', 'an', 'some', 'many'];
            expect(nounQuestions[1]['options'], raw);
            expect(choices, findsNWidgets(raw.length));
            for (var i = 0; i < raw.length; i++) {
              final option = choices.at(i);
              final label = String.fromCharCode(65 + i);
              final widget = tester.widget<GrammarAnswerOption>(option);
              expect(widget.answer, raw[i]);
              expect(widget.label, label);
              Finder descendant(Finder matching) =>
                  find.descendant(of: option, matching: matching);
              expect(descendant(find.text(label)), findsOneWidget);
              expect(descendant(find.text(raw[i])), findsNothing);
              expect(descendant(find.text(display[i])), findsOneWidget);
              expect(
                descendant(find.byWidgetPredicate(
                  (w) => w is Semantics &&
                      w.properties.label == '$label. ${display[i]}',
                )),
                findsOneWidget,
              );
            }
            await tap(tester, choices.at(2));
            expect(tester.widget<GrammarAnswerOption>(choices.at(2)).selected,
                isTrue);
            expect(tester.widget<GrammarAnswerOption>(choices.at(2)).answer,
                raw[2]);
            expect(beginRequests, isEmpty);
            expect((await GrammarScoreRepository().readEvidence()).correct,
                isNull);
            expect(tester.takeException(), isNull);
          },
        );
      }
    }
  }

  if (CloudLearningCatalog.enabled) {
    for (final width in [320.0, 390.0]) {
      for (final brightness in [Brightness.light, Brightness.dark]) {
        testWidgets(
          'Exact Nouns wrong-answer review projects labels at $width $brightness',
          (tester) async {
            nounsReleased = true;
            final target = nounQuestions[1];
            nounWrongQuestionId = target['id'] as String;
            const raw = ['A. a', 'B. an', 'C. some', 'D. many'];
            const display = ['a', 'an', 'some', 'many'];
            expect(target['options'], raw);
            expect(target['correctIndex'], 2);
            final router = await open(
              tester,
              '/learning',
              Size(width, 844),
              1.5,
              theme: brightness == Brightness.dark
                  ? AppTheme.darkTheme
                  : AppTheme.lightTheme,
            );
            router.push('/grammar/lesson', extra: {'lessonId': 'grm_02_nouns'});
            await settle(tester);
            await toPractice(tester);
            final options = find.byType(GrammarAnswerOption);
            for (var index = 0; index < nounQuestions.length; index++) {
              final selected = int.parse(expectedNounAnswer(nounQuestions[index]));
              await tap(tester, options.at(selected));
              if (index + 1 < nounQuestions.length) {
                await tap(tester, find.text('Câu tiếp theo'));
              }
            }
            // The source answers remain private until the exact section is
            // submitted; navigation and display changes cannot score it early.
            expect(beginRequests, isEmpty);
            expect((await GrammarScoreRepository().readEvidence()).correct, isNull);
            await tap(tester, find.text('Nộp bài để kiểm tra'));
            expect(beginRequests, hasLength(1));
            final receipt = await GrammarScoreRepository().readEvidenceForLesson(
                'grm_02_nouns', subtopicId: nounSections.first['id'] as String);
            expect((receipt.correct, receipt.total, receipt.count), (48, 49, 1));
            await tap(tester, find.text('Xem tất cả'));
            final grid = find.byType(GridView);
            final finalQuestion = find.descendant(
                of: grid, matching: find.text('49'));
            await tester.scrollUntilVisible(finalQuestion, 300,
                scrollable: find.descendant(of: grid, matching: find.byType(Scrollable)));
            await tap(tester, finalQuestion);
            await tap(tester, find.text('Xem kết quả'));
            expect(find.text('Đúng 48/49 câu'), findsOneWidget);
            final beforeReview = List.of(calls);
            await tap(tester, find.text('Ôn câu sai'));
            final review = find.byKey(const ValueKey('grammar-wrong-review-screen'));
            expect(review, findsOneWidget);
            expect(find.text('CÂU 1 / 1'), findsOneWidget);
            final theme = brightness == Brightness.dark ? 'dark' : 'light';
            await capture(tester, 'nouns-${width.toInt()}-$theme-wrong-review');
            expect(options, findsNWidgets(raw.length));
            for (var i = 0; i < raw.length; i++) {
              final option = options.at(i);
              final label = String.fromCharCode(65 + i);
              final widget = tester.widget<GrammarAnswerOption>(option);
              expect(widget.answer, raw[i]);
              expect(widget.label, label);
              expect(find.descendant(of: option, matching: find.text(label)),
                  findsOneWidget);
              expect(find.descendant(of: option, matching: find.text(raw[i])),
                  findsNothing);
              expect(find.descendant(of: option, matching: find.text(display[i])),
                  findsOneWidget);
              expect(find.descendant(
                of: option,
                matching: find.byWidgetPredicate((w) => w is Semantics &&
                    w.properties.label == '$label. ${display[i]}'),
              ), findsOneWidget);
            }
            await tap(tester, options.at(2));
            await tap(tester, find.text('Kiểm tra'));
            final correct = tester.widget<GrammarAnswerOption>(options.at(2));
            expect(correct.correct, isTrue);
            expect(correct.selected, isTrue);
            expect(correct.answer, raw[2]);
            expect(correct.answered, isTrue);
            await tap(tester, find.text('Về kết quả'));
            expect(find.text('Đúng 48/49 câu'), findsOneWidget);
            expect(calls, beforeReview);
            final after = await GrammarScoreRepository().readEvidenceForLesson(
                'grm_02_nouns', subtopicId: nounSections.first['id'] as String);
            expect((after.correct, after.total, after.count), (48, 49, 1));
            expect(target['options'], raw);
            expect(tester.takeException(), isNull);
          },
        );
      }
    }
  }

  for (final width in [320.0, 390.0]) {
    testWidgets('Exact Nouns gate and original 49-question score at $width', (tester) async {
      if (!CloudLearningCatalog.enabled) return;
      final router = await open(tester, '/learning', Size(width, 844), 1);
      router.push('/grammar/lesson', extra: {'lessonId': 'grm_02_nouns'});
      await settle(tester);
      expect(find.text('Lý thuyết'), findsWidgets);
      final releaseGate = releaseCheckGate = Completer<void>();
      addTearDown(() {
        if (!releaseGate.isCompleted) releaseGate.complete();
      });
      await toPractice(tester);
      final loading = find.text('Đang kiểm tra khả năng chấm điểm…');
      final failed = find.textContaining('Chưa xác minh được khả năng chấm điểm.');
      final retryCheck = find.text('Thử lại kiểm tra chấm điểm');
      expect(loading, findsOneWidget);
      expect(find.textContaining('Chưa mở chấm điểm phần này'), findsNothing);
      expect(tester.widget<GrammarAnswerOption>(
          find.byType(GrammarAnswerOption).first).onTap, isNull);
      releaseGate.complete();
      releaseCheckGate = null;
      await settle(tester);
      expect(loading, findsNothing);
      final unavailable = find.textContaining('Chưa mở chấm điểm phần này');
      final retryRelease = find.text('Thử lại mở chấm điểm');
      expect(unavailable, findsOneWidget);
      expect((await GrammarScoreRepository().readEvidence()).correct, isNull);
      final option = find.byType(GrammarAnswerOption);
      expect(tester.widget<GrammarAnswerOption>(option.first).onTap, isNull);
      await capture(tester, 'nouns-${width.toInt()}-unavailable');
      releaseTransportFails = true;
      await tap(tester, retryRelease);
      expect(failed, findsOneWidget);
      expect(unavailable, findsNothing);
      expect(tester.widget<GrammarAnswerOption>(option.first).onTap, isNull);
      expect(calls.where((p) => p.contains('/rpc/begin_grammar_')), isEmpty);
      releaseTransportFails = false;
      nounsReleased = true;
      nounsMismatch = true;
      await tap(tester, retryCheck);
      expect(failed, findsOneWidget);
      expect(unavailable, findsNothing);
      expect(tester.widget<GrammarAnswerOption>(option.first).onTap, isNull);
      nounsMismatch = false;
      await tap(tester, retryCheck);
      expect(unavailable, findsNothing);
      expect(failed, findsNothing);
      expect(loading, findsNothing);
      expect(tester.widget<GrammarAnswerOption>(option.first).onTap, isNotNull);
      for (var i = 0; i < nounQuestions.length; i++) {
        expect(find.text('CÂU ${i + 1} / ${nounQuestions.length}'), findsOneWidget);
        await tap(tester, option.at(nounQuestions[i]['correctIndex'] as int));
        if (i + 1 < nounQuestions.length) {
          await tap(tester, find.text('Câu tiếp theo'));
        }
      }
      failReview = true;
      await tap(tester, find.text('Nộp bài để kiểm tra'));
      expect(find.textContaining('Đã nộp bài · Chưa tải được phần giải thích'), findsOneWidget);
      var score = await GrammarScoreRepository().readEvidenceForLesson(
          'grm_02_nouns', subtopicId: 'grm-nouns_sub_1');
      expect((score.correct, score.total, score.count), (49, 49, 1));
      failReview = false;
      if (width == 390) {
        // A persisted exact backend marker must route the old attempt to
        // exact review after navigation, not begin a generic/new attempt.
        router.pop();
        await settle(tester);
        router.push('/grammar/lesson', extra: {'lessonId': 'grm_02_nouns'});
        await settle(tester);
        await toPractice(tester);
      } else {
        await tap(tester, find.text('Thử lại kết nối'));
      }
      await tap(tester, find.text(width == 390 ? 'Xem lại lời giải' : 'Thử lại'));
      score = await GrammarScoreRepository().readEvidenceForLesson(
          'grm_02_nouns', subtopicId: 'grm-nouns_sub_1');
      expect((score.correct, score.total, score.count), (49, 49, 1));
      expect(calls.where((p) => p.endsWith('/rpc/begin_grammar_nouns_attempt')), hasLength(1));
      expect(calls.where((p) => p.endsWith('/rpc/submit_grammar_nouns_answers')), hasLength(1));
      expect(calls.where((p) => p.endsWith('/rpc/begin_assessment_attempt')), isEmpty);
      expect(calls.where((p) => p.endsWith('/rpc/submit_assessment_answers')), isEmpty);
      expect(tester.widget<GrammarAnswerOption>(option.first).answered, isTrue);
      expect(await RoadmapProgressService().getAllCompletedLessonIds(),
          isNot(contains('grm_02_nouns')));
      await capture(tester, 'nouns-${width.toInt()}-reviewed');
      expect(tester.takeException(), isNull);
    });
  }

  for (final width in [320.0, 390.0]) {
    testWidgets('Remaining exact Grammar gate and independent source score at $width', (tester) async {
      if (!CloudLearningCatalog.enabled) return;
      final lesson = width == 320 ? 'grm_01_word_forms' : 'b11_prepositions';
      final section = remainingSections[lesson]!['id'] as String;
      final questions = remainingQuestions[lesson]!;
      final expected = width == 320 ? questions.length : 0;
      final router = await open(tester, '/learning', Size(width, 844), 1);
      router.push('/grammar/lesson', extra: {'lessonId': lesson});
      await settle(tester);
      expect(find.text('Lý thuyết'), findsWidgets);
      final releaseGate = releaseCheckGate = Completer<void>();
      addTearDown(() {
        if (!releaseGate.isCompleted) releaseGate.complete();
      });
      await toPractice(tester);
      final loading = find.text('Đang kiểm tra khả năng chấm điểm…');
      final failed = find.textContaining('Chưa xác minh được khả năng chấm điểm.');
      final retryCheck = find.text('Thử lại kiểm tra chấm điểm');
      expect(loading, findsOneWidget);
      expect(find.textContaining('Chưa mở chấm điểm phần này'), findsNothing);
      expect(tester.widget<GrammarAnswerOption>(
          find.byType(GrammarAnswerOption).first).onTap, isNull);
      releaseGate.complete();
      releaseCheckGate = null;
      await settle(tester);
      expect(loading, findsNothing);
      final blocked = find.textContaining('Chưa mở chấm điểm phần này');
      final retryRelease = find.text('Thử lại mở chấm điểm');
      final option = find.byType(GrammarAnswerOption);
      expect(blocked, findsOneWidget);
      expect((await GrammarScoreRepository().readEvidenceForLesson(lesson, subtopicId: section)).correct, isNull);
      expect(tester.widget<GrammarAnswerOption>(option.first).onTap, isNull);
      await capture(tester, 'remaining-${width.toInt()}-unavailable');
      releaseTransportFails = true;
      await tap(tester, retryRelease);
      expect(failed, findsOneWidget);
      expect(blocked, findsNothing);
      expect(tester.widget<GrammarAnswerOption>(option.first).onTap, isNull);
      expect(calls.where((p) => p.contains('/rpc/begin_grammar_')), isEmpty);
      releaseTransportFails = false;
      remainingReleased = true;
      remainingMismatch = true;
      await tap(tester, retryCheck);
      expect(failed, findsOneWidget);
      expect(blocked, findsNothing);
      expect(tester.widget<GrammarAnswerOption>(option.first).onTap, isNull);
      remainingMismatch = false;
      await tap(tester, retryCheck);
      expect(blocked, findsNothing);
      expect(failed, findsNothing);
      expect(loading, findsNothing);
      expect(tester.widget<GrammarAnswerOption>(option.first).onTap, isNotNull);
      for (var i=0; i<questions.length; i++) {
        expect(find.text('CÂU ${i+1} / ${questions.length}'), findsOneWidget);
        final correct = questions[i]['correctIndex'] as int;
        final selected = width == 320 ? correct : (correct + 1) % (questions[i]['options'] as List).length;
        await tap(tester, option.at(selected));
        if (i+1<questions.length) await tap(tester, find.text('Câu tiếp theo'));
      }
      failReview = true;
      await tap(tester, find.text('Nộp bài để kiểm tra'));
      expect(find.textContaining('Đã nộp bài · Chưa tải được phần giải thích'), findsOneWidget);
      var receipt = await GrammarScoreRepository().readEvidenceForLesson(lesson, subtopicId: section);
      expect((receipt.correct,receipt.total,receipt.count), (expected,questions.length,1));
      failReview = false;
      if (width == 390) {
        router.pop();
        await settle(tester);
        router.push('/grammar/lesson', extra: {'lessonId': lesson});
        await settle(tester);
        await toPractice(tester);
      } else {
        await tap(tester, find.text('Thử lại kết nối'));
      }
      await tap(tester, find.text(width == 390 ? 'Xem lại lời giải' : 'Thử lại'));
      receipt = await GrammarScoreRepository().readEvidenceForLesson(lesson, subtopicId: section);
      expect((receipt.correct,receipt.total,receipt.count), (expected,questions.length,1));
      expect(calls.where((p) => p.endsWith('/rpc/begin_grammar_remaining_attempt')), hasLength(1));
      expect(calls.where((p) => p.endsWith('/rpc/submit_grammar_remaining_answers')), hasLength(1));
      expect(calls.where((p) => p.endsWith('/rpc/begin_assessment_attempt')), isEmpty);
      expect(calls.where((p) => p.endsWith('/rpc/submit_assessment_answers')), isEmpty);
      expect(calls.where((p) => p.endsWith('/rpc/begin_grammar_nouns_attempt')), isEmpty);
      expect(tester.widget<GrammarAnswerOption>(option.first).answered, isTrue);
      expect(await RoadmapProgressService().getAllCompletedLessonIds(), isNot(contains(lesson)));
      final other = width == 320 ? 'b11_prepositions' : 'grm_01_word_forms';
      expect((await GrammarScoreRepository().readEvidenceForLesson(other)).correct, isNull);
      await capture(tester, 'remaining-${width.toInt()}-reviewed');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Timed route reopens the saved section without grading', (
    tester,
  ) async {
    if (!CloudLearningCatalog.enabled) return;
    final router = await open(tester, '/learning', const Size(390, 844), 1);
    router.push(
      '/grammar/lesson',
      extra: {'lessonId': 'grm_multiple_sections', 'initialSubtopicIndex': 1},
    );
    await settle(tester);
    await toPractice(tester);
    await tap(tester, find.byType(GrammarAnswerOption).first);
    await tap(tester, find.text('Câu tiếp theo'));
    final saved = await GrammarStudyCheckpointRepository().load();
    expect(saved?.subtopicId, 'progress-second');
    final checkpoint = saved!;
    router.pop();
    await settle(tester);

    void resume() => router.push('/grammar/lesson', extra: {
      'lessonId': checkpoint.lessonId,
      'resumeSubtopicId': checkpoint.subtopicId,
      'sessionMinutes': 1,
    });

    resume();
    await settle(tester);
    expect(find.text('CÂU 2 / 2'), findsOneWidget);
    expect(find.textContaining('Phiên học · Còn'), findsOneWidget);
    await tester.pump(const Duration(minutes: 1));
    await settle(tester);
    expect(find.text('Đã hết giờ phiên học'), findsOneWidget);
    expect(calls.where((path) => path.contains('assessment')), isEmpty);
    await tap(tester, find.text('Dừng và giữ tiến độ'));
    expect(find.byType(GrammarLessonDetailScreen), findsNothing);

    resume();
    await settle(tester);
    expect(find.text('CÂU 2 / 2'), findsOneWidget);
    expect(calls.where((path) => path.contains('assessment')), isEmpty);
    router.pop();
    await settle(tester);
  });

  testWidgets('Load, Retry same lesson, missing and theory-only states', (
    tester,
  ) async {
    if (!CloudLearningCatalog.enabled) return;
    final router = await open(tester, '/learning', const Size(390, 844), 1);
    offline = true;
    router.push('/grammar/lesson', extra: {'lessonId': 'grm_test'});
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byType(GrammarLessonDetailScreen), findsOneWidget);
    expect(find.text('Bài học ngữ pháp'), findsOneWidget);
    await settle(tester);
    expect(find.text('Thử lại'), findsOneWidget);
    offline = false;
    await tap(tester, find.text('Thử lại'));
    expect(
      tester
          .widget<GrammarLessonDetailScreen>(
            find.byType(GrammarLessonDetailScreen),
          )
          .lessonId,
      'grm_test',
    );
    expect(find.text('Bài tập'), findsOneWidget);
    router.pop();
    await settle(tester);
    router.push('/grammar/lesson', extra: {'lessonId': 'fixture-unknown'});
    await settle(tester);
    expect(find.text('Không tìm thấy bài học'), findsOneWidget);
    router.pop();
    await settle(tester);
    router.push('/grammar/lesson', extra: {'lessonId': 'grm_empty'});
    await settle(tester);
    await toPractice(tester);
    expect(find.text('Mục này tập trung vào phần lý thuyết'), findsOneWidget);
    expect(find.byType(GrammarAnswerOption), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'Local sample gives immediate feedback and locks the first choice',
    (tester) async {
      if (CloudLearningCatalog.enabled) return;
      final router = await open(
        tester,
        '/learning/grammar',
        const Size(390, 844),
        1,
      );
      // Inject a synthetic keyed lesson into the repository fixture only.
      GrammarLessonsRepository.fixtureLoaderForTesting = () async => [
        {...basic, 'id': 'sample_a2_comparatives', 'slug': 'sample-a2-comparatives'},
      ];
      GrammarLessonsRepository.instance.clearCache();
      addTearDown(() {
        GrammarLessonsRepository.fixtureLoaderForTesting = null;
        GrammarLessonsRepository.instance.clearCache();
      });
      router.push(
        '/grammar/lesson',
        extra: {'lessonId': 'sample_a2_comparatives'},
      );
      await settle(tester);
      await toPractice(tester);
      final options = find.byType(GrammarAnswerOption);
      await tap(tester, options.at(1));
      expect(tester.widget<GrammarAnswerOption>(options.at(1)).answered, isTrue);
      expect(find.textContaining('Chưa đúng!'), findsNothing);
      expect(find.text('Nộp bài'), findsNothing);
      await tester.ensureVisible(options.first);
      await tester.tap(options.first, warnIfMissed: false);
      await settle(tester);
      expect(
        tester.widget<GrammarAnswerOption>(options.at(1)).selected,
        isTrue,
      );
      await tap(tester, find.text('Câu tiếp theo'));
      await tap(tester, options.at(1));
      expect(find.textContaining('Chính xác!'), findsNothing);
      await tap(tester, find.text('Câu tiếp theo'));
      await tap(tester, options.first);
      await tap(tester, find.text('Xem kết quả'));
      expect(find.text('Đúng 1/3 câu'), findsOneWidget);
      await tap(tester, find.text('Ôn câu sai'));
      expect(find.text('CÂU 1 / 2'), findsOneWidget);
      await tap(tester, options.first);
      await rapidTaps(tester, find.text('Kiểm tra'));
      expect(find.text('CÂU 1 / 2'), findsOneWidget);
      await rapidTaps(tester, find.text('Câu tiếp theo'));
      expect(find.text('CÂU 2 / 2'), findsOneWidget);
      expect(
        tester.widget<GrammarAnswerOption>(options.first).selected,
        isFalse,
      );
      await tap(tester, options.first);
      await rapidTaps(tester, find.text('Kiểm tra'));
      expect(
        tester.widget<GrammarAnswerOption>(options.first).answered,
        isTrue,
      );
      await tap(tester, find.byTooltip('Quay lại'));
      expect(
        find.byKey(const ValueKey('grammar-summary-screen')),
        findsOneWidget,
      );
      expect(find.text('Đúng 1/3 câu'), findsOneWidget);
    },
  );
  testWidgets('Pending exact Grammar does not substitute a local practice', (tester) async {
    if (!CloudLearningCatalog.enabled) return;
    const lesson = 'grm_01_word_forms';
    const section = 'grm-word-forms_sub_1';
    final router = await open(tester, '/learning', const Size(390, 844), 1);
    router.push('/grammar/lesson', extra: {'lessonId': lesson});
    await settle(tester);
    await toPractice(tester);
    expect(find.textContaining('Chưa mở chấm điểm phần này'), findsOneWidget);
    expect(find.byKey(const ValueKey('grammar-original-practice-$section')), findsNothing);
    expect(await GrammarOriginalReceipts().read(), isEmpty);
    expect(await GrammarScoreRepository().readHistory(), isEmpty);
    expect(calls.where((p) => p.contains('/rpc/begin_grammar_') ||
        p.contains('/rpc/submit_grammar_')), isEmpty);
    expect(tester.widget<GrammarAnswerOption>(
        find.byType(GrammarAnswerOption).first).onTap, isNull);
    expect(tester.takeException(), isNull);
  });

}
