import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/services/roadmap_preferences_service.dart';
import 'package:studydeck_ai/services/roadmap_progress_service.dart';
import 'package:studydeck_ai/services/survey_service.dart';

class _FailingStore extends InMemorySharedPreferencesStore {
  _FailingStore() : super.empty();
  bool failNext = false;
  @override
  Future<bool> setValue(String type, String key, Object value) async {
    if (failNext) {
      failNext = false;
      return false;
    }
    return super.setValue(type, key, value);
  }
}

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
      expect(daily.studyTime.goalMinutes, 30);
      expect(daily.studyTime.milliseconds, 0);
      expect(daily.progressPercent, 0);
      expect(daily.completedLessons, 0);
    },
  );

  test('time-only saved edit preserves inherited skill selection and path key',
      () async {
    final prefs=service();
    final before=await prefs.load();
    final key=before.pathPreferenceKey();
    expect(before.savedSkills,isNull);
    await prefs.save(minutes:15,skills:before.skills,preserveSkills:true);
    final after=await prefs.load();
    expect(after.minutes,15);
    expect(after.savedSkills,isNull);
    expect(after.pathPreferenceKey(),key);
    await prefs.save(minutes:15,skills:{},preserveSkills:false);
    final all=await prefs.load();
    expect(all.savedSkills,isEmpty);
    expect(all.pathPreferenceKey(),isNot(key));
  });

  test('legacy larger selection reads unchanged; new invalid selection never writes', () async {
    final storage = UserScopedStorage();
    const old = ['cefr', 'grammar', 'reading', 'writing'];
    await storage.run(() async {
      final prefs = await storage.open();
      await prefs.setStringList('roadmap.skills', old);
      await prefs.setInt('roadmap.minutes', 15);
    });
    final before = await service().load();
    expect(before.savedSkills, old.toSet());
    var notifications = 0;
    void changed() => notifications++;
    RoadmapPreferencesService.changes.addListener(changed);
    addTearDown(() => RoadmapPreferencesService.changes.removeListener(changed));
    await expectLater(service().save(goal: 'Giao tiếp', minutes: 30,
        skills: old.toSet()), throwsArgumentError);
    final after = await service().load();
    expect(after.savedSkills, old.toSet());
    expect(after.minutes, 15);
    expect(after.savedGoal, before.savedGoal);
    expect(notifications, 0);
    expect(await storage.run(() async =>
        (await storage.open()).getStringList('roadmap.skills')), old);
    final chosen = {'cefr', 'grammar', 'reading'};
    final saving = service().save(minutes: 10, skills: chosen);
    chosen.add('writing'); // caller mutation cannot bypass the validated snapshot
    await saving;
    expect((await service().load()).savedSkills, {'cefr', 'grammar', 'reading'});
    await service().save(minutes: 10, skills: {});
    expect((await service().load()).savedSkills, isEmpty);
    expect((await service().load()).skills, isEmpty);
    expect(notifications, 2);
  });

  test('completed lesson with catalog duration never invents measured minutes', () async {
    final prefs = service();
    final goal = await prefs.load();
    final progress = RoadmapProgressService();
    await progress.recordLessonCompleted('fixture-lesson', durationMinutes: 30);
    final daily = await progress.getDailyGoalSummary(
      includeNextLesson: false, preferences: goal,
    );
    expect(daily.studyTime.goalMinutes, 10);
    expect(daily.studyTime.milliseconds, 0);
    expect(daily.completedLessons, 1);
  });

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
      expect(daily.studyTime.goalMinutes, isNull);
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

  for (final historical in <String?>[
    'Luyện thi chứng chỉ quốc tế',
    'Giao tiếp hàng ngày trôi chảy',
    'Chưa xác định',
    null,
  ]) {
    test('Time/skill-only edit preserves historical goal: $historical',
        () async {
      final prefs = RoadmapPreferencesService(
        survey: survey,
        surveyGoal: () => historical,
      );
      final initial = await prefs.load();
      expect(initial.goal, historical);
      expect(initial.savedGoal, isNull);
      await prefs.save(minutes: 30, skills: {'listening'});
      final updated = await prefs.load();
      expect(updated.minutes, 30);
      expect(updated.goal, historical);
      expect(updated.profileGoal, initial.profileGoal);
      expect(updated.savedGoal, isNull);
      expect(updated.skills, {'listening'});
      expect(survey.studyMinutes, 10);
      final storage = UserScopedStorage();
      expect(await storage.run(() async =>
          (await storage.open()).containsKey('roadmap.goal')), isFalse);

      await prefs.save(
          goal: 'Luyện thi IELTS', minutes: 15, skills: {'reading'});
      expect((await prefs.load()).goal, 'Luyện thi IELTS');
      await prefs.save(minutes: 5, skills: {'writing'});
      final explicit = await prefs.load();
      expect(explicit.goal, 'Luyện thi IELTS');
      expect(explicit.savedGoal, 'Luyện thi IELTS');
      expect(explicit.surveyGoal, historical);
      expect(explicit.minutes, 5);
    });
  }

  test('Unsupported explicit goal is rejected without writing a plan', () async {
    final prefs = service();
    await expectLater(
      prefs.save(
          goal: 'Luyện thi chứng chỉ quốc tế',
          minutes: 30,
          skills: {'listening'}),
      throwsArgumentError,
    );
    final plan = await prefs.load();
    expect(plan.goal, 'Giao tiếp hàng ngày trôi chảy');
    expect(plan.minutes, 10);
    expect(plan.savedGoal, isNull);
  });

  test('Failed time-only save leaves goal absent and prior plan effective',
      () async {
    final original = SharedPreferencesStorePlatform.instance;
    final store = _FailingStore();
    SharedPreferencesStorePlatform.instance = store;
    addTearDown(() => SharedPreferencesStorePlatform.instance = original);
    final prefs = RoadmapPreferencesService(
      survey: survey,
      surveyGoal: () => 'Luyện thi chứng chỉ quốc tế',
    );
    var changes = 0;
    void changed() => changes++;
    RoadmapPreferencesService.changes.addListener(changed);
    addTearDown(() => RoadmapPreferencesService.changes.removeListener(changed));

    store.failNext = true;
    await expectLater(
      prefs.save(minutes: 30, skills: {'listening'}),
      throwsStateError,
    );
    final failed = await prefs.load();
    expect(failed.goal, 'Luyện thi chứng chỉ quốc tế');
    expect(failed.savedGoal, isNull);
    expect(failed.minutes, 10);
    expect(failed.skills, {'reading'});
    expect(changes, 0);

    await prefs.save(minutes: 30, skills: {'listening'});
    final retried = await prefs.load();
    expect(retried.goal, 'Luyện thi chứng chỉ quốc tế');
    expect(retried.savedGoal, isNull);
    expect(retried.minutes, 30);
    expect(changes, 1);
  });

  test('duration-only Settings save preserves inherited and explicit skills',
      () async {
    final prefs = service();
    final storage = UserScopedStorage();
    int notifications = 0;
    void changed() => notifications++;
    RoadmapPreferencesService.changes.addListener(changed);
    addTearDown(() => RoadmapPreferencesService.changes.removeListener(changed));

    await prefs.saveMinutes(30);
    final inherited = await prefs.load();
    expect(inherited.minutes, 30);
    expect(inherited.savedGoal, isNull);
    expect(inherited.savedSkills, isNull);
    expect(inherited.skills, {'reading'});
    expect(inherited.profileGoal, 'Giao tiếp');
    expect(survey.studyMinutes, 10);
    expect(await storage.run(() async {
      final p = await storage.open();
      return [p.containsKey('roadmap.goal'), p.containsKey('roadmap.skills')];
    }), [false, false]);
    expect(notifications, 1);

    await prefs.save(goal: 'Xây nền tảng', minutes: 15, skills: {});
    await prefs.saveMinutes(5);
    final explicit = await prefs.load();
    expect(explicit.minutes, 5);
    expect(explicit.savedGoal, 'Xây nền tảng');
    expect(explicit.savedSkills, isEmpty);
    expect(notifications, 3);
    final daily = await RoadmapProgressService().getDailyGoalSummary(
        preferences: explicit, includeNextLesson: false);
    expect(daily.studyTime.goalMinutes, 5);
    expect(daily.studyTime.milliseconds, 0);
  });

  test('duration-only save rejects invalid or guest/stale owners', () async {
    final stale = service();
    final storage = UserScopedStorage();
    await expectLater(stale.saveMinutes(60), throwsArgumentError);
    expect(await storage.run(() async =>
        (await storage.open()).containsKey('roadmap.minutes')), isFalse);
    await stale.saveMinutes(15);
    UserScope.instance.selectForTesting('b');
    await expectLater(stale.saveMinutes(30), throwsA(isA<UserScopeException>()));
    expect((await service().load()).minutes, isNull);
    UserScope.instance.selectForTesting(null);
    await expectLater(service().saveMinutes(5), throwsA(isA<UserScopeException>()));
    UserScope.instance.selectForTesting('a');
    expect((await service().load()).minutes, 15);
  });

  test('duration-only failed write does not publish or change prior preferences',
      () async {
    final original = SharedPreferencesStorePlatform.instance;
    final store = _FailingStore();
    SharedPreferencesStorePlatform.instance = store;
    addTearDown(() => SharedPreferencesStorePlatform.instance = original);
    final prefs = service();
    await prefs.save(goal: 'Giao tiếp', minutes: 15, skills: {});
    var changes = 0;
    void changed() => changes++;
    RoadmapPreferencesService.changes.addListener(changed);
    addTearDown(() => RoadmapPreferencesService.changes.removeListener(changed));

    store.failNext = true;
    await expectLater(prefs.saveMinutes(30), throwsStateError);
    final failed = await prefs.load();
    expect(failed.minutes, 15);
    expect(failed.savedGoal, 'Giao tiếp');
    expect(failed.savedSkills, isEmpty);
    expect(changes, 0);
    await prefs.saveMinutes(30);
    expect((await prefs.load()).minutes, 30);
    expect(changes, 1);
  });

}
