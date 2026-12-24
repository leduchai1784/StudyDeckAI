import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/skills/listening/models/dictation_model.dart';
import 'package:studydeck_ai/features/skills/listening/models/ipa_practice_attempt.dart';
import 'package:studydeck_ai/features/skills/listening/screens/listening_ipa_screen.dart';
import 'package:studydeck_ai/services/ipa_progress_service.dart';
import 'package:studydeck_ai/services/listening_service.dart';

import '../support/ipa_practice_fixtures.dart';

class _ReviewCatalog extends ListeningService {
  Future<IpaMinimalPairCategory?> Function()? response;
  final opened = <String>[];
  int ordinaryCalls = 0;

  @override
  Future<IpaMinimalPairCategory?> fetchApprovedIpaReviewPair(
    String pairId,
  ) async {
    opened.add(pairId);
    final handler = response;
    return handler == null ? null : await handler();
  }

  @override
  Future<List<IpaMinimalPairCategory>> fetchIpaCategories({
    bool forceRefresh = false,
  }) async {
    ++ordinaryCalls;
    return [pair];
  }
}

void main() {
  late UserScope scope;
  late IpaProgressService progress;
  late _ReviewCatalog catalog;
  late FakeIpaRemote remote;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('flutter_tts'),
            (method) async => method.method == 'isLanguageAvailable' ? true : 1);
    scope = UserScope.forTesting()..selectForTesting('owner');
    remote = FakeIpaRemote();
    progress = IpaProgressService(scope: scope, remote: remote);
    catalog = _ReviewCatalog();
    ListeningService.overrideForTesting = catalog;
  });

  tearDown(() {
    ListeningService.overrideForTesting = null;
    progress.dispose();
    scope.dispose();
  });

  Future<void> showLauncher(WidgetTester tester, UserLease lease) async {
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => Navigator.of(context).push<void>(
              MaterialPageRoute<void>(
                builder: (_) => ListeningIpaScreen.forApprovedReview(
                  pairId: pair.id,
                  lease: lease,
                  progress: progress,
                ),
              ),
            ),
            child: const Text('Mở gợi ý'),
          ),
        ),
      ),
    ));
  }

  Future<void> open(WidgetTester tester) async {
    await tester.tap(find.text('Mở gợi ý'));
    await tester.pump();
  }

  testWidgets('every open rechecks approval; a missing pair cannot use cache',
      (tester) async {
    await showLauncher(tester, scope.capture());
    catalog.response = () async => pair;
    await open(tester);
    await tester.pumpAndSettle();
    expect(find.text(pair.wordPairLabel), findsOneWidget);
    expect(find.text('Bắt đầu luyện'), findsOneWidget);
    expect(catalog.opened, [pair.id]);
    expect(progress.attempts, isEmpty);

    await tester.tap(find.byTooltip('Quay lại'));
    await tester.pumpAndSettle();
    expect(find.text('Mở gợi ý'), findsOneWidget);
    catalog.response = () async => null;
    await open(tester);
    await tester.pumpAndSettle();
    expect(find.text('Chưa tải được bài luyện'), findsOneWidget);
    expect(find.text(pair.wordPairLabel), findsNothing);
    expect(find.text('Bắt đầu luyện'), findsNothing);
    expect(catalog.opened, [pair.id, pair.id]);
    expect(catalog.ordinaryCalls, 0);
  });

  testWidgets('opening approved review does not upload queued offline saves',
      (tester) async {
    remote.offline = true;
    final attempt = IpaPracticeAttempt.start(pair);
    await tester.runAsync(() async {
      await progress.save(attempt);
      await progress.sync();
    });
    expect(remote.rows, isEmpty);

    remote.offline = false;
    catalog.response = () async => pair;
    await showLauncher(tester, scope.capture());
    await open(tester);
    await tester.pumpAndSettle();

    expect(find.text(pair.wordPairLabel), findsOneWidget);
    expect(progress.attempts.single.id, attempt.id);
    expect(remote.rows, isEmpty);
    expect(catalog.ordinaryCalls, 0);
  });

  testWidgets('partial approved review cannot open or upload queued work',
      (tester) async {
    final saved = IpaPracticeAttempt.start(pair);
    remote.offline = true;
    await progress.save(saved);
    await progress.sync();
    remote.offline = false;
    catalog.response = () async => IpaMinimalPairCategory.fromRow(
          {'id': pair.id, 'total_questions': 2},
          questions: [pair.questions.first],
        );
    await showLauncher(tester, scope.capture());
    await open(tester);
    await tester.pumpAndSettle();
    expect(find.text('Chưa tải được bài luyện'), findsOneWidget);
    expect(find.text('Bắt đầu luyện'), findsNothing);
    expect(progress.attempts.single.id, saved.id);
    expect(remote.rows, isEmpty);
    expect(catalog.ordinaryCalls, 0);
  });

  testWidgets('server failure never presents reference content', (tester) async {
    await showLauncher(tester, scope.capture());
    catalog.response = () async => throw StateError('offline');
    await open(tester);
    await tester.pumpAndSettle();
    expect(find.text('Chưa tải được bài luyện'), findsOneWidget);
    expect(find.text(pair.wordPairLabel), findsNothing);
    expect(catalog.ordinaryCalls, 0);
  });

  testWidgets('guest lease does not look up catalog', (tester) async {
    scope.selectForTesting(null);
    await showLauncher(tester, scope.capture());
    await open(tester);
    await tester.pumpAndSettle();
    expect(find.text('Chưa tải được bài luyện'), findsOneWidget);
    expect(catalog.opened, isEmpty);
    expect(catalog.ordinaryCalls, 0);
  });

  testWidgets('account switch discards an in-flight approved response',
      (tester) async {
    await showLauncher(tester, scope.capture());
    final pending = Completer<IpaMinimalPairCategory?>();
    catalog.response = () => pending.future;
    await open(tester);
    expect(catalog.opened, [pair.id]);
    scope.selectForTesting('another');
    pending.complete(pair);
    await tester.pumpAndSettle();
    expect(find.text('Chưa tải được bài luyện'), findsOneWidget);
    expect(find.text(pair.wordPairLabel), findsNothing);
    expect(progress.attempts, isEmpty);
    expect(catalog.ordinaryCalls, 0);
  });
}
