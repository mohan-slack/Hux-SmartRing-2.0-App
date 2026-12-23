/// The Plans shelf: 8 big tiles people already understand (Walking,
/// Yoga, Gym, Home workouts, Running, Mind, Recovery, Journeys). Each
/// opens a short list of named programmes with one line of why.
///
/// Pure Dart: what is on each shelf and where a tap goes. The screens
/// are lib/screens/hubs/plans_hub.dart and plans/shelf_screen.dart.
library;

import '../gym/splits.dart';
import '../profile/feature_catalog.dart';
import 'plan_library.dart';
import 'plan_models.dart';

enum ShelfTile { walking, yoga, gym, homeWorkouts, running, mind, recovery, journeys }

extension ShelfTileInfo on ShelfTile {
  String get label => switch (this) {
        ShelfTile.walking => 'Walking',
        ShelfTile.yoga => 'Yoga',
        ShelfTile.gym => 'Gym',
        ShelfTile.homeWorkouts => 'Home workouts',
        ShelfTile.running => 'Running',
        ShelfTile.mind => 'Mind',
        ShelfTile.recovery => 'Recovery',
        ShelfTile.journeys => 'Journeys',
      };

  /// Counts read "7 walks", "2 programmes".
  String get noun => switch (this) {
        ShelfTile.walking => 'walk',
        _ => 'programme',
      };
}

/// Where a shelf entry opens.
sealed class ShelfTarget {
  const ShelfTarget();
}

/// A guided plan (voice-guided session player).
class PlanTarget extends ShelfTarget {
  final String planId;
  const PlanTarget(this.planId);
}

/// An existing feature screen (nudges, journal, Face check…).
class FeatureTarget extends ShelfTarget {
  final FeatureId id;
  const FeatureTarget(this.id);
}

/// A gym split (guided sessions with progression).
class GymTarget extends ShelfTarget {
  final String splitId;
  const GymTarget(this.splitId);
}

class JourneysTarget extends ShelfTarget {
  const JourneysTarget();
}

class RecoveryTarget extends ShelfTarget {
  const RecoveryTarget();
}

/// Camera-counted reps or a timed hold: 'squat', 'pushUp', 'lunge', 'plank'.
class RepsTarget extends ShelfTarget {
  final String exercise;
  const RepsTarget(this.exercise);
}

/// Mind tools: 'breathing' or 'wisdom'.
class MindTarget extends ShelfTarget {
  final String id;
  const MindTarget(this.id);
}

class ShelfEntry {
  final String id;
  final String name;

  /// One line of why. Quotes what a study found, never a promise.
  final String why;

  /// "6 weeks · 4 a week", "Daily nudge".
  final String meta;
  final ShelfTarget target;

  const ShelfEntry({required this.id, required this.name, required this.why, required this.meta, required this.target});
}

class PlanShelf {
  /// [faceCheck] false hides Face check (it needs an iPhone with Face ID).
  final bool faceCheck;

  /// [recovery] false hides Recovery check-ins (needs Health Records).
  final bool recovery;

  /// [gym] false shows Gym as "Coming soon" (no gym log wired).
  final bool gym;

  const PlanShelf({this.faceCheck = false, this.recovery = true, this.gym = true});

  static String _planMeta(Plan p) => p.id == 'stair_snacks'
      ? '${p.weeks} weeks · 3 a day'
      : p.id == 'wind_down_10'
          ? 'Nightly · ${p.sessions.first.minutes} min'
          : '${p.weeks} weeks · ${p.sessionsPerWeek} a week · ${p.sessions.first.minutes} min';

  static ShelfEntry _plan(String id, String why) {
    final p = planById(id)!;
    return ShelfEntry(id: id, name: p.name, why: why, meta: _planMeta(p), target: PlanTarget(id));
  }

  List<ShelfEntry> entries(ShelfTile tile) => switch (tile) {
        ShelfTile.walking => [
            _plan('interval_walk', 'In a study of 679 adults over 5 months, fitness rose 14% with 3-minute fast/easy rounds.'),
            const ShelfEntry(
              id: 'after_meal_walk',
              name: 'After-meal walk',
              why: 'Light walking after eating lowered blood sugar after meals more than standing, in studies.',
              meta: 'Daily nudge · 2–10 min',
              target: FeatureTarget(FeatureId.walkAfterMeal),
            ),
            const ShelfEntry(
              id: 'daily_steps',
              name: 'Daily steps goal',
              why: 'In large studies, risk of early death fell with steps up to about 8,000–10,000 a day (6,000–8,000 at 60+).',
              meta: 'Every day · rises slowly',
              target: FeatureTarget(FeatureId.nextStepTargets),
            ),
            _plan('brisk_100', 'About 100 steps a minute counts as moderate exercise for most adults.'),
            _plan('morning_sun_walk', 'Morning daylight helps set the body clock that times sleep.'),
            _plan('first_steps', 'For starting from zero: 10 minutes, building to 30.'),
            _plan('stair_snacks', 'Short climbs that fit office and flat life.'),
          ],
        ShelfTile.homeWorkouts => [
            _plan('home_strength_20', 'Body weight only, 3D guide for every move, harder every two weeks.'),
            _plan('core_10', 'Five floor moves, twice through. A mat or bedsheet is enough.'),
            _plan('indoor_cardio_15', 'For rain, heat or bad air. Low-impact first, jumps later.'),
            _plan('band_strength_25', 'One resistance band for back, shoulders and hips. Packs in a drawer.'),
            _plan('pilates_core_15', 'Slow mat Pilates for the middle, harder moves from week 3.'),
            _plan('desk_mobility_8', 'Eight minutes standing at your desk for neck, back and wrists.'),
            const ShelfEntry(
              id: 'reps_squat',
              name: 'Squats, counted',
              why: 'Lean the phone on a wall; the camera counts each squat and says "go a little lower" if needed.',
              meta: 'Camera · any time',
              target: RepsTarget('squat'),
            ),
            const ShelfEntry(
              id: 'reps_pushup',
              name: 'Push-ups, counted',
              why: 'Phone on the floor, side-on. Counts each push-up; reminds you to keep a straight line.',
              meta: 'Camera · any time',
              target: RepsTarget('pushUp'),
            ),
            const ShelfEntry(
              id: 'reps_lunge',
              name: 'Lunges, counted',
              why: 'Counts each lunge from the front knee. Quiet: no jumping.',
              meta: 'Camera · any time',
              target: RepsTarget('lunge'),
            ),
            const ShelfEntry(
              id: 'reps_plank',
              name: 'Plank, timed',
              why: 'The timer runs only while your body is straight.',
              meta: 'Camera · any time',
              target: RepsTarget('plank'),
            ),
            _plan('steady_strong_60', 'Strength and balance at home, based on a programme that cut falls in older adults.'),
            _plan('stair_snacks', 'One to two minutes, about three times a day, no workout clothes.'),
          ],
        ShelfTile.running => [
            _plan('zero_to_5k', 'Walk-run build to 30 minutes of running, three times a week.'),
            _plan('five_to_10k', 'After 5K: two easy runs and one longer run a week, up to about an hour.'),
          ],
        ShelfTile.mind => [
            const ShelfEntry(
              id: 'breathing',
              name: 'Breathe 2 minutes',
              why: 'In for 4, out for 6. Taps on the phone, so your eyes can close.',
              meta: 'Any time · 2 min',
              target: MindTarget('breathing'),
            ),
            const ShelfEntry(
              id: 'wisdom',
              name: 'Daily Wisdom',
              why: 'One verse of the Bhagavad Gita a day, and one small thing to do with it.',
              meta: 'Daily · 2 min',
              target: MindTarget('wisdom'),
            ),
            _plan('wind_down_10', 'Ten quiet minutes before bed: slow breathing and letting the body go.'),
            const ShelfEntry(
              id: 'journal',
              name: 'Journal',
              why: 'A few lines at night, in your own words.',
              meta: 'Daily · 2 min',
              target: FeatureTarget(FeatureId.indianJournal),
            ),
          ],
        ShelfTile.recovery => [
            if (recovery)
              const ShelfEntry(
                id: 'recovery_checkins',
                name: 'Recovery check-ins',
                why: 'The same camera check each week (a joint bend, face balance), compared with week 1.',
                meta: 'Weekly · 2 min',
                target: RecoveryTarget(),
              ),
            if (faceCheck)
              const ShelfEntry(
                id: 'face_check',
                name: 'Face check',
                why: 'A weekly depth scan that shows change in millimetres, not guesses.',
                meta: 'Weekly · 30 sec',
                target: FeatureTarget(FeatureId.faceCheck),
              ),
          ],
        ShelfTile.journeys => const [
            ShelfEntry(
              id: 'journeys',
              name: 'Sleep Reset and Fit in 30',
              why: 'One card a day for 21 or 30 days.',
              meta: '21 or 30 days',
              target: JourneysTarget(),
            ),
          ],
        ShelfTile.gym => [
            if (gym)
              for (final s in gymSplits)
                ShelfEntry(id: s.id, name: s.name, why: s.why, meta: '${s.frequency} · ${s.level}', target: GymTarget(s.id)),
          ],
        ShelfTile.yoga => [
            _plan('morning_yoga_15', 'Quiet standing and floor poses for early mornings, no jumps.'),
            _plan('surya_namaskar', 'Slow sun salutations, building from 3 rounds to 12.'),
            const ShelfEntry(
              id: 'reps_surya',
              name: 'Surya Namaskar, counted',
              why: 'Do your rounds at your own pace; the camera counts each one, standing to floor and back.',
              meta: 'Camera · any time',
              target: RepsTarget('suryaNamaskar'),
            ),
            _plan('desk_yoga_10', 'Ten minutes in your chair for a stiff neck and back.'),
          ],
      };

  /// "7 walks", "1 programme", or "Coming soon".
  String countLabel(ShelfTile tile) {
    if (tile == ShelfTile.journeys) return '2 journeys';
    final n = entries(tile).length;
    if (n == 0) return 'Coming soon';
    return '$n ${tile.noun}${n == 1 ? '' : 's'}';
  }

  bool comingSoon(ShelfTile tile) => entries(tile).isEmpty;
}
