import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/skills/writing/data/writing_translation_repository.dart';
import 'package:studydeck_ai/features/skills/writing/models/writing_translation_model.dart';
import 'package:studydeck_ai/features/skills/writing/screens/writing_translation_practice_screen.dart';
import 'package:studydeck_ai/features/skills/writing/screens/writing_translation_topics_screen.dart';

import 'writing_translation_fixture.dart';

const _expired = 'Phiên học đã kết thúc vì tài khoản thay đổi.';

class _ReadTrace extends WritingTranslationRepository {
  _ReadTrace() : super(useCloud: false);
  final reads = <String?>[];

  @override
  Future<Set<int>> getCompletedSentenceIndices(String exerciseId,
      {bool strict = false}) async {
    reads.add(UserScope.instance.owner);
    return super.getCompletedSentenceIndices(exerciseId, strict: strict);
  }
}

void main() {
  useWritingTranslationFixture();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('translation-a');
  });
  tearDown(() => UserScope.instance.selectForTesting(null));

  for (final width in [320.0, 390.0]) {
    for (final brightness in Brightness.values) {
      for (final roundTrip in [false, true]) {
        testWidgets(
            'Translation launch retains owner before practice mount $width $brightness roundTrip=$roundTrip',
            (t) async {
          t.view.devicePixelRatio = 1;
          t.view.physicalSize = Size(width, 844);
          addTearDown(t.view.reset);
          final repo = _ReadTrace();
          final exercise = (await repo.getExercisesByStep(1)).first;
          final prefs = await SharedPreferences.getInstance();
          Future<void> mount(String key) async {
            await t.pumpWidget(MaterialApp(
              key: ValueKey(key),
              theme: brightness == Brightness.dark
                  ? AppTheme.darkTheme
                  : AppTheme.lightTheme,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: const TextScaler.linear(1.5)),
                child: child!,
              ),
              home: WritingTranslationTopicsScreen(
                stepMeta: WritingTranslationStepMeta.allSteps.first,
                repository: repo,
                loadExercises: (_) async => [exercise],
              ),
            ));
            await t.pumpAndSettle();
          }

          await mount('a');
          final title = find.text(exercise.title);
          await t.ensureVisible(title);
          await t.pumpAndSettle();
          expect(repo.reads, ['translation-a']);
          repo.reads.clear();
          await t.tap(title);
          UserScope.instance.selectForTesting('translation-b');
          if (roundTrip) UserScope.instance.selectForTesting('translation-a');
          await t.pumpAndSettle();
          expect(find.byType(WritingTranslationPracticeScreen), findsOneWidget);
          expect(
            [
              find.text(_expired).evaluate().isNotEmpty,
              find.text(exercise.sentences.first.vi).evaluate().isNotEmpty,
              List<String?>.of(repo.reads)
            ],
            [true, false, <String?>[]],
            reason:
                'A stale tap must neither open learning nor read the current owner',
          );
          expect(prefs.getKeys(), isEmpty);
          await t.binding.handlePopRoute();
          await t.pumpAndSettle();
          expect(find.byType(WritingTranslationTopicsScreen), findsOneWidget);
          expect(find.text(_expired), findsOneWidget);
          expect(repo.reads, isEmpty);

          // Intentionally re-enter under the current owner on a new route.
          UserScope.instance.selectForTesting('translation-b');
          await mount('b');
          expect(repo.reads, ['translation-b']);
          await t.tap(title);
          await t.pumpAndSettle();
          expect(find.text(exercise.sentences.first.vi), findsOneWidget);
          expect(repo.reads, ['translation-b', 'translation-b']);
          expect(prefs.getKeys(), isEmpty);
          expect(t.takeException(), isNull);
          await t.pumpWidget(const SizedBox.shrink());
          await t.pumpAndSettle();
        });
      }
    }
  }
}
