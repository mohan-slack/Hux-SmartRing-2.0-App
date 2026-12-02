/// Medicine reminders: one per dose time, nothing named on the lock
/// screen, courses that stop by themselves.
import 'package:flutter_test/flutter_test.dart';
import 'package:hux_app/core/nudges/nudge_planner.dart';
import 'package:hux_app/core/vault/med_schedule.dart';
import 'package:hux_app/core/vault/vault_models.dart';

void main() {
  final now = DateTime(2026, 11, 17, 7);
  final ongoing = Medicine(
    name: 'Telma 40',
    dose: const {DoseSlot.morning: 1, DoseSlot.night: 1},
    start: DateTime(2026, 11, 1),
  );
  final course = Medicine(
    name: 'Augmentin 625',
    dose: const {DoseSlot.afternoon: 1},
    food: FoodTiming.after,
    days: 3,
    start: DateTime(2026, 11, 17),
  );

  test('ongoing medicines repeat daily, courses get one-offs', () {
    final plan = MedSchedule.plan([ongoing, course], now);
    expect(plan.daily.map((d) => d.id), [1801, 1804]);
    expect(plan.daily.first.at, const TimeOfDayHm(8, 0));
    expect(plan.once.map((o) => o.id), [18110, 18111, 18112]);
    expect(plan.once.first.at, DateTime(2026, 11, 17, 13, 30));
    expect(plan.once.last.at, DateTime(2026, 11, 19, 13, 30));
  });

  test('the text never names the medicine', () {
    final plan = MedSchedule.plan([ongoing, course], now);
    for (final t in [...plan.daily.map((d) => '${d.title} ${d.body}'), ...plan.once.map((o) => '${o.title} ${o.body}')]) {
      expect(t, isNot(contains('Telma')));
      expect(t, isNot(contains('Augmentin')));
    }
  });

  test('before food is 30 minutes earlier', () {
    final m = Medicine(name: 'Pan 40', dose: const {DoseSlot.morning: 1}, food: FoodTiming.before, start: DateTime(2026, 11, 1));
    expect(MedSchedule.plan([m], now).daily.single.at, const TimeOfDayHm(7, 30));
  });

  test('SOS, switched off and finished courses are never reminded', () {
    final sos = Medicine(name: 'Dolo', asNeeded: true, start: DateTime(2026, 11, 1));
    final off = Medicine(name: 'X', dose: const {DoseSlot.morning: 1}, start: DateTime(2026, 11, 1), remind: false);
    final done = Medicine(name: 'Y', dose: const {DoseSlot.morning: 1}, days: 5, start: DateTime(2026, 11, 1));
    final plan = MedSchedule.plan([sos, off, done], now);
    expect(plan.daily, isEmpty);
    expect(plan.once, isEmpty);
  });

  test('course-end heads-up the day before a 5+ day course ends', () {
    final m = Medicine(name: 'Z', dose: const {DoseSlot.morning: 1}, days: 10, start: DateTime(2026, 11, 17));
    expect(MedSchedule.courseEnd([m], now), DateTime(2026, 11, 25, 10));
    expect(MedSchedule.plan([m], now).once.map((o) => o.id), contains(MedSchedule.courseEndId));
  });

  test("today's list by dose time", () {
    final today = MedSchedule.today([ongoing, course], now);
    expect(today.keys, [DoseSlot.morning, DoseSlot.night, DoseSlot.afternoon]);
    expect(course.daysLeft(now), 3);
  });

  test('every id is a medicine id (never silenced by quiet hours)', () {
    expect(MedReminderPlan.allIds.every(NudgeIds.isMedicine), isTrue);
  });
}
