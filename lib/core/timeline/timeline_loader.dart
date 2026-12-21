/// Loads one day's [DayTimeline] from what HUX already keeps on the phone.
library;

import '../food/food_log_service.dart';
import '../gym/gym_log.dart';
import '../journal/journal.dart';
import '../journeys/workout_log.dart';
import '../progress/activity_log.dart';
import '../ring/ring_models.dart';
import '../storage/health_store.dart';
import '../water/water_log.dart';
import 'day_timeline.dart';

class TimelineLoader {
  final HealthStore store;
  final FoodLogService food;
  final JournalService journal;
  final DateTime Function() now;

  TimelineLoader({required this.store, required this.food, required this.journal, DateTime Function()? now})
      : now = now ?? DateTime.now;

  Future<T> _or<T>(Future<T> Function() f, T fallback) async {
    try {
      return await f();
    } catch (_) {
      return fallback;
    }
  }

  Future<DayTimeline> load(DateTime day) async {
    final d = DateTime(day.year, day.month, day.day);
    final t = now().toLocal();
    final ago = DateTime(t.year, t.month, t.day).difference(d).inDays;

    final nights = await _or(
        () => store.sleepSessionsBetween(d.subtract(const Duration(hours: 18)), d.add(const Duration(hours: 18))),
        const <SleepSession>[]);
    final water = ago < 0 || ago >= WaterLog.keepDays
        ? 0
        : await _or(() async => (await WaterLog(store, now: now).lastDays(ago + 1)).first, 0);
    final activity = await _or(() => ActivityLog(store).loadAll(), const <DateTime, Set<ActivityKind>>{});
    final walked = activity.entries.any((e) =>
        e.key.year == d.year && e.key.month == d.month && e.key.day == d.day && e.value.contains(ActivityKind.planSession));

    return LifestyleTimeline.build(
      day: d,
      nights: nights,
      meals: await _or(() => food.mealsFor(d), const []),
      gym: await _or(() => GymLog(store).sessions(), const []),
      workouts: await _or(() => WorkoutLog(store).all(), const []),
      waterGlasses: water,
      walkPlanDone: walked,
      tags: await _or(() => journal.tagsFor(d), const <JournalTag>{}),
    );
  }

  /// The user tapped Add on a "From your logs" tag.
  Future<void> addTag(DateTime day, JournalTag tag) async {
    final cur = await journal.tagsFor(day);
    await journal.setTags(day, {...cur, tag});
  }
}
