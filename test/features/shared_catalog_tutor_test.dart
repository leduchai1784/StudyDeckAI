import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/ai_tutor/screens/ai_tutor_chat_screen.dart';
import 'package:studydeck_ai/features/ai_tutor/services/ai_gateway.dart';
import 'package:studydeck_ai/features/ai_tutor/services/shared_catalog_lookup_service.dart';
import 'package:studydeck_ai/features/ai_tutor/services/shared_catalog_synthesis_service.dart';
import 'package:studydeck_ai/features/ai_tutor/widgets/ai_center_overview.dart';
import 'package:studydeck_ai/features/ai_tutor/widgets/shared_catalog_lookup_pane.dart';

const _chunk = 'a5000000-0000-4000-8000-000000000001';
const _quote = 'Fixture-only source excerpt.';
String _digest(String value) => sha256.convert(utf8.encode(value)).toString();

Map<String, Object?> _citation({String quote = _quote}) => {
      'chunkId': _chunk,
      'sourceId': 'fixture-only',
      'sourceRevision': 'rev1',
      'payloadSha256': List.filled(64, 'a').join(),
      'excerptSha256': _digest(quote),
      'namespace': 'studydeck.catalog.v1.cefr',
      'courseId': 'a2000000-0000-4000-8000-000000000001',
      'lessonId': 'a3000000-0000-4000-8000-000000000001',
      'vocabularyId': 'a4000000-0000-4000-8000-000000000001',
      'locator': 'meaning',
      'title': 'Fixture source',
      'excerpt': quote,
      'sourceUrl': 'https://example.test/source',
      'licenseId': 'FAKE_TEST_ONLY',
      'licenseUrl': 'https://example.test/license',
      'attribution': 'Fixture-only attribution',
    };

Map<String, Object?> _hit({String quote = _quote}) => {
      'output': {
        'grounding': 'reference_used',
        'text': 'Related excerpt only.',
        'citations': [_citation(quote: quote)],
      },
    };
const _miss = {
  'output': {
    'grounding': 'insufficient_evidence',
    'text': 'No source.',
    'citations': [],
  },
};
const _available = {
  'output': {'available': true},
};

Finder get _materials => find.byKey(const ValueKey('ai-tutor-mode-materials'));
Finder get _ordinary => find.byKey(const ValueKey('ai-tutor-mode-chat'));
Finder get _query => find.byKey(const ValueKey('shared-rag-query'));
Finder get _submit => find.byKey(const ValueKey('shared-rag-submit'));
Finder get _citationButton => find.byKey(const ValueKey('shared-rag-citation-$_chunk'));
Finder get _retry => find.byKey(const ValueKey('shared-rag-retry'));

Future<void> _mount(
  WidgetTester tester, double width, GoRouter router,
) async {
  await tester.binding.setSurfaceSize(Size(width, 800));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  addTearDown(router.dispose);
  await tester.pumpWidget(MaterialApp.router(
    theme: width == 320 ? AppTheme.lightTheme : AppTheme.darkTheme,
    routerConfig: router,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.5)),
      child: child!,
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Public source-only endpoint independent; QA opt-in retains old route', () {
    final site = Uri.parse('https://studydeck-ai-omega.vercel.app');
    String? route(bool qa, bool publicExamples, Uri origin) => sharedCatalogEndpoint(
      qaOptedIn: qa, publicExamplesOptedIn: publicExamples, web: true,
      platform: TargetPlatform.android, origin: origin,
    );
    expect(route(false, false, site), isNull);
    expect(route(true, false, site), 'shared-catalog-lookup');
    expect(route(false, true, site), 'shared-catalog-public-examples');
    expect(route(true, true, site), 'shared-catalog-lookup');
    expect(route(false, true, Uri.parse('https://preview.vercel.app')), isNull);
  });

  test('Public lookup rejects pilot and forged field digest', () async {
    final scope = UserScope.forTesting()..selectForTesting('A');
    addTearDown(scope.dispose);
    final citation = {
      ..._citation(),
      'namespace': 'studydeck.catalog.v1.ielts_open',
      'sourceId': 'word_atlas_cc_by_4',
      'sourceRevision': 'c892cccac179b3812693282b84f9f0c4653b224f302a111cd2f980e091c91ca5',
      'locator': 'example',
      'sourceUrl': 'https://github.com/designfuchen/word-atlas',
      'licenseId': 'CC-BY-4.0',
      'licenseUrl': 'https://creativecommons.org/licenses/by/4.0/',
      'attribution': 'Word Atlas contributors — CC BY 4.0; English example unchanged.',
    };
    citation['payloadSha256'] = _digest(jsonEncode([
      'studydeck.shared.vocabulary.extract.v1', citation['namespace'],
      citation['courseId'], citation['lessonId'], citation['vocabularyId'],
      citation['sourceId'], citation['sourceRevision'],
      '4800220c8f0d293bab804ebc02eca3f77ac40c5c288226298c813950690dc7fb',
      citation['title'], citation['locator'], citation['excerpt'],
    ]));
    Map<String, Object?> current = citation;
    final lookup = SharedCatalogLookupService.forTesting((body) async =>
      {'output': {'grounding': 'reference_used', 'text': 'Related', 'citations': [current]}},
      scope, publicExamples: true);
    expect((await lookup.lookup('example')).hasEvidence, isTrue);
    for (final mutation in [
      {'locator': 'meaning'},
      {'payloadSha256': List.filled(64, 'b').join()},
      {'attribution': 'Word Atlas contributors — CC BY 4.0; English example unchanged, selected ex[0].'},
    ]) {
      current = {...citation, ...mutation};
      await expectLater(lookup.lookup('example'), throwsA(isA<SharedCatalogLookupException>()));
    }
  });

  for (final width in [320.0, 390.0]) {
    testWidgets('Public examples pane never offers provider at $width', (tester) async {
      final scope = UserScope.forTesting()..selectForTesting('A');
      addTearDown(scope.dispose);
      final calls = <Map<String, Object?>>[];
      final lookup = SharedCatalogLookupService.forTesting((body) async {
        calls.add(Map.of(body));
        return _miss;
      }, scope, publicExamples: true);
      final synthesis = SharedCatalogSynthesisService.forTesting((_) async {
        throw StateError('Provider never invoked');
      }, scope);
      final preflight = SharedCatalogModelPreflightService.forTesting((_) async {
        throw StateError('Provider never invoked');
      }, scope);
      final router = GoRouter(routes: [
        GoRoute(path: '/', builder: (_, __) => Scaffold(
          body: SharedCatalogLookupPane(
            service: lookup, scope: scope, accessLease: scope.capture(),
            checking: false, onRetryAccess: () {},
            synthesisService: synthesis, modelPreflightService: preflight,
          ),
        )),
      ]);
      await _mount(tester, width, router);
      expect(find.text('Tra cứu ví dụ có nguồn…'), findsOneWidget);
      expect(find.byKey(const ValueKey('shared-model-preflight-check')), findsNothing);
      expect(find.byKey(const ValueKey('shared-synthesis-entry')), findsNothing);
      await tester.enterText(_query, 'example of fixture');
      await tester.pump();
      expect(tester.widget<IconButton>(_submit).onPressed, isNotNull);
      await tester.tap(_submit);
      await tester.pumpAndSettle();
      expect(calls, [{'operation': 'lookup', 'query': 'example of fixture'}]);
      expect(find.text('Chưa tìm thấy học liệu phù hợp.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }


  test('Metadata preflight route independently opts in and only canonical web', () {
    final site = Uri.parse('https://studydeck-ai-omega.vercel.app');
    expect(sharedModelPreflightRouteEnabled(modelPreflightOptIn: true,
        retrievalOptIn: true, web: true, origin: site), isTrue);
    for (final options in [
      (false, true, true, site),
      (true, false, true, site),
      (true, true, false, site),
      (true, true, true, Uri.parse('https://branch.vercel.app')),
      (true, true, true, Uri.parse('http://studydeck-ai-omega.vercel.app')),
    ]) {
      expect(sharedModelPreflightRouteEnabled(modelPreflightOptIn: options.$1,
          retrievalOptIn: options.$2, web: options.$3, origin: options.$4), isFalse);
    }
    if (!const bool.fromEnvironment('ENABLE_SHARED_RAG_MODEL_PREFLIGHT')) {
      expect(SharedCatalogModelPreflightService.maybeProduction(), isNull);
    }
  });

  test('Metadata service exact redacted DTO only; no raw payload or guest access', () async {
    final scope = UserScope.forTesting()..selectForTesting('A');
    addTearDown(scope.dispose);
    final calls = <Map<String, Object?>>[];
    Object? response = {'output': {'model': sharedPreflightModel, 'documentedServedVersion': sharedPreflightDocumentedVersion, 'status': 'listed'}};
    final service = SharedCatalogModelPreflightService.forTesting((body) async {
      calls.add(Map.of(body));
      return response;
    }, scope);
    expect(await service.check(), SharedModelPreflightStatus.listed);
    expect(calls, [{'operation': 'metadata_preflight'}]);
    for (final invalid in [
      {'model': 'DeepSeek-V4.1-Flash-1017', 'documentedServedVersion': sharedPreflightDocumentedVersion, 'status': 'listed'},
      {'model': sharedPreflightModel, 'status': 'listed'},
      {'model': sharedPreflightModel, 'documentedServedVersion': 'DeepSeek-V4.1-Flash-1017', 'status': 'listed'},
      {'model': 'deepseek-v4-pro', 'documentedServedVersion': sharedPreflightDocumentedVersion, 'status': 'listed'},
      {'model': sharedPreflightModel, 'documentedServedVersion': sharedPreflightDocumentedVersion, 'status': 'maybe'},
      {'model': sharedPreflightModel, 'documentedServedVersion': sharedPreflightDocumentedVersion, 'status': 'listed', 'data': ['secret']},
    ]) {
      response = {'output': invalid};
      await expectLater(service.check(), throwsA(isA<SharedCatalogLookupException>()));
    }
    scope.selectForTesting(null);
    final before = calls.length;
    await expectLater(service.check(), throwsA(isA<SharedCatalogLookupException>()));
    expect(calls.length, before);
  });

  for (final width in [320.0, 390.0]) {
    testWidgets('Metadata-only explicit control at $width, no automatic call or stale result',
        (tester) async {
      final scope = UserScope.forTesting()..selectForTesting('A');
      addTearDown(scope.dispose);
      final lease = scope.capture();
      final calls = <Map<String, Object?>>[];
      var check = Completer<Object?>();
      final preflight = SharedCatalogModelPreflightService.forTesting((body) {
        calls.add(Map.of(body));
        return check.future;
      }, scope);
      final lookup = SharedCatalogLookupService.forTesting((_) async =>
          throw StateError('No source call expected'), scope);
      final router = GoRouter(routes: [
        GoRoute(path: '/', builder: (_, __) => Scaffold(
          body: SharedCatalogLookupPane(
            service: lookup, scope: scope, accessLease: lease,
            checking: false, onRetryAccess: () {},
            modelPreflightService: preflight,
          ),
        )),
      ]);
      await _mount(tester, width, router);
      final action = find.byKey(const ValueKey('shared-model-preflight-check'));
      final status = find.byKey(const ValueKey('shared-model-preflight-status'));
      expect(action, findsOneWidget);
      expect(calls, isEmpty);
      expect(status, findsNothing);
      expect(find.byKey(const ValueKey('shared-synthesis-entry')), findsNothing);
      await tester.ensureVisible(action);
      await tester.tap(action);
      await tester.pump();
      expect(calls, [{'operation': 'metadata_preflight'}]);
      expect(tester.widget<TextButton>(action).onPressed, isNull);
      check.complete({'output': {'model': sharedPreflightModel, 'documentedServedVersion': sharedPreflightDocumentedVersion, 'status': 'not_listed'}});
      await tester.pumpAndSettle();
      expect(status, findsOneWidget);
      expect(find.textContaining('không có trong danh sách API.'), findsOneWidget);
      expect(tester.takeException(), isNull);
      check = Completer<Object?>();
      await tester.tap(action);
      await tester.pump();
      expect(calls.length, 2);
      scope.selectForTesting('B');
      scope.selectForTesting('A');
      check.complete({'output': {'model': sharedPreflightModel, 'documentedServedVersion': sharedPreflightDocumentedVersion, 'status': 'listed'}});
      await tester.pumpAndSettle();
      expect(action, findsNothing);
      expect(status, findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  const synthesisQuote = 'Multiply the price by three to find the total.';

  test('Synthesis exact selected excerpt, source and model only', () {
    if (!const bool.fromEnvironment('ENABLE_SHARED_RAG_SYNTHESIS')) {
      expect(SharedCatalogSynthesisService.maybeProduction(), isNull);
    }
    final canonical = Uri.parse('https://studydeck-ai-omega.vercel.app');
    for (final opt in [false, true]) {
      expect(sharedSynthesisRouteEnabled(synthesisOptIn: true,
          retrievalOptIn: opt, web: true, origin: canonical), opt);
      expect(sharedSynthesisRouteEnabled(synthesisOptIn: opt,
          retrievalOptIn: true, web: true, origin: canonical), opt);
    }
    expect(sharedSynthesisRouteEnabled(synthesisOptIn: true,
        retrievalOptIn: true, web: false, origin: canonical), isFalse);
    expect(sharedSynthesisRouteEnabled(synthesisOptIn: true,
        retrievalOptIn: true, web: true, origin: Uri.parse('https://preview.vercel.app')), isFalse);
    final citation = {
      ..._citation(quote: synthesisQuote),
      'sourceRevision': sharedSynthesisRevision,
      'sourceId': 'word_atlas_cc_by_4',
      'locator': 'example',
    };
    final response = {
      'grounding': 'reference_used',
      'answerKind': 'model_selected_extract_v2',
      'requestedModel': sharedSynthesisModel,
      'reportedModel': sharedSynthesisModel,
      'documentedServedVersion': sharedSynthesisDocumentedVersion,
      'text': 'Trích nguyên văn học liệu được chọn:\n\nVí dụ: $synthesisQuote',
      'citations': [citation],
    };
    expect(SharedSynthesisReply.read(response)?.citation?.excerpt, synthesisQuote);
    for (final mutation in [
      {'text': 'Invented answer'},
      {'requestedModel': 'other'},
      {'reportedModel': 'DeepSeek-V4.1-Flash-1017'},
      {'documentedServedVersion': 'DeepSeek-V4.1-Flash-1017'},
      {'citations': [_citation()]},
      {'citations': [citation, citation]},
      {'extra': 'unexpected'},
    ]) {
      expect(SharedSynthesisReply.read({...response, ...mutation}), isNull);
    }
    expect(SharedSynthesisReply.read(_miss['output'])?.citation, isNull);
  });


  test('Prepared synthesis ticket cannot cross owner generation', () async {
    final scope = UserScope.forTesting()..selectForTesting('A');
    addTearDown(scope.dispose);
    final calls = <String>[];
    final service = SharedCatalogSynthesisService.forTesting((body) async {
      calls.add(body['operation']! as String);
      return {'output': {
        'invocationId': _chunk,
        'expiresAtMs': DateTime.now().millisecondsSinceEpoch + 12000,
      }};
    }, scope);
    final ticket = await service.prepare();
    scope.selectForTesting('B');
    scope.selectForTesting('A');
    await expectLater(service.synthesize(ticket),
        throwsA(isA<SharedCatalogLookupException>()));
    expect(calls, ['prepare']);
  });

  for (final width in [320.0, 390.0]) {
    testWidgets('Independent synthesis consent, exact example, source and revoke at $width',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final scope = UserScope.instance..selectForTesting('synthesis-$width');
      final calls = <Map<String, Object?>>[];
      final lookupCalls = <Map<String, Object?>>[];
      final quote = {
        ..._citation(quote: synthesisQuote),
        'sourceRevision': sharedSynthesisRevision,
        'sourceId': 'word_atlas_cc_by_4',
        'locator': 'example',
      };
      var consent = false;
      final lookup = SharedCatalogLookupService.forTesting((body) async {
        lookupCalls.add(Map.of(body));
        if (body['operation'] == 'availability') return _available;
        if (body['operation'] == 'open_citation') {
          return {'output': {'citation': quote}};
        }
        throw StateError('Unexpected lookup');
      }, scope);
      final service = SharedCatalogSynthesisService.forTesting((body) async {
        calls.add(Map.of(body));
        switch (body['operation']) {
          case 'availability':
            return _available;
          case 'accept_consent':
            expect(body['policyVersion'], sharedSynthesisPolicy);
            consent = true;
            return {'output': {'consented': consent, 'policyVersion': sharedSynthesisPolicy}};
          case 'revoke_consent':
            expect(body['policyVersion'], sharedSynthesisPolicy);
            consent = false;
            return {'output': {'consented': consent, 'policyVersion': sharedSynthesisPolicy}};
          case 'consent_status':
            return {'output': {
              'consented': consent, 'policyVersion': sharedSynthesisPolicy,
            }};
          case 'prepare':
            expect(consent, isTrue);
            return {'output': {
              'invocationId': _chunk,
              'expiresAtMs': DateTime.now().millisecondsSinceEpoch + 12000,
            }};
          case 'synthesize':
            expect(consent, isTrue);
            expect(body, {
              'operation': 'synthesize', 'query': sharedSynthesisQuery,
              'invocationId': _chunk,
            });
            return {'output': {
              'grounding': 'reference_used',
              'answerKind': 'model_selected_extract_v2',
              'requestedModel': sharedSynthesisModel,
      'reportedModel': sharedSynthesisModel,
      'documentedServedVersion': sharedSynthesisDocumentedVersion,
              'text': 'Trích nguyên văn học liệu được chọn:\n\nVí dụ: $synthesisQuote',
              'citations': [quote],
            }};
        }
        throw StateError('Unexpected synthesis');
      }, scope);
      final gateway = AiGateway.forTesting(
        userId: () => scope.owner,
        transport: (_, __) async => throw StateError('Ordinary provider must not run'),
      );
      final router = GoRouter(routes: [
        GoRoute(path: '/', builder: (_, __) => AiTutorChatScreen(
          sharedLookup: lookup, sharedSynthesis: service, testGateway: gateway,
        )),
      ]);
      await _mount(tester, width, router);
      await tester.tap(_materials);
      await tester.pumpAndSettle();
      final entry = find.byKey(const ValueKey('shared-synthesis-entry'));
      expect(entry, findsOneWidget);
      await tester.tap(entry);
      await tester.pumpAndSettle();
      final accept = find.byKey(const ValueKey('shared-synthesis-accept'));
      final ask = find.byKey(const ValueKey('shared-synthesis-ask'));
      final revoke = find.byKey(const ValueKey('shared-synthesis-revoke'));
      expect(ask, findsNothing);
      expect(find.textContaining('đến dịch vụ AI bên ngoài DeepSeek'), findsOneWidget);
      expect(find.textContaining('Không gửi câu hỏi, dữ liệu cá nhân hoặc lịch sử hỏi đáp.'), findsOneWidget);
      expect(calls.any((b) => b['operation'] == 'synthesize'), isFalse);
      await tester.ensureVisible(accept);
      await tester.tap(accept);
      await tester.pumpAndSettle();
      await tester.ensureVisible(ask);
      await tester.tap(ask);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('shared-synthesis-excerpt')), findsOneWidget);
      final source = find.byKey(const ValueKey('shared-synthesis-source'));
      await tester.ensureVisible(source);
      await tester.tap(source);
      await tester.pumpAndSettle();
      await tester.ensureVisible(revoke);
      await tester.tap(revoke);
      await tester.pumpAndSettle();
      expect(ask, findsNothing);
      expect(find.text(synthesisQuote), findsNothing);
      expect(lookupCalls.where((b) => b['operation'] == 'open_citation').length, 1);
      expect(calls.where((b) => b['operation'] == 'synthesize').length, 1);
      expect(tester.takeException(), isNull);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(_query, findsOneWidget);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getKeys().map((key) => prefs.get(key)).toString(), isNot(contains(synthesisQuote)));
    });
  }

  test('default-off service and unauthenticated caller never invoke transport', () async {
    if (!const bool.fromEnvironment('ENABLE_SHARED_RAG_RETRIEVAL') &&
        !const bool.fromEnvironment('ENABLE_SHARED_RAG_PUBLIC_EXAMPLES')) {
      expect(SharedCatalogLookupService.maybeProduction(), isNull);
    }
    final canonical = Uri.parse('https://studydeck-ai-omega.vercel.app');
    expect(sharedCatalogRouteEnabled(optedIn: false, web: true,
        platform: TargetPlatform.android, origin: canonical), isFalse);
    expect(sharedCatalogRouteEnabled(optedIn: true, web: true,
        platform: TargetPlatform.iOS, origin: canonical), isTrue);
    for (final uri in ['http://studydeck-ai-omega.vercel.app',
      'https://studydeck-ai-omega.vercel.app:8443', 'https://preview.vercel.app']) {
      expect(sharedCatalogRouteEnabled(optedIn: true, web: true,
          platform: TargetPlatform.android, origin: Uri.parse(uri)), isFalse);
    }
    expect(sharedCatalogRouteEnabled(optedIn: true, web: false,
        platform: TargetPlatform.android, origin: Uri()), isTrue);
    expect(sharedCatalogRouteEnabled(optedIn: true, web: false,
        platform: TargetPlatform.iOS, origin: Uri()), isFalse);
    final scope = UserScope.forTesting();
    addTearDown(scope.dispose);
    var calls = 0;
    final service = SharedCatalogLookupService.forTesting((_) async {
      calls++;
      return _available;
    }, scope);
    expect(await service.isAvailable(), isFalse);
    await expectLater(service.lookup('fixture'), throwsA(isA<SharedCatalogLookupException>()));
    expect(calls, 0);
  });

  test('exact quote hash, known namespace, safe citation and revision checked', () async {
    final scope = UserScope.forTesting()..selectForTesting('A');
    addTearDown(scope.dispose);
    Object? response = _hit();
    final service = SharedCatalogLookupService.forTesting((_) async => response, scope);
    final valid = await service.lookup('fixture');
    expect(valid.citations.single.excerpt, _quote);
    for (final mutation in [
      {'excerpt': 'altered quote'},
      {'sourceUrl': 'https://theieltsdictionary.com/entry'},
      {'sourceUrl': 'https://name:pw@example.test/source'},
      {'namespace': 'private'},
      {'unexpected': 'data'},
    ]) {
      response = {
        'output': {
          'grounding': 'reference_used',
          'text': 'fixture',
          'citations': [{..._citation(), ...mutation}],
        },
      };
      await expectLater(service.lookup('fixture'), throwsA(isA<SharedCatalogLookupException>()));
    }
    response = {
      'output': {
        'citation': {..._citation(), 'sourceRevision': 'different'}
      },
    };
    await expectLater(service.openCitation(valid.citations.single.reference),
        throwsA(isA<SharedCatalogLookupException>()));
  });

  test('A-B-A owner epoch invalidates pending lookup', () async {
    final scope = UserScope.forTesting()..selectForTesting('A');
    addTearDown(scope.dispose);
    final pending = Completer<Object?>();
    final service =
        SharedCatalogLookupService.forTesting((_) => pending.future, scope);
    final future = service.lookup('fixture');
    final rejected = expectLater(future, throwsA(isA<SharedCatalogLookupException>()));
    scope.selectForTesting('B');
    scope.selectForTesting('A');
    pending.complete(_hit());
    await rejected;
  });

  for (final width in [320.0, 390.0]) {
    testWidgets('Shared Tutor lookup retry/read/revoke/no hit at $width, ordinary draft isolated',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final scope = UserScope.instance..selectForTesting('source-$width');
      final pending = Completer<Object?>();
      final calls = <Map<String, Object?>>[];
      var attempts = 0, opens = 0;
      final service = SharedCatalogLookupService.forTesting((body) {
        calls.add(Map.of(body));
        switch (body['operation']) {
          case 'availability':
            return Future.value(_available);
          case 'lookup':
            attempts++;
            if (attempts == 1) return pending.future;
            return Future.value(attempts == 2 ? _hit() : _miss);
          case 'open_citation':
            opens++;
            return Future.value({
              'output': {'citation': opens == 1 ? _citation() : null},
            });
        }
        throw StateError('Unexpected transport');
      }, scope);
      final ordinaryCalls = <String>[];
      final gateway = AiGateway.forTesting(
        userId: () => scope.owner,
        transport: (operation, input) async {
          ordinaryCalls.add(operation);
          return const AiGatewayReply(200, {'output': {'text': 'Gemini reply'}});
        },
      );
      final router = GoRouter(routes: [
        GoRoute(
          path: '/',
          builder: (_, __) => AiTutorChatScreen(
            sharedLookup: service,
            testGateway: gateway,
          ),
        ),
      ]);
      await _mount(tester, width, router);
      await tester.enterText(find.byType(TextField), 'Ordinary draft');
      await tester.tap(_materials);
      await tester.pumpAndSettle();
      expect(_query, findsOneWidget);
      expect(tester.widget<TextField>(_query).controller!.text, isEmpty);
      await tester.enterText(_query, 'fixture query');
      await tester.pump();
      expect(tester.widget<IconButton>(_submit).onPressed, isNotNull);
      await tester.tap(_submit);
      await tester.pump();
      expect(tester.widget<IconButton>(_submit).onPressed, isNull);
      expect(attempts, 1);
      pending.completeError(StateError('backend fixture failure'));
      await tester.pumpAndSettle();
      expect(_retry, findsOneWidget);
      expect(tester.widget<TextField>(_query).controller!.text, 'fixture query');
      await tester.tap(_retry);
      await tester.pumpAndSettle();
      expect(find.text(_quote), findsOneWidget);
      expect(attempts, 2);
      await tester.ensureVisible(_citationButton);
      await tester.tap(_citationButton);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('shared-rag-opened-excerpt')), findsOneWidget);
      expect(find.text('Fixture-only attribution'), findsOneWidget);
      await tester.tap(find.byTooltip('Đóng'));
      await tester.pumpAndSettle();
      await tester.tap(_citationButton);
      await tester.pumpAndSettle();
      expect(find.text(_quote), findsNothing);
      expect(find.text('Nguồn học liệu không còn khả dụng.'), findsOneWidget);
      await tester.tap(_retry);
      await tester.pumpAndSettle();
      expect(find.text('Chưa tìm thấy học liệu phù hợp.'), findsOneWidget);
      expect(calls.where((body) => body['operation'] == 'open_citation').length, 2);
      final citationCalls = calls.where((body) => body['operation'] == 'open_citation');
      for (final body in citationCalls) {
        expect(body.keys.toSet(), {'operation', 'reference'});
        expect((body['reference']! as Map).keys.toSet(), SharedCatalogCitationRef.keys);
      }
      await tester.tap(_ordinary);
      await tester.pumpAndSettle();
      expect(_query, findsNothing);
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
          'Ordinary draft');
      expect(ordinaryCalls, isEmpty);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getKeys().map((key) => prefs.get(key)).toString(), isNot(contains(_quote)));
      expect(prefs.getKeys().map((key) => prefs.get(key)).toString(),
          isNot(contains('fixture query')));
      expect(tester.takeException(), isNull);
    });

    testWidgets('Late shared source neither visible nor sent after A-B-A at $width',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final scope = UserScope.instance..selectForTesting('source-A-$width');
      final pending = Completer<Object?>();
      final calls = <Map<String, Object?>>[];
      final service = SharedCatalogLookupService.forTesting((body) {
        calls.add(Map.of(body));
        if (body['operation'] == 'availability') return Future.value(_available);
        return pending.future;
      }, scope);
      final gateway = AiGateway.forTesting(
        userId: () => scope.owner,
        transport: (_, __) async => throw StateError('Ordinary provider must not run'),
      );
      final router = GoRouter(routes: [
        GoRoute(
          path: '/',
          builder: (_, __) =>
              AiTutorChatScreen(sharedLookup: service, testGateway: gateway),
        ),
      ]);
      await _mount(tester, width, router);
      await tester.tap(_materials);
      await tester.pumpAndSettle();
      await tester.enterText(_query, 'old account question');
      await tester.pump();
      expect(tester.widget<IconButton>(_submit).onPressed, isNotNull);
      await tester.tap(_submit);
      await tester.pump();
      scope.selectForTesting('source-B-$width');
      await tester.pumpAndSettle();
      scope.selectForTesting('source-A-$width');
      await tester.pumpAndSettle();
      pending.complete(_hit());
      await tester.pumpAndSettle();
      expect(find.text(_quote), findsNothing);
      expect(_query, findsNothing);
      await tester.tap(_materials);
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(_query).controller!.text, isEmpty);
      expect(calls.where((b) => b['operation'] == 'lookup').length, 1);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Unauthorized Tutor never calls shared endpoint, locked mode', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final scope = UserScope.instance..selectForTesting(null);
    var calls = 0;
    final service = SharedCatalogLookupService.forTesting((_) async {
      calls++;
      return _available;
    }, scope);
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, __) => AiTutorChatScreen(sharedLookup: service)),
    ]);
    await _mount(tester, 320, router);
    expect(tester.widget<OutlinedButton>(_materials).onPressed, isNull);
    expect(calls, 0);
    expect(_query, findsNothing);
  });

  testWidgets('Single Tutor entry routes explicit source queries without ordinary provider',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final scope = UserScope.instance..selectForTesting('source-overview');
    final calls = <Map<String, Object?>>[];
    final service = SharedCatalogLookupService.forTesting((body) async {
      calls.add(Map.of(body));
      return body['operation'] == 'availability' ? _available : _miss;
    }, scope);
    final gateway = AiGateway.forTesting(
      userId: () => scope.owner,
      transport: (_, __) async => throw StateError('Ordinary provider must not run'),
    );
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, __) => AiCenterOverview(sharedLookup: service)),
      GoRoute(
        path: '/ai-tutor/chat',
        builder: (_, __) => AiTutorChatScreen(
          unifiedComposer: true, sharedLookup: service, testGateway: gateway,
        ),
      ),
    ]);
    await _mount(tester, 390, router);
    expect(find.byKey(const ValueKey('ai-overview-rag')), findsNothing);
    expect(calls, isEmpty);
    final target = find.text('Mở hội thoại');
    await tester.ensureVisible(target);
    await tester.tap(target);
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    expect(_materials, findsNothing);
    expect(calls, isEmpty);
    await tester.enterText(find.byType(TextField), 'Học liệu StudyDeck: multiply');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('ai-chat-submit')));
    await tester.pumpAndSettle();
    expect(calls.map((body) => body['operation']).toList(),
        ['availability', 'lookup']);
    expect(calls.last['query'], 'multiply');
    expect(find.text('Chưa tìm thấy học liệu phù hợp.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Unified inline citation rechecks source and clears on owner change',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final scope = UserScope.instance..selectForTesting('inline-source-one');
    final calls = <String>[];
    var providerCalls = 0;
    final service = SharedCatalogLookupService.forTesting((body) async {
      final op = body['operation']! as String;
      calls.add(op);
      if (op == 'availability') return _available;
      if (op == 'lookup') return _hit();
      return {'output': {'citation': null}};
    }, scope);
    final gateway = AiGateway.forTesting(userId: () => scope.owner,
      transport: (_, __) async {
        providerCalls++;
        throw StateError('No ordinary transport for a source question');
      },
    );
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, __) => AiTutorChatScreen(
        unifiedComposer: true, sharedLookup: service, testGateway: gateway,
      )),
    ]);
    await _mount(tester, 390, router);
    await tester.enterText(find.byType(TextField), 'Học liệu StudyDeck: fixture');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('ai-chat-submit')));
    await tester.pumpAndSettle();
    expect(find.text(_quote), findsOneWidget);
    final recheck = find.text('Kiểm tra lại nguồn');
    await tester.ensureVisible(recheck);
    await tester.tap(recheck);
    await tester.pumpAndSettle();
    expect(find.text(_quote), findsNothing);
    expect(find.text('Nguồn không còn khả dụng.'), findsWidgets);
    expect(calls, ['availability', 'lookup', 'open_citation']);
    expect(providerCalls, 0);
    scope.selectForTesting('inline-source-two');
    await tester.pumpAndSettle();
    expect(find.text('Học liệu StudyDeck: fixture'), findsNothing);
    expect(find.text('Nguồn không còn khả dụng.'), findsNothing);
    expect(providerCalls, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Unavailable source retries capability, then explicit submit at 320', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final scope = UserScope.instance..selectForTesting('source-capability');
    final first = Completer<Object?>();
    final calls = <String>[];
    final service = SharedCatalogLookupService.forTesting((body) {
      final op = body['operation']! as String;
      calls.add(op);
      if (calls.length == 1) return first.future;
      return Future.value(op == 'availability' ? _available : _miss);
    }, scope);
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, __) => AiTutorChatScreen(
        sharedLookup: service, initialMode: 'studydeck_materials',
        initialPrompt: 'keep draft',
      )),
    ]);
    await tester.binding.setSurfaceSize(const Size(320, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(theme: AppTheme.lightTheme, routerConfig: router));
    await tester.pump();
    expect(tester.widget<TextField>(_query).enabled, isFalse);
    first.complete({'output': {'available': false}});
    await tester.pumpAndSettle();
    expect(find.text('Học liệu chưa khả dụng.'), findsOneWidget);
    expect(tester.widget<TextField>(_query).controller!.text, 'keep draft');
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(calls, ['availability', 'availability']);
    expect(tester.widget<TextField>(_query).enabled, isTrue);
    await tester.tap(_submit);
    await tester.pumpAndSettle();
    expect(calls, ['availability', 'availability', 'lookup']);
    expect(find.text('Chưa tìm thấy học liệu phù hợp.'), findsOneWidget);
  });

  testWidgets('Direct source entry does not read corrupt ordinary history',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final scope = UserScope.instance..selectForTesting('source-direct');
    final history = UserScopedStorage();
    await history.run(() async =>
        (await history.open()).setString('studydeck_ai_tutor_chat_history_v1', '{bad'));
    final calls = <Map<String, Object?>>[];
    final service = SharedCatalogLookupService.forTesting((body) async {
      calls.add(Map.of(body));
      return body['operation'] == 'availability' ? _available : _miss;
    }, scope);
    final router = GoRouter(routes: [
      GoRoute(
        path: '/',
        builder: (_, __) => AiTutorChatScreen(
          initialMode: 'studydeck_materials',
          initialPrompt: 'source entry draft',
          sharedLookup: service,
        ),
      ),
    ]);
    await _mount(tester, 320, router);
    expect(_query, findsOneWidget);
    expect(tester.widget<TextField>(_query).controller!.text, 'source entry draft');
    expect(calls.map((body) => body['operation']), ['availability']);
    await tester.tap(_submit);
    await tester.pumpAndSettle();
    expect(find.text('Chưa tìm thấy học liệu phù hợp.'), findsOneWidget);
    await tester.tap(_ordinary);
    await tester.pumpAndSettle();
    expect(_query, findsNothing);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, isEmpty);
    expect(find.text('Thử lại'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
