/// Gym exercise library (v1: 36 common exercises). HUX's own words and
/// cues; nothing taken from openGym (AGPL) — ideas only.
///
/// Each exercise lists the muscles it works (for the session muscle map),
/// its equipment (for the filter and the load step) and swaps for when a
/// machine is taken.
library;

enum Muscle {
  chest('Chest'),
  lats('Lats'),
  upperBack('Upper back'),
  lowerBack('Lower back'),
  shoulders('Shoulders'),
  biceps('Biceps'),
  triceps('Triceps'),
  quads('Quads'),
  hamstrings('Hamstrings'),
  glutes('Glutes'),
  calves('Calves'),
  core('Core');

  final String label;
  const Muscle(this.label);
}

enum Equipment {
  barbell('Barbell'),
  dumbbell('Dumbbells'),
  machine('Machine'),
  cable('Cable'),
  bodyweight('Bodyweight');

  final String label;
  const Equipment(this.label);

  /// Smallest sensible load step in kg (Indian gyms: 2.5 kg plates,
  /// dumbbells in 2.5 kg steps, machine stacks in 5 kg).
  double step({required bool lower}) => switch (this) {
        Equipment.barbell => lower ? 5 : 2.5,
        Equipment.dumbbell => 2.5,
        Equipment.machine || Equipment.cable => 5,
        Equipment.bodyweight => 0,
      };
}

class Exercise {
  final String id;
  final String name;
  final Equipment equipment;
  final List<Muscle> primary;
  final List<Muscle> secondary;

  /// Big multi-joint lifts rest longer.
  final bool compound;

  /// Legs and hips: bigger load steps on a barbell.
  final bool lower;

  /// One line on how to do it.
  final String cue;

  /// Alternatives when the equipment is busy.
  final List<String> swaps;

  const Exercise({
    required this.id,
    required this.name,
    required this.equipment,
    required this.primary,
    this.secondary = const [],
    this.compound = false,
    this.lower = false,
    required this.cue,
    this.swaps = const [],
  });

  double get step => equipment.step(lower: lower);

  /// Seconds of rest between sets.
  int get restSeconds => compound ? 150 : 75;
}


const exerciseLibrary = <Exercise>[
  // ---- barbell ----
  Exercise(id: 'back_squat', name: 'Back squat', equipment: Equipment.barbell, primary: [Muscle.quads, Muscle.glutes],
      secondary: [Muscle.hamstrings, Muscle.core, Muscle.lowerBack], compound: true, lower: true,
      cue: 'Bar on upper back, feet shoulder-width, sit down between your heels, knees follow toes, stand tall.',
      swaps: ['leg_press', 'goblet_squat']),
  Exercise(id: 'bench_press', name: 'Bench press', equipment: Equipment.barbell, primary: [Muscle.chest],
      secondary: [Muscle.triceps, Muscle.shoulders], compound: true,
      cue: 'Eyes under the bar, shoulder blades pinched, lower to mid-chest, press up and slightly back.',
      swaps: ['db_bench_press', 'push_up']),
  Exercise(id: 'deadlift', name: 'Deadlift', equipment: Equipment.barbell, primary: [Muscle.hamstrings, Muscle.glutes, Muscle.lowerBack],
      secondary: [Muscle.upperBack, Muscle.quads, Muscle.core], compound: true, lower: true,
      cue: 'Bar over mid-foot, flat back, push the floor away, lock out with hips — never round to lift.',
      swaps: ['romanian_deadlift', 'db_romanian_deadlift']),
  Exercise(id: 'overhead_press', name: 'Overhead press', equipment: Equipment.barbell, primary: [Muscle.shoulders],
      secondary: [Muscle.triceps, Muscle.core], compound: true,
      cue: 'Standing, bar at collarbone, squeeze glutes, press straight up, head through at the top.',
      swaps: ['db_shoulder_press']),
  Exercise(id: 'barbell_row', name: 'Barbell row', equipment: Equipment.barbell, primary: [Muscle.upperBack, Muscle.lats],
      secondary: [Muscle.biceps, Muscle.lowerBack], compound: true,
      cue: 'Hinge to about 45°, flat back, pull the bar to your lower ribs, lower under control.',
      swaps: ['db_row', 'seated_cable_row']),
  Exercise(id: 'romanian_deadlift', name: 'Romanian deadlift', equipment: Equipment.barbell, primary: [Muscle.hamstrings, Muscle.glutes],
      secondary: [Muscle.lowerBack], compound: true, lower: true,
      cue: 'Soft knees, push hips back until you feel the hamstrings stretch, keep the bar close, stand up.',
      swaps: ['db_romanian_deadlift', 'leg_curl']),
  Exercise(id: 'hip_thrust', name: 'Hip thrust', equipment: Equipment.barbell, primary: [Muscle.glutes],
      secondary: [Muscle.hamstrings], compound: true, lower: true,
      cue: 'Upper back on a bench, bar on hips, drive hips up until body is flat, pause, lower.',
      swaps: ['glute_bridge']),
  // ---- dumbbell ----
  Exercise(id: 'db_bench_press', name: 'Dumbbell bench press', equipment: Equipment.dumbbell, primary: [Muscle.chest],
      secondary: [Muscle.triceps, Muscle.shoulders], compound: true,
      cue: 'Dumbbells at chest level, press up and together, lower slowly to a deep stretch.',
      swaps: ['bench_press', 'chest_press_machine']),
  Exercise(id: 'incline_db_press', name: 'Incline dumbbell press', equipment: Equipment.dumbbell, primary: [Muscle.chest, Muscle.shoulders],
      secondary: [Muscle.triceps], compound: true,
      cue: 'Bench at 30°, press up over the upper chest, lower to a stretch.',
      swaps: ['db_bench_press', 'chest_press_machine']),
  Exercise(id: 'db_shoulder_press', name: 'Dumbbell shoulder press', equipment: Equipment.dumbbell, primary: [Muscle.shoulders],
      secondary: [Muscle.triceps], compound: true,
      cue: 'Seated, back supported, press dumbbells up from ear level without arching.',
      swaps: ['overhead_press']),
  Exercise(id: 'db_row', name: 'One-arm dumbbell row', equipment: Equipment.dumbbell, primary: [Muscle.lats, Muscle.upperBack],
      secondary: [Muscle.biceps], compound: true,
      cue: 'Hand and knee on a bench, pull the dumbbell to your hip, elbow close.',
      swaps: ['seated_cable_row', 'barbell_row']),
  Exercise(id: 'goblet_squat', name: 'Goblet squat', equipment: Equipment.dumbbell, primary: [Muscle.quads, Muscle.glutes],
      secondary: [Muscle.core], compound: true, lower: true,
      cue: 'Hold one dumbbell at the chest, squat between your knees, chest up.',
      swaps: ['back_squat', 'leg_press']),
  Exercise(id: 'db_lunge', name: 'Dumbbell lunge', equipment: Equipment.dumbbell, primary: [Muscle.quads, Muscle.glutes],
      secondary: [Muscle.hamstrings], compound: true, lower: true,
      cue: 'Long step forward, back knee towards the floor, push back up through the front heel.',
      swaps: ['leg_press', 'bodyweight_squat']),
  Exercise(id: 'db_romanian_deadlift', name: 'Dumbbell Romanian deadlift', equipment: Equipment.dumbbell,
      primary: [Muscle.hamstrings, Muscle.glutes], secondary: [Muscle.lowerBack], compound: true, lower: true,
      cue: 'Dumbbells close to the legs, hips back, flat back, stand up by squeezing glutes.',
      swaps: ['romanian_deadlift', 'leg_curl']),
  Exercise(id: 'db_curl', name: 'Dumbbell curl', equipment: Equipment.dumbbell, primary: [Muscle.biceps],
      cue: 'Elbows still at your sides, curl up, lower slowly.', swaps: ['cable_curl']),
  Exercise(id: 'hammer_curl', name: 'Hammer curl', equipment: Equipment.dumbbell, primary: [Muscle.biceps],
      cue: 'Palms facing each other, curl without swinging.', swaps: ['db_curl']),
  Exercise(id: 'lateral_raise', name: 'Lateral raise', equipment: Equipment.dumbbell, primary: [Muscle.shoulders],
      cue: 'Light weight, raise out to the sides to shoulder height, slight bend in the elbows.',
      swaps: ['cable_lateral_raise']),
  Exercise(id: 'db_overhead_extension', name: 'Overhead triceps extension', equipment: Equipment.dumbbell, primary: [Muscle.triceps],
      cue: 'One dumbbell in both hands overhead, lower behind your head, straighten up.', swaps: ['triceps_pushdown']),
  // ---- machine / cable ----
  Exercise(id: 'lat_pulldown', name: 'Lat pulldown', equipment: Equipment.cable, primary: [Muscle.lats],
      secondary: [Muscle.biceps, Muscle.upperBack], compound: true,
      cue: 'Grip just wider than shoulders, pull the bar to your upper chest, lean back slightly.',
      swaps: ['pull_up', 'db_row']),
  Exercise(id: 'seated_cable_row', name: 'Seated cable row', equipment: Equipment.cable, primary: [Muscle.upperBack, Muscle.lats],
      secondary: [Muscle.biceps], compound: true,
      cue: 'Chest tall, pull the handle to your stomach, squeeze shoulder blades, return slowly.',
      swaps: ['db_row', 'barbell_row']),
  Exercise(id: 'leg_press', name: 'Leg press', equipment: Equipment.machine, primary: [Muscle.quads, Muscle.glutes],
      compound: true, lower: true,
      cue: 'Feet shoulder-width, lower until knees are near 90°, press without locking the knees.',
      swaps: ['goblet_squat', 'back_squat']),
  Exercise(id: 'leg_curl', name: 'Leg curl', equipment: Equipment.machine, primary: [Muscle.hamstrings], lower: true,
      cue: 'Curl the pad towards you, pause, lower slowly.', swaps: ['db_romanian_deadlift']),
  Exercise(id: 'leg_extension', name: 'Leg extension', equipment: Equipment.machine, primary: [Muscle.quads], lower: true,
      cue: 'Straighten your knees fully, pause, lower slowly.', swaps: ['goblet_squat']),
  Exercise(id: 'chest_press_machine', name: 'Chest press machine', equipment: Equipment.machine, primary: [Muscle.chest],
      secondary: [Muscle.triceps, Muscle.shoulders], compound: true,
      cue: 'Handles at mid-chest, press forward, return slowly.', swaps: ['db_bench_press', 'push_up']),
  Exercise(id: 'triceps_pushdown', name: 'Triceps pushdown', equipment: Equipment.cable, primary: [Muscle.triceps],
      cue: 'Elbows pinned to your sides, push down to straight arms.', swaps: ['db_overhead_extension', 'dips']),
  Exercise(id: 'cable_curl', name: 'Cable curl', equipment: Equipment.cable, primary: [Muscle.biceps],
      cue: 'Elbows still, curl the bar up, lower slowly.', swaps: ['db_curl']),
  Exercise(id: 'face_pull', name: 'Face pull', equipment: Equipment.cable, primary: [Muscle.upperBack, Muscle.shoulders],
      cue: 'Rope at face height, pull towards your eyes, elbows high, hands apart.', swaps: ['lateral_raise']),
  Exercise(id: 'cable_lateral_raise', name: 'Cable lateral raise', equipment: Equipment.cable, primary: [Muscle.shoulders],
      cue: 'Handle across the body, raise out to shoulder height.', swaps: ['lateral_raise']),
  Exercise(id: 'calf_raise', name: 'Calf raise', equipment: Equipment.machine, primary: [Muscle.calves], lower: true,
      cue: 'Full stretch at the bottom, rise high on your toes, pause.', swaps: ['bodyweight_calf_raise']),
  // ---- bodyweight ----
  Exercise(id: 'push_up', name: 'Push-up', equipment: Equipment.bodyweight, primary: [Muscle.chest],
      secondary: [Muscle.triceps, Muscle.shoulders, Muscle.core], compound: true,
      cue: 'Body in a straight line, lower your chest to the floor, push up. Hands on a bench to make it easier.',
      swaps: ['db_bench_press']),
  Exercise(id: 'pull_up', name: 'Pull-up', equipment: Equipment.bodyweight, primary: [Muscle.lats],
      secondary: [Muscle.biceps, Muscle.upperBack], compound: true,
      cue: 'Hang with straight arms, pull your chest towards the bar, lower all the way.', swaps: ['lat_pulldown']),
  Exercise(id: 'dips', name: 'Dips', equipment: Equipment.bodyweight, primary: [Muscle.triceps, Muscle.chest],
      secondary: [Muscle.shoulders], compound: true,
      cue: 'On parallel bars, lower until elbows reach 90°, press up. Skip if your shoulders hurt.',
      swaps: ['triceps_pushdown']),
  Exercise(id: 'bodyweight_squat', name: 'Bodyweight squat', equipment: Equipment.bodyweight, primary: [Muscle.quads, Muscle.glutes],
      compound: true, lower: true, cue: 'Arms forward, sit back and down, stand tall.', swaps: ['goblet_squat']),
  Exercise(id: 'glute_bridge', name: 'Glute bridge', equipment: Equipment.bodyweight, primary: [Muscle.glutes],
      secondary: [Muscle.hamstrings], lower: true, cue: 'On your back, knees bent, lift hips until body is flat, squeeze.',
      swaps: ['hip_thrust']),
  Exercise(id: 'bodyweight_calf_raise', name: 'Standing calf raise', equipment: Equipment.bodyweight, primary: [Muscle.calves],
      lower: true, cue: 'On a step edge, lower heels, rise high on your toes.', swaps: ['calf_raise']),
  Exercise(id: 'plank', name: 'Plank (seconds)', equipment: Equipment.bodyweight, primary: [Muscle.core],
      cue: 'Forearms and toes, body straight, squeeze glutes, breathe. Count seconds as reps.'),
];

Exercise exerciseById(String id) => exerciseLibrary.firstWhere((e) => e.id == id);

/// Every muscle a list of exercises works (primary first).
({Set<Muscle> primary, Set<Muscle> secondary}) musclesOf(Iterable<Exercise> exercises) {
  final p = <Muscle>{for (final e in exercises) ...e.primary};
  final s = <Muscle>{for (final e in exercises) ...e.secondary}..removeAll(p);
  return (primary: p, secondary: s);
}

