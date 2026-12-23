/// HUX plan library — seven plans, each built on published research or a plain habit, in
/// HUX's own words and progressions (no copied programme content).
///
/// 1. First Steps — gentle build to a 30-minute walk (WHO: 150 min/week).
/// 2. Brisk 100 — walk at ~100 steps/min, the moderate-intensity cadence
///    from the CADENCE-Adults studies (Tudor-Locke; ~130/min = vigorous).
/// 3. Japanese Interval Walk — 3 min fast / 3 min slow ×5, ≥4 days/week
///    (Nose & Masuki, Shinshu University; fitness gains vs steady walking).
/// 4. Zero to 5K — 9-week walk-run build to 30 minutes of running,
///    3 sessions/week (the structure popularised by the NHS Couch to 5K).
/// 5. Stair Snacks — 1–2 minute vigorous bursts, ~3 a day (VILPA,
///    Stamatakis et al. 2022, Nature Medicine, 25,241 non-exercisers).
/// 6. Steady & Strong 60+ — strength, balance and walking, 3×/week,
///    inspired by the Otago programme (fewer falls in older adults).
/// 7. Morning Sun Walk — 15 minutes outside soon after waking (daylight
///    and the body clock; no number claimed).
library;

import 'plan_models.dart';

const _m = 60;

Segment _wu([int min = 5]) => Segment(SegmentKind.warmup, min * _m);
Segment _cd([int min = 5]) => Segment(SegmentKind.cooldown, min * _m);

List<Session> _weekly(int weeks, int perWeek, List<Segment> Function(int week) build) => [
      for (var w = 1; w <= weeks; w++)
        for (var d = 1; d <= perWeek; d++) Session(week: w, day: d, segments: build(w)),
    ];

final _firstSteps = Plan(
  id: 'first_steps',
  name: 'First Steps',
  tagline: 'From 10 minutes to a confident 30-minute walk in 6 weeks',
  evidence: 'WHO recommends at least 150 minutes of moderate activity a week. '
      'Five 30-minute walks gets you there — this plan builds up to it gently.',
  level: PlanLevel.gentle,
  weeks: 6,
  sessionsPerWeek: 5,
  sessions: _weekly(6, 5, (w) {
    const mins = [10, 15, 20, 25, 30, 30];
    if (w < 6) return [Segment(SegmentKind.walk, mins[w - 1] * _m)];
    return [_wu(), const Segment(SegmentKind.brisk, 20 * _m), _cd()];
  }),
);

final _brisk100 = Plan(
  id: 'brisk_100',
  name: 'Brisk 100',
  tagline: 'Walk at about 100 steps a minute — real exercise, no gym',
  evidence: 'Studies (CADENCE-Adults, Tudor-Locke) found ~100 steps per minute is '
      'moderate-intensity exercise for most adults, and ~130 is vigorous. '
      'Check yourself: count steps for 15 seconds — 25 or more means you\'re there.',
  level: PlanLevel.beginner,
  weeks: 6,
  sessionsPerWeek: 4,
  sessions: _weekly(6, 4, (w) {
    const brisk = [10, 15, 20, 25, 30, 30];
    return [_wu(3), Segment(SegmentKind.brisk, brisk[w - 1] * _m), _cd(3)];
  }),
);

final _intervalWalk = Plan(
  id: 'interval_walk',
  name: 'Japanese Interval Walk',
  tagline: '3 minutes fast, 3 minutes easy — fitter in weeks',
  evidence: 'Developed at Shinshu University (Nose & Masuki): alternating 3 minutes of '
      'fast walking (breathing hard, talking is difficult) with 3 minutes of easy '
      'walking, 5 rounds, 4+ days a week. In studies it improved fitness, leg '
      'strength and blood pressure more than steady walking.',
  level: PlanLevel.intermediate,
  weeks: 8,
  sessionsPerWeek: 4,
  needsReadinessCheck: true,
  sessions: _weekly(8, 4, (w) {
    final sets = w == 1 ? 3 : (w == 2 ? 4 : 5);
    return [
      _wu(3),
      for (var i = 0; i < sets; i++) ...[
        const Segment(SegmentKind.fast, 3 * _m),
        const Segment(SegmentKind.slow, 3 * _m),
      ],
      _cd(3),
    ];
  }),
);

final _zeroTo5k = Plan(
  id: 'zero_to_5k',
  name: 'Zero to 5K',
  tagline: 'From walking to 30 minutes of running in 9 weeks',
  evidence: 'Walk-run plans like the NHS Couch to 5K have helped millions start '
      'running: 3 sessions a week with rest days between, running a little longer '
      'each week. HUX\'s version adds a 5-minute warm-up and cool-down walk.',
  level: PlanLevel.advanced,
  weeks: 9,
  sessionsPerWeek: 3,
  needsReadinessCheck: true,
  sessions: _weekly(9, 3, (w) {
    // (run seconds, walk seconds, repeats) per week.
    const table = [
      (60, 90, 8),
      (90, 120, 6),
      (120, 90, 6),
      (180, 90, 5),
      (300, 180, 3),
      (480, 120, 3),
      (720, 120, 2),
      (1500, 0, 1),
      (1800, 0, 1),
    ];
    final (run, walk, reps) = table[w - 1];
    return [
      _wu(),
      for (var i = 0; i < reps; i++) ...[
        Segment(SegmentKind.run, run),
        if (walk > 0 && i < reps - 1) Segment(SegmentKind.walk, walk),
      ],
      _cd(),
    ];
  }),
);

final _fiveTo10k = Plan(
  id: 'five_to_10k',
  name: '5K to 10K',
  tagline: 'From 30 minutes of running to about an hour in 8 weeks',
  evidence: 'For after Zero to 5K. Three runs a week: two easy runs and one longer run that '
      'grows a little each week, with every third or fourth week easier so the body can '
      'catch up. Almost all of it at talking pace: if you can\'t speak in sentences, slow down.',
  level: PlanLevel.advanced,
  weeks: 8,
  sessionsPerWeek: 3,
  needsReadinessCheck: true,
  sessions: [
    for (var w = 1; w <= 8; w++)
      for (var d = 1; d <= 3; d++)
        Session(week: w, day: d, segments: [
          _wu(),
          Segment(SegmentKind.run, (d == 3 ? _fiveTo10kLong[w - 1] : _fiveTo10kEasy[w - 1]) * _m),
          _cd(),
        ]),
  ],
);

/// Minutes of easy running per week (days 1–2), and the long run (day 3).
/// Weeks 4 and 7 step back.
const _fiveTo10kEasy = [30, 30, 35, 30, 35, 40, 35, 40];
const _fiveTo10kLong = [35, 40, 45, 35, 50, 55, 45, 60];

/// Plans where the main blocks are running (heat, air and repeat-week
/// rules treat them as runs, not walks).
const runPlanIds = {'zero_to_5k', 'five_to_10k'};

Segment _pose(int seconds, String instruction) => Segment(SegmentKind.exercise, seconds, instruction: instruction);

/// Plans made of yoga poses and breathing (the player says "Pose").
const yogaPlanIds = {'morning_yoga_15', 'surya_namaskar', 'desk_yoga_10'};

const _yogaSafety = 'Move slowly and only as far as is comfortable; never into pain. '
    'If you are pregnant, have high blood pressure, glaucoma, a back or neck problem, or '
    'had recent surgery, check with your doctor first. Stop if you feel dizzy.';

final _morningYoga = Plan(
  id: 'morning_yoga_15',
  name: 'Morning Yoga 15',
  tagline: 'Quiet standing and floor poses, 15 minutes, no jumps',
  evidence: 'Gentle hatha yoga: standing poses, a few floor stretches and slow breathing. '
      'Reviews of studies suggest regular yoga can ease back stiffness and help people feel '
      'calmer and sleep a little better. HUX makes no number claims for it. Works in a saree '
      'or kurta, on a mat or a folded bedsheet.',
  level: PlanLevel.gentle,
  weeks: 4,
  sessionsPerWeek: 5,
  safetyNote: _yogaSafety,
  sessions: _weekly(4, 5, (w) {
    final hold = w <= 2 ? 45 : 60;
    return [
      _pose(60, 'Tadasana: stand tall, feet together, arms by your sides. Breathe in and out slowly through your nose.'),
      _pose(hold, 'Urdhva Hastasana: breathe in and raise both arms overhead, palms facing. Stretch up gently.'),
      _pose(hold, 'Vrikshasana, right leg: place your left foot on your right calf or thigh, never the knee. Hold a wall if needed.'),
      _pose(hold, 'Vrikshasana, left leg: now the right foot on your left calf or thigh. Keep breathing.'),
      _pose(hold, 'Trikonasana, right side: feet wide, slide your right hand down your right leg, left arm up.'),
      _pose(hold, 'Trikonasana, left side: slide your left hand down your left leg, right arm up.'),
      _pose(90, 'Cat and cow, on hands and knees: breathe in and let the belly drop, breathe out and round the back. Slowly.'),
      _pose(60, 'Balasana, child\'s pose: sit back on your heels, forehead down, arms resting. Breathe.'),
      _pose(hold, 'Bhujangasana, cobra: lie on your front, hands under shoulders, lift the chest a little. Elbows soft.'),
      _pose(60, 'Balasana again: rest back on your heels.'),
      _pose(w <= 2 ? 180 : 240,
          'Anulom Vilom: sit comfortably. Breathe in through the left nostril, out through the right, then back. Slow and easy.'),
      _pose(180, 'Shavasana: lie on your back, arms loose, eyes closed. Just breathe.'),
    ];
  }),
);

final _suryaNamaskar = Plan(
  id: 'surya_namaskar',
  name: 'Surya Namaskar',
  tagline: 'Slow sun salutations, from 3 rounds to 12 in 6 weeks',
  evidence: 'Surya Namaskar links 12 positions, one breath each. Done slowly it warms the whole '
      'body and builds strength and flexibility. HUX builds the rounds up week by week and keeps '
      'the pace slow, about a minute a round. No number claims.',
  level: PlanLevel.beginner,
  weeks: 6,
  sessionsPerWeek: 4,
  needsReadinessCheck: true,
  safetyNote: _yogaSafety,
  sessions: _weekly(6, 4, (w) {
    const rounds = [3, 4, 6, 8, 10, 12];
    final n = rounds[w - 1];
    return [
      _pose(60, 'Get ready: stand at the front of your mat, feet together, palms together at your chest. Breathe.'),
      for (var i = 1; i <= n; i++)
        _pose(70, 'Round $i of $n: Surya Namaskar, one breath for each position. Slow and steady.'),
      _pose(120, 'Shavasana: lie on your back and rest. Let your breathing settle.'),
    ];
  }),
);

final _deskYoga = Plan(
  id: 'desk_yoga_10',
  name: 'Desk Yoga 10',
  tagline: 'Ten minutes in your chair for a stiff neck and back',
  evidence: 'Chair-based stretches for people who sit all day: neck, shoulders, back and wrists, '
      'with slow breathing. No mat, no changing clothes, quiet enough for an office.',
  level: PlanLevel.gentle,
  weeks: 4,
  sessionsPerWeek: 5,
  safetyNote: _yogaSafety,
  sessions: _weekly(4, 5, (w) => [
        _pose(60, 'Sit tall, feet flat, hands on your thighs. Breathe in for 4, out for 6.'),
        _pose(40, 'Neck: slowly tip your right ear towards your right shoulder. Hold, then the left side.'),
        _pose(40, 'Shoulder rolls: lift your shoulders up, back and down. Slowly, ten times.'),
        _pose(45, 'Seated twist, right: hold the back of the chair and turn your chest to the right. Breathe.'),
        _pose(45, 'Seated twist, left: turn your chest to the left.'),
        _pose(45, 'Seated cat-cow: breathe in and lift the chest, breathe out and round the back.'),
        _pose(40, 'Wrists: arm out, palm up, gently pull the fingers back with the other hand. Then the other arm.'),
        _pose(45, 'Seated forward fold: feet wide, let your chest rest towards your knees, head heavy.'),
        _pose(60, 'Close your eyes. Breathe in for 4, out for 6, ten times.'),
      ]),
);

/// Calm, guided plans in the Mind tile (the player says "Wind-down");
/// they never become Today's training session.
const mindPlanIds = {'wind_down_10'};

final _windDown = Plan(
  id: 'wind_down_10',
  name: 'Wind-down 10',
  tagline: 'Ten quiet minutes before bed: breathing and letting the body go',
  evidence: 'A short routine before bed: dim lights, slow breathing (in for 4, out for 6) and '
      'relaxing the body part by part. A regular wind-down helps many people fall asleep more '
      'easily. HUX makes no number claims for it.',
  level: PlanLevel.gentle,
  weeks: 4,
  sessionsPerWeek: 7,
  sessions: _weekly(4, 7, (w) => [
        _pose(60, 'Dim the lights. After this, put your phone face down. Sit or lie comfortably.'),
        _pose(120, 'Breathe in for 4, out for 6. Let each breath out be a little slower than the last.'),
        _pose(120, 'Relax from the top: forehead, jaw, shoulders, arms, hands. Let each part go heavy.'),
        _pose(120, 'Now the lower body: belly, hips, legs, feet. Heavy and warm.'),
        _pose(60, 'Think of one good thing from today, however small.'),
        _pose(120, 'Keep breathing slowly. When you are ready, sleep.'),
      ]),
);

final _stairSnacks = Plan(
  id: 'stair_snacks',
  name: 'Stair Snacks',
  tagline: '1–2 minute bursts, about 3 a day — no workout clothes needed',
  evidence: 'A 2022 Nature Medicine study (Stamatakis et al., 25,241 adults who '
      'didn\'t exercise) linked about three 1–2 minute bursts of vigorous daily '
      'activity — climbing stairs fast, brisk uphill walking, carrying heavy bags — '
      'with markedly lower risk of early death. Each session here is one snack; '
      'aim for three spread across the day.',
  level: PlanLevel.intermediate,
  weeks: 4,
  sessionsPerWeek: 21,
  needsReadinessCheck: true,
  sessions: _weekly(4, 21, (w) => [Segment(SegmentKind.snack, w <= 2 ? 60 : 90)]),
);

final _steadyStrong = Plan(
  id: 'steady_strong_60',
  name: 'Steady & Strong 60+',
  tagline: 'Strength, balance and walking for steadier legs',
  evidence: 'Inspired by the Otago programme for older adults, where home strength '
      'and balance exercises with regular walking reduced falls by about a third. '
      'Always keep a sturdy chair or kitchen counter within reach.',
  level: PlanLevel.gentle,
  weeks: 8,
  sessionsPerWeek: 3,
  safetyNote: 'Hold a chair or counter for every balance exercise. If you have had '
      'a fall, dizziness, or joint surgery, check with your doctor or physiotherapist first.',
  sessions: _weekly(8, 3, (w) {
    const walkMins = [10, 10, 15, 15, 20, 20, 25, 30];
    return [
      const Segment(SegmentKind.exercise, 60,
          instruction: 'Sit to stand: from a chair, stand up slowly and sit back down. Repeat 5 to 10 times.'),
      const Segment(SegmentKind.exercise, 60,
          instruction: 'Heel raises: holding the chair, rise onto your toes, then lower slowly. Repeat 10 times.'),
      const Segment(SegmentKind.exercise, 60,
          instruction: 'One-leg stand: holding the counter, stand on one leg for 10 seconds, then the other. Repeat.'),
      const Segment(SegmentKind.exercise, 60,
          instruction: 'Heel-to-toe walk: along a wall, place one heel right in front of the other toes, 10 steps.'),
      Segment(SegmentKind.walk, walkMins[w - 1] * _m),
    ];
  }),
);

final _morningSun = Plan(
  id: 'morning_sun_walk',
  name: 'Morning Sun Walk',
  tagline: '15 minutes outside within an hour of waking',
  evidence: 'Morning daylight is the strongest signal that sets the body clock, which times '
      'when you feel sleepy at night. HUX makes no number claim for this one: it is an '
      'easy walk, outdoors, early.',
  level: PlanLevel.gentle,
  weeks: 4,
  sessionsPerWeek: 5,
  sessions: _weekly(4, 5, (w) => [const Segment(SegmentKind.walk, 15 * _m)]),
);

// ---- Home workouts with 3D clips (no equipment) ----

/// One timed move with its clip.
Segment _move(String clipId, String name, int seconds, String how) =>
    Segment(SegmentKind.exercise, seconds, instruction: how, name: name, clipId: clipId);

/// A short rest that says what is next.
Segment _rest(int seconds, String next) =>
    Segment(SegmentKind.exercise, seconds, instruction: 'Breathe and shake out. Next: $next.', name: 'Rest');

/// Moves, each followed by a rest (none after the last).
List<Segment> _circuit(List<Segment> moves, int rest) => [
      for (var i = 0; i < moves.length; i++) ...[
        moves[i],
        if (i < moves.length - 1) _rest(rest, moves[i + 1].name ?? 'the next move'),
      ],
    ];

List<Segment> _homeWarmUp() => [
      _move('s_hip_circles', 'Hip circles', 40, 'Hands on hips, slow big circles, change direction halfway.'),
      _move('s_knee_raise', 'Knee raises', 40, 'Lift one knee to your chest, hug it briefly, switch legs.'),
      _move('s_dynamic_chest', 'Arm swings', 40, 'Swing your arms open and across your chest, a little wider each time.'),
    ];

List<Segment> _homeCoolDown() => [
      _move('s_quad', 'Quad stretch', 40, 'Hold one foot behind you, knees together, stand tall. Switch at halfway.'),
      _move('s_hamstring', 'Hamstring stretch', 40, 'Heel forward, leg straight, hinge at the hips. Switch at halfway.'),
      _move('s_above_head_chest', 'Chest stretch', 40, 'Hands behind your head, elbows back, chest up.'),
    ];

const _homeSafety = 'Move within a comfortable range and keep breathing. Stop if you feel pain, '
    'dizziness or chest discomfort. If you have a heart, joint or back condition, are pregnant, '
    'or had recent surgery, check with your doctor first.';

final _homeStrength = Plan(
  id: 'home_strength_20',
  name: 'Home Strength 20',
  tagline: 'No equipment, about 20 minutes, three levels over 6 weeks',
  evidence: 'WHO advises muscle-strengthening activity on 2 or more days a week for adults. '
      'This plan uses your body weight only: squats, push-ups, lunges, bridges and planks, '
      'getting a little harder every two weeks. Quiet enough for a flat, no jumping.',
  level: PlanLevel.beginner,
  weeks: 6,
  sessionsPerWeek: 3,
  safetyNote: _homeSafety,
  sessions: _weekly(6, 3, (w) {
    final level = (w + 1) ~/ 2; // 1,1,2,2,3,3
    final work = level == 1 ? 40 : 45;
    final rounds = level == 3 ? 3 : 2;
    final round = _circuit([
      _move('bodyweight_squat', 'Squats', work, 'Feet shoulder-width, sit back and down, knees follow your toes, stand tall.'),
      level == 1
          ? _move('incline_push_up', 'Incline push-ups', work, 'Hands on a sturdy table or wall, body straight, lower your chest, push back.')
          : _move('push_up', 'Push-ups', work, 'Body in one straight line. On your knees is fine. Lower, then push away.'),
      _move('db_lunge', 'Lunges', work, 'No weights needed. Long step, back knee towards the floor, push back up. Switch legs each time.'),
      _move('glute_bridge', 'Glute bridge', work, 'Lie on your back, knees bent, push through your heels and lift your hips. Squeeze, lower slowly.'),
      _move('side_plank', 'Side plank', work, 'On your elbow, hips lifted, body straight. Switch sides at halfway. Knees down is fine.'),
      _move('plank', 'Plank', level == 1 ? 30 : 45, 'Elbows under shoulders, body straight from head to heels. Breathe.'),
    ], 20);
    return [
      ..._homeWarmUp(),
      for (var r = 1; r <= rounds; r++) ...[
        ...round,
        if (r < rounds) Segment(SegmentKind.exercise, 60, name: 'Rest', instruction: 'Round $r of $rounds done. Sip water. Round ${r + 1} next.'),
      ],
      ..._homeCoolDown(),
    ];
  }),
);

final _core10 = Plan(
  id: 'core_10',
  name: 'Core 10',
  tagline: 'Ten minutes on the floor for a stronger middle',
  evidence: 'Five core moves, twice through. A strong trunk supports posture and everyday '
      'lifting and carrying. HUX makes no number claims for it. A mat or a folded bedsheet is enough.',
  level: PlanLevel.beginner,
  weeks: 4,
  sessionsPerWeek: 3,
  safetyNote: _homeSafety,
  sessions: _weekly(4, 3, (w) {
    final work = w <= 2 ? 40 : 45;
    final rest = w <= 2 ? 20 : 15;
    final moves = [
      w <= 2
          ? _move('crunch', 'Crunches', work, 'Knees bent, hands by your ears, lift your shoulders a little. Chin off your chest.')
          : _move('reverse_crunch', 'Reverse crunches', work, 'Knees bent and lifted, roll your hips up off the floor, lower slowly.'),
      _move('lying_leg_raise', 'Leg raises', work, 'Lie flat, lower back pressed down, raise and lower your legs slowly. Bend your knees to make it easier.'),
      _move('bicycle_crunch', 'Bicycle crunches', work, 'Elbow towards the opposite knee, slow and controlled, other leg long.'),
      _move('side_plank', 'Side plank', work, 'On your elbow, hips lifted. Switch sides at halfway.'),
      _move('plank', 'Plank', work, 'Elbows under shoulders, body straight. Breathe.'),
    ];
    return [
      _move('s_side_bend', 'Side bends', 30, 'Reach one arm over your head and lean, then the other side.'),
      ..._circuit(moves, rest),
      Segment(SegmentKind.exercise, 40, name: 'Rest', instruction: 'Halfway. Round 2 next: ${moves.first.name}.'),
      ..._circuit(moves, rest),
      _move('s_seated_twist', 'Seated twist', 40, 'Sit tall, turn towards one knee, then the other side.'),
    ];
  }),
);

final _indoorCardio = Plan(
  id: 'indoor_cardio_15',
  name: 'Indoor Cardio 15',
  tagline: 'For rain, heat or bad air: 15 minutes indoors',
  evidence: 'WHO counts vigorous activity at double: 75 minutes a week equals 150 of moderate. '
      'Short indoor rounds keep you moving when it is too wet, hot or smoky to walk outside. '
      'Weeks 1–2 are low-impact (no jumping); weeks 3–4 add jumps if your knees and neighbours allow.',
  level: PlanLevel.beginner,
  weeks: 4,
  sessionsPerWeek: 3,
  needsReadinessCheck: true,
  safetyNote: '$_homeSafety Keep water nearby and a fan on if the room is warm.',
  sessions: _weekly(4, 3, (w) {
    final low = w <= 2;
    final moves = [
      _move('jumping_jack', low ? 'Step jacks' : 'Jumping jacks', 30,
          low ? 'Step one foot out as your arms go up, step back in. Then the other side.' : 'Light and springy on the balls of your feet.'),
      _move('running', 'Run in place', 30, low ? 'March fast, knees up, arms pumping.' : 'Jog on the spot, knees up, land softly.'),
      _move('bodyweight_squat', 'Squats', 30, 'Sit back and down, stand tall. Steady pace.'),
      low
          ? _move('step_up', 'Step-ups', 30, 'On a stair or sturdy step: up with one foot, then the other, down the same way. No jump.')
          : _move('burpee', 'Burpees', 30, 'Squat, hands down, step or jump back, step in, stand. Go at your own pace.'),
    ];
    return [
      _move('s_hip_circles', 'Hip circles', 40, 'Hands on hips, slow big circles.'),
      _move('s_knee_raise', 'Knee raises', 40, 'Lift one knee at a time, easy pace.'),
      for (var r = 1; r <= 4; r++) ...[
        ..._circuit(moves, 15),
        if (r < 4) Segment(SegmentKind.exercise, 45, name: 'Rest', instruction: 'Round $r of 4 done. Walk around, breathe.'),
      ],
      _move('s_quad', 'Quad stretch', 40, 'Hold one foot behind you, stand tall. Switch at halfway.'),
      _move('s_calf_bench', 'Calf stretch', 40, 'Ball of the foot on a step, heel down. Switch at halfway.'),
    ];
  }),
);

final _bandStrength = Plan(
  id: 'band_strength_25',
  name: 'Band Strength 25',
  tagline: 'One resistance band, whole body, about 25 minutes',
  evidence: 'WHO advises muscle-strengthening activity on 2 or more days a week. A resistance '
      'band adds load that body weight alone cannot, for back, shoulders and hips, and packs '
      'into a drawer. A door anchor helps for the pulldown.',
  level: PlanLevel.beginner,
  weeks: 6,
  sessionsPerWeek: 3,
  safetyNote: '$_homeSafety Check the band for nicks before each session and anchor it firmly; '
      'a snapping band can hurt your eyes.',
  sessions: _weekly(6, 3, (w) {
    final work = w <= 2 ? 40 : w <= 4 ? 45 : 50;
    final moves = [
      _move('bodyweight_squat', 'Squats', work, 'Feet shoulder-width, sit back and down, stand tall.'),
      _move('band_row', 'Band row', work, 'Sit tall, band around your feet, pull your elbows back, squeeze your shoulder blades.'),
      _move('push_up', 'Push-ups', work, 'Body straight; knees down or hands on a table is fine.'),
      _move('band_pulldown', 'Band pulldown', work, 'Band anchored high. Pull your elbow down to your side, slowly back up. Switch arms at halfway.'),
      _move('band_hip_extension', 'Band kickback', work, 'Band around the ankle, hold a chair, push the leg straight back. Switch legs at halfway.'),
      _move('band_pushdown', 'Band pushdown', work, 'Band anchored high, elbows at your sides, push your hands down until the arms are straight.'),
      _move('band_rear_delt_raise', 'Band rear raise', work, 'Lean forward a little, arms slightly bent, pull the band apart to the sides.'),
      _move('band_hip_abduction', 'Band side steps', work, 'Band above the knees, small steps to the side, knees pushing out. Then back the other way.'),
    ];
    return [
      ..._homeWarmUp(),
      _move('s_band_shoulder', 'Shoulder pass-throughs', 40, 'Band held wide, lift it over your head and back, arms straight.'),
      ..._circuit(moves, 20),
      const Segment(SegmentKind.exercise, 60, name: 'Rest', instruction: 'Round 1 done. Sip water. Round 2 next: Squats.'),
      ..._circuit(moves, 20),
      ..._homeCoolDown(),
    ];
  }),
);

final _pilatesCore = Plan(
  id: 'pilates_core_15',
  name: 'Pilates Core 15',
  tagline: 'Slow, controlled floor work for the middle, 15 minutes',
  evidence: 'Mat Pilates moves done slowly with steady breathing, for posture and trunk control. '
      'The harder moves (jackknife, corkscrew) come in from week 3. HUX makes no number claims. '
      'A mat or folded bedsheet is enough.',
  level: PlanLevel.beginner,
  weeks: 4,
  sessionsPerWeek: 3,
  safetyNote: _homeSafety,
  sessions: _weekly(4, 3, (w) {
    final early = w <= 2;
    final moves = [
      _move('pilates_hundred', 'The Hundred', 45, 'Lie back, head and shoulders lifted, legs up. Pump your arms: breathe in for 5, out for 5.'),
      _move('scissor_kick', 'Scissor kicks', 40, 'Lower back pressed down, legs long, small kicks up and down. Bend your knees to make it easier.'),
      _move('reverse_crunch', 'Reverse crunches', 40, 'Knees bent and lifted, curl your hips off the floor, lower slowly.'),
      early
          ? _move('crunch', 'Crunches', 40, 'Knees bent, lift your shoulders a little, breathe out on the way up.')
          : _move('jackknife', 'Jackknife', 40, 'Arms and legs long, lift both to meet above your middle, lower with control.'),
      early
          ? _move('glute_bridge', 'Bridge', 40, 'Knees bent, push through your heels and lift your hips, one bone at a time down.')
          : _move('corkscrew', 'Corkscrew', 40, 'Legs up together, draw small circles with them, lower back stays down.'),
      _move('plank', 'Plank', 40, 'Elbows under shoulders, body straight. Breathe.'),
    ];
    return [
      _move('s_side_bend', 'Side bends', 30, 'Reach one arm over your head and lean, then the other side.'),
      ..._circuit(moves, 20),
      const Segment(SegmentKind.exercise, 45, name: 'Rest', instruction: 'Halfway. Round 2 next: The Hundred.'),
      ..._circuit(moves, 20),
      _move('s_seated_twist', 'Seated twist', 40, 'Sit tall, turn towards one knee, then the other side.'),
      _move('s_lower_back', 'Lower back stretch', 40, 'Seated, lean forward slowly over your legs, breathe out as you go.'),
    ];
  }),
);

final _deskMobility = Plan(
  id: 'desk_mobility_8',
  name: 'Desk Mobility 8',
  tagline: 'Eight minutes standing at your desk: neck, back, wrists, hips',
  evidence: 'Short movement breaks help people who sit for long hours feel less stiff. '
      'No mat, no changing clothes. Pairs with Desk Yoga 10 on other days. No number claims.',
  level: PlanLevel.gentle,
  weeks: 4,
  sessionsPerWeek: 5,
  safetyNote: 'Move gently and never into pain. If you have a neck or back problem, check with your doctor first.',
  sessions: _weekly(4, 5, (w) => [
        _move('s_neck_side', 'Neck side stretch', 60, 'Tip your right ear towards your right shoulder, hold, then the left. Shoulders down.'),
        _move('s_chin_to_chest', 'Chin to chest', 60, 'Let your head drop forward slowly, hands resting on the back of your head. Breathe.'),
        _move('s_wrist_circles', 'Wrist circles', 60, 'Hands loose, circle your wrists both ways. Then gently pull each hand back.'),
        _move('s_above_head_chest', 'Chest opener', 60, 'Hands behind your head, elbows back, chest up. Breathe in.'),
        _move('s_back_rotation', 'Standing twists', 60, 'Feet planted, turn your upper body side to side, hips still.'),
        _move('s_side_bend', 'Side bends', 60, 'Reach one arm over your head and lean, then the other side.'),
        _move('s_middle_back', 'Upper back stretch', 60, 'Arms forward, hands together, round your upper back and push away.'),
        _move('s_hip_flexor_quad', 'Hip flexor stretch', 60, 'Step one foot back, squeeze that glute, shift forward gently. Switch at halfway.'),
      ]),
);

/// Home workouts built from timed moves with 3D clips.
const homePlanIds = {'home_strength_20', 'core_10', 'indoor_cardio_15', 'band_strength_25', 'pilates_core_15', 'desk_mobility_8'};

/// Short breaks that never become Today's training session.
const notTodayPlanIds = {...mindPlanIds, 'desk_mobility_8'};

final planLibrary = <Plan>[
  _firstSteps,
  _brisk100,
  _intervalWalk,
  _morningSun,
  _stairSnacks,
  _steadyStrong,
  _zeroTo5k,
  _fiveTo10k,
  _morningYoga,
  _suryaNamaskar,
  _deskYoga,
  _windDown,
  _homeStrength,
  _core10,
  _indoorCardio,
  _bandStrength,
  _pilatesCore,
  _deskMobility,
];

Plan? planById(String id) {
  for (final p in planLibrary) {
    if (p.id == id) return p;
  }
  return null;
}

/// Plans that fit the user's onboarding answers, best first.
List<String> recommendedPlanIds({required bool elder, required bool fitGoal, required bool weightOrSugar, required bool desk}) {
  final ids = <String>[];
  void add(String id) {
    if (!ids.contains(id)) ids.add(id);
  }

  if (elder) {
    add('steady_strong_60');
    add('first_steps');
  }
  if (fitGoal) {
    add('interval_walk');
    add('zero_to_5k');
  }
  if (weightOrSugar) {
    add('brisk_100');
    add('first_steps');
  }
  if (desk) add('stair_snacks');
  if (ids.isEmpty) {
    add('first_steps');
    add('brisk_100');
  }
  return ids;
}
