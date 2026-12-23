/// Weekly recovery check-ins (Phase 2): the same guided measurement each
/// week, compared with week 1.
///
/// Measures (phone camera only, no hospital files):
/// - Joint bend: knee, elbow (side-on), shoulder raise (facing). Degrees.
/// - Neck turn: how far the head turns each way. Degrees (estimate).
/// - Nose line: angle of the nose against the face midline. Degrees.
/// - Face balance: left/right symmetry of the face. Percent.
///
/// Honesty rules from the plan's research table:
/// - One camera is good for side-on bends (a few degrees), weaker for
///   twisting; every value is shown as an estimate.
/// - A change smaller than [RecoveryKind.noise] is "within measuring
///   noise" (elbow: changes under ~7° are noise, Fresia et al. 2026).
/// - Each check-in is the median of three tries, each try the median of
///   its five best frames, so one bad frame cannot set the number.
/// - Wellness tracking, not a medical measurement.
library;

import 'dart:math' as math;
import 'dart:ui';

import 'mirror_anchors.dart';
import 'personal_fit.dart';
import 'vault_models.dart';

enum RecoveryKind {
  kneeBend('Knee bend', BodyPart.knee, '°', 7, true, 'Stand side-on to the camera. Bend the knee as far as is comfortable, then straighten.'),
  elbowBend('Elbow bend', BodyPart.elbow, '°', 7, true, 'Stand side-on. Bend the elbow as far as is comfortable, then straighten.'),
  shoulderRaise('Arm raise', BodyPart.shoulder, '°', 7, true, 'Face the camera. Raise the arm out to the side as high as is comfortable.'),
  neckTurn('Neck turn', BodyPart.neck, '°', 6, true, 'Look at the phone, then turn your head slowly as far as is comfortable each way.'),
  noseLine('Nose line', BodyPart.nose, '°', 2, false, 'Look straight at the phone and hold still.'),
  faceBalance('Face balance', BodyPart.face, '%', 2, false, 'Look straight at the phone and hold still, face relaxed.'),

  // Swelling by tape measure (the clinical standard). Measure both sides
  // at the same spot each week; tape repeats to about half a centimetre.
  kneeGirth('Knee size', BodyPart.knee, 'cm', 0.5, true,
      'Sit with the leg straight and relaxed. Measure around the middle of the kneecap.'),
  calfGirth('Calf size', BodyPart.leg, 'cm', 0.5, true, 'Sit with the foot flat. Measure around the widest part of the calf.'),
  ankleGirth('Ankle size', BodyPart.ankle, 'cm', 0.5, true,
      'Foot relaxed at a right angle. Figure-of-eight: around the ankle bones, under the arch, and back across the front.'),
  wristGirth('Wrist size', BodyPart.wrist, 'cm', 0.5, true, 'Arm resting, palm down. Measure around the wrist just above the wrist bones.'),
  elbowGirth('Elbow size', BodyPart.elbow, 'cm', 0.5, true, 'Arm straight and relaxed. Measure around the elbow crease.'),

  // Face swelling in 3D (iPhone Face ID depth camera). Millimetres.
  cheekSwelling('Cheek fullness', BodyPart.face, 'mm', 1, true,
      'Hold the phone at arm\'s length, look straight at it, relax your face and keep still for 3 seconds.'),
  noseOffset('Nose off-centre', BodyPart.nose, 'mm', 1, false,
      'Hold the phone at arm\'s length, look straight at it and keep still for 3 seconds.');

  final String label;
  final BodyPart part;
  final String unit;

  /// Changes smaller than this are within measuring noise.
  final double noise;

  /// Measured per side (left / right).
  final bool sided;
  final String how;

  const RecoveryKind(this.label, this.part, this.unit, this.noise, this.sided, this.how);

  bool get usesFace => this == neckTurn || this == noseLine || this == faceBalance;

  /// Measured with a tape and typed in.
  bool get byTape => unit == 'cm';

  /// Measured with the iPhone depth camera.
  bool get byDepth => this == cheekSwelling || this == noseOffset;

  /// Best at 0, either sign is off-centre.
  bool get centered => this == noseLine || this == noseOffset;

  /// Bigger is better (more movement / more balance). Nose line and nose
  /// offset: closer to 0. Swelling: smaller.
  bool get higherIsBetter => !(this == noseLine || this == noseOffset || byTape || this == cheekSwelling);

  /// Value with its unit: 95°, 82%, 38.5 cm, 2.4 mm.
  String format(double v) => switch (unit) {
        '%' => '${v.round()}%',
        '°' => '${v.round()}°',
        _ => '${v.toStringAsFixed(1)} $unit',
      };

  /// Signed change: +14°, −1.5 cm.
  String formatChange(double v) => '${v >= 0 ? '+' : '−'}${format(v.abs())}';

  static RecoveryKind? parse(String? s) {
    for (final k in values) {
      if (k.name == s) return k;
    }
    return null;
  }
}

class RecoveryEntry {
  final RecoveryKind kind;
  final BodySide? side;
  final double value;
  final DateTime at;

  /// Share of frames that passed the quality checks, 0..1.
  final double quality;

  /// Encrypted swelling photo in the Vault files, if one was taken.
  final String? photoId;

  /// What measured it: [methodMediaPipe] (the original face mesh) or
  /// [methodGnm] (GNM's 729 face points). Values from different methods
  /// are never compared with each other.
  final String method;

  static const methodMediaPipe = 'mp';
  static const methodGnm = 'gnm';

  const RecoveryEntry({
    required this.kind,
    this.side,
    required this.value,
    required this.at,
    this.quality = 1,
    this.photoId,
    this.method = methodMediaPipe,
  });

  RecoveryEntry withPhoto(String? id) =>
      RecoveryEntry(kind: kind, side: side, value: value, at: at, quality: quality, photoId: id, method: method);

  String get label {
    final base = kind.sided && side != null ? '${side!.label} ${kind.label.toLowerCase()}' : kind.label;
    return method == methodGnm ? '$base (v2)' : base;
  }

  String get valueLabel => kind.format(value);

  Map<String, Object?> toJson() => {
        'kind': kind.name,
        if (side != null) 'side': side!.name,
        'value': value,
        'at': at.toUtc().toIso8601String(),
        'q': quality,
        if (photoId != null) 'img': photoId,
        if (method != methodMediaPipe) 'm': method,
      };

  static RecoveryEntry? fromJson(Map<String, Object?> j) {
    final kind = RecoveryKind.parse(j['kind'] as String?);
    final value = (j['value'] as num?)?.toDouble();
    final at = DateTime.tryParse((j['at'] as String?) ?? '');
    if (kind == null || value == null || at == null) return null;
    return RecoveryEntry(
      kind: kind,
      side: BodySide.parse(j['side'] as String?),
      value: value,
      at: at.toLocal(),
      quality: (j['q'] as num?)?.toDouble() ?? 1,
      photoId: j['img'] as String?,
      method: (j['m'] as String?) ?? methodMediaPipe,
    );
  }
}

enum RecoveryTrend { better, same, worse, first }

/// One measure over time, oldest first.
class RecoverySeries {
  final RecoveryKind kind;
  final BodySide? side;
  final List<RecoveryEntry> entries;

  const RecoverySeries(this.kind, this.side, this.entries);

  RecoveryEntry get baseline => entries.first;
  RecoveryEntry get latest => entries.last;

  /// Oldest and newest check-ins that have a photo (null if fewer than 2).
  (RecoveryEntry, RecoveryEntry)? get photoPair {
    final withPhoto = [for (final e in entries) if (e.photoId != null) e];
    return withPhoto.length < 2 ? null : (withPhoto.first, withPhoto.last);
  }

  /// Newest photo, to line up the next one.
  String? get lastPhotoId {
    for (final e in entries.reversed) {
      if (e.photoId != null) return e.photoId;
    }
    return null;
  }

  String get label => latest.label;

  /// Latest minus week 1.
  double get change => latest.value - baseline.value;

  RecoveryTrend get trend {
    if (entries.length < 2) return RecoveryTrend.first;
    // Centred measures (nose) improve towards 0 from either side; swelling
    // and girth improve as the number falls.
    final c = kind.higherIsBetter
        ? change
        : kind.centered
            ? baseline.value.abs() - latest.value.abs()
            : -change;
    if (c.abs() < kind.noise) return RecoveryTrend.same;
    return c > 0 ? RecoveryTrend.better : RecoveryTrend.worse;
  }

  String get changeLabel => switch (trend) {
        RecoveryTrend.first => 'Week 1 — your starting point',
        RecoveryTrend.same => 'About the same as week 1 (within measuring noise)',
        RecoveryTrend.better => '${_signed(change)} since week 1',
        RecoveryTrend.worse => '${_signed(change)} since week 1',
      };

  String _signed(double v) => kind.formatChange(v);

  /// Next weekly check-in.
  DateTime get nextDue => latest.at.add(const Duration(days: 7));

  static List<RecoverySeries> group(List<RecoveryEntry> all) {
    final by = <String, List<RecoveryEntry>>{};
    for (final e in all) {
      // Different methods start their own series (own week 1).
      (by['${e.kind.name}|${e.side?.name}|${e.method}'] ??= []).add(e);
    }
    return [
      for (final v in by.values) RecoverySeries(v.first.kind, v.first.side, v..sort((a, b) => a.at.compareTo(b.at))),
    ]..sort((a, b) => a.kind.index != b.kind.index ? a.kind.index.compareTo(b.kind.index) : (a.side?.index ?? 0).compareTo(b.side?.index ?? 0));
  }
}

// ---- geometry ------------------------------------------------------------

class RecoveryMath {
  const RecoveryMath._();

  /// Angle at [b] between b→a and b→c, degrees 0..180.
  static double angleAt(Offset a, Offset b, Offset c) {
    final v1 = a - b, v2 = c - b;
    final l = v1.distance * v2.distance;
    if (l == 0) return 0;
    final cos = ((v1.dx * v2.dx + v1.dy * v2.dy) / l).clamp(-1.0, 1.0).toDouble();
    return math.acos(cos) * 180 / math.pi;
  }

  /// Bend from straight: 0 = straight limb.
  static double bend(Offset a, Offset joint, Offset c) => 180 - angleAt(a, joint, c);

  /// Signed angle (degrees) from direction [u] to direction [v].
  static double signedAngle(Offset u, Offset v) {
    final a = math.atan2(u.dx * v.dy - u.dy * v.dx, u.dx * v.dx + u.dy * v.dy);
    return a * 180 / math.pi;
  }

  /// One frame's value for [kind] (and [side]), or null if the needed
  /// points are missing or unsure.
  static double? bodyValue(RecoveryKind kind, BodySide side, Map<String, BodyPoint> pts, {double minLikelihood = 0.7}) {
    final s = side.name;
    Offset? p(String n) {
      final q = pts['$s$n'];
      return q == null || q.likelihood < minLikelihood ? null : q.at;
    }

    switch (kind) {
      case RecoveryKind.kneeBend:
        final h = p('Hip'), k = p('Knee'), a = p('Ankle');
        return h == null || k == null || a == null ? null : bend(h, k, a);
      case RecoveryKind.elbowBend:
        final sh = p('Shoulder'), e = p('Elbow'), w = p('Wrist');
        return sh == null || e == null || w == null ? null : bend(sh, e, w);
      case RecoveryKind.shoulderRaise:
        final h = p('Hip'), sh = p('Shoulder'), e = p('Elbow');
        return h == null || sh == null || e == null ? null : angleAt(h, sh, e);
      default:
        return null;
    }
  }

  /// Head turn in degrees (estimate) from the face mesh: + = toward the
  /// picture's right. Uses where the nose tip sits between the face edges.
  static double? headTurn(List<Offset> lm) {
    final pose = FacePose.of(lm);
    if (pose == null) return null;
    final x = ((pose.turn - 0.5) / 0.45).clamp(-1.0, 1.0).toDouble();
    return math.asin(x) * 180 / math.pi;
  }

  /// Nose line against the face midline, degrees (0 = straight).
  static double? noseLine(List<Offset> lm) {
    if (lm.length <= MirrorAnchors.leftFaceEdge) return null;
    final mid = lm[MirrorAnchors.chin] - lm[MirrorAnchors.forehead];
    final nose = lm[MirrorAnchors.noseTip] - lm[MirrorAnchors.noseBridge];
    if (mid.distance == 0 || nose.distance == 0) return null;
    return signedAngle(mid, nose);
  }

  /// Mirror-pairs (person's right, left) used for face balance.
  static const _pairs = [(33, 263), (133, 362), (61, 291), (234, 454), (50, 280), (172, 397)];

  /// Left/right balance, 100% = perfectly even. Distances from the
  /// forehead–chin midline of matching points on each side.
  static double? faceBalance(List<Offset> lm) {
    if (lm.length <= 454) return null;
    final a = lm[MirrorAnchors.forehead], b = lm[MirrorAnchors.chin];
    final d = b - a;
    final len = d.distance;
    if (len == 0) return null;
    double dist(Offset p) => ((p.dx - a.dx) * d.dy - (p.dy - a.dy) * d.dx).abs() / len;
    var sum = 0.0;
    for (final (r, l) in _pairs) {
      final dr = dist(lm[r]), dl = dist(lm[l]);
      final t = dr + dl;
      if (t == 0) continue;
      sum += (dr - dl).abs() / t;
    }
    return 100 * (1 - sum / _pairs.length);
  }
}

// ---- capture -------------------------------------------------------------

/// One check-in: three tries; each try records frames until [tryFrames]
/// usable frames, then keeps the median of its five best.
class RecoveryCapture {
  static const tries = 3;
  static const defaultTryFrames = 45;

  /// GNM's face points are slower per frame but steadier: fewer frames.
  static const gnmTryFrames = 8;

  final RecoveryKind kind;
  final BodySide? side;
  final int tryFrames;
  final String method;

  int _try = 0;
  final List<double> _frames = [];
  final List<double> _results = [];
  int _seen = 0, _used = 0;

  RecoveryCapture(this.kind, {this.side, this.tryFrames = defaultTryFrames, this.method = RecoveryEntry.methodMediaPipe});

  bool get done => _try >= tries;
  int get currentTry => _try + 1;
  double get progress => (_try * tryFrames + _frames.length) / (tries * tryFrames);

  /// Feeds one frame's value (null = unusable frame). Returns true when
  /// a try just finished.
  bool feed(double? value) {
    if (done) return false;
    _seen++;
    if (value == null || value.isNaN) return false;
    _used++;
    _frames.add(value);
    if (_frames.length < tryFrames) return false;
    _results.add(_best(_frames));
    _frames.clear();
    _try++;
    return true;
  }

  /// The "best" of a try: furthest movement for bends and turns, the
  /// steady middle for still measures.
  double _best(List<double> v) {
    final s = [...v]..sort();
    switch (kind) {
      case RecoveryKind.noseLine:
      case RecoveryKind.faceBalance:
        return s[s.length ~/ 2];
      default:
        final top = s.sublist(s.length - 5);
        return top[2];
    }
  }

  RecoveryEntry? result(DateTime at) {
    if (!done) return null;
    final s = [..._results]..sort();
    return RecoveryEntry(
      kind: kind,
      side: side,
      value: s[s.length ~/ 2],
      at: at,
      quality: _seen == 0 ? 0 : _used / _seen,
      method: method,
    );
  }
}

/// Neck turn needs both directions: the value is the smaller of the two
/// (so a stiff side shows), and each side is kept as its own entry.
class NeckTurnCapture {
  final RecoveryCapture right = RecoveryCapture(RecoveryKind.neckTurn, side: BodySide.right);
  final RecoveryCapture left = RecoveryCapture(RecoveryKind.neckTurn, side: BodySide.left);

  /// [turn] from [RecoveryMath.headTurn], already in the person's terms:
  /// positive = turning to their left.
  void feed(double? turn) {
    if (turn == null) {
      right.feed(null);
      left.feed(null);
      return;
    }
    if (turn > 5) left.feed(turn);
    if (turn < -5) right.feed(-turn);
  }

  bool get done => left.done && right.done;
  double get progress => (left.progress + right.progress) / 2;
}
