/// Lifestyle timeline: one day, in order — last night's sleep, meals,
/// workouts, walks, water and the journal tags — so the user can see a
/// day at a glance and later habit insights have clean inputs.
///
/// Rules:
///  * Built on the phone from what HUX already has; nothing new is sent
///    anywhere and nothing new is stored except tags the user confirms.
///  * "From your logs" tags (a dinner logged after 10 PM, a workout) are
///    suggestions; they join the journal only when the user taps Add.
///  * No health records (medicines, reports, cycle, Face check) here.
library;

import '../food/nutrients.dart';
import '../gym/gym_log.dart';
import '../gym/splits.dart';
import '../journal/journal.dart';
import '../journeys/workout_log.dart';
import '../ring/ring_models.dart';

enum TimelineKind { sleep, meal, gym, workout }

class TimelineEvent {
  /// When it happened (local time).
  final DateTime at;
  final TimelineKind kind;
  final String title;
  final String detail;

  const TimelineEvent(this.at, this.kind, this.title, this.detail);
}

class DayTimeline {
  /// Local midnight of the day.
  final DateTime day;

  /// Timed events, earliest first.
  final List<TimelineEvent> events;

  /// Things with no time: water glasses, a guided walk session.
  final int waterGlasses;
  final bool walkPlanDone;

  /// Tags the user set in the journal.
  final Set<JournalTag> tags;

  /// Tags HUX sees in the logs that the user hasn't added yet.
  final Set<JournalTag> suggested;

  const DayTimeline({
    required this.day,
    this.events = const [],
    this.waterGlasses = 0,
    this.walkPlanDone = false,
    this.tags = const {},
    this.suggested = const {},
  });

  bool get isEmpty => events.isEmpty && waterGlasses == 0 && !walkPlanDone && tags.isEmpty;
}

class LifestyleTimeline {
  const LifestyleTimeline._();

  /// A meal logged at or after this hour (or before 3 AM) is a late dinner.
  static const lateDinnerHour = 22;

  static bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

  static String _hm(Duration d) {
    final h = d.inHours, m = d.inMinutes % 60;
    return h == 0 ? '${m}m' : m == 0 ? '${h}h' : '${h}h ${m}m';
  }

  static String _gymName(GymSession s) {
    final split = splitById(s.splitId);
    final day = split?.days.where((d) => d.id == s.dayId).firstOrNull;
    return day?.name ?? split?.name ?? 'Gym session';
  }

  static bool isLate(DateTime t) => t.hour >= lateDinnerHour || t.hour < 3;

  /// [nights]: sleep sessions near the day; the one that ends on [day]
  /// is "last night".
  static DayTimeline build({
    required DateTime day,
    List<SleepSession> nights = const [],
    List<Meal> meals = const [],
    List<GymSession> gym = const [],
    List<WorkoutRecord> workouts = const [],
    int waterGlasses = 0,
    bool walkPlanDone = false,
    Set<JournalTag> tags = const {},
  }) {
    final d = DateTime(day.year, day.month, day.day);
    final events = <TimelineEvent>[];

    final night = nights.where((n) => _sameDay(n.wakeTime.toLocal(), d)).fold<SleepSession?>(
        null, (best, n) => best == null || n.totalSleep > best.totalSleep ? n : best);
    if (night != null) {
      events.add(TimelineEvent(night.wakeTime.toLocal(), TimelineKind.sleep, 'Woke up',
          'Slept ${_hm(night.totalSleep)} (bed ${_clock(night.bedtime.toLocal())})'));
    }

    for (final m in meals) {
      final at = m.loggedAt.toLocal();
      final names = m.items.map((i) => i.name).take(3).join(', ');
      events.add(TimelineEvent(at, TimelineKind.meal, m.type.label, names.isEmpty ? 'Logged' : names));
    }
    for (final s in gym.where((s) => _sameDay(s.at.toLocal(), d))) {
      events.add(TimelineEvent(s.at.toLocal(), TimelineKind.gym, _gymName(s), '${s.setCount} set${s.setCount == 1 ? '' : 's'}'));
    }
    for (final w in workouts.where((w) => _sameDay(w.at.toLocal(), d))) {
      events.add(TimelineEvent(w.at.toLocal(), TimelineKind.workout, w.title, '${(w.seconds / 60).round()} min'));
    }
    events.sort((a, b) => a.at.compareTo(b.at));

    final seen = <JournalTag>{
      if (meals.any((m) => m.type == MealType.dinner && isLate(m.loggedAt.toLocal()))) JournalTag.lateDinner,
      if (events.any((e) => e.kind == TimelineKind.gym || e.kind == TimelineKind.workout)) JournalTag.workout,
    };
    return DayTimeline(
      day: d,
      events: events,
      waterGlasses: waterGlasses,
      walkPlanDone: walkPlanDone,
      tags: tags,
      suggested: seen.difference(tags),
    );
  }

  static String _clock(DateTime t) {
    final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
    return '$h:${t.minute.toString().padLeft(2, '0')} ${t.hour < 12 ? 'AM' : 'PM'}';
  }

  /// "7:05 AM" for the screen.
  static String clock(DateTime t) => _clock(t);
}
