import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/placement_test/domain/entry_check.dart';
import 'package:studydeck_ai/features/placement_test/screens/entry_check_screen.dart';
import 'package:studydeck_ai/services/entry_check_service.dart';
import 'package:studydeck_ai/shared/widgets/foundation_buttons.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('Android asset playback replay and hardware Back at 360x640',
      (tester) async {
    // An isolated local test owner; do not touch the emulator's real Auth session.
    final scope = UserScope.forTesting()
      ..selectForTesting(
          'entry-device-harness-${DateTime.now().microsecondsSinceEpoch}');
    final store = EntryCheckService(scope: scope);
    await store.start(EntryCheckForms.twelve.id);
    for (final q in EntryCheckForms.ten.questions) {
      await store.answer(q.id, q.correctChoiceId);
    }
    await store.moveTo(10);
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final router = GoRouter(initialLocation: '/entry-check', routes: [
      GoRoute(
          path: '/', builder: (_, __) => const Text('Local device harness')),
      GoRoute(
          path: '/entry-check',
          builder: (_, __) => EntryCheckScreen(service: store, scope: scope)),
    ]);
    await tester.pumpWidget(
        MaterialApp.router(theme: AppTheme.lightTheme, routerConfig: router));
    await tester.pumpAndSettle();
    expect(find.text('Câu 11/12'), findsOneWidget);
    expect(find.textContaining('Can we meet on Friday'), findsNothing);
    await tester.tap(find.text('Phát audio'));
    double progress() => tester
        .widget<LinearProgressIndicator>(
            find.byKey(const ValueKey('entry-audio-progress')))
        .value!;
    for (var attempt = 0; attempt < 40 && progress() < .08; attempt++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    final beforeReplay = progress();
    expect(beforeReplay, greaterThan(.05), reason: 'Native audio must advance');
    await tester.tap(find.text('Phát lại'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(progress(), lessThan(beforeReplay),
        reason: 'Replay must restart audio');
    final choice = find.byKey(const ValueKey('entry-choice-q11-d'));
    await tester.ensureVisible(choice);
    await tester.tap(choice);
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byType(PrimaryButton)).bottom,
        lessThanOrEqualTo(640));
    // The host's bounded monitor sends an actual adb KEYCODE_BACK on this marker.
    debugPrint('ENTRY_NATIVE_READY_FOR_BACK');
    for (var attempt = 0;
        attempt < 60 && find.text('Câu 10/12').evaluate().isEmpty;
        attempt++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    expect(find.text('Câu 10/12'), findsOneWidget);
    expect((await store.load())!.answers['q11'], 'd');
    await tester.tap(find.text('Tiếp tục'));
    await tester.pumpAndSettle();
    expect(find.text('Câu 11/12'), findsOneWidget);
    expect(tester.widget<Semantics>(choice).properties.selected, isTrue);
    expect(tester.takeException(), isNull);
    debugPrint('ENTRY_NATIVE_PLAYBACK_REPLAY_BACK_PASS');
    await tester.pumpWidget(const SizedBox());
    router.dispose();
    final storage = UserScopedStorage(scope: scope);
    await storage.run(() async {
      await (await storage.open()).remove(EntryCheckService.storageKey);
      await (await storage.open()).remove(EntryCheckService.syncKey);
    });
    scope.dispose();
  }, timeout: const Timeout(Duration(minutes: 4)));
}
