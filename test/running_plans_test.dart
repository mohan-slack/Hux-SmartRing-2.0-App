/// Running plans: 5K to 10K, repeating a week after a short night, easy
/// walks on very low days, and heat/air notes that speak of running.
import 'package:flutter_test/flutter_test.dart';
import 'package:hux_app/core/environment/outlook.dart';
import 'package:hux_app/core/meaning/hux_charge.dart';
import 'package:hux_app/core/plans/plan_library.dart';
import 'package:hux_app/core/plans/plan_models.dart';
import 'package:hux_app/core/plans/today_verdict.dart';

HuxCharge charge(int v, ChargeLevel level, {bool shortSleep = false}) =>
    HuxCharge(value: v, morningCharge: v, level: level, label: '', shortSleep: shortSleep);

void main() {
  final now = DateTime(2026, 12, 17, 6);
  final c5k = planById('zero_to_5k')!;

  // Index of week [w] day [d] in a plan.
  int at(Plan p, int w, int d) => p.sessions.indexWhere((s) => s.week == w && s.day == d);

  test('5K to 10K: 8 weeks × 3, long run grows to an hour, weeks 4 and 7 step back', () {
    final p = planById('five_to_10k')!;
    int run(int w, int d) => p.sessions[at(p, w, d)].segments.firstWhere((s) => s.kind == SegmentKind.run).seconds ~/ 60;
    expect(p.sessions.length, 24);
    expect(run(8, 3), 60);
    expect(run(4, 3), lessThan(run(3, 3)));
    expect(run(7, 3), lessThan(run(6, 3)));
    expect(runPlanIds, containsAll(['zero_to_5k', 'five_to_10k']));
  });

  test('a short night before a new week repeats last week instead of stepping up', () {
    final next = at(c5k, 3, 1);
    final ctx = TrainingContext(walkPlan: c5k, nextWalkIndex: next);
    final v = TodayPlanner.build(charge: charge(70, ChargeLevel.good, shortSleep: true), training: ctx, now: now);
    expect(v.session.kind, TodayKind.walkPlan);
    expect(v.session.sessionIndex, next - 1);
    expect(v.session.detail, startsWith('Repeat week 2, day 3'));
    expect(v.rule, contains("repeat last week's session"));
  });

  test('a good day steps up as planned; mid-week low days just slow down', () {
    final ctx = TrainingContext(walkPlan: c5k, nextWalkIndex: at(c5k, 3, 1));
    final good = TodayPlanner.build(charge: charge(80, ChargeLevel.full), training: ctx, now: now);
    expect(good.session.sessionIndex, isNull);
    expect(good.session.detail, startsWith('Week 3, day 1'));

    final mid = TrainingContext(walkPlan: c5k, nextWalkIndex: at(c5k, 3, 2));
    final low = TodayPlanner.build(charge: charge(35, ChargeLevel.low), training: mid, now: now);
    expect(low.session.sessionIndex, isNull);
    expect(low.session.detail, contains('run slower, walk when you need to'));
  });

  test('very low Charge on a running plan: an easy walk, not a run', () {
    final ctx = TrainingContext(walkPlan: c5k, nextWalkIndex: at(c5k, 2, 1));
    final v = TodayPlanner.build(charge: charge(15, ChargeLevel.veryLow), training: ctx, now: now);
    expect(v.session.kind, TodayKind.easyWalk);
    expect(v.rule, contains('instead of the run'));
  });

  test('heat and poor air speak of running, not walking', () {
    final ctx = TrainingContext(walkPlan: c5k, nextWalkIndex: at(c5k, 2, 2));
    final hot = TodayPlanner.build(training: ctx, now: now, conditions: const TodayConditions(heat: HeatLevel.caution));
    expect(hot.conditionNote, contains('run before 8 AM'));
    final air = TodayPlanner.build(training: ctx, now: now, conditions: const TodayConditions(airPoor: true));
    expect(air.conditionNote, contains('treadmill'));
  });
}
