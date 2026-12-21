import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hux_app/core/gym/exercises.dart';
import 'package:hux_app/core/gym/splits.dart';

void main() {
  test('about 80 exercises, unique ids', () {
    final ids = exerciseLibrary.map((e) => e.id).toList();
    expect(ids.toSet().length, ids.length);
    expect(ids.length, greaterThanOrEqualTo(70));
  });

  test('every swap points at a real exercise, not itself', () {
    final ids = {for (final e in exerciseLibrary) e.id};
    for (final e in exerciseLibrary) {
      for (final s in e.swaps) {
        expect(ids, contains(s), reason: '${e.id} → $s');
        expect(s, isNot(e.id));
      }
    }
  });

  test('every exercise except hip thrust has at least one swap and a clip entry', () {
    final data = jsonDecode(File('tool/media/clip_sources.json').readAsStringSync()) as Map<String, dynamic>;
    final clips = {for (final c in (data['clips'] as List)) (c as Map)['id']: c['match']};
    for (final e in exerciseLibrary) {
      expect(clips.containsKey(e.id), isTrue, reason: e.id);
      if (e.id != 'hip_thrust') expect(clips[e.id], isNot('none'), reason: e.id);
      if (e.id != 'plank' && e.id != 'hip_thrust') expect(e.swaps, isNotEmpty, reason: e.id);
    }
  });

  test('splits now train core and rear shoulders', () {
    final all = [for (final s in gymSplits) for (final d in s.days) ...d.exercises];
    final muscles = {for (final e in all) ...e.primary};
    expect(muscles, containsAll([Muscle.core, Muscle.shoulders, Muscle.upperBack]));
    final ppl = gymSplits.firstWhere((s) => s.id == 'ppl');
    expect(ppl.days.first.slots.map((s) => s.exerciseId), contains('rear_delt_raise'));
    expect(ppl.days[1].slots.map((s) => s.exerciseId), contains('db_shrug'));
  });
}
