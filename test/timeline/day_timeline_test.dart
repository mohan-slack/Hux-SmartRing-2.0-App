/// Lifestyle timeline: order, last night, and "From your logs" tags.
import 'package:flutter_test/flutter_test.dart';
import 'package:hux_app/core/food/nutrients.dart';
import 'package:hux_app/core/gym/gym_log.dart';
import 'package:hux_app/core/gym/progression.dart';
import 'package:hux_app/core/journal/journal.dart';
import 'package:hux_app/core/journeys/workout_log.dart';
import 'package:hux_app/core/ring/ring_models.dart';
import 'package:hux_app/core/timeline/day_timeline.dart';

void main() {
  final day = DateTime(2026, 12, 15);
  DateTime at(int h, [int m = 0, int dayOffset = 0]) => DateTime(day.year, day.month, day.day + dayOffset, h, m);

  Meal meal(MealType type, DateTime t, String name) => Meal(type: type, loggedAt: t, items: [
        FoodEntry(
          name: name,
          foodId: null,
          quantity: 1,
          unit: FoodUnit.plate,
          nutrients: Nutrients.zero,
          source: NutrientSource.database,
        ),
      ]);

  SleepSession night(DateTime bed, DateTime wake) =>
      SleepSession(bedtime: bed, wakeTime: wake, segments: [SleepSegment(start: bed, end: wake, stage: SleepStage.light)]);

  test('events in order, starting with the night that ended this morning', () {
    final t = LifestyleTimeline.build(
      day: day,
      nights: [night(at(23, 0, -2), at(6, 0, -1)), night(at(23, 30, -1), at(6, 45))],
      meals: [meal(MealType.dinner, at(20, 30), 'Dal'), meal(MealType.breakfast, at(8), 'Idli')],
      gym: [GymSession(at: at(18), splitId: 'full_body', dayId: 'a', sets: {'squat': const [SetLog(40, 8)]})],
      workouts: [WorkoutRecord(at: at(7, 15, -1), title: 'Yesterday', moves: 1, seconds: 600, kcal: 0)],
    );
    expect(t.events.map((e) => e.kind), [TimelineKind.sleep, TimelineKind.meal, TimelineKind.gym, TimelineKind.meal]);
    expect(t.events.first.detail, 'Slept 7h 15m (bed 11:30 PM)');
    expect(t.events[2].detail, '1 set');
  });

  test('a dinner logged after 10 PM and a workout are suggested, not added', () {
    final t = LifestyleTimeline.build(
      day: day,
      meals: [meal(MealType.dinner, at(22, 20), 'Biryani')],
      workouts: [WorkoutRecord(at: at(7), title: 'Morning flow', moves: 5, seconds: 900, kcal: 40)],
      tags: {JournalTag.workout},
    );
    expect(t.suggested, {JournalTag.lateDinner}, reason: 'workout is already in the journal');
    expect(t.tags, {JournalTag.workout});
  });

  test('an early dinner suggests nothing; an empty day says so', () {
    expect(LifestyleTimeline.build(day: day, meals: [meal(MealType.dinner, at(20), 'Roti')]).suggested, isEmpty);
    expect(LifestyleTimeline.build(day: day).isEmpty, isTrue);
  });

  test('clock reads like a phone clock', () {
    expect(LifestyleTimeline.clock(at(0, 5)), '12:05 AM');
    expect(LifestyleTimeline.clock(at(18, 30)), '6:30 PM');
  });
}
