/// Rain, heat or bad air: Today keeps the walk or run (indoors) and offers
/// Indoor Cardio 15 as an option. Home workouts get indoor notes.
import 'package:flutter_test/flutter_test.dart';
import 'package:hux_app/core/environment/outlook.dart';
import 'package:hux_app/core/plans/plan_library.dart';
import 'package:hux_app/core/plans/today_verdict.dart';

void main() {
  final day = DateTime(2026, 7, 14);
  DateTime at(int h) => DateTime(day.year, day.month, day.day, h);

  final walker = TrainingContext(walkPlan: planById('first_steps')!, nextWalkIndex: 4);
  final runner = TrainingContext(walkPlan: planById('zero_to_5k')!, nextWalkIndex: 4);

  TodayVerdict build(TrainingContext t, TodayConditions c, {int hour = 7}) =>
      TodayPlanner.build(training: t, now: at(hour), conditions: c);

  test('a rainy day keeps the walk and offers Indoor Cardio 15', () {
    final v = build(walker, const TodayConditions(rain: RainLevel.rainyDay));
    expect(v.session.planId, 'first_steps');
    expect(v.indoor?.planId, 'indoor_cardio_15');
    expect(v.indoor?.minutes, 15);
  });

  test('poor air and heatwaves offer it for runs too', () {
    expect(build(runner, const TodayConditions(airPoor: true)).indoor, isNotNull);
    expect(build(runner, const TodayConditions(heat: HeatLevel.heatwave)).indoor, isNotNull);
  });

  test('showers: only when no dry hour is left', () {
    expect(build(walker, const TodayConditions(rain: RainLevel.showers, wetHours: {7, 8})).indoor, isNull);
    final allWet = {for (var h = 14; h <= 20; h++) h};
    expect(build(walker, TodayConditions(rain: RainLevel.showers, wetHours: allWet), hour: 15).indoor, isNotNull);
    expect(build(walker, TodayConditions(rain: RainLevel.showers, wetHours: allWet), hour: 9).indoor, isNull);
  });

  test('a normal day offers nothing', () {
    expect(build(walker, TodayConditions.none).indoor, isNull);
    expect(build(walker, const TodayConditions(heat: HeatLevel.caution)).indoor, isNull);
  });

  test('home workouts are indoors: no walk notes, no indoor option', () {
    final home = TrainingContext(walkPlan: planById('home_strength_20')!, nextWalkIndex: 2);
    final v = build(home, const TodayConditions(rain: RainLevel.rainyDay, airPoor: true));
    expect(v.session.planId, 'home_strength_20');
    expect(v.session.isHome, isTrue);
    expect(v.indoor, isNull);
    expect(v.conditionNote, isNull);
    expect(v.rule, 'The next session in your home workout.');
  });
}
