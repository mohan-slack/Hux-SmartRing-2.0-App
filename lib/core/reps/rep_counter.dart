/// Camera rep counting from the phone's 33-point body tracking. Pure Dart.
///
/// How it counts: one joint angle per exercise (knee for squats and
/// lunges, elbow for push-ups), smoothed, with two thresholds. A rep is
/// counted when the angle goes below the "down" line and comes back above
/// the "up" line, no faster than [RepCounter.minRepTime]. Frames where the
/// joints aren't clearly seen are skipped, never guessed.
///
/// Honesty rule (plan doc, "Validation before launch"): until the
/// 30-person test shows the count matches a hand count 9 in 10 reps,
/// totals are saved and shown as "about N".
///
/// Privacy: points come from frames that stay in memory; nothing is
/// recorded, saved or sent.
library;

import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui';

import '../storage/health_store.dart';
import '../vault/mirror_anchors.dart' show BodyPoint;
import '../vault/recovery.dart' show RecoveryMath;

enum RepExercise { squat, pushUp, lunge, plank, suryaNamaskar }

extension RepExerciseInfo on RepExercise {
  /// The 3D clip shown before counting (tool/media/clip_sources.json); null = none.
  String? get clipId => switch (this) {
        RepExercise.squat => 'bodyweight_squat',
        RepExercise.pushUp => 'push_up',
        RepExercise.lunge => 'db_lunge',
        RepExercise.plank => 'plank',
        RepExercise.suryaNamaskar => null,
      };

  String get label => switch (this) {
        RepExercise.squat => 'Squats',
        RepExercise.pushUp => 'Push-ups',
        RepExercise.lunge => 'Lunges',
        RepExercise.plank => 'Plank hold',
        RepExercise.suryaNamaskar => 'Surya Namaskar',
      };

  /// How to place the phone.
  String get setup => switch (this) {
        RepExercise.squat || RepExercise.lunge =>
          'Lean the phone against a wall at hip height, 2 to 3 metres away. Stand side-on so your whole body shows.',
        RepExercise.suryaNamaskar =>
          'Phone on a low shelf or the floor, 2.5 to 3 metres away, side-on, so it sees you standing and lying down.',
        RepExercise.pushUp || RepExercise.plank =>
          'Put the phone on the floor, 1.5 to 2 metres away, side-on to you, so your whole body shows.',
      };

  /// A hold (timer) rather than reps.
  bool get isHold => this == RepExercise.plank;
}

/// Gym exercises the camera can count (side-on, whole body in view).
RepExercise? repExerciseFor(String gymExerciseId) => switch (gymExerciseId) {
      'bodyweight_squat' || 'goblet_squat' || 'back_squat' => RepExercise.squat,
      'db_lunge' => RepExercise.lunge,
      'push_up' => RepExercise.pushUp,
      'plank' => RepExercise.plank,
      _ => null,
    };

/// One counted set: reps, or seconds for a hold.
typedef RepResult = ({RepExercise exercise, int count, String summary});

enum Posture { standing, between, floor }

/// One correction, spoken at most once per few reps.
enum FormCue { goLower, straightBody, stepIntoView }

extension FormCueText on FormCue {
  String get text => switch (this) {
        FormCue.goLower => 'Go a little lower',
        FormCue.straightBody => 'Keep your body in a straight line',
        FormCue.stepIntoView => 'Step back so your whole body is in view',
      };
}

class RepCounter {
  final RepExercise exercise;

  /// Two reps closer than this are jitter, not reps.
  static const minRepTime = Duration(milliseconds: 600);

  /// Joints seen less surely than this are ignored.
  static const minLikelihood = 0.6;

  /// Smoothing: share of the new frame in the running angle.
  static const smoothing = 0.4;

  RepCounter(this.exercise);

  int _reps = 0;
  bool _down = false;
  double? _angle;
  double _deepest = 180;
  DateTime? _lastRep;
  int _partial = 0;
  int _missing = 0;

  // Holds.
  Duration _held = Duration.zero;
  DateTime? _holdFrom;
  DateTime? _lastFrame;
  bool _sagCued = false;

  int get reps => _reps;
  Duration get held => _held + (_holdFrom != null && _lastFrame != null ? _lastFrame!.difference(_holdFrom!) : Duration.zero);
  bool get holding => _holdFrom != null;

  /// The smoothed angle now (for the screen), or null when unseen.
  double? get angle => _angle;

  (double up, double down) get _lines => switch (exercise) {
        RepExercise.squat => (160, 110),
        RepExercise.lunge => (160, 110),
        RepExercise.pushUp => (150, 100),
        RepExercise.plank || RepExercise.suryaNamaskar => (0, 0),
      };

  /// A rep that turned back above this didn't go deep enough.
  double get _partialAbove => _lines.$2 + 20;

  static Offset? _p(Map<String, BodyPoint> pts, String name) {
    final q = pts[name];
    return q == null || q.likelihood < minLikelihood ? null : q.at;
  }

  /// The angle used for [exercise] from one frame, or null.
  static double? angleFor(RepExercise e, Map<String, BodyPoint> pts) {
    double? side(String s, String a, String b, String c) {
      final pa = _p(pts, '$s$a'), pb = _p(pts, '$s$b'), pc = _p(pts, '$s$c');
      return pa == null || pb == null || pc == null ? null : RecoveryMath.angleAt(pa, pb, pc);
    }

    double? best(String a, String b, String c, {bool smallest = false}) {
      final l = side('left', a, b, c), r = side('right', a, b, c);
      if (l == null) return r;
      if (r == null) return l;
      // Squats and push-ups: the two sides move together; use the mean.
      // Lunges: the front knee bends most.
      return smallest ? math.min(l, r) : (l + r) / 2;
    }

    return switch (e) {
      RepExercise.squat => best('Hip', 'Knee', 'Ankle'),
      RepExercise.lunge => best('Hip', 'Knee', 'Ankle', smallest: true),
      RepExercise.pushUp => best('Shoulder', 'Elbow', 'Wrist'),
      RepExercise.plank => best('Shoulder', 'Hip', 'Ankle'),
      RepExercise.suryaNamaskar => null,
    };
  }

  /// Standing tall, or down on the floor (plank, Ashtanga, cobra), or
  /// in between; from where shoulders, hips and ankles sit. null = unseen.
  static Posture? postureOf(Map<String, BodyPoint> pts) {
    Offset? mid(String n) {
      final l = _p(pts, 'left$n'), r = _p(pts, 'right$n');
      if (l == null) return r;
      if (r == null) return l;
      return Offset((l.dx + r.dx) / 2, (l.dy + r.dy) / 2);
    }

    final sh = mid('Shoulder'), hip = mid('Hip'), an = mid('Ankle');
    if (sh == null || hip == null || an == null) return null;
    final torso = (sh - hip).distance;
    if (torso == 0) return null;
    final rise = hip.dy - sh.dy; // + = shoulders above hips (y grows down)
    final legDrop = an.dy - hip.dy; // + = ankles below hips
    if (rise > 0.75 * torso && legDrop > 0.75 * torso) return Posture.standing;
    if (rise.abs() < 0.45 * torso && legDrop.abs() < 0.45 * torso) return Posture.floor;
    return Posture.between;
  }

  /// Body line (shoulder-hip-ankle), 180 = straight.
  static double? bodyLine(Map<String, BodyPoint> pts) => angleFor(RepExercise.plank, pts);

  /// Surya Namaskar: a round is standing, down to the floor, and back to
  /// standing (the 12 positions), no faster than [minRoundTime].
  static const minRoundTime = Duration(seconds: 12);

  /// Frames in a row a posture must hold before it counts (no flicker).
  static const steadyFrames = 4;

  Posture? _posture;
  Posture? _candidate;
  int _candidateFrames = 0;
  bool _wentDown = false;

  FormCue? _addSurya(Map<String, BodyPoint> pts, DateTime at) {
    final p = postureOf(pts);
    if (p == null) {
      _missing++;
      return _missing == 15 ? FormCue.stepIntoView : null;
    }
    _missing = 0;
    if (p != _candidate) {
      _candidate = p;
      _candidateFrames = 1;
    } else {
      _candidateFrames++;
    }
    if (_candidateFrames < steadyFrames || p == _posture) return null;
    _posture = p;
    if (p == Posture.floor) _wentDown = true;
    if (p == Posture.standing && _wentDown) {
      _wentDown = false;
      final last = _lastRep;
      if (last == null || at.difference(last) >= minRoundTime) {
        _reps++;
        _lastRep = at;
      }
    }
    return null;
  }

  /// Feeds one frame; returns a cue to say now, if any.
  FormCue? add(Map<String, BodyPoint> pts, DateTime at) {
    _lastFrame = at;
    if (exercise == RepExercise.suryaNamaskar) return _addSurya(pts, at);
    final raw = angleFor(exercise, pts);
    if (raw == null) {
      _missing++;
      _stopHold(at);
      if (_missing == 15) return FormCue.stepIntoView; // about 1 s unseen
      return null;
    }
    _missing = 0;
    final a = _angle = _angle == null ? raw : _angle! + smoothing * (raw - _angle!);

    if (exercise.isHold) {
      final straight = a >= 160;
      if (straight) {
        _holdFrom ??= at;
        _sagCued = false;
        return null;
      }
      _stopHold(at);
      // Was holding, now sagging or piking: say it once.
      if (held > Duration.zero && a < 150 && !_sagCued) {
        _sagCued = true;
        return FormCue.straightBody;
      }
      return null;
    }

    final (up, down) = _lines;
    FormCue? cue;
    if (!_down) {
      if (a < _deepest) _deepest = a;
      if (a <= down) {
        _down = true;
      } else if (a >= up && _deepest < up - 15) {
        // Came back up without reaching the "down" line.
        if (_deepest > _partialAbove) {
          // Barely moved: not an attempt.
        } else {
          _partial++;
          if (_partial % 3 == 1) cue = FormCue.goLower;
        }
        _deepest = 180;
      }
    } else if (a >= up) {
      final last = _lastRep;
      if (last == null || at.difference(last) >= minRepTime) {
        _reps++;
        _lastRep = at;
        if (exercise == RepExercise.pushUp) {
          final line = bodyLine(pts);
          if (line != null && line < 155) cue = FormCue.straightBody;
        }
      }
      _down = false;
      _deepest = 180;
    }
    return cue;
  }

  void _stopHold(DateTime at) {
    final from = _holdFrom;
    if (from != null) _held += at.difference(from);
    _holdFrom = null;
  }

  /// "about 18 squats" / "about 45 seconds" until counting is validated.
  String summary({bool validated = false}) {
    if (exercise.isHold) {
      final s = held.inSeconds;
      return validated ? '$s seconds held' : 'about ${(s / 5).round() * 5} seconds held';
    }
    final noun = exercise == RepExercise.suryaNamaskar
        ? (_reps == 1 ? 'round of Surya Namaskar' : 'rounds of Surya Namaskar')
        : exercise.label.toLowerCase();
    return validated || _reps < 3 ? '$_reps $noun' : 'about $_reps $noun';
  }
}

/// Counted sets on this phone: exercise, count and time only.
class RepLog {
  static const _key = 'rep_log_v1';
  static const keepDays = 400;

  final HealthStore _store;
  final DateTime Function() _now;

  RepLog(this._store, {DateTime Function()? now}) : _now = now ?? DateTime.now;

  Future<List<({DateTime at, RepExercise exercise, int count})>> all() async {
    try {
      final raw = jsonDecode(await _store.readSetting(_key) ?? '[]');
      return [
        if (raw is List)
          for (final r in raw)
            if (r is Map &&
                DateTime.tryParse('${r['at']}') != null &&
                r['n'] is int &&
                RepExercise.values.any((e) => e.name == r['e']))
              (
                at: DateTime.parse('${r['at']}'),
                exercise: RepExercise.values.firstWhere((e) => e.name == r['e']),
                count: r['n'] as int,
              ),
      ];
    } catch (_) {
      return [];
    }
  }

  Future<void> add(RepResult r) async {
    if (r.count <= 0) return;
    final cutoff = _now().subtract(const Duration(days: keepDays));
    final list = [...await all(), (at: _now(), exercise: r.exercise, count: r.count)]
      ..removeWhere((x) => x.at.isBefore(cutoff));
    await _store.writeSetting(
        _key, jsonEncode([for (final x in list) {'at': x.at.toUtc().toIso8601String(), 'e': x.exercise.name, 'n': x.count}]));
  }

  /// The last count for [e] before today, for "last time: about 14".
  Future<int?> lastBefore(RepExercise e, DateTime day) async {
    final start = DateTime(day.year, day.month, day.day);
    final earlier = [for (final x in await all()) if (x.exercise == e && x.at.toLocal().isBefore(start)) x];
    return earlier.isEmpty ? null : earlier.last.count;
  }
}
