/// Gym splits: ready-made weekly routines people already know. Loaded
/// as routines HUX guides; the day order rotates (A, B, C, A…) so a
/// missed day never breaks the plan.
library;

import 'exercises.dart';

class Slot {
  final String exerciseId;
  final int sets;
  final int repsLow;
  final int repsHigh;

  const Slot(this.exerciseId, this.sets, this.repsLow, this.repsHigh);

  Exercise get exercise => exerciseById(exerciseId);

  /// Fixed reps (5×5): low == high.
  bool get fixedReps => repsLow == repsHigh;

  String get label => fixedReps ? '$sets × $repsLow' : '$sets × $repsLow–$repsHigh';
}

class GymDay {
  final String id;
  final String name;
  final List<Slot> slots;

  const GymDay(this.id, this.name, this.slots);

  List<Exercise> get exercises => [for (final s in slots) s.exercise];
}

class GymSplit {
  final String id;
  final String name;
  final String why;

  /// "3 days a week", "3–6 days a week".
  final String frequency;
  final String level;
  final List<GymDay> days;

  const GymSplit({
    required this.id,
    required this.name,
    required this.why,
    required this.frequency,
    required this.level,
    required this.days,
  });
}

const gymSplits = <GymSplit>[
  GymSplit(
    id: 'full_body',
    name: 'Full body',
    why: 'Every muscle two or three times a week in short sessions: the simplest start, and it fits a busy week.',
    frequency: '3 days a week',
    level: 'Beginner',
    days: [
      GymDay('fb_a', 'Full body A', [
        Slot('goblet_squat', 3, 8, 12),
        Slot('db_bench_press', 3, 8, 12),
        Slot('lat_pulldown', 3, 8, 12),
        Slot('db_romanian_deadlift', 3, 8, 12),
        Slot('plank', 3, 20, 45),
      ]),
      GymDay('fb_b', 'Full body B', [
        Slot('leg_press', 3, 10, 15),
        Slot('db_shoulder_press', 3, 8, 12),
        Slot('seated_cable_row', 3, 8, 12),
        Slot('glute_bridge', 3, 10, 15),
        Slot('db_curl', 2, 10, 15),
        Slot('side_plank', 2, 20, 40),
      ]),
    ],
  ),
  GymSplit(
    id: 'upper_lower',
    name: 'Upper / Lower',
    why: 'Upper body one day, legs the next: each muscle twice a week with time to recover.',
    frequency: '4 days a week',
    level: 'Beginner to intermediate',
    days: [
      GymDay('ul_upper_a', 'Upper A', [
        Slot('bench_press', 3, 6, 10),
        Slot('barbell_row', 3, 6, 10),
        Slot('db_shoulder_press', 3, 8, 12),
        Slot('lat_pulldown', 3, 8, 12),
        Slot('db_curl', 2, 10, 15),
        Slot('triceps_pushdown', 2, 10, 15),
        Slot('rear_delt_raise', 2, 12, 20),
      ]),
      GymDay('ul_lower_a', 'Lower A', [
        Slot('back_squat', 3, 6, 10),
        Slot('romanian_deadlift', 3, 8, 12),
        Slot('leg_curl', 3, 10, 15),
        Slot('calf_raise', 3, 10, 15),
        Slot('plank', 3, 20, 45),
      ]),
      GymDay('ul_upper_b', 'Upper B', [
        Slot('incline_db_press', 3, 8, 12),
        Slot('seated_cable_row', 3, 8, 12),
        Slot('overhead_press', 3, 6, 10),
        Slot('pull_up', 3, 5, 10),
        Slot('lateral_raise', 3, 12, 20),
        Slot('hammer_curl', 2, 10, 15),
      ]),
      GymDay('ul_lower_b', 'Lower B', [
        Slot('deadlift', 3, 5, 8),
        Slot('leg_press', 3, 10, 15),
        Slot('db_lunge', 3, 8, 12),
        Slot('leg_extension', 2, 12, 15),
        Slot('calf_raise', 3, 10, 15),
        Slot('hanging_leg_raise', 2, 8, 15),
      ]),
    ],
  ),
  GymSplit(
    id: 'ppl',
    name: 'Push / Pull / Legs',
    why: 'Pushing muscles, pulling muscles, then legs. Run it 3 days a week, or twice through for 6.',
    frequency: '3–6 days a week',
    level: 'Intermediate',
    days: [
      GymDay('ppl_push', 'Push', [
        Slot('bench_press', 3, 6, 10),
        Slot('db_shoulder_press', 3, 8, 12),
        Slot('incline_db_press', 3, 8, 12),
        Slot('lateral_raise', 3, 12, 20),
        Slot('triceps_pushdown', 3, 10, 15),
        Slot('rear_delt_raise', 2, 12, 20),
      ]),
      GymDay('ppl_pull', 'Pull', [
        Slot('lat_pulldown', 3, 8, 12),
        Slot('barbell_row', 3, 6, 10),
        Slot('face_pull', 3, 12, 20),
        Slot('db_curl', 3, 10, 15),
        Slot('hammer_curl', 2, 10, 15),
        Slot('db_shrug', 2, 10, 15),
      ]),
      GymDay('ppl_legs', 'Legs', [
        Slot('back_squat', 3, 6, 10),
        Slot('romanian_deadlift', 3, 8, 12),
        Slot('leg_press', 3, 10, 15),
        Slot('leg_curl', 3, 10, 15),
        Slot('calf_raise', 3, 10, 15),
      ]),
    ],
  ),
  GymSplit(
    id: 'five_by_five',
    name: '5 × 5',
    why: 'Three big barbell lifts, five sets of five, a little heavier each time while you can: simple strength building.',
    frequency: '3 days a week',
    level: 'Beginner strength',
    days: [
      GymDay('fxf_a', 'Workout A', [
        Slot('back_squat', 5, 5, 5),
        Slot('bench_press', 5, 5, 5),
        Slot('barbell_row', 5, 5, 5),
      ]),
      GymDay('fxf_b', 'Workout B', [
        Slot('back_squat', 5, 5, 5),
        Slot('overhead_press', 5, 5, 5),
        Slot('deadlift', 1, 5, 5),
      ]),
    ],
  ),
];

GymSplit? splitById(String id) {
  for (final s in gymSplits) {
    if (s.id == id) return s;
  }
  return null;
}
