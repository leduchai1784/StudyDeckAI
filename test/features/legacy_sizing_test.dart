import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/skills/listening/screens/cambridge_tests_list_screen.dart';
import 'package:studydeck_ai/features/skills/listening/screens/listening_ipa_screen.dart';
import 'package:studydeck_ai/features/skills/listening/data/listening_mock_data.dart';
import 'package:studydeck_ai/features/skills/reading/data/reading_mock_data.dart';
import 'package:studydeck_ai/features/skills/reading/screens/cambridge_reading_tests_screen.dart';
import 'package:studydeck_ai/features/skills/reading/screens/reading_practice_screen.dart';
import 'package:studydeck_ai/features/skills/speaking/screens/speaking_part1_compulsory_screen.dart';
import 'package:studydeck_ai/features/skills/speaking/screens/speaking_part1_topics_screen.dart';
import 'package:studydeck_ai/features/skills/speaking/screens/speaking_part2_3_screen.dart';
import 'package:studydeck_ai/features/skills/speaking/screens/speaking_forecast_screen.dart';
import 'package:studydeck_ai/features/skills/speaking/screens/speaking_shadowing_library_screen.dart';
import 'package:studydeck_ai/features/skills/speaking/data/speaking_forecast_repository.dart';
import 'package:studydeck_ai/features/skills/writing/screens/writing_tests_list_screen.dart';
import 'package:studydeck_ai/features/skills/writing/screens/writing_practice_screen.dart';
import 'package:studydeck_ai/features/skills/writing/screens/writing_translation_hub_screen.dart';
import 'package:studydeck_ai/features/skills/writing/screens/writing_translation_screen.dart';
import 'package:studydeck_ai/features/skills/writing/data/writing_mock_data.dart';
import 'package:studydeck_ai/features/flashcard/screens/create_flashcard_screen.dart';
import 'package:studydeck_ai/features/flashcard/screens/personal_decks_screen.dart';
import 'package:studydeck_ai/features/flashcard/widgets/flashcard_study_modes_modal.dart';
import 'package:studydeck_ai/features/flashcard/widgets/flashcard_mode_bottom_bar.dart';
import 'package:studydeck_ai/features/skills/reading/widgets/reading_matrix_jump_modal.dart';

import 'package:studydeck_ai/features/skills/listening/models/dictation_model.dart';
import 'package:studydeck_ai/features/skills/writing/data/writing_translation_repository.dart';
import 'package:studydeck_ai/services/ipa_progress_service.dart';
import 'package:studydeck_ai/services/listening_service.dart';

import '../support/ipa_practice_fixtures.dart';
import 'speaking_cloud_fixture.dart';
import 'writing_translation_fixture.dart';

class _SizingListeningService extends ListeningService {
  @override
  Future<List<IpaMinimalPairCategory>> fetchIpaCategories({
    bool forceRefresh = false,
  }) async =>
      const [pair];
}

void main() {
  useSpeakingFixture();
  useWritingTranslationFixture();
  tearDown(() => ListeningService.overrideForTesting = null);
  late WritingTranslationRepository translations;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ListeningService.overrideForTesting = _SizingListeningService();
    UserScope.instance.selectForTesting('sizing-test-owner');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('flutter_tts'), (_) async => 1);
  });
  final screens = <String, Widget Function()>{
    'listening tests': () => CambridgeTestsListScreen(
        volume: 10, tests: ListeningMockData.allTests.take(4).toList()),
    'IPA catalog': () => ListeningIpaScreen(
        progress: IpaProgressService(remote: FakeIpaRemote())),
    'reading tests': () => CambridgeReadingTestsScreen(
        volume: 20, tests: ReadingMockData.allTests.take(1).toList()),
    'reading practice': () =>
        ReadingPracticeScreen(test: ReadingMockData.allTests.first),
    'speaking compulsory': () => const SpeakingPart1CompulsoryScreen(),
    'speaking topics': () => const SpeakingPart1TopicsScreen(),
    'speaking parts 2-3': () => const SpeakingPart23Screen(),
    'speaking forecast': () => const SpeakingForecastScreen(),
    'shadowing library': () => const SpeakingShadowingLibraryScreen(),
    'writing tests': () => WritingTestsListScreen(
        loadPrompts: () async => WritingMockData.prompts),
    'writing practice': () =>
        WritingPracticeScreen(prompt: WritingMockData.prompts.first),
    'translation hub': () =>
        WritingTranslationHubScreen(repository: translations),
    'translation list': () => const WritingTranslationScreen(),
    'create flashcard': () => const CreateFlashcardScreen(),
    'personal decks': () => const PersonalDecksScreen(),
    'study modes sheet': () => Scaffold(
        body: SingleChildScrollView(
            child: FlashcardStudyModesModal(
                currentMode: FlashcardStudyMode.flipCard,
                onSelectMode: (_) {}))),
    'reading jump sheet': () => Scaffold(
        body: SingleChildScrollView(
            child: ReadingMatrixJumpModal(
                totalQuestions: 40,
                answers: const {},
                currentQuestionNumber: 1,
                onSelectQuestion: (_) {},
                onSubmit: () {}))),
  };
  for (final size in const [
    Size(320, 568),
    Size(360, 640),
    Size(360, 800),
    Size(375, 812),
    Size(390, 844),
    Size(412, 915),
    Size(430, 932),
    Size(800, 1280)
  ]) {
    for (final scale in [1.0, 1.3, 1.5, 2.0]) {
      for (final screen in screens.entries) {
        testWidgets('${screen.key} $size scale $scale', (tester) async {
          final errorHandler = FlutterError.onError;
          FlutterError.onError = (details) {
            debugPrint(details.toString());
            errorHandler?.call(details);
          };
          addTearDown(() => FlutterError.onError = errorHandler);
          final dpr = scale == 1.5 ? 3.0 : 1.0;
          tester.view.devicePixelRatio = dpr;
          tester.view.physicalSize = size * dpr;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          if (screen.key == 'translation hub') {
            translations = WritingTranslationRepository(useCloud: false);
            await tester.runAsync(() async {
              for (var step = 1; step <= 5; step++) {
                expect(await translations.getExercisesByStep(step), isNotEmpty);
              }
            });
          }
          if (screen.key.startsWith('speaking ')) {
            await tester.runAsync(SpeakingForecastRepository.ensureLoaded);
            expect(SpeakingForecastRepository.getAllTopics(), hasLength(112));
          }
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.lightTheme,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: screen.value(),
            ),
          );

          await tester.pumpAndSettle();
          expect(find.text('Thử lại'), findsNothing, reason: screen.key);
          if (screen.key == 'translation hub') {
            expect(find.text('8 chủ đề · 200 câu'), findsOneWidget);
            expect(find.text('51 chủ đề · 1713 mục dịch'), findsOneWidget);
            expect(find.text('15 chủ đề · 525 đoạn'), findsOneWidget);
          }
          if (screen.key == 'IPA catalog') {
            expect(find.text('1 cặp âm'), findsOneWidget);
          }
          expect(tester.takeException(), isNull, reason: screen.key);
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pumpAndSettle();
        });
      }
    }
  }
}
