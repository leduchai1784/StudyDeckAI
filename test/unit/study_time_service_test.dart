import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/services/study_time_service.dart';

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

class _FakeClock {
  _FakeClock(this.wall);
  DateTime wall;
  int elapsed = 0;
  void advance(Duration duration) {
    elapsed += duration.inMilliseconds;
    wall = wall.add(duration);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('multiple activities add minutes, not a minimum per exercise', () {
    final clock = _FakeClock(DateTime(2026, 12, 24, 9));
    final meter = StudyTimeMeter(
        elapsedMilliseconds: () => clock.elapsed, wallNow: () => clock.wall);
    final day = StudyTimeLedger.dateKey(clock.wall);
    final total = <String, int>{};
    void add(Map<String, int> batch) {
      for (final entry in batch.entries) {
        total[entry.key] = (total[entry.key] ?? 0) + entry.value;
      }
    }
    meter.foreground(true);
    meter.learning(true);
    clock.advance(const Duration(seconds: 25));
    add(meter.learning(false));
    clock.advance(const Duration(seconds: 20));
    add(meter.sample());
    meter.learning(true);
    clock.advance(const Duration(seconds: 25));
    add(meter.sample());
    clock.advance(const Duration(seconds: 20));
    add(meter.learning(false));
    expect(total[day], 70000);
    final goal = DailyStudyTime(milliseconds: total[day]!, goalMinutes: 30);
    expect(goal.wholeMinutes, 1);
    expect(goal.label, '1/30 phút');
    expect(goal.fraction, closeTo(70/1800, 0.000001));
  });

  test('inactive route, background, idle and resume without input excluded', () {
    final clock = _FakeClock(DateTime(2026, 12, 24, 9));
    final meter = StudyTimeMeter(
        elapsedMilliseconds: () => clock.elapsed, wallNow: () => clock.wall,
        idleLimit: const Duration(seconds: 20));
    final day = StudyTimeLedger.dateKey(clock.wall);
    meter.foreground(true);
    meter.learning(true);
    clock.advance(const Duration(seconds: 15));
    expect(meter.sample(), {day: 15000});
    clock.advance(const Duration(seconds: 15));
    expect(meter.sample(), {day: 5000});
    clock.advance(const Duration(seconds: 10));
    expect(meter.interaction(), isEmpty);
    clock.advance(const Duration(seconds: 10));
    expect(meter.foreground(false), {day: 10000});
    clock.advance(const Duration(minutes: 2));
    expect(meter.foreground(true), isEmpty);
    clock.advance(const Duration(seconds: 5));
    expect(meter.interaction(), isEmpty);
    clock.advance(const Duration(seconds: 5));
    expect(meter.learning(false), {day: 5000});
    clock.advance(const Duration(seconds: 5));
    expect(meter.sample(), isEmpty);
  });

  test('midnight splits milliseconds exactly between local civil dates', () {
    final clock = _FakeClock(DateTime(2026, 12, 24, 23, 59, 55));
    final before = StudyTimeLedger.dateKey(clock.wall);
    final meter = StudyTimeMeter(
        elapsedMilliseconds: () => clock.elapsed, wallNow: () => clock.wall);
    meter.foreground(true);
    meter.learning(true);
    clock.advance(const Duration(seconds: 10));
    final after = StudyTimeLedger.dateKey(clock.wall);
    expect(meter.sample(), {before: 5000, after: 5000});
    expect(meter.sample(), isEmpty);
  });

  test('clock rollback and suspended browser gap cannot invent elapsed time', () {
    final clock = _FakeClock(DateTime(2026, 12, 24, 9));
    final meter = StudyTimeMeter(
        elapsedMilliseconds: () => clock.elapsed, wallNow: () => clock.wall);
    meter.foreground(true);
    meter.learning(true);
    clock.advance(const Duration(seconds: 10));
    clock.wall = clock.wall.subtract(const Duration(hours: 2));
    expect(meter.sample(), isEmpty);
    clock.advance(const Duration(seconds: 10));
    expect(meter.sample(), isEmpty);
    meter.interaction();
    clock.advance(const Duration(seconds: 45));
    expect(meter.sample(), isEmpty);
    meter.interaction();
    clock.advance(const Duration(seconds: 5));
    expect(meter.sample().values.single, 5000);
  });

  test('durable account-scoped totals, previous day and stale lease', () async {
    SharedPreferences.setMockInitialValues({});
    final scope = UserScope.forTesting()..selectForTesting('A');
    addTearDown(scope.dispose);
    var date = DateTime(2026, 12, 24);
    final first = StudyTimeLedger(scope: scope, now: () => date);
    final day = StudyTimeLedger.dateKey(date);
    await first.add({day: 40000});
    await first.add({day: 25000});
    final restored = StudyTimeLedger(scope: scope, now: () => date);
    expect((await restored.today(goalMinutes: 5)).milliseconds, 65000);
    expect((await restored.today(goalMinutes: 5)).label, '1/5 phút');
    date = date.add(const Duration(days: 1));
    expect((await restored.today()).milliseconds, 0);
    await restored.add({StudyTimeLedger.dateKey(date): 10000});
    scope.selectForTesting('B');
    final other = StudyTimeLedger(scope: scope, now: () => date);
    expect((await other.today()).milliseconds, 0);
    await expectLater(first.add({day: 9999}), throwsA(isA<UserScopeException>()));
    scope.selectForTesting('A');
    date = DateTime(2026, 12, 24);
    expect((await StudyTimeLedger(scope: scope, now: () => date).today()).milliseconds, 65000);
    scope.selectForTesting(null);
    final anonymous = StudyTimeLedger(scope: scope, now: () => date);
    expect((await anonymous.today()).milliseconds, 0);
    await expectLater(anonymous.add({day: 1000}),
        throwsA(isA<UserScopeException>()));
  });
  test('failed durable interval write leaves total intact, retry counts once', () async {
    SharedPreferences.setMockInitialValues({});
    final original = SharedPreferencesStorePlatform.instance;
    final store = _FailingStore();
    SharedPreferencesStorePlatform.instance = store;
    addTearDown(() => SharedPreferencesStorePlatform.instance = original);
    final scope = UserScope.forTesting()..selectForTesting('retry-owner');
    addTearDown(scope.dispose);
    final date = DateTime(2026, 12, 24);
    final ledger = StudyTimeLedger(scope: scope, now: () => date);
    final key = StudyTimeLedger.dateKey(date);
    await ledger.add({key: 10000});
    store.failNext = true;
    await expectLater(ledger.add({key: 20000}), throwsStateError);
    expect((await ledger.today()).milliseconds, 10000);
    await ledger.add({key: 20000});
    expect((await ledger.today()).milliseconds, 30000);
  });


  test('recorded days use positive persisted time, valid dates and exact owner',
      () async {
    SharedPreferences.setMockInitialValues({});
    final scope = UserScope.forTesting()..selectForTesting('days-a');
    addTearDown(scope.dispose);
    final now = DateTime(2026, 12, 24, 20);
    final ledger = StudyTimeLedger(scope: scope, now: () => now);
    await ledger.add({'2026-12-24': 1, '2026-12-23': 60000,
      '2026-12-25': 9999, '2026-02-30': 10000});
    final storage = UserScopedStorage(scope: scope);
    await storage.run(() async {
      final prefs = await storage.open();
      await prefs.setInt('studydeck_active_study_ms_v1_2026-12-22', 0);
      await prefs.setInt('studydeck_active_study_ms_v1_2026-12-21', -1);
      await prefs.setString('studydeck_active_study_ms_v1_2026-12-20', '60000');
      await prefs.setDouble('studydeck_active_study_ms_v1_2026-12-19', 5.5);
      await prefs.setInt('studydeck_active_study_ms_v1_not-a-date', 60000);
    });
    final prefs = await SharedPreferences.getInstance();
    final original = prefs.getString(storage.namespace!);
    expect(await ledger.recordedDays(), {'2026-12-24', '2026-12-23'});
    expect(prefs.getString(storage.namespace!), original);
    scope.selectForTesting('days-b');
    final other = StudyTimeLedger(scope: scope, now: () => now);
    expect(await other.recordedDays(), isEmpty);
    await expectLater(ledger.recordedDays(), throwsA(isA<UserScopeException>()));
    scope.selectForTesting('days-a');
    await expectLater(ledger.recordedDays(), throwsA(isA<UserScopeException>()));
    expect(await StudyTimeLedger(scope: scope, now: () => now).recordedDays(),
        {'2026-12-24', '2026-12-23'});
    expect(prefs.getString(storage.namespace!), original);
  });
}
