import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/services/roadmap_preferences_service.dart';
import 'package:studydeck_ai/services/roadmap_progress_service.dart';
import 'package:studydeck_ai/services/survey_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SurveyService survey;
  RoadmapPreferencesService service() => RoadmapPreferencesService(
        survey: survey,
        surveyGoal: () => 'Giao tiếp hàng ngày trôi chảy',
      );

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('a');
    survey = SurveyService.isolated()
      ..selectAccount(
        'a',
        savedStudyMinutes: 10,
        savedPracticePriority: PracticePriority.reading,
      );
  });
  tearDown(() {
    UserScope.instance.selectForTesting(null);
    survey.dispose();
  });

  test(
    'save overrides current plan but leaves survey history unchanged',
    () async {
      final prefs = service();
      final old = await prefs.load();
      expect(old.minutes, 10);
      expect(old.profileGoal, 'Giao tiếp');
      expect(old.skills, {'reading'});
      expect(old.savedSkills, isNull);
      var notifications = 0;
      void changed() => notifications++;
      RoadmapPreferencesService.changes.addListener(changed);
      addTearDown(
        () => RoadmapPreferencesService.changes.removeListener(changed),
      );

      await prefs.save(
        goal: 'Xây nền tảng',
        minutes: 30,
        skills: {'listening'},
      );
      final updated = await service().load();
      expect(updated.minutes, 30);
      expect(updated.goal, 'Xây nền tảng');
      expect(updated.skills, {'listening'});
      expect(survey.studyMinutes, 10);
      expect(survey.practicePriority, PracticePriority.reading);
      expect(notifications, 1);

      final daily = await RoadmapProgressService().getDailyGoalSummary(
        preferences: updated,
        includeNextLesson: false,
      );
      expect(daily.timeGoalLabel, '30 phút');
      expect(daily.targetLessons, 3);
      expect(daily.completedLessons, 0);
    },
  );

  test(
    'explicitly cleared priority does not restore old survey skill',
    () async {
      await service().save(goal: 'Giao tiếp', minutes: 15, skills: {});
      final updated = await service().load();
      expect(updated.savedSkills, isEmpty);
      expect(updated.skills, isEmpty);
      expect(survey.practicePriority, PracticePriority.reading);
    },
  );

  test(
    'invalid legacy duration falls back to valid survey or no target',
    () async {
      final storage = UserScopedStorage();
      await storage.run(
        () async => (await storage.open()).setInt('roadmap.minutes', 60),
      );
      expect((await service().load()).minutes, 10);
      survey.selectAccount('a', savedStudyMinutes: 60);
      final absent = await service().load();
      expect(absent.minutes, isNull);
      final daily = await RoadmapProgressService().getDailyGoalSummary(
        preferences: absent,
        includeNextLesson: false,
      );
      expect(daily.targetLessons, 0);
    },
  );

  test('account B cannot read A plan or mismatched A survey', () async {
    final stale = service();
    await stale.save(goal: 'Giao tiếp', minutes: 30, skills: {'speaking'});
    UserScope.instance.selectForTesting('b');
    final b = await service().load();
    expect(b.minutes, isNull);
    expect(b.goal, isNull);
    expect(b.skills, isEmpty);
    await expectLater(stale.load(), throwsA(isA<UserScopeException>()));
    await expectLater(
      stale.save(goal: 'Giao tiếp', minutes: 5, skills: {}),
      throwsA(isA<UserScopeException>()),
    );
    UserScope.instance.selectForTesting('a');
    expect((await service().load()).minutes, 30);
  });
}
