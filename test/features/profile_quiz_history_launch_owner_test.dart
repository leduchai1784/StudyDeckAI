import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/models/user_deck_progress.dart';
import 'package:studydeck_ai/services/flashcard_progress_service.dart';

const _deck = 'SAME_TEST_DECK';
const _session = 'same-receipt';
const _title = 'Quiz SAME_TEST_DECK';
const _detail = '/profile/history/SAME_TEST_DECK/same-receipt';
const _expired = 'Phiên đăng nhập đã thay đổi';

Future<void> _save(String owner, int correct) async {
  UserScope.instance.selectForTesting(owner);
  await FlashcardProgressService().recordQuizResult(QuizSession(
    id: _session,
    deckId: _deck,
    totalQuestions: 10,
    correctAnswers: correct,
    score: correct * 10.0,
    completedAt: DateTime.utc(2026, 1, 1),
  ));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final width in [320.0, 390.0]) {
    for (final brightness in Brightness.values) {
      for (final roundTrip in [false, true]) {
        testWidgets(
            'Quiz history launch keeps origin $width $brightness roundTrip=$roundTrip',
            (tester) async {
          SharedPreferences.setMockInitialValues({});
          tester.view.physicalSize = Size(width, 844);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          addTearDown(() => UserScope.instance.selectForTesting(null));

          // Receipt IDs deliberately overlap: an old navigation must not
          // open even a valid receipt belonging to the now-current owner.
          await tester.runAsync(() async {
            await _save('history-launch-a', 8);
            await _save('history-launch-b', 3);
          });
          UserScope.instance.selectForTesting('history-launch-a');
          final prefs = await SharedPreferences.getInstance();
          final before = {
            for (final k in prefs.getKeys()) k: prefs.get(k),
          };

          Future<GoRouter> open(String location) async {
            final router = GoRouter(initialLocation: location, routes: userRoutes);
            addTearDown(router.dispose);
            await tester.pumpWidget(MaterialApp.router(
              routerConfig: router,
              theme: brightness == Brightness.dark
                  ? AppTheme.darkTheme
                  : AppTheme.lightTheme,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: const TextScaler.linear(1.5)),
                child: child!,
              ),
            ));
            await tester.pumpAndSettle();
            return router;
          }

          final router = await open('/profile/history');
          final row = find.text(_title);
          expect(row, findsOneWidget);
          expect(find.textContaining('8/10 câu đúng'), findsOneWidget);
          await tester.ensureVisible(row);
          await tester.pumpAndSettle();
          // Do not pump the destination until the account lease changes.
          await tester.tap(row);
          UserScope.instance.selectForTesting('history-launch-b');
          if (roundTrip) {
            UserScope.instance.selectForTesting('history-launch-a');
          }
          await tester.pumpAndSettle();
          expect(router.state.uri.path, _detail);
          expect(find.text(_expired), findsOneWidget);
          expect(find.text('Điểm Quiz đã lưu: 80.0/100'), findsNothing);
          expect(find.text('Điểm Quiz đã lưu: 30.0/100'), findsNothing);
          expect(find.text('Không tìm thấy kết quả'), findsNothing);

          // This is an intentional direct route under current owner B, not
          // a replay of the previous list's pending navigation.
          await tester.pumpWidget(const SizedBox.shrink());
          UserScope.instance.selectForTesting('history-launch-b');
          await open(_detail);
          expect(find.text(_expired), findsNothing);
          expect(find.text('Điểm Quiz đã lưu: 30.0/100'), findsOneWidget);
          expect(find.text('Điểm Quiz đã lưu: 80.0/100'), findsNothing);

          expect({for (final k in prefs.getKeys()) k: prefs.get(k)}, before);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox.shrink());
        });
      }
    }
  }
}
