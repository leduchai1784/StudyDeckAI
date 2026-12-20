import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/release_pilot/screens/ipa_pilot_screen.dart';
import 'package:studydeck_ai/features/skills/listening/models/ipa_practice_attempt.dart';

import '../support/ipa_practice_fixtures.dart';

void main() {
  late UserScope scope;

  setUp(() {
    scope = UserScope.forTesting()..selectForTesting('ipa-test-owner');
  });
  tearDown(() => scope.dispose());

  IpaPracticeAttempt completedFixture() {
    final q = pair.questions.first;
    final t = DateTime.now().toUtc().subtract(const Duration(minutes: 1));
    return IpaPracticeAttempt(
      id: 'owner-history-fixture',
      categoryId: pair.id,
      questionIds: [for (final question in pair.questions) question.id],
      answers: {
        for (final question in pair.questions) question.id: question.targetWord,
        q.id: q.targetWord == q.wordA ? q.wordB : q.wordA,
      },
      targetWords: {
        for (final question in pair.questions) question.id: question.targetWord,
      },
      cursor: pair.questions.length - 1,
      startedAt: t.subtract(const Duration(minutes: 2)),
      completedAt: t,
    );
  }

  Future<void> show(
    WidgetTester tester, {
    IpaPilotAttemptsLoader? loadAttempts,
    IpaPilotApprovedPairLoader? loadApprovedPair,
  }) async {
    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
      home: IpaPilotScreen(
        lease: scope.capture(),
        loadAttempts: loadAttempts,
        loadApprovedPair: loadApprovedPair,
      ),
    ));
  }

  Future<void> tap(WidgetTester tester, String label) async {
    final button = find.text(label);
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pump();
  }

  testWidgets('synthetic results are labeled and never read real data',
      (tester) async {
    await show(
      tester,
      loadAttempts: (_) async => throw StateError('Unexpected history read'),
      loadApprovedPair: (_) async => throw StateError('Unexpected catalog read'),
    );
    await tap(tester, 'Lượt gần nhất sai');
    expect(find.textContaining('Giả lập: Gợi ý /b/ – /p/'), findsOneWidget);
    await tap(tester, 'Lượt gần nhất đúng');
    expect(find.textContaining('Giả lập: Không gợi ý'), findsOneWidget);
    expect(find.textContaining('Gợi ý từ dữ liệu thật:'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('real result requires an explicitly verified pair for the owner',
      (tester) async {
    final reads = <String>[];
    var approved = false;
    await show(
      tester,
      loadAttempts: (lease) async {
        expect(lease.owner, 'ipa-test-owner');
        return [completedFixture()];
      },
      loadApprovedPair: (id) async {
        reads.add(id);
        return approved ? pair : null;
      },
    );
    await tap(tester, 'Kiểm tra dữ liệu thật');
    await tester.pumpAndSettle();
    expect(find.textContaining('Không có gợi ý từ dữ liệu kiểm được'),
        findsOneWidget);
    approved = true;
    await tap(tester, 'Kiểm tra dữ liệu thật');
    await tester.pumpAndSettle();
    expect(find.textContaining('Gợi ý từ dữ liệu thật: ${pair.soundPairTitle}'),
        findsOneWidget);
    expect(reads, [pair.id, pair.id]);
  });

  testWidgets('empty history does not read the catalog', (tester) async {
    var calls = 0;
    await show(
      tester,
      loadAttempts: (_) async => [],
      loadApprovedPair: (_) async {
        calls++;
        return pair;
      },
    );
    await tap(tester, 'Kiểm tra dữ liệu thật');
    await tester.pumpAndSettle();
    expect(find.textContaining('chưa có lượt IPA gốc hoàn tất'), findsOneWidget);
    expect(calls, 0);
  });

  testWidgets('account switch discards an in-flight response', (tester) async {
    final pending = Completer<List<IpaPracticeAttempt>>();
    var calls = 0;
    await show(
      tester,
      loadAttempts: (_) => pending.future,
      loadApprovedPair: (_) async {
        calls++;
        return pair;
      },
    );
    await tap(tester, 'Kiểm tra dữ liệu thật');
    scope.selectForTesting('different-account');
    pending.complete([completedFixture()]);
    await tester.pumpAndSettle();
    expect(find.text('Phiên kiểm thử này không còn hiệu lực.'), findsOneWidget);
    expect(find.textContaining('Gợi ý từ dữ liệu thật:'), findsNothing);
    expect(calls, 0);
  });

  testWidgets('a guest cannot launch either check', (tester) async {
    scope.selectForTesting(null);
    await show(tester);
    expect(find.text('Phiên kiểm thử này không còn hiệu lực.'), findsOneWidget);
    expect(find.text('Kiểm tra dữ liệu thật'), findsNothing);
    expect(find.text('Lượt gần nhất sai'), findsNothing);
  });
}
