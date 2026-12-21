import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hux_app/core/gym/splits.dart';
import 'package:hux_app/core/gym/warm_up.dart';
import 'package:hux_app/core/reps/rep_counter.dart';
import 'package:hux_app/core/storage/health_store.dart';

class _Settings implements HealthStore {
  final m = <String, String>{};
  @override
  Future<String?> readSetting(String key) async => m[key];
  @override
  Future<void> writeSetting(String key, String value) async => m[key] = value;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

GymDay _day(String id) => [for (final s in gymSplits) ...s.days].firstWhere((d) => d.id == id);

void main() {
  test('every gym day gets a 3–5 min warm-up and a 1–3 min cool-down', () {
    for (final split in gymSplits) {
      for (final day in split.days) {
        final warm = GymWarmUp.warmUp(day);
        final cool = GymWarmUp.coolDown(day);
        expect(warm.first.id, 'stationary_bike', reason: day.id);
        expect(warm.length, inInclusiveRange(2, 4), reason: day.id);
        expect(GymWarmUp.seconds(warm), inInclusiveRange(150, 300), reason: day.id);
        expect(cool.length, inInclusiveRange(1, 3), reason: day.id);
        expect(GymWarmUp.seconds(cool), inInclusiveRange(40, 180), reason: day.id);
        expect({for (final m in [...warm, ...cool]) m.id}.length, warm.length + cool.length, reason: day.id);
      }
    }
  });

  test('moves match the day', () {
    final legs = _day('ppl_legs');
    expect(GymWarmUp.warmUp(legs).map((m) => m.id), containsAll(['s_hip_circles', 's_knee_raise']));
    expect(GymWarmUp.coolDown(legs).map((m) => m.id), contains('s_quad'));

    final push = _day('ppl_push');
    expect(GymWarmUp.warmUp(push).map((m) => m.id), contains('s_dynamic_chest'));
    expect(GymWarmUp.coolDown(push).map((m) => m.id), containsAll(['s_rear_delt', 's_above_head_chest']));

    final pull = _day('ppl_pull');
    expect(GymWarmUp.warmUp(pull).map((m) => m.id), contains('s_dynamic_back'));
  });

  test('every move has a mapped clip', () {
    final data = jsonDecode(File('tool/media/clip_sources.json').readAsStringSync()) as Map<String, dynamic>;
    final ids = {for (final c in (data['clips'] as List)) (c as Map)['id']};
    expect([for (final id in warmUpMoveIds) if (!ids.contains(id)) id], isEmpty);
  });

  test('minutes label rounds up', () {
    expect(GymWarmUp.minutes(const [Move('a', 'A', 120, ''), Move('b', 'B', 30, '')]), '3 min');
    expect(GymWarmUp.minutes(const [Move('a', 'A', 120, '')]), '2 min');
  });

  test('switches default on and remember off', () async {
    final s = _Settings();
    expect(await WarmUpPrefs.warmOn(s), isTrue);
    expect(await WarmUpPrefs.coolOn(s), isTrue);
    await WarmUpPrefs.setWarm(s, false);
    expect(await WarmUpPrefs.warmOn(s), isFalse);
    expect(await WarmUpPrefs.coolOn(s), isTrue);
  });

  test("runner's stretch: 5 held stretches, about 3–4 min", () {
    final moves = runnersStretch();
    expect(moves.length, 5);
    expect(GymWarmUp.seconds(moves), inInclusiveRange(150, 240));
    expect(moves.first.id, 's_runners');
  });

  test('camera reps clips are mapped', () {
    final data = jsonDecode(File('tool/media/clip_sources.json').readAsStringSync()) as Map<String, dynamic>;
    final ids = {for (final c in (data['clips'] as List)) (c as Map)['id']};
    for (final e in RepExercise.values) {
      final id = e.clipId;
      if (id != null) expect(ids, contains(id), reason: e.name);
    }
    expect(RepExercise.suryaNamaskar.clipId, isNull);
  });

  test('run stretch switch defaults on', () async {
    final s = _Settings();
    expect(await WarmUpPrefs.runOn(s), isTrue);
    await WarmUpPrefs.setRun(s, false);
    expect(await WarmUpPrefs.runOn(s), isFalse);
  });
}
