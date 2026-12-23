/// Today's verdict: how hard to go and the one session, from Charge and
/// what the user follows.
import 'package:flutter_test/flutter_test.dart';
import 'package:hux_app/core/gym/splits.dart';
import 'package:hux_app/core/meaning/hux_charge.dart';
import 'package:hux_app/core/plans/plan_library.dart';
import 'package:hux_app/core/plans/today_verdict.dart';

HuxCharge charge(int v, ChargeLevel level, {bool shortSleep = false}) =>
    HuxCharge(value: v, morningCharge: v, level: level, label: '', shortSleep: shortSleep);

void main() {
  final now = DateTime(2026, 12, 15, 8);
  final split = splitById('full_body')!;
  final gym = TrainingContext(split: split, nextGymDay: split.days[1], lastGym: DateTime(2026, 12, 12, 19));
  final walk = TrainingContext(walkPlan: planById('brisk_100'), nextWalkIndex: 5);

  test('good Charge: next gym day, full version', () {
    final v = TodayPlanner.build(charge: charge(82, ChargeLevel.full), training: gym, now: now);
    expect(v.headline, 'Good day to push');
    expect(v.reason, 'Charge 82.');
    expect(v.session.kind, TodayKind.gym);
    expect(v.session.title, 'Full body B');
    expect(v.session.light, isFalse);
  });

  test('low Charge or a short night: the light version', () {
    final low = TodayPlanner.build(charge: charge(38, ChargeLevel.low), training: gym, now: now);
    expect(low.headline, 'Go easy today');
    expect(low.session.light, isTrue);
    expect(low.session.detail, contains('one set fewer'));

    final short = TodayPlanner.build(charge: charge(70, ChargeLevel.good, shortSleep: true), training: gym, now: now);
    expect(short.reason, 'Charge 70 after a short night.');
    expect(short.session.light, isTrue);
  });

  test('very low Charge: an easy walk instead of the gym; the gym day waits', () {
    final v = TodayPlanner.build(charge: charge(18, ChargeLevel.veryLow), training: gym, now: now);
    expect(v.headline, 'Rest and recover');
    expect(v.session.kind, TodayKind.easyWalk);
    expect(v.session.detail, contains('Full body B waits'));
  });

  test('lifted yesterday: a walk today; lifted today: done', () {
    final yesterday = TrainingContext(split: split, nextGymDay: split.days[1], lastGym: DateTime(2026, 12, 14, 19));
    expect(TodayPlanner.build(charge: charge(60, ChargeLevel.good), training: yesterday, now: now).session.kind,
        TodayKind.easyWalk);
    final today = TrainingContext(split: split, nextGymDay: split.days[1], lastGym: DateTime(2026, 12, 15, 7));
    final done = TodayPlanner.build(charge: charge(60, ChargeLevel.good), training: today, now: now);
    expect(done.session.kind, TodayKind.done);
    expect(done.session.detail, contains('Full body B is next'));
  });

  test('missed days carry over; a week off starts light', () {
    final gap5 = TrainingContext(split: split, nextGymDay: split.days[1], lastGym: DateTime(2026, 12, 10, 19));
    final v5 = TodayPlanner.build(charge: charge(70, ChargeLevel.good), training: gap5, now: now);
    expect(v5.session.title, 'Full body B');
    expect(v5.session.detail, contains('5 days ago'));
    expect(v5.session.light, isFalse);

    final gap9 = TrainingContext(split: split, nextGymDay: split.days[1], lastGym: DateTime(2026, 12, 6, 19));
    expect(TodayPlanner.build(charge: charge(70, ChargeLevel.good), training: gap9, now: now).session.light, isTrue);
  });

  test('walk plan only: next session, easy pace when Charge is low', () {
    final v = TodayPlanner.build(charge: charge(35, ChargeLevel.low), training: walk, now: now);
    expect(v.session.kind, TodayKind.walkPlan);
    expect(v.session.planId, 'brisk_100');
    expect(v.session.detail, startsWith('Week 2, day 2'));
    expect(v.session.detail, contains('talking pace'));
  });

  test('nothing followed, no Charge yet: pick a plan', () {
    final v = TodayPlanner.build(training: TrainingContext.none, now: now);
    expect(v.headline, 'Today');
    expect(v.session.kind, TodayKind.startSomething);
  });

  test('light gym day: one set fewer, last exercise dropped, same rotation id', () {
    final day = split.days.first;
    final light = TodayPlanner.lighter(day);
    expect(light.id, day.id);
    expect(light.slots.length, day.slots.length - 1);
    expect(light.slots.first.sets, day.slots.first.sets - 1);
  });

  test('morning note after a session: plain words, no health numbers', () {
    final n = TodayPlanner.afterSession(done: 'Full body A', sets: 15, bests: 2, next: 'Full body B');
    expect(n.title, 'Yesterday: Full body A');
    expect(n.body, "15 sets, 2 new bests. Next up: Full body B. Open HUX for today's verdict.");
    expect(TodayPlanner.afterSession(done: 'Brisk 100').body, startsWith('Well done.'));
  });

  test('Why this? lists every input with its source, and the rule used', () {
    final v = TodayPlanner.build(charge: charge(38, ChargeLevel.low), training: gym, now: now);
    expect(v.why.map((w) => w.label), containsAll(['Charge', 'Gym', 'Last workout']));
    expect(v.why.firstWhere((w) => w.label == 'Charge').value, '38 \u00b7 low');
    expect(v.why.firstWhere((w) => w.label == 'Last workout').value, '3 days ago');
    expect(v.rule, contains('light version'));
  });

  test('"Adjust plans to my Charge" off: plan as written, never lighter', () {
    final v = TodayPlanner.build(charge: charge(18, ChargeLevel.veryLow), training: gym, now: now, useCharge: false);
    expect(v.session.kind, TodayKind.gym);
    expect(v.session.light, isFalse);
    expect(v.headline, 'Today');
    expect(v.why.first.value, contains('not used'));
  });
}
