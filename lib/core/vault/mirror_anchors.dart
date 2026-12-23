/// Where to light up a body part in the live Mirror view, from tracked
/// points. Pure Dart (unit-tested); the camera screen feeds it.
///
/// - Face parts come from the 478-point face mesh (MediaPipe canonical
///   indices, the person's own left/right).
/// - Body parts come from the 33-point body tracker (ML Kit names, the
///   person's own left/right).
/// - All points are normalised 0..1 in the on-screen (already mirrored)
///   picture, so drawing is just a multiply.
library;

import 'dart:math' as math;
import 'dart:ui';

import 'vault_models.dart';

class BodyPoint {
  final Offset at;
  final double likelihood;
  const BodyPoint(this.at, this.likelihood);
}

class MirrorAnchors {
  const MirrorAnchors._();

  static const faceParts = {BodyPart.head, BodyPart.face, BodyPart.eyes, BodyPart.ears, BodyPart.nose, BodyPart.mouth};

  /// Face mesh indices (MediaPipe canonical face model).
  static const forehead = 10;
  static const chin = 152;
  static const noseBridge = 168;
  static const noseTip = 4;
  static const upperLip = 13;
  static const lowerLip = 14;
  static const rightFaceEdge = 234; // the person's right
  static const leftFaceEdge = 454; // the person's left
  static const rightEyeOuter = 33, rightEyeInner = 133;
  static const leftEyeOuter = 263, leftEyeInner = 362;

  static Offset _mid(Offset a, Offset b) => Offset((a.dx + b.dx) / 2, (a.dy + b.dy) / 2);
  static Offset _lerp(Offset a, Offset b, double t) => Offset(a.dx + (b.dx - a.dx) * t, a.dy + (b.dy - a.dy) * t);

  /// Face width (edge to edge) in normalised units, or null.
  static double? faceWidth(List<Offset> lm) =>
      lm.length > leftFaceEdge ? (lm[leftFaceEdge] - lm[rightFaceEdge]).distance : null;

  /// Points to light for a face part. Empty when the mesh is missing.
  static List<Offset> face(List<Offset> lm, BodyPart part) {
    if (lm.length <= leftFaceEdge) return const [];
    final w = faceWidth(lm)!;
    // "Down" along the face, so a tilted head still lands right.
    final down = lm[chin] - lm[forehead];
    final unit = down.distance == 0 ? const Offset(0, 1) : down / down.distance;
    switch (part) {
      case BodyPart.nose:
        return [_mid(lm[noseBridge], lm[noseTip])];
      case BodyPart.eyes:
        return [_mid(lm[rightEyeOuter], lm[rightEyeInner]), _mid(lm[leftEyeOuter], lm[leftEyeInner])];
      case BodyPart.mouth:
        return [_mid(lm[upperLip], lm[lowerLip])];
      case BodyPart.ears:
        return [lm[rightFaceEdge], lm[leftFaceEdge]];
      case BodyPart.face:
        return [_mid(lm[rightFaceEdge], lm[leftFaceEdge])];
      case BodyPart.head:
        return [lm[forehead] - unit * (w * 0.25)];
      case BodyPart.neck:
        return [lm[chin] + unit * (w * 0.35)];
      default:
        return const [];
    }
  }

  static Offset? _p(Map<String, BodyPoint> pts, String name, double min) {
    final p = pts[name];
    return p == null || p.likelihood < min ? null : p.at;
  }

  /// Shoulder width in normalised units, or null.
  static double? bodyScale(Map<String, BodyPoint> pts, {double minLikelihood = 0.5}) {
    final l = _p(pts, 'leftShoulder', minLikelihood);
    final r = _p(pts, 'rightShoulder', minLikelihood);
    return l == null || r == null ? null : (l - r).distance;
  }

  /// Points to light for a body part; both sides when [side] is null or
  /// both. Parts the camera cannot see confidently are left out.
  static List<Offset> body(Map<String, BodyPoint> pts, BodyPart part, BodySide? side, {double minLikelihood = 0.5}) {
    Offset? p(String n) => _p(pts, n, minLikelihood);
    final sides = side == null || side == BodySide.both || !part.paired ? ['left', 'right'] : [side.name];

    Offset? one(String s) {
      Offset? mid(String a, String b) {
        final x = p('$s$a'), y = p('$s$b');
        return x == null || y == null ? null : _mid(x, y);
      }

      switch (part) {
        case BodyPart.shoulder:
          return p('${s}Shoulder');
        case BodyPart.upperArm:
          return mid('Shoulder', 'Elbow');
        case BodyPart.elbow:
          return p('${s}Elbow');
        case BodyPart.forearm:
          return mid('Elbow', 'Wrist');
        case BodyPart.wrist:
          return p('${s}Wrist');
        case BodyPart.hand:
          return mid('Wrist', 'Index') ?? p('${s}Wrist');
        case BodyPart.hip:
          return p('${s}Hip');
        case BodyPart.thigh:
          return mid('Hip', 'Knee');
        case BodyPart.knee:
          return p('${s}Knee');
        case BodyPart.leg:
          return mid('Knee', 'Ankle');
        case BodyPart.ankle:
          return p('${s}Ankle');
        case BodyPart.foot:
          return p('${s}FootIndex') ?? p('${s}Ankle');
        default:
          return null;
      }
    }

    if (part.paired) {
      return [for (final s in sides) ?one(s)];
    }

    // Torso parts from the shoulder and hip lines.
    final ls = p('leftShoulder'), rs = p('rightShoulder'), lh = p('leftHip'), rh = p('rightHip');
    if (ls == null || rs == null) {
      if (part == BodyPart.head || part == BodyPart.face) return [?p('nose')];
      return const [];
    }
    final top = _mid(ls, rs);
    final width = (ls - rs).distance;
    final bottom = lh != null && rh != null ? _mid(lh, rh) : top + Offset(0, width * 1.4);
    switch (part) {
      case BodyPart.neck:
        final nose = p('nose');
        return [nose == null ? top - Offset(0, width * 0.2) : _lerp(top, nose, 0.35)];
      case BodyPart.head:
      case BodyPart.face:
        return [?p('nose')];
      case BodyPart.chest:
      case BodyPart.lungs:
      case BodyPart.upperBack:
        return [_lerp(top, bottom, 0.25)];
      case BodyPart.heart:
        // Towards the person's left shoulder.
        return [_lerp(_lerp(top, bottom, 0.28), ls, 0.25)];
      case BodyPart.abdomen:
      case BodyPart.lowerBack:
        return [_lerp(top, bottom, 0.7)];
      case BodyPart.spine:
        return [_lerp(top, bottom, 0.5)];
      default:
        return const [];
    }
  }
}

/// One Euro filter (Casiez et al., CHI 2012): steady when still, little
/// lag when moving. Used to calm the glow on shaky tracking.
class OneEuroFilter {
  final double minCutoff;
  final double beta;
  final double dCutoff;

  double? _x;
  double _dx = 0;
  Duration? _t;

  OneEuroFilter({this.minCutoff = 1.0, this.beta = 0.02, this.dCutoff = 1.0});

  static double _alpha(double cutoff, double dt) {
    final tau = 1 / (2 * math.pi * cutoff);
    return 1 / (1 + tau / dt);
  }

  double filter(double x, Duration t) {
    final prevX = _x;
    final prevT = _t;
    _t = t;
    if (prevX == null || prevT == null) return _x = x;
    final dt = (t - prevT).inMicroseconds / 1e6;
    if (dt <= 0) return prevX;
    final dx = (x - prevX) / dt;
    _dx = _dx + _alpha(dCutoff, dt) * (dx - _dx);
    final cutoff = minCutoff + beta * _dx.abs();
    return _x = prevX + _alpha(cutoff, dt) * (x - prevX);
  }

  void reset() {
    _x = null;
    _t = null;
    _dx = 0;
  }
}

/// A smoothed 2-D point.
class OneEuroPoint {
  final OneEuroFilter _x = OneEuroFilter();
  final OneEuroFilter _y = OneEuroFilter();

  Offset filter(Offset p, Duration t) => Offset(_x.filter(p.dx, t), _y.filter(p.dy, t));
}
