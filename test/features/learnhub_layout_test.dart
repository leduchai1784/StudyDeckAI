import 'package:go_router/go_router.dart';
import 'package:studydeck_ai/shared/widgets/learning_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/features/home/screens/home_screen.dart';
import 'package:studydeck_ai/features/learning/widgets/learning_overview.dart';
import 'package:studydeck_ai/services/roadmap_progress_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:studydeck_ai/features/ai_tutor/widgets/ai_center_overview.dart';
import 'package:studydeck_ai/features/ai_tutor/screens/ai_tutor_chat_screen.dart';
import 'package:studydeck_ai/features/documents/screens/document_list_screen.dart';
import 'package:studydeck_ai/features/profile/screens/settings_screen.dart';
import 'package:studydeck_ai/features/profile/screens/profile_screen.dart';
import 'package:studydeck_ai/features/profile/screens/material_roadmap_screen.dart';
import 'package:studydeck_ai/features/placement_test/screens/entry_check_screen.dart';
import 'package:studydeck_ai/features/placement_test/domain/entry_check.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/services/entry_check_service.dart';
import 'package:studydeck_ai/models/user_profile.dart';
import 'package:studydeck_ai/features/flashcard/widgets/flashcard_study_card.dart';
import 'package:studydeck_ai/models/edu_word.dart';
import 'package:studydeck_ai/features/skills/reading/models/reading_test_model.dart';
import 'package:studydeck_ai/features/skills/reading/widgets/reading_passage_view.dart';
import 'package:studydeck_ai/features/skills/speaking/screens/speaking_hub_screen.dart';
import 'package:studydeck_ai/features/skills/reading/screens/reading_hub_screen.dart';
import 'package:studydeck_ai/features/skills/listening/screens/listening_hub_screen.dart';
import 'package:studydeck_ai/features/skills/writing/screens/writing_hub_screen.dart';

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
        url: 'https://fixture.invalid',
        publishableKey: 'fixture',
        httpClient:
            MockClient((r) async => http.Response('[]', 200, request: r)));
    UserScope.instance.selectForTesting('review');
  });
  tearDownAll(() => Supabase.instance.dispose());
  for (final dark in [false, true]) {
    for (final width in [390, 320]) {
      testWidgets('LearnHub dark=$dark width=$width', (t) async {
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = Size(width.toDouble(), width == 320 ? 568 : 844);
        await t.runAsync(() async {
          final fonts = FontLoader('BeVietnamPro');
          for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
            fonts.addFont(rootBundle
                .load('assets/fonts/be_vietnam_pro/BeVietnamPro-$w.ttf'));
          }
          await fonts.load();
          final icons = FontLoader('MaterialIcons')
            ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
          await icons.load();
        });
        const home =
            LearningPage(title: 'Trang chủ', showAppBar: false, children: [
          HomeFoundation(
              data: HomeSnapshot(
                  streak: 0,
                  dueCount: 0,
                  roadmap: RoadmapDailyGoalSummary(
                      targetLessons: 0,
                      completedLessons: 0,
                      remainingLessons: 0,
                      progressPercent: 0,
                      timeGoalLabel: '',
                      subtitle: '',
                      nextLessonId: '',
                      nextLessonTitle: '',
                      nextLessonRoute: '/learning')))
        ]);

        final scope = UserScope.forTesting()..selectForTesting('demo');
        final store = EntryCheckService(scope: scope);
        final screens = <String, Widget>{
          'home': home,
          'learning': const LearningOverview(),
          'ai': const AiCenterOverview(),
          'chat': const AiTutorChatScreen(),
          'documents': const DocumentListScreen(),
          'settings': const SettingsScreen(),
          'profile': Scaffold(
              body: SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: ProfileFoundation(
                      data: ProfileSnapshot(
                          user: UserProfileModel(
                              name: 'Người học', email: 'demo@example.invalid'),
                          targetBand: 6.5,
                          streak: 0,
                          favoriteCount: 0,
                          activityDays: 0,
                          completedDecks: 0,
                          history: [])))),
          'speaking': const SpeakingHubScreen(),
          'writing': const WritingHubScreen(),
          'flashcard': Scaffold(
              body: Padding(
                  padding: const EdgeInsets.all(20),
                  child: FlashcardStudyCard(
                      word: EduWord.fromJson({
                        'id': 1,
                        'title': 'chapter',
                        'viword': 'chương',
                        'description': 'A section of a book.',
                        'videscription': 'Một phần của sách.',
                        'example': 'Read this chapter.',
                        'example_vi': 'Hãy đọc chương này.',
                        'level': 'IELTS'
                      }),
                      isStarred: false,
                      isFlipped: true,
                      flipAnimation: const AlwaysStoppedAnimation(1),
                      onFlip: () {},
                      onSpeak: () {},
                      onToggleStar: () {}))),
          'passage': Scaffold(
              body: ReadingPassageView(
                  passage: const ReadingPassage(
                      partNumber: 1,
                      title: 'A walk in the woods',
                      subtitle: 'Reading',
                      content:
                          'The path followed the river until it reached an old wooden bridge. Beyond the trees stood a small stone house.',
                      questionGroups: []),
                  fontSize: 16,
                  onZoomIn: () {},
                  onZoomOut: () {})),
          'error': LearningPage(title: 'Học tập', children: [
            LearningStatePanel(kind: LearningStateKind.error, onRetry: () {})
          ]),
          'entry': EntryCheckScreen(
              scope: scope, service: store, formId: EntryCheckForms.ten.id),
          'reading': const ReadingHubScreen(),
          'listening': const ListeningHubScreen(),
          'roadmap': const MaterialRoadmapScreen()
        };
        for (final e in screens.entries) {
          final key = GlobalKey();
          final router = GoRouter(routes: [
            GoRoute(
                path: '/',
                builder: (context, state) =>
                    RepaintBoundary(key: key, child: e.value))
          ]);
          addTearDown(router.dispose);
          await t.pumpWidget(ProviderScope(
              child: MaterialApp.router(
                  routerConfig: router,
                  key: UniqueKey(),
                  debugShowCheckedModeBanner: false,
                  theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme)));
          await t.pump(const Duration(milliseconds: 500));
          await t.pump(const Duration(milliseconds: 500));
          expect(t.takeException(), isNull, reason: e.key);
          expect(find.byKey(key), findsOneWidget, reason: e.key);
        }
      });
    }
  }
}
