/// Heat-, air- and fast-aware verdict: lighter on fast days, no gym on
/// Karwa Chauth, walks kept out of hot hours.
import 'package:flutter_test/flutter_test.dart';
import 'package:hux_app/core/calendar/free_busy.dart';
import 'package:hux_app/core/environment/outlook.dart';
import 'package:hux_app/core/gym/splits.dart';
import 'package:hux_app/core/modes/mode.dart';
import 'package:hux_app/core/plans/plan_library.dart';
import 'package:hux_app/core/plans/today_verdict.dart';

void main() {
  final day = DateTime(2026, 12, 15);
  DateTime at(int h, [int m = 0]) => DateTime(day.year, day.month, day.day, h, m);

  final split = splitById('full_body')!;
  final gym = TrainingContext(
      split: split, nextGymDay: split.days.first, lastGym: at(9).subtract(const Duration(days: 2)));

  FastingConfig fast(FastType type, {int? eatFrom}) => FastingConfig(
        type: type,
        start: day,
        end: day,
        eatingWindowStartHour: eatFrom,
        startedAt: day,
      );

  test('no conditions: unchanged full gym day, no condition note', () {
    final v = TodayPlanner.build(training: gym, now: at(7));
    expect(v.session.kind, TodayKind.gym);
    expect(v.session.light, isFalse);
    expect(v.conditionNote, isNull);
  });

  test('fast day: gym light, with a Fast line in Why this', () {
    final v = TodayPlanner.build(
        training: gym, now: at(7), conditions: TodayConditions(fast: fast(FastType.ekadashi)));
    expect(v.session.kind, TodayKind.gym);
    expect(v.session.light, isTrue);
    expect(v.rule, contains('Fast day'));
    expect(v.why.any((w) => w.label == 'Fast' && w.value.contains('Ekadashi')), isTrue);
  });

  test('Karwa Chauth: no gym, an easy walk after the fast', () {
    final v = TodayPlanner.build(
        training: gym, now: at(7), conditions: TodayConditions(fast: fast(FastType.karwaChauth)));
    expect(v.session.kind, TodayKind.easyWalk);
    expect(v.conditionNote, contains('after you break your fast'));
  });

  test('Roza in a heatwave: no gym; Roza on a mild day: gym after iftar', () {
    final hot = TodayPlanner.build(
        training: gym,
        now: at(7),
        conditions: TodayConditions(heat: HeatLevel.heatwave, fast: fast(FastType.roza, eatFrom: 18)));
    expect(hot.session.kind, TodayKind.easyWalk);

    final mild = TodayPlanner.build(
      training: gym,
      now: at(7),
      busy: const [],
      conditions: TodayConditions(fast: fast(FastType.roza, eatFrom: 18)),
    );
    expect(mild.session.kind, TodayKind.gym);
    expect(mild.conditionNote, 'Train after you eat, from 6 pm.');
    expect(mild.slot!.start, at(18));
  });

  final walker = TrainingContext(walkPlan: planById('first_steps')!, nextWalkIndex: 0);

  test('hot day: walk kept out of 11 AM to 5 PM in the calendar', () {
    final v = TodayPlanner.build(
      training: walker,
      now: at(10, 55),
      busy: const [],
      conditions: const TodayConditions(heat: HeatLevel.caution),
    );
    expect(v.slot!.start, at(17));
    expect(v.conditionNote, contains('before 11 AM or after 5 PM'));
  });

  test('poor air or a heatwave: walk indoors', () {
    final air = TodayPlanner.build(training: walker, now: at(7), conditions: const TodayConditions(airPoor: true));
    expect(air.conditionNote, contains('walk indoors'));
    final heat =
        TodayPlanner.build(training: walker, now: at(7), conditions: const TodayConditions(heat: HeatLevel.severe));
    expect(heat.conditionNote, contains('Too hot outside'));
  });

  test('best walk hour shows when the calendar is off', () {
    final v = TodayPlanner.build(
        training: walker, now: at(5), conditions: const TodayConditions(bestWalk: WalkWindow(6, '6–7 AM')));
    expect(v.conditionNote, 'Best time to walk: 6–7 AM.');
  });

  test('FreeBusy.without cuts a stretch out of free windows', () {
    final w = FreeBusy.without([FreeWindow(at(8), at(20))], at(11), at(17));
    expect(w, [FreeWindow(at(8), at(11)), FreeWindow(at(17), at(20))]);
  });
}
