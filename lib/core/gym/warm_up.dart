/// Gym warm-up and cool-down, built from the day's muscles.
///
/// Warm-up: 2 min easy cardio, then up to 3 moving stretches (30 s each)
/// for the main muscle groups of the day. Cool-down: up to 3 held
/// stretches (40 s each) for the muscles worked most. Every move has a 3D
/// clip in assets/clips (ids match tool/media/clip_sources.json).
library;

import '../storage/health_store.dart';
import 'exercises.dart';
import 'splits.dart';

class Move {
  final String id;
  final String name;
  final int seconds;
  final String cue;

  const Move(this.id, this.name, this.seconds, this.cue);
}

/// All warm-up and cool-down moves, by id.
const _moves = <String, Move>{
  // cardio
  'stationary_bike': Move('stationary_bike', 'Easy bike', 120, 'Easy pace, you can still talk. Treadmill walk or cross-trainer is fine too.'),
  'jumping_jack': Move('jumping_jack', 'Jumping jacks', 60, 'Light and springy. Step side to side instead if you prefer no jumping.'),
  // moving stretches (warm-up)
  's_hip_circles': Move('s_hip_circles', 'Hip circles', 30, 'Hands on hips, slow big circles, change direction halfway.'),
  's_knee_raise': Move('s_knee_raise', 'Knee raises', 30, 'Lift one knee to your chest, hug it briefly, switch legs.'),
  's_ankles': Move('s_ankles', 'Ankle circles', 30, 'Toes on the floor, roll each ankle slowly both ways.'),
  's_dynamic_chest': Move('s_dynamic_chest', 'Arm swings', 30, 'Swing arms open and across your chest, a little wider each time.'),
  's_band_shoulder': Move('s_band_shoulder', 'Shoulder pass-throughs', 30, 'Band or towel held wide, lift it over your head and back, arms straight.'),
  's_dynamic_back': Move('s_dynamic_back', 'Back openers', 30, 'Round your back then lift your chest, slow and easy.'),
  's_back_rotation': Move('s_back_rotation', 'Standing twists', 30, 'Feet planted, turn your upper body side to side, hips stay still.'),
  's_side_bend': Move('s_side_bend', 'Side bends', 30, 'Reach one arm over your head and lean, then the other side.'),
  // held stretches (cool-down)
  's_runners': Move('s_runners', "Runner's lunge stretch", 40, 'Long lunge, back knee down, hands beside the front foot, hips low. Switch at halfway.'),
  's_quad': Move('s_quad', 'Quad stretch', 40, 'Hold one foot behind you, knees together, stand tall. Switch at halfway.'),
  's_hamstring': Move('s_hamstring', 'Hamstring stretch', 40, 'Heel forward, leg straight, hinge at the hips until you feel the back of the leg.'),
  's_hip_flexor_quad': Move('s_hip_flexor_quad', 'Hip flexor stretch', 40, 'Half-kneel, squeeze the back glute, shift forward gently. Switch at halfway.'),
  's_calf_bench': Move('s_calf_bench', 'Calf stretch', 40, 'Ball of the foot on a step or bench, heel down, leg straight.'),
  's_above_head_chest': Move('s_above_head_chest', 'Chest stretch', 40, 'Hands clasped behind your head, elbows back, chest up.'),
  's_rear_delt': Move('s_rear_delt', 'Shoulder stretch', 40, 'Pull one arm across your chest with the other. Switch at halfway.'),
  's_triceps': Move('s_triceps', 'Triceps stretch', 40, 'Hand behind your head, gently press the elbow back. Switch at halfway.'),
  's_kneeling_lat': Move('s_kneeling_lat', 'Lat stretch', 40, 'Kneel, hands forward on the floor, sit back toward your heels.'),
  's_middle_back': Move('s_middle_back', 'Upper back stretch', 40, 'Arms forward, hands together, round your upper back and push away.'),
  's_lower_back': Move('s_lower_back', 'Lower back stretch', 40, 'Seated, lean forward slowly over your legs, breathe out as you go.'),
  's_back_pec': Move('s_back_pec', 'Biceps and chest opener', 40, 'Hands clasped behind your back, arms straight, lift gently.'),
  's_seated_twist': Move('s_seated_twist', 'Seated twist', 40, 'Sit tall, turn toward one knee, then the other side.'),
};

Move moveById(String id) => _moves[id]!;

/// Every move id used here (for the clip check in tests).
Iterable<String> get warmUpMoveIds => _moves.keys;

enum _Group { lower, push, pull, core }

_Group _groupOf(Muscle m) => switch (m) {
      Muscle.quads || Muscle.hamstrings || Muscle.glutes || Muscle.calves => _Group.lower,
      Muscle.chest || Muscle.shoulders || Muscle.triceps => _Group.push,
      Muscle.lats || Muscle.upperBack || Muscle.biceps || Muscle.lowerBack => _Group.pull,
      Muscle.core => _Group.core,
    };

const _warmFor = <_Group, String>{
  _Group.lower: 's_hip_circles',
  _Group.push: 's_dynamic_chest',
  _Group.pull: 's_dynamic_back',
  _Group.core: 's_side_bend',
};

/// Second moving stretch when a group leads the day.
const _warmExtra = <_Group, String>{
  _Group.lower: 's_knee_raise',
  _Group.push: 's_band_shoulder',
  _Group.pull: 's_back_rotation',
  _Group.core: 's_back_rotation',
};

const _coolFor = <Muscle, String>{
  Muscle.quads: 's_quad',
  Muscle.hamstrings: 's_hamstring',
  Muscle.glutes: 's_hip_flexor_quad',
  Muscle.calves: 's_calf_bench',
  Muscle.chest: 's_above_head_chest',
  Muscle.shoulders: 's_rear_delt',
  Muscle.triceps: 's_triceps',
  Muscle.lats: 's_kneeling_lat',
  Muscle.upperBack: 's_middle_back',
  Muscle.lowerBack: 's_lower_back',
  Muscle.biceps: 's_back_pec',
  Muscle.core: 's_seated_twist',
};

/// Main muscles of [day], most-worked first (sets count; ties keep slot order).
List<Muscle> rankedMuscles(GymDay day) {
  final score = <Muscle, int>{};
  final order = <Muscle>[];
  for (final s in day.slots) {
    for (final m in s.exercise.primary) {
      if (!score.containsKey(m)) order.add(m);
      score[m] = (score[m] ?? 0) + s.sets;
    }
  }
  order.sort((a, b) => score[b]!.compareTo(score[a]!));
  return order;
}

class GymWarmUp {
  const GymWarmUp._();

  /// 2 min bike + up to 3 moving stretches for the day's groups.
  static List<Move> warmUp(GymDay day) {
    final groups = <_Group>[];
    for (final m in rankedMuscles(day)) {
      final g = _groupOf(m);
      if (!groups.contains(g)) groups.add(g);
    }
    final ids = <String>[for (final g in groups) _warmFor[g]!];
    if (groups.isNotEmpty) ids.insert(1, _warmExtra[groups.first]!);
    final picked = <String>[];
    for (final id in ids) {
      if (!picked.contains(id)) picked.add(id);
      if (picked.length == 3) break;
    }
    return [moveById('stationary_bike'), for (final id in picked) moveById(id)];
  }

  /// Up to 3 held stretches for the muscles worked most.
  static List<Move> coolDown(GymDay day) {
    final picked = <String>[];
    for (final m in rankedMuscles(day)) {
      final id = _coolFor[m]!;
      if (!picked.contains(id)) picked.add(id);
      if (picked.length == 3) break;
    }
    return [for (final id in picked) moveById(id)];
  }

  static int seconds(List<Move> moves) => moves.fold(0, (a, m) => a + m.seconds);

  /// "4 min" rounded up to whole minutes.
  static String minutes(List<Move> moves) => '${(seconds(moves) + 59) ~/ 60} min';
}

/// After a run or interval walk: hips, thighs and calves, about 4 min.
const runnersStretchIds = ['s_runners', 's_quad', 's_hamstring', 's_calf_bench', 's_hip_flexor_quad'];

List<Move> runnersStretch() => [for (final id in runnersStretchIds) moveById(id)];

/// Whether the warm-up and cool-down cards show (both on by default).
class WarmUpPrefs {
  static const warmKey = 'gym_warm_up';
  static const coolKey = 'gym_cool_down';
  static const runKey = 'run_stretch';

  const WarmUpPrefs._();

  static Future<bool> _on(HealthStore store, String key) async {
    try {
      return await store.readSetting(key) != 'off';
    } catch (_) {
      return true;
    }
  }

  static Future<bool> warmOn(HealthStore store) => _on(store, warmKey);
  static Future<bool> coolOn(HealthStore store) => _on(store, coolKey);

  static Future<bool> runOn(HealthStore store) => _on(store, runKey);
  static Future<void> setRun(HealthStore store, bool on) => store.writeSetting(runKey, on ? 'on' : 'off');

  static Future<void> setWarm(HealthStore store, bool on) => store.writeSetting(warmKey, on ? 'on' : 'off');
  static Future<void> setCool(HealthStore store, bool on) => store.writeSetting(coolKey, on ? 'on' : 'off');
}
