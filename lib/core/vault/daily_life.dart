/// "Daily life" for the doctor visit pack: the last four weeks of sleep,
/// heart rate asleep and steps from the patient's own watch or ring
/// (Apple Health / Health Connect), one row per week.
///
/// This is the part no chatbot or records app can add: the weeks around
/// a lab test or a visit, measured every day. Consumer-device numbers,
/// shown as context with no interpretation.
///
/// Pure Dart except [load], which reads the phone's store.
library;

import '../meaning/baseline.dart';
import '../meaning/step_target.dart';
import '../ring/ring_models.dart';
import '../storage/health_store.dart';

class DailyLifeWeek {
  /// First day of the week (a local day label, `DateTime.utc(y, m, d)`).
  final DateTime start;

  /// Nights with sleep data in the week.
  final int nights;
  final Duration? avgSleep;

  /// Average heart rate while asleep (the closest a watch gets to resting).
  final int? heartAsleep;

  /// Average steps on days with steps.
  final int? steps;

  const DailyLifeWeek({required this.start, required this.nights, this.avgSleep, this.heartAsleep, this.steps});

  bool get isEmpty => nights == 0 && steps == null;
}

class DailyLife {
  const DailyLife._();

  static const weeks = 4;

  /// [now] = today; the weeks end yesterday (today isn't finished).
  static List<DailyLifeWeek> weekly({
    required List<SleepSession> sessions,
    required Map<DateTime, int> stepsByDay,
    required DateTime now,
  }) {
    final today = DateTime.utc(now.year, now.month, now.day);
    final byWake = _byWake(sessions);
    final out = [
      for (var w = weeks; w >= 1; w--) _summarise(byWake, stepsByDay, today.subtract(Duration(days: 7 * w)), 7),
    ];
    return [for (final w in out) if (!w.isEmpty) w];
  }

  /// Days that make the "before this test" window for a lab result.
  static const daysBeforeTest = 30;

  /// The [daysBeforeTest] days up to and including the day before [test]
  /// (a lab result's date). Null when there's no watch data in that time.
  static DailyLifeWeek? beforeTest({
    required List<SleepSession> sessions,
    required Map<DateTime, int> stepsByDay,
    required DateTime test,
  }) {
    final day = DateTime.utc(test.year, test.month, test.day);
    final w = _summarise(_byWake(sessions), stepsByDay, day.subtract(const Duration(days: daysBeforeTest)), daysBeforeTest);
    return w.isEmpty ? null : w;
  }

  static Map<DateTime, SleepSession> _byWake(List<SleepSession> sessions) => {
        for (final s in PersonalBaseline.mainSleepPerDay(sessions))
          DateTime.utc(s.wakeTime.toLocal().year, s.wakeTime.toLocal().month, s.wakeTime.toLocal().day): s,
      };

  static DailyLifeWeek _summarise(Map<DateTime, SleepSession> byWake, Map<DateTime, int> stepsByDay, DateTime start, int days) {
    final sleepMin = <int>[], hr = <int>[], steps = <int>[];
    for (var d = 0; d < days; d++) {
      final day = start.add(Duration(days: d));
      final s = byWake[day];
      if (s != null) {
        final m = s.totalSleep.inMinutes;
        if (m >= 60 && m <= 14 * 60) sleepMin.add(m);
        if (s.avgHeartRateBpm != null) hr.add(s.avgHeartRateBpm!);
      }
      final st = stepsByDay[day];
      if (st != null && st > 0) steps.add(st);
    }
    int? avg(List<int> v) => v.isEmpty ? null : (v.reduce((a, b) => a + b) / v.length).round();
    final sleep = avg(sleepMin);
    return DailyLifeWeek(
      start: start,
      nights: sleepMin.length,
      avgSleep: sleep == null ? null : Duration(minutes: sleep),
      heartAsleep: avg(hr),
      steps: avg(steps),
    );
  }

  /// For each test date: the 30 days before it, or null without data.
  static Future<List<DailyLifeWeek?>> beforeTests(HealthStore store, List<DateTime> tests) async {
    if (tests.isEmpty) return const [];
    final first = tests.reduce((a, b) => a.isBefore(b) ? a : b);
    final last = tests.reduce((a, b) => a.isAfter(b) ? a : b);
    final from = first.toUtc().subtract(const Duration(days: daysBeforeTest + 2));
    final to = last.toUtc().add(const Duration(days: 1));
    final sessions = await store.sleepSessionsBetween(from, to);
    final steps = StepTargetCalculator.dailyTotals(await store.snapshotsBetween(from, to));
    return [for (final t in tests) beforeTest(sessions: sessions, stepsByDay: steps, test: t)];
  }

  static Future<List<DailyLifeWeek>> load(HealthStore store, DateTime now) async {
    final from = now.toUtc().subtract(const Duration(days: 7 * weeks + 2));
    final to = now.toUtc();
    final sessions = await store.sleepSessionsBetween(from, to);
    final snaps = await store.snapshotsBetween(from, to);
    return weekly(sessions: sessions, stepsByDay: StepTargetCalculator.dailyTotals(snaps), now: now);
  }
}
