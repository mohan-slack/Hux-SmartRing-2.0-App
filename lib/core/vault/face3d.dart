/// Face swelling from the iPhone's depth camera (Face ID / TrueDepth).
///
/// ARKit fits a 1,220-point face model to the depth camera in real
/// metres, in the face's own frame: x across (+ = the person's left),
/// y up, z forward out of the face, origin near the centre of the head.
/// Averaged over many still frames, it gives:
/// - cheek fullness: how far each cheek stands forward of the forehead,
///   in mm (swelling makes it larger; compare with week 1 and the other
///   side),
/// - nose offset: how far the nose tip sits from the face midline, mm.
///
/// ARKit's face model is smoothed, so this is an estimate to compare
/// week to week on the same phone, not a clinical measurement.
library;

class FaceScan3D {
  /// Vertex positions in metres, [x, y, z] repeated.
  final List<double> xyz;
  const FaceScan3D(this.xyz);

  int get length => xyz.length ~/ 3;

  /// Mean of [pick]ed coordinates over vertices inside a box (metres).
  double? _mean(int pick, {required double x0, required double x1, required double y0, required double y1}) {
    var sum = 0.0;
    var n = 0;
    for (var i = 0; i + 2 < xyz.length; i += 3) {
      final x = xyz[i], y = xyz[i + 1];
      if (x < x0 || x > x1 || y < y0 || y > y1) continue;
      sum += xyz[i + pick];
      n++;
    }
    return n < 3 ? null : sum / n;
  }

  /// Forehead depth: the reference plane (stable, rarely swollen).
  double? get _forehead => _mean(2, x0: -0.03, x1: 0.03, y0: 0.045, y1: 0.075);

  /// How far the points in a box stand forward of the forehead, mm
  /// (less negative = fuller). Null when the box has too few points.
  double? depthAt({required double x0, required double x1, required double y0, required double y1}) {
    final f = _forehead;
    final z = _mean(2, x0: x0, x1: x1, y0: y0, y1: y1);
    if (f == null || z == null) return null;
    return (z - f) * 1000;
  }

  /// Cheek fullness in mm for the person's [left] or right cheek.
  double? cheek({required bool left}) {
    final f = _forehead;
    final c = left
        ? _mean(2, x0: 0.030, x1: 0.058, y0: -0.045, y1: -0.005)
        : _mean(2, x0: -0.058, x1: -0.030, y0: -0.045, y1: -0.005);
    if (f == null || c == null) return null;
    // Cheeks sit behind the forehead plane; less negative = fuller.
    return (c - f) * 1000;
  }

  /// Nose tip distance from the midline, mm (+ = towards their left).
  double? get noseOffset {
    // Not a face mesh (ARKit gives 1,220 points).
    if (length < 100) return null;
    // The nose tip: the most forward points near the centre.
    var best = -1e9;
    for (var i = 0; i + 2 < xyz.length; i += 3) {
      if (xyz[i].abs() < 0.02 && xyz[i + 1] > -0.04 && xyz[i + 1] < 0.02 && xyz[i + 2] > best) best = xyz[i + 2];
    }
    if (best < -1e8) return null;
    // Average x of the points within 3 mm of the tip.
    var sum = 0.0;
    var n = 0;
    for (var i = 0; i + 2 < xyz.length; i += 3) {
      if (xyz[i].abs() < 0.02 && xyz[i + 1] > -0.04 && xyz[i + 1] < 0.02 && xyz[i + 2] > best - 0.003) {
        sum += xyz[i];
        n++;
      }
    }
    if (n == 0) return null;
    return sum / n * 1000;
  }
}
