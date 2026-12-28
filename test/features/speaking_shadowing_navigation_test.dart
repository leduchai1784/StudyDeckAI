import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/skills/speaking/screens/speaking_hub_screen.dart';
import 'package:studydeck_ai/features/skills/speaking/data/studydeck_shadowing_audio_data.dart';
import 'package:studydeck_ai/features/skills/speaking/data/speaking_shadowing_data.dart';
import 'package:studydeck_ai/features/skills/speaking/screens/speaking_shadowing_library_screen.dart';


// Archived exercises are injected only into this regression fixture.
SpeakingShadowingLibraryScreen _archivedShadowing() => const SpeakingShadowingLibraryScreen(
  archivedFixtureExercises: [...SpeakingShadowingData.allExercises, ...StudyDeckShadowingAudioData.exercises],
);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('fixture');
  });
  tearDown(() => UserScope.instance.selectForTesting(null));
  for (final width in [320.0, 390.0]) {
    for (final brightness in Brightness.values) {
      for (final phase in ['next', 'previous', 'finish']) {
        testWidgets('Shadowing rapid $phase $width $brightness',
            (tester) async {
          tester.view.physicalSize = Size(width, 844);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          final messenger = tester.binding.defaultBinaryMessenger;
          void handle(String channel, Future<dynamic> Function(MethodCall) fn) {
            messenger.setMockMethodCallHandler(MethodChannel(channel), fn);
            addTearDown(() => messenger.setMockMethodCallHandler(
                MethodChannel(channel), null));
          }

          handle('flutter_tts',
              (call) async => call.method == 'isLanguageAvailable' ? true : 1);
          handle('xyz.luan/audioplayers.global', (_) async => null);
          handle('xyz.luan/audioplayers.global/events', (_) async => null);
          handle('xyz.luan/audioplayers', (call) async {
            if (call.method == 'create') {
              handle(
                  'xyz.luan/audioplayers/events/${call.arguments['playerId']}',
                  (_) async => null);
            }
            return null;
          });
          handle('com.llfbandit.record/messages', (call) async {
            if (call.method == 'create') {
              handle(
                  'com.llfbandit.record/events/${call.arguments['recorderId']}',
                  (_) async => null);
            }
            return null;
          });
          await tester.pumpWidget(MaterialApp(
            theme: brightness == Brightness.dark
                ? AppTheme.darkTheme
                : AppTheme.lightTheme,
            home: SpeakingHubScreen(archivedShadowingFixture: (_) => _archivedShadowing()),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(1.5)),
              child: child!,
            ),
          ));
          await tester.pumpAndSettle();
          Future<void> tap(String label, {bool twice = false}) async {
            final target = find.text(label).first;
            await tester.ensureVisible(target);
            await tester.pumpAndSettle();
            await tester.tap(target);
            if (twice) {
              // The completion dialog legitimately intercepts a second tap.
              await tester.tap(target,
                  warnIfMissed: label != 'Hoàn tất bài luyện');
            }
            await tester.pumpAndSettle();
          }

          await tap('Luyện Shadowing');
          await tap('Bắt đầu');
          expect(find.text('Câu 1/3'), findsOneWidget);
          String visibleQuestion() => [1, 2, 3]
              .where((i) => find.text('Câu $i/3').evaluate().isNotEmpty)
              .join(',');
          if (phase == 'next') {
            await tap('Câu tiếp theo', twice: true);
            expect(visibleQuestion(), '2');
            expect(find.text('Tổng kết Shadowing'), findsNothing);
            await tap('Câu tiếp theo', twice: true);
            expect(visibleQuestion(), '3');
            expect(find.text('Tổng kết Shadowing'), findsNothing);
          } else {
            await tap('Câu tiếp theo');
            await tap('Câu tiếp theo');
            expect(visibleQuestion(), '3');
            if (phase == 'previous') {
              await tap('Câu trước', twice: true);
              expect(visibleQuestion(), '2');
              await tap('Câu tiếp theo');
              expect(visibleQuestion(), '3');
            } else {
              await tap('Hoàn tất bài luyện', twice: true);
              expect(find.text('Tổng kết Shadowing', skipOffstage: false),
                  findsOneWidget);
              expect(find.textContaining('0/3 câu có bản ghi'), findsOneWidget);
              await tap('Luyện lại từ đầu');
              expect(find.text('Tổng kết Shadowing'), findsNothing);
              expect(visibleQuestion(), '1');
            }
          }
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pumpAndSettle();
        });
      }
    }
  }
}
