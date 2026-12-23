/// Doctor visit pack: last 4 weeks of sleep, heart and steps.
import 'package:flutter_test/flutter_test.dart';
import 'package:hux_app/core/ring/ring_models.dart';
import 'package:hux_app/core/vault/daily_life.dart';
import 'package:hux_app/core/vault/doctor_summary.dart';
import 'package:hux_app/core/vault/vault_service.dart';

SleepSession night(DateTime bed, Duration sleep, int hr) {
  final wake = bed.add(sleep);
  return SleepSession(
    bedtime: bed,
    wakeTime: wake,
    segments: [SleepSegment(start: bed, end: wake, stage: SleepStage.light)],
    avgHeartRateBpm: hr,
  );
}

void main() {
  final now = DateTime(2026, 12, 4, 10); // weeks end on 3 Dec

  final sessions = [
    // Week 4 (27 Nov - 3 Dec): 7 nights of 7 h at 60 bpm
    for (var i = 0; i < 7; i++) night(DateTime(2026, 11, 26 + i, 23), const Duration(hours: 7), 60),
    // Week 3 (20-26 Nov): 2 nights of 6 h at 66 bpm
    night(DateTime(2026, 11, 20, 23), const Duration(hours: 6), 66),
    night(DateTime(2026, 11, 22, 23), const Duration(hours: 6), 66),
  ];
  final steps = {
    for (var d = 27; d <= 30; d++) DateTime.utc(2026, 11, d): 8000,
    for (var d = 1; d <= 3; d++) DateTime.utc(2026, 12, d): 6000,
  };

  test('weekly averages, oldest first, empty weeks dropped', () {
    final w = DailyLife.weekly(sessions: sessions, stepsByDay: steps, now: now);
    expect(w, hasLength(2));
    expect(w.first.start, DateTime.utc(2026, 11, 20));
    expect(w.first.nights, 2);
    expect(w.first.avgSleep, const Duration(hours: 6));
    expect(w.first.heartAsleep, 66);
    expect(w.first.steps, isNull);
    expect(w.last.start, DateTime.utc(2026, 11, 27));
    expect(w.last.nights, 7);
    expect(w.last.heartAsleep, 60);
    expect(w.last.steps, ((4 * 8000 + 3 * 6000) / 7).round());
  });

  test('today is left out: it is not finished', () {
    final w = DailyLife.weekly(
      sessions: [night(DateTime(2026, 12, 3, 23), const Duration(hours: 8), 55)],
      stepsByDay: {DateTime.utc(2026, 12, 4): 9000},
      now: now,
    );
    expect(w, isEmpty);
  });

  test('the doctor summary gets a weekly table with units', () {
    final s = DoctorSummary.build(
      VaultData.empty,
      now: now,
      sections: {SummarySection.dailyLife},
      dailyLife: DailyLife.weekly(sessions: sessions, stepsByDay: steps, now: now),
    );
    final t = s.tables.single;
    expect(t.title, 'Sleep, heart and steps, last 4 weeks');
    expect(t.rows.last, ['27 Nov - 3 Dec', '7 h 00 m', '60 bpm', '7,143', '7']);
    expect(t.rows.first.first, '20-26 Nov');
    expect(t.note, contains('not for diagnosis'));
  });

  test('the 30 days before a lab test, not counting the test day', () {
    final w = DailyLife.beforeTest(sessions: sessions, stepsByDay: steps, test: DateTime(2026, 12, 3, 9))!;
    expect(w.start, DateTime.utc(2026, 11, 3));
    // Wake days 21 & 23 Nov (6 h) and 27 Nov - 2 Dec (7 h); 3 Dec is the test day.
    expect(w.nights, 8);
    expect(w.avgSleep, const Duration(minutes: (2 * 360 + 6 * 420) ~/ 8));
    expect(w.steps, ((4 * 8000 + 2 * 6000) / 6).round());
  });

  test('no watch data before an old test: null', () {
    expect(DailyLife.beforeTest(sessions: sessions, stepsByDay: steps, test: DateTime(2026, 6, 1)), isNull);
  });

  test('no watch data: no table', () {
    final s = DoctorSummary.build(VaultData.empty, now: now, sections: {SummarySection.dailyLife});
    expect(s.isEmpty, isTrue);
  });
}
