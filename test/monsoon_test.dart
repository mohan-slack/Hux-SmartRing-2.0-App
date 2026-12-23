/// Monsoon swap: rain from the forecast moves walks and runs indoors (a
/// rainy day) or into dry hours (showers), without changing the plan.
import 'package:flutter_test/flutter_test.dart';
import 'package:hux_app/core/environment/india_cities.dart' show Terrain;
import 'package:hux_app/core/environment/outlook.dart';
import 'package:hux_app/core/plans/plan_library.dart';
import 'package:hux_app/core/plans/today_verdict.dart';

void main() {
  final day = DateTime(2026, 7, 14);
  DateTime at(int h) => DateTime(day.year, day.month, day.day, h);

  List<HourPoint> hours({required Set<int> wet}) => [
        for (var h = 0; h < 24; h++)
          HourPoint(time: at(h), tempC: 28, feelsC: 31, pm25: 20, rainMm: wet.contains(h) ? 3 : 0, rainChance: wet.contains(h) ? 80 : 10),
      ];

  test('rain most of the waking day is a rainy day; a few wet hours are showers', () {
    const calc = OutlookCalculator();
    final monsoon = calc.forDay(day, hours(wet: {for (var h = 6; h <= 16; h++) h}), Terrain.coastal);
    expect(monsoon.rain, RainLevel.rainyDay);
    expect(monsoon.advice, contains('Rain most of the day'));

    final showers = calc.forDay(day, hours(wet: {6, 7, 18}), Terrain.coastal);
    expect(showers.rain, RainLevel.showers);
    expect(showers.wetHours, {6, 7, 18});
    expect(showers.bestWalk?.startHour, isNot(anyOf(6, 7, 18)), reason: 'best walk is a dry hour');

    expect(calc.forDay(day, hours(wet: {}), Terrain.coastal).rain, RainLevel.none);
  });

  final c5k = planById('zero_to_5k')!;
  final runner = TrainingContext(walkPlan: c5k, nextWalkIndex: 4);
  final walker = TrainingContext(walkPlan: planById('first_steps')!, nextWalkIndex: 4);

  test('a rainy day keeps the same run, indoors, with a Rain line in Why this', () {
    final v = TodayPlanner.build(
        training: runner, now: at(6), conditions: const TodayConditions(rain: RainLevel.rainyDay));
    expect(v.session.kind, TodayKind.walkPlan);
    expect(v.session.planId, 'zero_to_5k');
    expect(v.conditionNote, contains('run the same blocks indoors'));
    expect(v.why.any((w) => w.label == 'Rain' && w.value == 'most of the day'), isTrue);
  });

  test('a rainy day moves walks indoors too', () {
    final v = TodayPlanner.build(
        training: walker, now: at(6), conditions: const TodayConditions(rain: RainLevel.rainyDay));
    expect(v.conditionNote, contains('walk indoors'));
  });

  test('showers: the calendar finds a dry hour', () {
    final v = TodayPlanner.build(
      training: runner,
      now: at(6),
      busy: const [],
      conditions: const TodayConditions(rain: RainLevel.showers, wetHours: {6, 7, 8}),
    );
    expect(v.slot!.start, at(9));
    expect(v.conditionNote, startsWith('Showers today: go in a dry hour'));
  });

  test('yoga is untouched by rain', () {
    final v = TodayPlanner.build(
      training: TrainingContext(walkPlan: planById('morning_yoga_15')!, nextWalkIndex: 2),
      now: at(6),
      conditions: const TodayConditions(rain: RainLevel.rainyDay),
    );
    expect(v.conditionNote, isNull);
  });
}
