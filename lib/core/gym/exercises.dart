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
      cue: 'Elbows still at your sides, curl up, lower slowly.', swaps: ['cable_curl', 'barbell_curl', 'concentration_curl']),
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
      swaps: ['pull_up', 'chin_up', 'db_row']),
  Exercise(id: 'seated_cable_row', name: 'Seated cable row', equipment: Equipment.cable, primary: [Muscle.upperBack, Muscle.lats],
      secondary: [Muscle.biceps], compound: true,
      cue: 'Chest tall, pull the handle to your stomach, squeeze shoulder blades, return slowly.',
      swaps: ['db_row', 'barbell_row']),
  Exercise(id: 'leg_press', name: 'Leg press', equipment: Equipment.machine, primary: [Muscle.quads, Muscle.glutes],
      compound: true, lower: true,
      cue: 'Feet shoulder-width, lower until knees are near 90°, press without locking the knees.',
      swaps: ['hack_squat', 'goblet_squat', 'back_squat']),
  Exercise(id: 'leg_curl', name: 'Leg curl', equipment: Equipment.machine, primary: [Muscle.hamstrings], lower: true,
      cue: 'Curl the pad towards you, pause, lower slowly.', swaps: ['seated_leg_curl', 'db_romanian_deadlift']),
  Exercise(id: 'leg_extension', name: 'Leg extension', equipment: Equipment.machine, primary: [Muscle.quads], lower: true,
      cue: 'Straighten your knees fully, pause, lower slowly.', swaps: ['goblet_squat']),
  Exercise(id: 'chest_press_machine', name: 'Chest press machine', equipment: Equipment.machine, primary: [Muscle.chest],
      secondary: [Muscle.triceps, Muscle.shoulders], compound: true,
      cue: 'Handles at mid-chest, press forward, return slowly.', swaps: ['db_bench_press', 'push_up']),
  Exercise(id: 'triceps_pushdown', name: 'Triceps pushdown', equipment: Equipment.cable, primary: [Muscle.triceps],
      cue: 'Elbows pinned to your sides, push down to straight arms.',
      swaps: ['rope_pushdown', 'db_overhead_extension', 'dips']),
  Exercise(id: 'cable_curl', name: 'Cable curl', equipment: Equipment.cable, primary: [Muscle.biceps],
      cue: 'Elbows still, curl the bar up, lower slowly.', swaps: ['db_curl', 'preacher_curl']),
  Exercise(id: 'face_pull', name: 'Face pull', equipment: Equipment.cable, primary: [Muscle.upperBack, Muscle.shoulders],
      cue: 'Rope at face height, pull towards your eyes, elbows high, hands apart.',
      swaps: ['rear_delt_raise', 'reverse_fly_machine']),
  Exercise(id: 'cable_lateral_raise', name: 'Cable lateral raise', equipment: Equipment.cable, primary: [Muscle.shoulders],
      cue: 'Handle across the body, raise out to shoulder height.', swaps: ['lateral_raise']),
  Exercise(id: 'calf_raise', name: 'Calf raise', equipment: Equipment.machine, primary: [Muscle.calves], lower: true,
      cue: 'Full stretch at the bottom, rise high on your toes, pause.', swaps: ['bodyweight_calf_raise']),
  // ---- bodyweight ----
  Exercise(id: 'push_up', name: 'Push-up', equipment: Equipment.bodyweight, primary: [Muscle.chest],
      secondary: [Muscle.triceps, Muscle.shoulders, Muscle.core], compound: true,
      cue: 'Body in a straight line, lower your chest to the floor, push up. Hands on a bench to make it easier.',
      swaps: ['incline_push_up', 'db_bench_press']),
  Exercise(id: 'pull_up', name: 'Pull-up', equipment: Equipment.bodyweight, primary: [Muscle.lats],
      secondary: [Muscle.biceps, Muscle.upperBack], compound: true,
      cue: 'Hang with straight arms, pull your chest towards the bar, lower all the way.',
      swaps: ['chin_up', 'lat_pulldown', 'inverted_row']),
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
      cue: 'Forearms and toes, body straight, squeeze glutes, breathe. Count seconds as reps.',
      swaps: ['side_plank', 'crunch']),

  // ---- core ----
  Exercise(id: 'crunch', name: 'Crunch', equipment: Equipment.bodyweight, primary: [Muscle.core],
      cue: 'Knees bent, hands by your ears, lift your shoulders a little, breathe out. Chin off your chest.',
      swaps: ['reverse_crunch', 'cable_kneeling_crunch']),
  Exercise(id: 'reverse_crunch', name: 'Reverse crunch', equipment: Equipment.bodyweight, primary: [Muscle.core],
      cue: 'Knees bent and lifted, curl your hips off the floor, lower slowly.', swaps: ['crunch', 'lying_leg_raise']),
  Exercise(id: 'lying_leg_raise', name: 'Lying leg raise', equipment: Equipment.bodyweight, primary: [Muscle.core],
      cue: 'Lower back pressed down, raise and lower straight legs slowly. Bend the knees to make it easier.',
      swaps: ['reverse_crunch', 'hanging_leg_raise']),
  Exercise(id: 'bicycle_crunch', name: 'Bicycle crunch', equipment: Equipment.bodyweight, primary: [Muscle.core],
      cue: 'Elbow towards the opposite knee, other leg long, slow and controlled.', swaps: ['russian_twist', 'crunch']),
  Exercise(id: 'side_plank', name: 'Side plank (seconds)', equipment: Equipment.bodyweight, primary: [Muscle.core],
      secondary: [Muscle.glutes], cue: 'On one elbow, hips lifted, body straight. Half the time each side. Count seconds as reps.',
      swaps: ['plank']),
  Exercise(id: 'russian_twist', name: 'Russian twist', equipment: Equipment.bodyweight, primary: [Muscle.core],
      cue: 'Sit leaning back, feet down or lifted, turn your chest side to side. Hold a plate to make it harder.',
      swaps: ['bicycle_crunch']),
  Exercise(id: 'v_up', name: 'V-up', equipment: Equipment.bodyweight, primary: [Muscle.core],
      cue: 'Lift arms and legs to meet above your middle, lower with control. Bend the knees to make it easier.',
      swaps: ['lying_leg_raise', 'crunch']),
  Exercise(id: 'hanging_leg_raise', name: 'Hanging leg raise', equipment: Equipment.bodyweight, primary: [Muscle.core],
      cue: 'Hang from a bar, lift knees or straight legs without swinging, lower slowly.',
      swaps: ['lying_leg_raise', 'cable_kneeling_crunch']),
  Exercise(id: 'cable_kneeling_crunch', name: 'Cable crunch', equipment: Equipment.cable, primary: [Muscle.core],
      cue: 'Kneel, rope beside your head, curl your chest towards your knees, hips still.', swaps: ['crunch']),

  // ---- shoulders and upper back ----
  Exercise(id: 'rear_delt_raise', name: 'Rear delt raise', equipment: Equipment.dumbbell, primary: [Muscle.shoulders],
      secondary: [Muscle.upperBack], cue: 'Lean forward, flat back, light dumbbells out to the sides, elbows soft.',
      swaps: ['reverse_fly_machine', 'face_pull']),
  Exercise(id: 'reverse_fly_machine', name: 'Reverse fly machine', equipment: Equipment.machine, primary: [Muscle.shoulders],
      secondary: [Muscle.upperBack], cue: 'Face the pad, arms straight, open wide, squeeze the back of the shoulders.',
      swaps: ['rear_delt_raise', 'face_pull']),
  Exercise(id: 'db_shrug', name: 'Dumbbell shrug', equipment: Equipment.dumbbell, primary: [Muscle.upperBack],
      cue: 'Stand tall, lift your shoulders to your ears, pause, lower. No rolling.', swaps: ['barbell_shrug']),
  Exercise(id: 'barbell_shrug', name: 'Barbell shrug', equipment: Equipment.barbell, primary: [Muscle.upperBack],
      cue: 'Bar in front of the thighs, shoulders straight up and down, pause at the top.', swaps: ['db_shrug']),
  Exercise(id: 'arnold_press', name: 'Arnold press', equipment: Equipment.dumbbell, primary: [Muscle.shoulders],
      secondary: [Muscle.triceps], compound: true,
      cue: 'Start palms facing you at the chin, turn them out as you press up, reverse on the way down.',
      swaps: ['db_shoulder_press', 'overhead_press']),
  Exercise(id: 'front_raise', name: 'Front raise', equipment: Equipment.dumbbell, primary: [Muscle.shoulders],
      cue: 'Light weights, raise in front to shoulder height, lower slowly.', swaps: ['lateral_raise']),

  // ---- chest ----
  Exercise(id: 'cable_fly', name: 'Cable fly', equipment: Equipment.cable, primary: [Muscle.chest],
      cue: 'Step forward, slight bend in the elbows, bring the handles together in front of your chest.',
      swaps: ['pec_deck', 'db_fly']),
  Exercise(id: 'db_fly', name: 'Dumbbell fly', equipment: Equipment.dumbbell, primary: [Muscle.chest],
      cue: 'On a bench, arms open wide with soft elbows until you feel the stretch, then hug back up.',
      swaps: ['cable_fly', 'pec_deck']),
  Exercise(id: 'pec_deck', name: 'Pec deck', equipment: Equipment.machine, primary: [Muscle.chest],
      cue: 'Elbows at chest height, squeeze the pads together, open slowly.', swaps: ['cable_fly', 'db_fly']),
  Exercise(id: 'incline_push_up', name: 'Incline push-up', equipment: Equipment.bodyweight, primary: [Muscle.chest],
      secondary: [Muscle.triceps, Muscle.shoulders], compound: true,
      cue: 'Hands on a bench or table, body straight, lower your chest, push away.', swaps: ['push_up']),
  Exercise(id: 'incline_barbell_press', name: 'Incline bench press', equipment: Equipment.barbell,
      primary: [Muscle.chest, Muscle.shoulders], secondary: [Muscle.triceps], compound: true,
      cue: 'Bench at about 30°, lower the bar to your upper chest, press up.', swaps: ['incline_db_press']),
  Exercise(id: 'close_grip_push_up', name: 'Close-grip push-up', equipment: Equipment.bodyweight,
      primary: [Muscle.triceps, Muscle.chest], compound: true,
      cue: 'Hands under your shoulders, elbows close to your body, lower and press.', swaps: ['bench_dips', 'push_up']),

  // ---- back ----
  Exercise(id: 't_bar_row', name: 'T-bar row', equipment: Equipment.machine, primary: [Muscle.upperBack, Muscle.lats],
      secondary: [Muscle.biceps, Muscle.lowerBack], compound: true,
      cue: 'Chest on the pad or hinged forward with a flat back, pull the handles to your stomach.',
      swaps: ['barbell_row', 'seated_cable_row']),
  Exercise(id: 'chin_up', name: 'Chin-up', equipment: Equipment.bodyweight, primary: [Muscle.lats, Muscle.biceps],
      secondary: [Muscle.upperBack], compound: true,
      cue: 'Palms facing you, pull your chin over the bar, lower all the way.', swaps: ['pull_up', 'lat_pulldown']),
  Exercise(id: 'inverted_row', name: 'Inverted row', equipment: Equipment.bodyweight, primary: [Muscle.upperBack, Muscle.lats],
      secondary: [Muscle.biceps], compound: true,
      cue: 'Under a low bar or Smith bar, body straight, pull your chest to the bar.', swaps: ['seated_cable_row', 'db_row']),
  Exercise(id: 'straight_arm_pulldown', name: 'Straight-arm pulldown', equipment: Equipment.cable, primary: [Muscle.lats],
      cue: 'Arms straight, push the bar down to your thighs in an arc, return slowly.', swaps: ['lat_pulldown']),
  Exercise(id: 'back_extension', name: 'Back extension', equipment: Equipment.machine, primary: [Muscle.lowerBack],
      secondary: [Muscle.glutes, Muscle.hamstrings],
      cue: 'Hinge at the hips over the pad, rise until your body is straight, no arching past it.',
      swaps: ['glute_bridge', 'db_romanian_deadlift']),

  // ---- legs ----
  Exercise(id: 'hack_squat', name: 'Hack squat', equipment: Equipment.machine, primary: [Muscle.quads, Muscle.glutes],
      compound: true, lower: true, cue: 'Back on the pad, feet mid-platform, lower to about 90°, drive up.',
      swaps: ['leg_press', 'back_squat']),
  Exercise(id: 'sumo_squat', name: 'Sumo squat', equipment: Equipment.dumbbell, primary: [Muscle.glutes, Muscle.quads],
      compound: true, lower: true, cue: 'Wide stance, toes out, one dumbbell hanging, sit straight down, knees out.',
      swaps: ['goblet_squat']),
  Exercise(id: 'single_leg_squat', name: 'Split squat', equipment: Equipment.dumbbell, primary: [Muscle.quads, Muscle.glutes],
      compound: true, lower: true, cue: 'One foot forward, one back, lower the back knee towards the floor, drive up.',
      swaps: ['db_lunge', 'goblet_squat']),
  Exercise(id: 'front_squat', name: 'Front squat', equipment: Equipment.barbell, primary: [Muscle.quads, Muscle.glutes],
      secondary: [Muscle.core], compound: true, lower: true,
      cue: 'Bar on the front of the shoulders, elbows high, sit down tall.', swaps: ['goblet_squat', 'back_squat']),
  Exercise(id: 'barbell_lunge', name: 'Barbell lunge', equipment: Equipment.barbell, primary: [Muscle.quads, Muscle.glutes],
      compound: true, lower: true, cue: 'Bar on the upper back, long step, back knee towards the floor, push back.',
      swaps: ['db_lunge']),
  Exercise(id: 'seated_leg_curl', name: 'Seated leg curl', equipment: Equipment.machine, primary: [Muscle.hamstrings],
      lower: true, cue: 'Pad above the heels, curl down, pause, return slowly.', swaps: ['leg_curl']),
  Exercise(id: 'hip_abduction', name: 'Hip abduction machine', equipment: Equipment.machine, primary: [Muscle.glutes],
      lower: true, cue: 'Sit tall, push your knees apart, pause, return slowly.', swaps: ['glute_bridge']),
  Exercise(id: 'seated_calf_raise', name: 'Seated calf raise', equipment: Equipment.machine, primary: [Muscle.calves],
      lower: true, cue: 'Pad on the knees, lower the heels fully, rise high, pause.', swaps: ['calf_raise']),

  // ---- arms ----
  Exercise(id: 'barbell_curl', name: 'Barbell curl', equipment: Equipment.barbell, primary: [Muscle.biceps],
      cue: 'Elbows at your sides, curl without leaning back, lower slowly.', swaps: ['db_curl', 'cable_curl']),
  Exercise(id: 'concentration_curl', name: 'Concentration curl', equipment: Equipment.dumbbell, primary: [Muscle.biceps],
      cue: 'Seated, elbow against the inner thigh, curl up, lower slowly.', swaps: ['db_curl']),
  Exercise(id: 'preacher_curl', name: 'Preacher curl', equipment: Equipment.machine, primary: [Muscle.biceps],
      cue: 'Arms on the pad, curl up, lower almost straight without locking.', swaps: ['cable_curl', 'db_curl']),
  Exercise(id: 'rope_pushdown', name: 'Rope pushdown', equipment: Equipment.cable, primary: [Muscle.triceps],
      cue: 'Elbows pinned, push down and pull the rope ends apart at the bottom.', swaps: ['triceps_pushdown']),
  Exercise(id: 'db_kickback', name: 'Triceps kickback', equipment: Equipment.dumbbell, primary: [Muscle.triceps],
      cue: 'Lean forward, upper arm still by your side, straighten the elbow back.', swaps: ['db_overhead_extension']),
  Exercise(id: 'bench_dips', name: 'Bench dips', equipment: Equipment.bodyweight, primary: [Muscle.triceps],
      secondary: [Muscle.chest, Muscle.shoulders],
      cue: 'Hands on a bench behind you, bend the elbows to about 90°, press up. Skip if your shoulders hurt.',
      swaps: ['triceps_pushdown', 'close_grip_push_up']),
];

Exercise exerciseById(String id) => exerciseLibrary.firstWhere((e) => e.id == id);

/// Every muscle a list of exercises works (primary first).
({Set<Muscle> primary, Set<Muscle> secondary}) musclesOf(Iterable<Exercise> exercises) {
  final p = <Muscle>{for (final e in exercises) ...e.primary};
  final s = <Muscle>{for (final e in exercises) ...e.secondary}..removeAll(p);
  return (primary: p, secondary: s);
}

