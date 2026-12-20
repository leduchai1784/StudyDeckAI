import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/release_pilot/screens/release_pilot_hub.dart';

void main() {
  late UserScope scope;
  const label = 'Kiểm thử tính năng';

  setUp(() => scope = UserScope.forTesting());
  tearDown(() => scope.dispose());

  Future<void> mount(WidgetTester tester, Future<bool> Function() check) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: ReleasePilotShortcut.forTesting(
        scope: scope, checkAccess: check,
      )),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('guest gets no test shortcut or network check', (tester) async {
    var calls = 0;
    await mount(tester, () async {
      calls++;
      return true;
    });
    expect(calls, 0);
    expect(find.text(label), findsNothing);
  });

  testWidgets('server denial keeps the shortcut hidden', (tester) async {
    scope.selectForTesting('other');
    await mount(tester, () async => false);
    expect(find.text(label), findsNothing);
  });

  testWidgets('only current allowed owner can open pilot menu', (tester) async {
    scope.selectForTesting('tester');
    await mount(tester, () async => scope.owner == 'tester');
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
    expect(find.text('Reading: làm bài và xem điểm'), findsOneWidget);
    expect(find.text('IPA: kiểm tra gợi ý ôn'), findsOneWidget);
    expect(find.text('AI Tutor: hỏi theo học liệu'), findsOneWidget);

    scope.selectForTesting('other');
    await tester.pumpAndSettle();
    expect(find.text('Reading: làm bài và xem điểm'), findsNothing);
    expect(find.text('Phiên kiểm thử đã kết thúc.'), findsOneWidget);
  });

  testWidgets('late approval cannot follow a different account', (tester) async {
    final completer = Completer<bool>();
    scope.selectForTesting('tester');
    await mount(tester, () => scope.owner == 'tester'
        ? completer.future
        : Future<bool>.value(false));
    scope.selectForTesting('other');
    completer.complete(true);
    await tester.pumpAndSettle();
    expect(find.text(label), findsNothing);
  });

  testWidgets('menu opening rechecks revoked grants', (tester) async {
    var allowed = true;
    scope.selectForTesting('tester');
    await mount(tester, () async => allowed);
    allowed = false;
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
    expect(find.text('Reading: làm bài và xem điểm'), findsNothing);
    expect(find.text(label), findsNothing);
  });
}
