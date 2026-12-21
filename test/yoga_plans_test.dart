/// Yoga plans: content, safety note, and Today treating them as indoor
/// sessions (no heat or air moves, gentler on low days).
import 'package:flutter_test/flutter_test.dart';
import 'package:hux_app/core/environment/outlook.dart';
import 'package:hux_app/core/meaning/hux_charge.dart';
import 'package:hux_app/core/plans/plan_library.dart';
import 'package:hux_app/core/plans/plan_models.dart';
import 'package:hux_app/core/plans/today_verdict.dart';

void main() {
  final now = DateTime(2026, 12, 18, 6);

  test('three yoga plans, each with a safety note and spoken pose instructions', () {
    for (final id in yogaPlanIds) {
      final p = planById(id)!;
      expect(p.safetyNote, contains('never into pain'), reason: id);
      for (final s in p.sessions) {
        expect(s.segments.every((x) => x.kind == SegmentKind.exercise && (x.instruction ?? '').isNotEmpty), isTrue,
            reason: id);
      }
    }
  });

  test('Surya Namaskar builds from 3 rounds to 12', () {
    final p = planById('surya_namaskar')!;
    int rounds(int week) =>
        p.sessions.firstWhere((s) => s.week == week).segments.where((x) => x.instruction!.startsWith('Round')).length;
    expect(rounds(1), 3);
    expect(rounds(6), 12);
  });

  test('Morning Yoga 15 is about 15 minutes and holds grow after week 2', () {
    final p = planById('morning_yoga_15')!;
    expect(p.sessions.first.minutes, inInclusiveRange(13, 17));
    expect(p.sessions.last.totalSeconds, greaterThan(p.sessions.first.totalSeconds));
  });

  final yoga = TrainingContext(walkPlan: planById('morning_yoga_15')!, nextWalkIndex: 3);

  test('on a heatwave or poor-air day, yoga stays as planned with no outdoor note', () {
    final v = TodayPlanner.build(
        training: yoga, now: now, busy: const [], conditions: const TodayConditions(heat: HeatLevel.heatwave, airPoor: true));
    expect(v.session.kind, TodayKind.walkPlan);
    expect(v.conditionNote, isNull);
    expect(v.slot!.start.hour, lessThan(11), reason: 'hot hours are only kept clear for walks and runs');
  });

  test('a low day: the same yoga session, gentler', () {
    final v = TodayPlanner.build(
      charge: const HuxCharge(value: 35, morningCharge: 35, level: ChargeLevel.low, label: '', shortSleep: false),
      training: yoga,
      now: now,
    );
    expect(v.session.detail, contains('gentler, shorter holds'));
    expect(v.rule, contains('the same session, gentler'));
  });
}
