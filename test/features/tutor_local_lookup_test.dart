import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/ai_tutor/screens/ai_tutor_chat_screen.dart';
import 'package:studydeck_ai/features/ai_tutor/services/ai_gateway.dart';
import 'package:studydeck_ai/features/ai_tutor/services/tutor_local_lookup.dart';
import 'package:studydeck_ai/features/ai_tutor/widgets/ai_center_overview.dart';
import 'package:studydeck_ai/features/ai_tutor/widgets/tutor_local_lookup_sheet.dart';

// Historical corpus remains available to offline tests only. These files
// are not declared as Flutter assets and cannot be opened in release UI.
Future<TutorLocalLookup> loadArchive() async => TutorLocalLookup.fromAssetText(
      await File(TutorLocalLookup.assetPath).readAsString(),
    ).withLocalExtension(
      await File(TutorLocalLookup.extensionAssetPath).readAsString(),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('exact archived source and all 92 TS/Dart lexical lookup cases', () async {
    final lookup = TutorLocalLookup.fromAssetText(await File(TutorLocalLookup.assetPath).readAsString());
    expect(lookup.sources.length, 7);
    expect(lookup.sources.map((source) => source.id).toSet().length, 7);
    final file = File('test/fixtures/tutor_local_lookup_cases.json');
    final fixture = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    expect(fixture['schemaVersion'], 'tutor-local-parity.v1');
    final cases = fixture['cases'] as List;
    expect(cases.length, 92);
    for (final item in cases.cast<Map<String, dynamic>>()) {
      final question = item['question'] as String;
      final source = lookup.lookup(question);
      expect(source?.id, item['expected'], reason: question);
      if (source != null) {
        expect(source.revision, 1);
        expect(source.sections.length, 2);
        expect(source.sections.join(' ').length, lessThanOrEqualTo(1000));
        expect(() => source.sections.add('unreviewed'), throwsUnsupportedError);
      }
    }
  });

  test('extension has 19 exact authored notes and abstains on conflicts', () async {
    final lookup = await loadArchive();
    expect(lookup.sources.length, 19);
    expect(lookup.sources.map((source) => source.id).toSet().length, 19);
    final original = jsonDecode(await File('test/fixtures/tutor_local_lookup_cases.json').readAsString()) as Map<String, dynamic>;
    for (final item in (original['cases'] as List).cast<Map<String, dynamic>>()) {
      final question = item['question'] as String;
      // This formerly unsupported topic now has an authored local source.
      final expected = question == 'Giải thích câu bị động.'
          ? 'sd-grammar-passive-01' : item['expected'];
      expect(lookup.lookup(question)?.id, expected, reason: question);
    }
    for (final (question, expected) in <(String, String?)>[
      ("Hiện tại tiếp diễn và hiện tại đơn", "sd-grammar-present-continuous-01"),
      ("present continuous", "sd-grammar-present-continuous-01"),
      ("When should I use present continuous?", "sd-grammar-present-continuous-01"),
      ("hiện tại đơn và hiện tại tiếp diễn", "sd-grammar-present-continuous-01"),
      ("Quá khứ tiếp diễn", "sd-grammar-past-continuous-01"),
      ("past continuous", "sd-grammar-past-continuous-01"),
      ("When should I use past continuous?", "sd-grammar-past-continuous-01"),
      ("quá khứ tiếp diễn", "sd-grammar-past-continuous-01"),
      ("Will và be going to", "sd-grammar-future-choice-01"),
      ("will vs going to", "sd-grammar-future-choice-01"),
      ("When should I use will vs going to?", "sd-grammar-future-choice-01"),
      ("tương lai với will và going to", "sd-grammar-future-choice-01"),
      ("Câu bị động", "sd-grammar-passive-01"),
      ("passive voice", "sd-grammar-passive-01"),
      ("When should I use passive voice?", "sd-grammar-passive-01"),
      ("thể bị động", "sd-grammar-passive-01"),
      ("Câu tường thuật", "sd-grammar-reported-01"),
      ("reported speech", "sd-grammar-reported-01"),
      ("When should I use reported speech?", "sd-grammar-reported-01"),
      ("lời nói gián tiếp", "sd-grammar-reported-01"),
      ("Mệnh đề quan hệ", "sd-grammar-relative-01"),
      ("relative clause", "sd-grammar-relative-01"),
      ("When should I use relative clause?", "sd-grammar-relative-01"),
      ("mệnh đề quan hệ", "sd-grammar-relative-01"),
      ("Câu điều kiện loại một", "sd-grammar-first-conditional-01"),
      ("first conditional", "sd-grammar-first-conditional-01"),
      ("When should I use first conditional?", "sd-grammar-first-conditional-01"),
      ("điều kiện loại 1", "sd-grammar-first-conditional-01"),
      ("Câu điều kiện loại hai", "sd-grammar-second-conditional-01"),
      ("second conditional", "sd-grammar-second-conditional-01"),
      ("When should I use second conditional?", "sd-grammar-second-conditional-01"),
      ("điều kiện loại 2", "sd-grammar-second-conditional-01"),
      ("So sánh hơn và so sánh nhất", "sd-grammar-comparison-01"),
      ("comparative and superlative", "sd-grammar-comparison-01"),
      ("When should I use comparative and superlative?", "sd-grammar-comparison-01"),
      ("so sánh nhất", "sd-grammar-comparison-01"),
      ("Động từ khuyết thiếu", "sd-grammar-modals-01"),
      ("modal verbs", "sd-grammar-modals-01"),
      ("When should I use modal verbs?", "sd-grammar-modals-01"),
      ("động từ tình thái", "sd-grammar-modals-01"),
      ("Phân biệt affect và effect", "sd-vocab-affect-effect-01"),
      ("affect and effect", "sd-vocab-affect-effect-01"),
      ("When should I use affect and effect?", "sd-vocab-affect-effect-01"),
      ("phân biệt affect và effect", "sd-vocab-affect-effect-01"),
      ("Phân biệt since và for", "sd-vocab-since-for-01"),
      ("since and for", "sd-vocab-since-for-01"),
      ("When should I use since and for?", "sd-vocab-since-for-01"),
      ("phân biệt since và for", "sd-vocab-since-for-01"),
      ("Compare the first conditional and second conditional", null),
      ("Compare passive voice and reported speech", null),
      ("Tell me the population of Mars", null),
      ("Explain quantum entanglement", null),
      ("", null),
      ("I have a dog", null),
      ('Giải thích câu bị động.', 'sd-grammar-passive-01'),
    ]) {
      final source = lookup.lookup(question);
      expect(source?.id, expected, reason: question);
      if (source != null) {
        expect(source.sections.length, 2);
        expect(source.revision, 1);
      }
    }
  });

  test('exact candidates preserve ambiguity, identity and boundaries', () async {
    final lookup = await loadArchive();
    final ambiguous = lookup.candidates('Compare passive voice and reported speech');
    expect(ambiguous.map((source) => source.id), [
      'sd-grammar-passive-01',
      'sd-grammar-reported-01',
    ]);
    expect(lookup.lookup('Compare passive voice and reported speech'), isNull);
    expect(ambiguous.first, same(lookup.lookup('passive voice')));
    expect(() => ambiguous.clear(), throwsUnsupportedError);
    expect(lookup.candidates('Explain quantum entanglement'), isEmpty);
    expect(lookup.candidates('   '), isEmpty);
    expect(lookup.candidates(List.filled(2001, 'x').join()), isEmpty);
    final exact = lookup.candidates('What are countable nouns?');
    expect(exact.single, same(lookup.lookup('What are countable nouns?')));
  });

  test('predeclared local synonym anchor fixtures preserve exact sources and abstentions', () async {
    final lookup = await loadArchive();
    final raw = jsonDecode(await File('test/fixtures/tutor_local_related_cases.json')
        .readAsString()) as Map<String, dynamic>;
    expect(raw['schemaVersion'], 'local-related-anchor-fixtures.v1');
    final cases = (raw['cases'] as List).cast<Map<String, dynamic>>();
    expect(cases.length, 80);
    final byGroup = <String, int>{};
    for (final item in cases) {
      final query = item['query'] as String;
      final group = item['group'] as String;
      final expected = (item['expected'] as List).cast<String>();
      final previous = lookup.candidates(query);
      if (group == 'exact-first') {
        expect(previous, isNotEmpty, reason: query);
      } else {
        expect(previous, isEmpty, reason: query);
        expect(lookup.lookup(query), isNull, reason: query);
      }
      final actual = lookup.relatedCandidates(query);
      expect(actual.map((source) => source.id), expected, reason: query);
      for (final source in actual) {
        expect(source, same(lookup.sources.singleWhere((s) => s.id == source.id)));
        expect(source.revision, 1);
        expect(source.sections, hasLength(2));
      }
      byGroup.update(group, (count) => count + 1, ifAbsent: () => 1);
    }
    expect(byGroup, {'coverage': 27, 'variant': 19, 'near-negative': 28,
      'ambiguity': 3, 'exact-first': 3});
    expect(lookup.relatedCandidates(List.filled(2001, 'x').join()), isEmpty);
    expect(() => lookup.relatedCandidates('Dùng many vs much').clear(),
        throwsUnsupportedError);
    final base = TutorLocalLookup.fromAssetText(
        await File(TutorLocalLookup.assetPath).readAsString());
    expect(base.relatedCandidates('Why use be + V3?'), isEmpty);
  });


  test('contextual local recovery uses exact archived notes and abstains otherwise', () async {
    final lookup = await loadArchive();
    final raw = jsonDecode(await File('test/fixtures/tutor_local_contextual_cases.json')
        .readAsString()) as Map<String, dynamic>;
    expect(raw['schemaVersion'], 'local-contextual-recovery.v1');
    final cases = (raw['cases'] as List).cast<Map<String, dynamic>>();
    expect(cases.length, 24);
    final mismatches = <String>[];
    final byGroup = <String, int>{};
    for (final item in cases) {
      final query = item['query'] as String;
      final group = item['group'] as String;
      final expected = (item['expected'] as List).cast<String>();
      final exact = lookup.candidates(query);
      if (group == 'exact-first') {
        expect(exact.map((s) => s.id), ['sd-grammar-tense-01'], reason: query);
      } else {
        expect(exact, isEmpty, reason: query);
      }
      final actual = lookup.relatedCandidates(query);
      if (jsonEncode(actual.map((s) => s.id).toList()) != jsonEncode(expected)) {
        mismatches.add('$group: $query => ${actual.map((s) => s.id).toList()}, expected $expected');
      }
      for (final source in actual) {
        expect(source, same(lookup.sources.singleWhere((s) => s.id == source.id)));
        expect(source.revision, 1);
        expect(source.sections, hasLength(2));
      }
      byGroup.update(group, (count) => count + 1, ifAbsent: () => 1);
    }
    expect(byGroup, {'recovery': 4, 'variant': 8, 'near-negative': 9,
      'ambiguity': 2, 'exact-first': 1});
    expect(mismatches, isEmpty, reason: 'Contextual fallback only, not an automatic answer.');
  });

  test('extension is pinned and cannot overwrite base or be appended twice', () async {
    final base = TutorLocalLookup.fromAssetText(await File(TutorLocalLookup.assetPath).readAsString());
    final text = await File(TutorLocalLookup.extensionAssetPath).readAsString();
    for (final corrupt in [
      '$text ',
      text.replaceFirst('studydeck-tutor-local-extension-v3', 'obsolete'),
      text.replaceFirst('sd-grammar-passive-01', 'sd-grammar-tense-01'),
      text.replaceFirst('The rooms are cleaned', 'Injected source'),
    ]) {
      expect(() => base.withLocalExtension(corrupt), throwsFormatException);
    }
    final extended = base.withLocalExtension(text);
    expect(() => extended.withLocalExtension(text), throwsFormatException);
    expect(base.lookup('passive voice'), isNull);
    expect(extended.lookup('passive voice')?.id, 'sd-grammar-passive-01');
  });

  test('local lookup fails closed on byte, version, or source substitution', () async {
    final text = await File(TutorLocalLookup.assetPath).readAsString();
    for (final corrupt in [
      '$text ',
      text.replaceFirst('studydeck-tutor-local-v2', 'obsolete'),
      text.replaceFirst('StudyDeck', 'invented'),
      text.replaceFirst('Present Perfect', 'Injected answer'),
    ]) {
      // ReplaceFirst can be a no-op if a string is absent; only actual byte
      // differences are tested. Hash validation rejects even whitespace drift.
      if (corrupt != text) {
        expect(() => TutorLocalLookup.fromAssetText(corrupt),
            throwsFormatException);
      }
    }
    expect(TutorLocalLookup.fromAssetText(text).lookup('borrow')?.id,
        'sd-vocab-contrast-01');
  });

  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      testWidgets('local lookup stays clear at ${width}dp 2x dark=$dark with no provider/history write',
          (tester) async {
        // Validate the REAL bundle outside the fake animation clock, then
        // supply that immutable source object to the actual modal route.
        final local = await tester.runAsync(() => loadArchive());
        expect(local, isNotNull);
        SharedPreferences.setMockInitialValues({});
        UserScope.instance.selectForTesting('local-fixture-$width-$dark');
        await tester.binding.setSurfaceSize(Size(width, 760));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final shotKey = GlobalKey();
        Future<void> capture(String state) async {
          final directory = Platform.environment['TUTOR_LOCAL_CAPTURE_DIR'];
          if (directory == null) return;
          await tester.runAsync(() async {
            final layer = shotKey.currentContext!.findRenderObject() as RenderRepaintBoundary;
            final image = await layer.toImage(pixelRatio: 2);
            final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
            final theme = dark ? 'dark' : 'light';
            await File('$directory/${width.toInt()}-$theme-$state.png')
                .writeAsBytes(bytes!.buffer.asUint8List());
            image.dispose();
          });
        }
        final calls = <String>[];
        final gateway = AiGateway.forTesting(
          userId: () => UserScope.instance.owner,
          transport: (operation, _) async {
            calls.add(operation);
            return const AiGatewayReply(503, {});
          },
        );
        final router = GoRouter(routes: [
          GoRoute(
            path: '/',
            builder: (_, __) => AiTutorChatScreen(
              ragAccessCheck: () async => false,
              testGateway: gateway,
              localLookupLoader: () async => local!,
            ),
          ),
        ]);
        addTearDown(router.dispose);
        await tester.pumpWidget(MaterialApp.router(
          theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
          routerConfig: router,
          builder: (context, child) => RepaintBoundary(
              key: shotKey,
              child: MediaQuery(
                  data: MediaQuery.of(context)
                      .copyWith(textScaler: const TextScaler.linear(2)),
                  child: child!)),
        ));
        await tester.pumpAndSettle();
        final ordinaryInput = find.byType(TextField);
        await tester.enterText(ordinaryInput, 'Keep my ordinary draft');
        await tester.pumpAndSettle();
        final prefs = await SharedPreferences.getInstance();
        final savedBefore = prefs.getKeys().toSet();
        final open = find.byTooltip('Tra cứu học liệu (không gọi AI)');
        await tester.tap(open);
        await tester.pumpAndSettle();
        expect(find.byType(TutorLocalLookupSheet), findsOneWidget);
        expect(find.text('Không gọi AI · Chỉ học liệu StudyDeck có sẵn.'),
            findsOneWidget);
        final query = find.byKey(const ValueKey('tutor-local-query'));
        final search = find.byKey(const ValueKey('tutor-local-search'));
        await tester.enterText(query, 'What are countable nouns?');
        await tester.pumpAndSettle();
        await tester.ensureVisible(search);
        await tester.tap(search);
        await tester.pumpAndSettle();
        final cite = find.byKey(const ValueKey('local-source-sd-grammar-countable-01'));
        expect(cite, findsOneWidget);
        await tester.ensureVisible(cite);
        await tester.tap(cite);
        await tester.pumpAndSettle();
        final excerpt = find.byWidgetPredicate((widget) =>
            widget is SelectableText &&
            (widget.data ?? '').contains('A countable noun can refer'));
        expect(excerpt, findsOneWidget);
        await tester.ensureVisible(excerpt);
        await tester.pumpAndSettle();
        await capture('source');
        await tester.ensureVisible(query);
        await tester.enterText(query, 'Giải thích câu bị động.');
        await tester.pumpAndSettle();
        await tester.ensureVisible(search);
        await tester.tap(search);
        await tester.pumpAndSettle();
        final newCite = find.byKey(const ValueKey('local-source-sd-grammar-passive-01'));
        expect(newCite, findsOneWidget);
        await tester.ensureVisible(newCite);
        await tester.tap(newCite);
        await tester.pumpAndSettle();
        final originalExcerpt = find.byWidgetPredicate((widget) => widget is SelectableText && (widget.data ?? '').contains('A common passive form'));
        expect(originalExcerpt, findsOneWidget);
        await tester.ensureVisible(query);
        await tester.enterText(query, 'Compare passive voice and reported speech');
        await tester.pumpAndSettle();
        await tester.ensureVisible(search);
        await tester.tap(search);
        await tester.pumpAndSettle();
        expect(find.text('Có nhiều học liệu liên quan.'), findsOneWidget);
        expect(newCite, findsNothing);
        final passive = find.byKey(const ValueKey('local-match-sd-grammar-passive-01'));
        final reported = find.byKey(const ValueKey('local-match-sd-grammar-reported-01'));
        expect(passive, findsOneWidget);
        expect(reported, findsOneWidget);
        expect(find.byKey(const ValueKey('local-match-sd-grammar-countable-01')), findsNothing);
        await tester.ensureVisible(reported);
        await capture('ambiguous');
        await tester.tap(reported);
        await tester.pumpAndSettle();
        final selected = find.byKey(const ValueKey('local-source-sd-grammar-reported-01'));
        expect(selected.hitTestable(), findsOneWidget);
        expect(tester.widget<TextField>(query).controller!.text,
            'Compare passive voice and reported speech');
        expect(passive, findsNothing);
        expect(reported, findsNothing);
        await tester.ensureVisible(selected);
        await tester.tap(selected);
        await tester.pumpAndSettle();
        for (final section in local!.lookup('reported speech')!.sections) {
          expect(find.byWidgetPredicate((widget) =>
              widget is SelectableText && widget.data == section), findsOneWidget);
        }
        final otherMatches = find.byKey(const ValueKey('local-other-matches'));
        await tester.ensureVisible(otherMatches);
        await tester.tap(otherMatches);
        await tester.pumpAndSettle();
        expect(tester.widget<TextField>(query).controller!.text,
            'Compare passive voice and reported speech');
        expect(selected, findsNothing);
        expect(passive, findsOneWidget);
        expect(reported, findsOneWidget);
        await tester.ensureVisible(passive);
        await tester.tap(passive);
        await tester.pumpAndSettle();
        expect(newCite.hitTestable(), findsOneWidget);
        await tester.ensureVisible(query);
        await tester.enterText(query, 'Dùng many vs much thế nào?');
        await tester.pumpAndSettle();
        await tester.ensureVisible(search);
        await tester.tap(search);
        await tester.pumpAndSettle();
        expect(find.text('Gợi ý chủ đề theo cụm từ.'), findsOneWidget);
        expect(cite, findsNothing);
        final suggested = find.byKey(const ValueKey('local-match-sd-grammar-countable-01'));
        expect(suggested, findsOneWidget);
        expect(find.byKey(const ValueKey('local-match-sd-grammar-passive-01')), findsNothing);
        await tester.ensureVisible(suggested);
        await capture('local-related');
        await tester.tap(suggested);
        await tester.pumpAndSettle();
        expect(cite.hitTestable(), findsOneWidget);
        expect(tester.widget<TextField>(query).controller!.text,
            'Dùng many vs much thế nào?');
        await tester.tap(cite);
        await tester.pumpAndSettle();
        expect(excerpt, findsOneWidget);
        await tester.ensureVisible(query);
        await tester.enterText(query, 'Why use BE + V3 or WAS/WERE + V-ing?');
        await tester.pumpAndSettle();
        await tester.ensureVisible(search);
        await tester.tap(search);
        await tester.pumpAndSettle();
        expect(find.text('Gợi ý chủ đề theo cụm từ.'), findsOneWidget);
        expect(passive, findsOneWidget);
        final past = find.byKey(const ValueKey('local-match-sd-grammar-past-continuous-01'));
        expect(past, findsOneWidget);
        expect(newCite, findsNothing);
        await tester.ensureVisible(passive);
        await tester.tap(passive);
        await tester.pumpAndSettle();
        expect(newCite.hitTestable(), findsOneWidget);
        await tester.ensureVisible(otherMatches);
        await tester.tap(otherMatches);
        await tester.pumpAndSettle();
        expect(find.text('Gợi ý chủ đề theo cụm từ.'), findsOneWidget);
        expect(passive, findsOneWidget);
        expect(past, findsOneWidget);
        expect(tester.widget<TextField>(query).controller!.text,
            'Why use BE + V3 or WAS/WERE + V-ing?');

        await tester.ensureVisible(query);
        await tester.enterText(query, 'How to count a piece of advice?');
        await tester.pumpAndSettle();
        await tester.ensureVisible(search);
        await tester.tap(search);
        await tester.pumpAndSettle();
        expect(find.text('Gợi ý chủ đề theo cụm từ.'), findsOneWidget);
        expect(cite, findsNothing);
        expect(suggested, findsOneWidget);
        await tester.ensureVisible(suggested);
        await capture('contextual-related');
        await tester.tap(suggested);
        await tester.pumpAndSettle();
        expect(cite.hitTestable(), findsOneWidget);
        expect(tester.widget<TextField>(query).controller!.text,
            'How to count a piece of advice?');
        await tester.tap(cite);
        await tester.pumpAndSettle();
        for (final section in local.lookup('countable nouns')!.sections) {
          expect(find.byWidgetPredicate((widget) =>
              widget is SelectableText && widget.data == section), findsOneWidget);
        }
        await tester.ensureVisible(query);
        await tester.enterText(query, 'Give me a piece of advice about jobs.');
        await tester.pumpAndSettle();
        await tester.ensureVisible(search);
        await tester.tap(search);
        await tester.pumpAndSettle();
        expect(find.text('Chưa có học liệu phù hợp.'), findsOneWidget);
        expect(cite, findsNothing);
        expect(suggested, findsNothing);
        await capture('contextual-abstain');
        await tester.ensureVisible(query);
        await tester.enterText(query, 'Explain quantum entanglement.');
        await tester.pumpAndSettle();
        await tester.ensureVisible(search);
        await tester.tap(search);
        await tester.pumpAndSettle();
        expect(find.text('Chưa có học liệu phù hợp.'), findsOneWidget);
        expect(cite, findsNothing);
        expect(otherMatches, findsNothing);
        await capture('abstain');
        final lastTopic = find.byKey(const ValueKey('local-topic-sd-vocab-since-for-01'));
        await tester.ensureVisible(lastTopic);
        await tester.pumpAndSettle();
        await tester.tap(lastTopic);
        await tester.pumpAndSettle();
        final lastCite = find.byKey(const ValueKey('local-source-sd-vocab-since-for-01'));
        expect(lastCite.hitTestable(), findsOneWidget);
        expect(find.byKey(const ValueKey('local-other-matches')), findsNothing);
        await capture('catalog-navigation');
        await tester.tap(find.byTooltip('Đóng'));
        await tester.pumpAndSettle();
        expect(find.byType(TutorLocalLookupSheet), findsNothing);
        expect(tester.widget<TextField>(ordinaryInput).controller!.text,
            'Keep my ordinary draft');
        expect(calls, isEmpty);
        expect(prefs.getKeys(), savedBefore);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('guest can open local lookup in existing Tutor hero and scope change clears query',
      (tester) async {
    final local = await tester.runAsync(() => loadArchive());
    expect(local, isNotNull);
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting(null);
    final router = GoRouter(routes: [
      GoRoute(
        path: '/',
        builder: (_, __) => AiCenterOverview(
            ragAccessCheck: () async => false, localLookupLoader: () async => local!),
      ),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(
      theme: AppTheme.lightTheme, routerConfig: router));
    await tester.pumpAndSettle();
    final open = find.byKey(const ValueKey('ai-overview-local-lookup'));
    await tester.ensureVisible(open);
    await tester.tap(open);
    await tester.pumpAndSettle();
    final topic = find.byKey(const ValueKey('local-topic-sd-grammar-third-conditional-01'));
    await tester.ensureVisible(topic);
    await tester.tap(topic);
    await tester.pumpAndSettle();
    final citation = find.byKey(const ValueKey('local-source-sd-grammar-third-conditional-01'));
    expect(citation.hitTestable(), findsOneWidget);
    final staleCatalog = tester.widget<OutlinedButton>(topic).onPressed!;
    final query = find.byKey(const ValueKey('tutor-local-query'));
    await tester.ensureVisible(query);
    await tester.enterText(query, 'Compare passive voice and reported speech');
    await tester.pumpAndSettle();
    final search = find.byKey(const ValueKey('tutor-local-search'));
    await tester.ensureVisible(search);
    await tester.tap(search);
    await tester.pumpAndSettle();
    final match = find.byKey(const ValueKey('local-match-sd-grammar-passive-01'));
    expect(match, findsOneWidget);
    final stale = tester.widget<OutlinedButton>(match).onPressed!;
    UserScope.instance.selectForTesting('next-local-account');
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(query).controller!.text, isEmpty);
    expect(citation, findsNothing);
    expect(match, findsNothing);
    stale();
    staleCatalog();
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(query).controller!.text, isEmpty);
    expect(find.byKey(const ValueKey('local-source-sd-grammar-passive-01')), findsNothing);
    expect(find.text('Có nhiều học liệu liên quan.'), findsNothing);
    await tester.ensureVisible(query);
    await tester.enterText(query, 'Dùng many vs much');
    await tester.pumpAndSettle();
    await tester.ensureVisible(search);
    await tester.tap(search);
    await tester.pumpAndSettle();
    final related = find.byKey(const ValueKey('local-match-sd-grammar-countable-01'));
    expect(related, findsOneWidget);
    final staleRelated = tester.widget<OutlinedButton>(related).onPressed!;
    UserScope.instance.selectForTesting('third-local-account');
    await tester.pumpAndSettle();
    staleRelated();
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(query).controller!.text, isEmpty);
    expect(related, findsNothing);
    expect(find.text('Gợi ý chủ đề theo cụm từ.'), findsNothing);
    expect(find.byKey(const ValueKey('local-source-sd-grammar-countable-01')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('invalid asset displays local error and no search or topic controls',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.lightTheme,
      home: Scaffold(body: TutorLocalLookupSheet(loadLookup: () async {
        throw const FormatException('Corrupt bundled source');
      })),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Không thể xác minh học liệu trên thiết bị.'), findsOneWidget);
    expect(find.byKey(const ValueKey('tutor-local-query')), findsNothing);
    expect(find.byKey(const ValueKey('local-topic-sd-grammar-tense-01')), findsNothing);
    expect(find.text('Thử lại'), findsOneWidget);
  });
}
