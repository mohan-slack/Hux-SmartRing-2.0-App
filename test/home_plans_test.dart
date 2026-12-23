import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hux_app/core/plans/plan_library.dart';
import 'package:hux_app/core/plans/plan_models.dart';
import 'package:hux_app/core/plans/voice_cues.dart';

void main() {
  final data = jsonDecode(File('tool/media/clip_sources.json').readAsStringSync()) as Map<String, dynamic>;
  final clipIds = {for (final c in (data['clips'] as List)) (c as Map)['id']};

  Plan plan(String id) => planById(id)!;

  test('the home plans are in the library', () {
    for (final id in homePlanIds) {
      expect(planById(id), isNotNull, reason: id);
    }
  });

  test('every move names a mapped clip; rests never start or end a session or come twice', () {
    for (final id in homePlanIds) {
      for (final s in plan(id).sessions) {
        final segs = s.segments;
        expect(segs.first.name, isNot('Rest'), reason: id);
        expect(segs.last.name, isNot('Rest'), reason: id);
        for (var i = 0; i < segs.length; i++) {
          final seg = segs[i];
          expect(seg.name, isNotNull, reason: '$id #$i');
          expect(seg.instruction, isNotNull, reason: '$id #$i');
          if (seg.name == 'Rest') {
            expect(seg.clipId, isNull);
            expect(segs[i + 1].name, isNot('Rest'), reason: '$id #$i');
          } else {
            expect(clipIds, contains(seg.clipId), reason: '$id ${seg.name}');
          }
        }
      }
    }
  });

  test('session lengths match the names', () {
    int mins(String id, int week) => plan(id).sessions.firstWhere((s) => s.week == week).minutes;
    for (var w = 1; w <= 6; w++) {
      expect(mins('home_strength_20', w), inInclusiveRange(14, 26), reason: 'week $w');
    }
    for (var w = 1; w <= 4; w++) {
      expect(mins('core_10', w), inInclusiveRange(9, 13), reason: 'week $w');
      expect(mins('indoor_cardio_15', w), inInclusiveRange(13, 18), reason: 'week $w');
      expect(mins('pilates_core_15', w), inInclusiveRange(12, 17), reason: 'week $w');
      expect(mins('desk_mobility_8', w), 8, reason: 'week $w');
    }
    for (var w = 1; w <= 6; w++) {
      expect(mins('band_strength_25', w), inInclusiveRange(19, 27), reason: 'week $w');
    }
  });

  test('home strength gets harder; cardio is low-impact first', () {
    List<String?> names(String id, int week) =>
        [for (final s in plan(id).sessions.firstWhere((s) => s.week == week).segments) s.name];
    expect(names('home_strength_20', 1), contains('Incline push-ups'));
    expect(names('home_strength_20', 5), contains('Push-ups'));
    expect(plan('home_strength_20').sessions.last.totalSeconds,
        greaterThan(plan('home_strength_20').sessions.first.totalSeconds));
    expect(names('indoor_cardio_15', 1), isNot(contains('Burpees')));
    expect(names('indoor_cardio_15', 1), contains('Step jacks'));
    expect(names('indoor_cardio_15', 3), contains('Burpees'));
    expect(plan('indoor_cardio_15').needsReadinessCheck, isTrue);
  });

  test('voice says the move name before the instruction, not for rests', () {
    const move = Segment(SegmentKind.exercise, 40, name: 'Squats', instruction: 'Sit back.', clipId: 'bodyweight_squat');
    const rest = Segment(SegmentKind.exercise, 20, name: 'Rest', instruction: 'Breathe. Next: Plank.');
    const s = Session(week: 1, day: 1, segments: [move, rest]);
    final cues = VoiceCues.forSession(s, CueLanguage.english).map((c) => c.text).join(' | ');
    expect(cues, contains('Squats. Sit back.'));
    expect(cues, isNot(contains('Rest. Breathe')));
  });

  test('pilates adds the harder moves from week 3; desk mobility is never Today', () {
    List<String?> names(String id, int week) =>
        [for (final s in plan(id).sessions.firstWhere((s) => s.week == week).segments) s.name];
    expect(names('pilates_core_15', 1), isNot(contains('Jackknife')));
    expect(names('pilates_core_15', 3), containsAll(['Jackknife', 'Corkscrew']));
    expect(notTodayPlanIds, contains('desk_mobility_8'));
    expect(notTodayPlanIds, containsAll(mindPlanIds));
  });
}
