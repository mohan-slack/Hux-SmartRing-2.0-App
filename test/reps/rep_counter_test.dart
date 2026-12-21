/// Camera reps: counting with thresholds and smoothing, jitter and
/// half-reps ignored, unseen frames skipped, holds timed, "about N".
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:hux_app/core/reps/rep_counter.dart';
import 'package:hux_app/core/storage/sqlite_health_store.dart';
import 'package:hux_app/core/vault/mirror_anchors.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Points for one side where the angle at [b] between [a] and [c] is [deg].
Map<String, BodyPoint> limb(String a, String b, String c, double deg, {double sure = 0.95, bool both = true}) {
  final r = deg * math.pi / 180;
  Map<String, BodyPoint> side(String s) => {
        '$s$a': BodyPoint(const Offset(0.5, 0.3), sure),
        '$s$b': BodyPoint(const Offset(0.5, 0.5), sure),
        '$s$c': BodyPoint(Offset(0.5 + 0.2 * math.sin(r), 0.5 - 0.2 * math.cos(r)), sure),
      };
  return {...side('left'), if (both) ...side('right')};
}

Map<String, BodyPoint> knee(double deg, {double sure = 0.95}) => limb('Hip', 'Knee', 'Ankle', deg, sure: sure);

void main() {
  final t0 = DateTime(2026, 12, 19, 7);

  /// Feeds a smooth path of angles, 15 frames a second.
  List<FormCue> run(RepCounter c, List<double> path, Map<String, BodyPoint> Function(double) frame, {int startMs = 0}) {
    final cues = <FormCue>[];
    for (var i = 0; i < path.length; i++) {
      final cue = c.add(frame(path[i]), t0.add(Duration(milliseconds: startMs + i * 66)));
      if (cue != null) cues.add(cue);
    }
    return cues;
  }

  List<double> rep(double low, {int frames = 30}) => [
        for (var i = 0; i <= frames; i++) 175 - (175 - low) * math.sin(math.pi * i / frames),
      ];

  test('angle maths: a straight leg is 180°, a right angle is 90°', () {
    expect(RepCounter.angleFor(RepExercise.squat, knee(180)), closeTo(180, 0.5));
    expect(RepCounter.angleFor(RepExercise.squat, knee(90)), closeTo(90, 0.5));
  });

  test('five full squats count as five', () {
    final c = RepCounter(RepExercise.squat);
    final path = [for (var r = 0; r < 5; r++) ...rep(80)];
    run(c, path, knee);
    expect(c.reps, 5);
  });

  test('a half squat is not counted and gets "Go a little lower"', () {
    final c = RepCounter(RepExercise.squat);
    final cues = run(c, rep(122), knee);
    expect(c.reps, 0);
    expect(cues, contains(FormCue.goLower));
  });

  test('tiny wobbles standing still count nothing', () {
    final c = RepCounter(RepExercise.squat);
    run(c, [for (var i = 0; i < 60; i++) 170 + 5 * math.sin(i / 3)], knee);
    expect(c.reps, 0);
  });

  test('frames with unsure joints are skipped, and a long gap asks to step into view', () {
    final c = RepCounter(RepExercise.squat);
    final cues = run(c, List.filled(20, 90), (d) => knee(d, sure: 0.2));
    expect(c.reps, 0);
    expect(cues, [FormCue.stepIntoView]);
  });

  test('push-ups count on the elbow', () {
    final c = RepCounter(RepExercise.pushUp);
    run(c, [for (var r = 0; r < 3; r++) ...rep(70)], (d) => limb('Shoulder', 'Elbow', 'Wrist', d));
    expect(c.reps, 3);
  });

  test('plank: the timer runs only while the body is straight', () {
    final c = RepCounter(RepExercise.plank);
    Map<String, BodyPoint> line(double d) => limb('Shoulder', 'Hip', 'Ankle', d);
    run(c, List.filled(150, 175.0), line); // ~10 s straight
    final cues = run(c, List.filled(45, 130.0), line, startMs: 150 * 66); // ~3 s sagging
    expect(c.held.inSeconds, inInclusiveRange(9, 11));
    expect(cues, contains(FormCue.straightBody));
  });

  test('summary says "about" until counting is validated', () {
    final c = RepCounter(RepExercise.squat);
    run(c, [for (var r = 0; r < 12; r++) ...rep(80)], knee);
    expect(c.summary(), 'about 12 squats');
    expect(c.summary(validated: true), '12 squats');
  });

  test('gym exercises the camera can count', () {
    expect(repExerciseFor('bodyweight_squat'), RepExercise.squat);
    expect(repExerciseFor('goblet_squat'), RepExercise.squat);
    expect(repExerciseFor('push_up'), RepExercise.pushUp);
    expect(repExerciseFor('db_lunge'), RepExercise.lunge);
    expect(repExerciseFor('plank'), RepExercise.plank);
    expect(repExerciseFor('bench_press'), isNull);
  });

  test('RepLog keeps counts only and gives last time before today', () async {
    sqfliteFfiInit();
    final store = await SqliteHealthStore.open(inMemoryDatabasePath, factory: databaseFactoryFfi);
    await store.deleteAllData();
    var clock = DateTime(2026, 12, 18, 7);
    final log = RepLog(store, now: () => clock);
    await log.add((exercise: RepExercise.squat, count: 14, summary: 'about 14 squats'));
    clock = DateTime(2026, 12, 19, 7);
    await log.add((exercise: RepExercise.squat, count: 16, summary: 'about 16 squats'));
    await log.add((exercise: RepExercise.squat, count: 0, summary: '0 squats'));
    expect((await log.all()).length, 2);
    expect(await log.lastBefore(RepExercise.squat, clock), 14);
    expect(await log.lastBefore(RepExercise.pushUp, clock), isNull);
    await store.close();
  });

  group('Surya Namaskar rounds', () {
    Map<String, BodyPoint> pose(Offset sh, Offset hip, Offset an) => {
          for (final side in ['left', 'right']) ...{
            '${side}Shoulder': BodyPoint(sh, 0.9),
            '${side}Hip': BodyPoint(hip, 0.9),
            '${side}Ankle': BodyPoint(an, 0.9),
          },
        };
    final standing = pose(const Offset(0.5, 0.3), const Offset(0.5, 0.5), const Offset(0.5, 0.9));
    final fold = pose(const Offset(0.5, 0.7), const Offset(0.5, 0.5), const Offset(0.5, 0.9));
    final floor = pose(const Offset(0.3, 0.70), const Offset(0.5, 0.72), const Offset(0.8, 0.74));

    test('postures', () {
      expect(RepCounter.postureOf(standing), Posture.standing);
      expect(RepCounter.postureOf(fold), Posture.between);
      expect(RepCounter.postureOf(floor), Posture.floor);
    });

    /// One slow round: about 70 s, 15 frames a second.
    List<Map<String, BodyPoint>> round() => [
          ...List.filled(150, standing),
          ...List.filled(150, fold),
          ...List.filled(300, floor),
          ...List.filled(150, fold),
          ...List.filled(150, standing),
        ];

    test('three slow rounds count as three', () {
      final c = RepCounter(RepExercise.suryaNamaskar);
      final frames = [for (var r = 0; r < 3; r++) ...round()];
      for (var i = 0; i < frames.length; i++) {
        c.add(frames[i], t0.add(Duration(milliseconds: i * 66)));
      }
      expect(c.reps, 3);
      expect(c.summary(validated: true), '3 rounds of Surya Namaskar');
    });

    test('bending forward and back up without going to the floor is not a round', () {
      final c = RepCounter(RepExercise.suryaNamaskar);
      final frames = [...List.filled(60, standing), ...List.filled(60, fold), ...List.filled(60, standing)];
      for (var i = 0; i < frames.length; i++) {
        c.add(frames[i], t0.add(Duration(milliseconds: i * 66)));
      }
      expect(c.reps, 0);
    });

    test('a single flickering frame does not change posture', () {
      final c = RepCounter(RepExercise.suryaNamaskar);
      final frames = [
        ...List.filled(60, standing),
        floor, // one bad frame
        ...List.filled(60, standing),
      ];
      for (var i = 0; i < frames.length; i++) {
        c.add(frames[i], t0.add(Duration(milliseconds: i * 66)));
      }
      expect(c.reps, 0);
    });
  });
}
