/// GNM face points (GLR edge_xxs) for Recovery check-ins: the pure-Dart
/// parts, unit-tested without the model.
///
/// - [GlrRoles]: which of the 729 points are the nose tip, chin, eye
///   corners..., and 245 left/right mirror pairs (from GNM's own symmetry
///   data). assets/face/glr_roles.json, made by tool/face.
/// - [GlrRoi]: the square crop the model reads (GNM's ROI.from_box:
///   fit to a square without shrinking, grow by 20 %, same centre) and
///   the map from crop pixels back to photo pixels.
/// - [GlrLocator]: finds the face without a separate detector, as GNM's
///   iterative detector does: start from the whole photo, crop around the
///   points found, repeat until the box settles.
/// - [GlrMeasures]: head turn, nose line and face balance, chosen by the
///   bench (tool/face/bench_compare.py): all 245 pairs, and only frames
///   facing the camera (turn 0.46–0.54) count.
library;

import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart';

class GlrRoles {
  static const asset = 'assets/face/glr_roles.json';

  final int inputSize;
  final double expansionFactor;
  final String inputKey, coordinatesKey, variancesKey;
  final int points, facePoints;
  final int noseTip, noseBridge, chin, forehead;
  final int leftEyeOuter, leftEyeInner, rightEyeOuter, rightEyeInner;
  final int leftFaceEdge, rightFaceEdge;

  /// (person's right, person's left), indices into the 729 points.
  final List<(int, int)> mirrorPairs;

  const GlrRoles({
    required this.inputSize,
    required this.expansionFactor,
    required this.inputKey,
    required this.coordinatesKey,
    required this.variancesKey,
    required this.points,
    required this.facePoints,
    required this.noseTip,
    required this.noseBridge,
    required this.chin,
    required this.forehead,
    required this.leftEyeOuter,
    required this.leftEyeInner,
    required this.rightEyeOuter,
    required this.rightEyeInner,
    required this.leftFaceEdge,
    required this.rightFaceEdge,
    required this.mirrorPairs,
  });

  factory GlrRoles.fromJson(Map<String, dynamic> j) {
    final r = (j['roles'] as Map).cast<String, dynamic>();
    int role(String k) => (r[k] as num).toInt();
    final points = (j['points'] as num).toInt();
    final roles = GlrRoles(
      inputSize: (j['inputSize'] as num).toInt(),
      expansionFactor: (j['expansionFactor'] as num).toDouble(),
      inputKey: j['inputKey'] as String,
      coordinatesKey: j['coordinatesKey'] as String,
      variancesKey: j['variancesKey'] as String,
      points: points,
      facePoints: (j['facePoints'] as num).toInt(),
      noseTip: role('noseTip'),
      noseBridge: role('noseBridge'),
      chin: role('chin'),
      forehead: role('forehead'),
      leftEyeOuter: role('leftEyeOuter'),
      leftEyeInner: role('leftEyeInner'),
      rightEyeOuter: role('rightEyeOuter'),
      rightEyeInner: role('rightEyeInner'),
      leftFaceEdge: role('leftFaceEdge'),
      rightFaceEdge: role('rightFaceEdge'),
      mirrorPairs: [
        for (final p in (j['mirrorPairs'] as List)) (((p as List)[0] as num).toInt(), (p[1] as num).toInt()),
      ],
    );
    final all = [
      roles.noseTip, roles.noseBridge, roles.chin, roles.forehead, roles.leftEyeOuter, roles.leftEyeInner,
      roles.rightEyeOuter, roles.rightEyeInner, roles.leftFaceEdge, roles.rightFaceEdge,
      for (final (a, b) in roles.mirrorPairs) ...[a, b],
    ];
    if (all.any((i) => i < 0 || i >= roles.facePoints)) throw const FormatException('role outside face points');
    return roles;
  }

  static Future<GlrRoles> load([AssetBundle? bundle]) async =>
      GlrRoles.fromJson(jsonDecode(await (bundle ?? rootBundle).loadString(asset)) as Map<String, dynamic>);
}

/// The square crop the model reads, in photo pixels.
class GlrRoi {
  /// Crop area in the photo (may reach past its edges; outside is black).
  final Rect source;
  final int size;

  const GlrRoi(this.source, this.size);

  /// GNM ROI.from_box with a square ROI: grow the short side to match the
  /// long one (never shrink), then grow both by [expansion], same centre.
  factory GlrRoi.fromBox(Rect box, {required int size, required double expansion}) {
    final side = math.max(box.width, box.height) * (1 + expansion);
    return GlrRoi(Rect.fromCenter(center: box.center, width: side, height: side), size);
  }

  /// The whole photo as a square (GNM's starting guess, no expansion).
  factory GlrRoi.wholeImage(double width, double height, {required int size}) =>
      GlrRoi.fromBox(Rect.fromLTWH(0, 0, width, height), size: size, expansion: 0);

  /// Photo pixels per crop pixel.
  double get scale => source.width / size;

  /// Crop pixel → photo pixel.
  Offset toImage(double x, double y) => Offset(source.left + x * scale, source.top + y * scale);

  /// Uncertainty in crop pixels → photo pixels.
  double sigmaToImage(double sigma) => sigma * scale;
}

/// The model's answer for one crop, already in photo pixels.
class GlrPoints {
  final List<Offset> points;

  /// Per-point uncertainty (standard deviation), photo pixels.
  final List<double> sigmas;

  const GlrPoints(this.points, this.sigmas);

  /// Raw model output (crop pixels, variances) → photo pixels, sigmas.
  factory GlrPoints.fromModel(List<double> xy, List<double> variances, GlrRoi roi) {
    final n = variances.length;
    return GlrPoints(
      [for (var i = 0; i < n; i++) roi.toImage(xy[i * 2], xy[i * 2 + 1])],
      [for (final v in variances) roi.sigmaToImage(math.sqrt(math.max(v, 0)))],
    );
  }

  /// Tight box around the first [count] points.
  Rect box(int count) {
    var l = double.infinity, t = double.infinity, r = -double.infinity, b = -double.infinity;
    for (final p in points.take(count)) {
      l = math.min(l, p.dx);
      t = math.min(t, p.dy);
      r = math.max(r, p.dx);
      b = math.max(b, p.dy);
    }
    return Rect.fromLTRB(l, t, r, b);
  }

  /// Mean uncertainty of the first [count] points as a share of face width.
  double relativeSigma(int count) {
    final w = box(count).width;
    if (w <= 0) return double.infinity;
    final s = sigmas.take(count);
    return s.fold(0.0, (a, x) => a + x) / s.length / w;
  }
}

/// Runs the model on one crop; real version in step 3 (LiteRT), fakes in tests.
typedef GlrRunner = Future<GlrPoints?> Function(GlrRoi roi);

class GlrLocator {
  final GlrRoles roles;
  final GlrRunner run;
  final int maxSteps;
  final double settleIoU;

  const GlrLocator(this.roles, this.run, {this.maxSteps = 3, this.settleIoU = 0.95});

  /// Points for the face in a [width] × [height] photo. [hint] (e.g. a box
  /// from MediaPipe) skips the whole-photo start. Null when no face.
  Future<GlrPoints?> locate(double width, double height, {Rect? hint}) async {
    var roi = hint == null
        ? GlrRoi.wholeImage(width, height, size: roles.inputSize)
        : GlrRoi.fromBox(hint, size: roles.inputSize, expansion: roles.expansionFactor);
    GlrPoints? last;
    Rect? lastBox;
    for (var step = 0; step < maxSteps; step++) {
      final p = await run(roi);
      if (p == null || p.points.length < roles.facePoints) return last;
      final box = p.box(roles.facePoints);
      if (!box.isFinite || box.width < 4 || box.height < 4) return last;
      if (box.right < 0 || box.bottom < 0 || box.left > width || box.top > height) return last;
      last = p;
      if (lastBox != null && iou(lastBox, box) >= settleIoU) break;
      lastBox = box;
      roi = GlrRoi.fromBox(box, size: roles.inputSize, expansion: roles.expansionFactor);
    }
    return last;
  }

  static double iou(Rect a, Rect b) {
    final i = a.intersect(b);
    if (i.width <= 0 || i.height <= 0) return 0;
    final inter = i.width * i.height;
    return inter / (a.width * a.height + b.width * b.height - inter);
  }
}

class GlrMeasures {
  final GlrRoles roles;
  const GlrMeasures(this.roles);

  /// Head facing the camera when turn is within this of 0.5 (bench).
  static const facingTolerance = 0.04;

  /// Nose tip between the face edges: 0.5 = facing the camera.
  double? turn(List<Offset> lm) {
    final r = lm[roles.rightFaceEdge], l = lm[roles.leftFaceEdge];
    final span = l.dx - r.dx;
    if (span.abs() < 1e-6) return null;
    return (lm[roles.noseTip].dx - r.dx) / span;
  }

  bool facing(List<Offset> lm) {
    final t = turn(lm);
    return t != null && (t - 0.5).abs() <= facingTolerance;
  }

  /// Nose line against the forehead–chin midline, degrees (0 = straight).
  double? noseLine(List<Offset> lm) {
    final mid = lm[roles.chin] - lm[roles.forehead];
    final nose = lm[roles.noseTip] - lm[roles.noseBridge];
    if (mid.distance == 0 || nose.distance == 0) return null;
    return math.atan2(mid.dx * nose.dy - mid.dy * nose.dx, mid.dx * nose.dx + mid.dy * nose.dy) * 180 / math.pi;
  }

  /// Left/right balance over the 245 mirror pairs, 100 % = even.
  double? balance(List<Offset> lm) {
    final a = lm[roles.forehead], d = lm[roles.chin] - a;
    final len = d.distance;
    if (len == 0) return null;
    double dist(Offset p) => ((p.dx - a.dx) * d.dy - (p.dy - a.dy) * d.dx).abs() / len;
    var sum = 0.0;
    var n = 0;
    for (final (r, l) in roles.mirrorPairs) {
      final dr = dist(lm[r]), dl = dist(lm[l]);
      if (dr + dl == 0) continue;
      sum += (dr - dl).abs() / (dr + dl);
      n++;
    }
    return n == 0 ? null : 100 * (1 - sum / n);
  }
}
