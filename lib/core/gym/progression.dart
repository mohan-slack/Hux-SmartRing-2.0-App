/// What to lift next time, and why — HUX's own rules:
///
///  * Double progression for rep ranges: when every set reaches the top
///    of the range, add one load step and start again at the bottom.
///  * Fixed reps (5×5): all sets done → add one step.
///  * Missed reps never add load.
///  * No progress for 3 sessions in a row → 10% lighter for a week, then
///    build back.
///  * Bodyweight: more reps instead of more load.
///
/// Every target carries a one-line reason the user sees.
library;

import 'exercises.dart';
import 'splits.dart';

class SetLog {
  /// kg; null for bodyweight.
  final double? weight;
  final int reps;

  const SetLog(this.weight, this.reps);

  Map<String, Object?> toJson() => {if (weight != null) 'w': weight, 'r': reps};

  static SetLog fromJson(Map<String, Object?> j) => SetLog((j['w'] as num?)?.toDouble(), (j['r'] as num?)?.toInt() ?? 0);
}

class Target {
  /// null = pick a starting weight (first time) or bodyweight.
  final double? weight;
  final int repsLow;
  final int repsHigh;
  final String reason;

  /// This session is a lighter week after a stall.
  final bool deload;

  const Target(this.weight, this.repsLow, this.repsHigh, this.reason, {this.deload = false});
}

String kg(double w) => w == w.roundToDouble() ? '${w.toInt()} kg' : '$w kg';

class Progression {
  const Progression._();

  static const stallSessions = 3;
  static const deloadFactor = 0.9;

  static double _round(double w, double step) => step <= 0 ? w : (w / step).round() * step;

  /// [history]: this exercise's past sessions, oldest first, each a list
  /// of sets.
  static Target next(Slot slot, List<List<SetLog>> history) {
    final ex = slot.exercise;
    final lo = slot.repsLow, hi = slot.repsHigh;
    final bodyweight = ex.equipment == Equipment.bodyweight;

    if (history.isEmpty || history.last.isEmpty) {
      return Target(
        null,
        lo,
        hi,
        bodyweight
            ? 'First time: do what you can with good form, up to $hi.'
            : 'First time: pick a weight you could lift for ${hi + 2} reps, and do $lo–$hi.',
      );
    }

    final last = history.last;
    final weight = bodyweight ? null : last.map((s) => s.weight ?? 0).reduce((a, b) => a > b ? a : b);
    final allTop = last.length >= slot.sets && last.every((s) => s.reps >= hi);
    final anyMissed = last.any((s) => s.reps < lo);

    if (bodyweight) {
      if (allTop) return Target(null, hi, hi + 2, 'You hit $hi on every set: aim for ${hi + 2} this time.');
      return Target(null, lo, hi, 'Add a rep where you can, with good form.');
    }

    // Stall: same top weight and no more total reps for 3 sessions.
    if (history.length >= stallSessions && !allTop) {
      final recent = history.sublist(history.length - stallSessions);
      double top(List<SetLog> s) => s.map((x) => x.weight ?? 0).fold(0, (a, b) => a > b ? a : b);
      int total(List<SetLog> s) => s.fold(0, (a, x) => a + x.reps);
      final sameWeight = recent.every((s) => top(s) == weight);
      final noGain = total(recent.last) <= total(recent.first);
      if (sameWeight && noGain && weight! > 0) {
        final lighter = _round(weight * deloadFactor, ex.step);
        return Target(lighter, lo, hi, 'No progress for $stallSessions sessions: ${kg(lighter)} this week, then build back.',
            deload: true);
      }
    }

    if (allTop) {
      final up = weight! + ex.step;
      return Target(up, lo, hi,
          slot.fixedReps ? 'All $hi-rep sets done: add ${kg(ex.step)}.' : 'You hit $hi reps on every set: add ${kg(ex.step)}, back to $lo reps.');
    }
    if (anyMissed) {
      return Target(weight, lo, hi, 'Fewer than $lo reps last time: same ${kg(weight!)}, aim for $lo or more.');
    }
    return Target(weight, lo, hi, 'Same ${kg(weight!)}: add a rep on any set you can.');
  }

  /// Estimated one-rep max (Epley), for spotting personal bests.
  static double estimatedMax(SetLog s) => s.weight == null ? s.reps.toDouble() : s.weight! * (1 + s.reps / 30);

  /// True when [set] beats every set in [history].
  static bool isBest(SetLog set, List<List<SetLog>> history) {
    if (history.isEmpty || set.reps <= 0) return false;
    final best = history.expand((s) => s).map(estimatedMax).fold<double>(0, (a, b) => a > b ? a : b);
    return best > 0 && estimatedMax(set) > best + 1e-9;
  }
}
