/// When to remind about medicines. Pure Dart.
///
/// - One reminder per dose time (morning / afternoon / evening / night),
///   however many medicines are due then.
/// - The text never names a medicine: notifications show on the lock
///   screen, and medicines are health data.
/// - Ongoing medicines repeat daily. Courses ("x 5 days") get one-off
///   reminders for the next [horizonDays] days only, so they stop by
///   themselves when the course ends (re-planned on every app open and
///   every Vault change). iOS allows 64 pending notifications in total.
/// - "Only if needed" (SOS) medicines are never reminded.
library;

import '../nudges/nudge_planner.dart';
import 'vault_models.dart';

class OnceNudge {
  final int id;
  final DateTime at;
  final String title;
  final String body;
  const OnceNudge({required this.id, required this.at, required this.title, required this.body});
}

class MedReminderPlan {
  final List<DailyNudge> daily;
  final List<OnceNudge> once;

  /// Every id this feature may use, to cancel before applying a new plan.
  static List<int> get allIds => [
        ...MedSchedule.dailyIds.values,
        for (final s in DoseSlot.values)
          for (var d = 0; d < MedSchedule.horizonDays; d++) MedSchedule.onceId(s, d),
        MedSchedule.courseEndId,
        for (var p = 1; p <= MedSchedule.maxPeople; p++)
          for (final s in DoseSlot.values) ...[
            MedSchedule.dailyId(s, person: p),
            for (var d = 0; d < MedSchedule.familyHorizonDays; d++) MedSchedule.onceId(s, d, person: p),
          ],
      ];

  const MedReminderPlan({required this.daily, required this.once});
}

class MedSchedule {
  const MedSchedule._();

  static const horizonDays = 7;
  static final dailyIds = {
    for (final s in DoseSlot.values) s: NudgeIds.medicineDailyBase + s.index,
  };
  static const courseEndId = NudgeIds.medicineCourseEnd;

  /// Family members (1..[maxPeople]) get their own ids and a shorter
  /// one-off window (iOS allows 64 pending notifications in total).
  static const maxPeople = 3;
  static const familyHorizonDays = 3;

  static int dailyId(DoseSlot s, {int person = 0}) => person == 0 ? dailyIds[s]! : 18200 + person * 10 + s.index;

  static int onceId(DoseSlot s, int dayOffset, {int person = 0}) =>
      person == 0 ? NudgeIds.medicineOnceBase + s.index * 10 + dayOffset : 18400 + person * 100 + s.index * 10 + dayOffset;

  /// Default dose time; a before-food dose is 30 minutes earlier.
  static TimeOfDayHm timeFor(DoseSlot s, {bool beforeFood = false, Map<DoseSlot, TimeOfDayHm>? custom}) {
    final base = custom?[s] ?? TimeOfDayHm(s.hour, s.minute);
    return beforeFood ? base.plusMinutes(-30) : base;
  }

  static bool _reminds(Medicine m) => m.remind && !m.asNeeded && m.dose.isNotEmpty;

  static String _title(DoseSlot s, String? who) => who == null ? '${s.label} medicines' : '${s.label} medicines for $who';
  static String _body(String? who) =>
      who == null ? 'Time for your medicines. Open HUX to tick them off.' : 'Time for $who\'s medicines. Open HUX to tick them off.';

  /// [person] 0 = the user; 1..[maxPeople] = a family member named [who].
  static MedReminderPlan plan(
    List<Medicine> meds,
    DateTime now, {
    Map<DoseSlot, TimeOfDayHm>? times,
    int person = 0,
    String? who,
  }) {
    final horizon = person == 0 ? horizonDays : familyHorizonDays;
    final today = DateTime(now.year, now.month, now.day);
    final daily = <DailyNudge>[];
    final once = <OnceNudge>[];
    for (final slot in DoseSlot.values) {
      final inSlot = [for (final m in meds) if (_reminds(m) && m.slots.contains(slot)) m];
      if (inSlot.isEmpty) continue;
      final ongoing = inSlot.where((m) => m.ongoing && !m.start.isAfter(today));
      final beforeFood = inSlot.any((m) => m.food == FoodTiming.before);
      final at = timeFor(slot, beforeFood: beforeFood, custom: times);
      if (ongoing.isNotEmpty) {
        daily.add(DailyNudge(id: dailyId(slot, person: person), at: at, title: _title(slot, who), body: _body(who)));
        continue;
      }
      for (var d = 0; d < horizon; d++) {
        final day = today.add(Duration(days: d));
        if (!inSlot.any((m) => m.activeOn(day))) continue;
        final when = DateTime(day.year, day.month, day.day, at.hour, at.minute);
        if (!when.isAfter(now)) continue;
        once.add(OnceNudge(id: onceId(slot, d, person: person), at: when, title: _title(slot, who), body: _body(who)));
      }
    }
    final end = person == 0 ? courseEnd(meds, now) : null;
    if (end != null) {
      once.add(OnceNudge(
        id: courseEndId,
        at: end,
        title: 'A medicine course ends tomorrow',
        body: 'Check with your doctor if you need to continue or get a refill.',
      ));
    }
    return MedReminderPlan(daily: daily, once: once);
  }

  /// 10:00 the day before the soonest course (5+ days) ends, if ahead.
  static DateTime? courseEnd(List<Medicine> meds, DateTime now) {
    DateTime? best;
    for (final m in meds) {
      final last = m.lastDay;
      if (!_reminds(m) || last == null || (m.days ?? 0) < 5) continue;
      final at = DateTime(last.year, last.month, last.day - 1, 10);
      if (!at.isAfter(now)) continue;
      if (best == null || at.isBefore(best)) best = at;
    }
    return best;
  }

  /// Medicines due today, by slot (for the Vault's "Today" card).
  static Map<DoseSlot, List<Medicine>> today(List<Medicine> meds, DateTime now) {
    final out = <DoseSlot, List<Medicine>>{};
    for (final m in meds) {
      if (m.asNeeded || m.dose.isEmpty || !m.activeOn(now)) continue;
      for (final s in m.slots) {
        (out[s] ??= []).add(m);
      }
    }
    return out;
  }
}
