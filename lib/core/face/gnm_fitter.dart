/// Fits GNM's 3D head to GNM's 2D face points on the phone (Phase 3).
///
/// Model (assets/face/gnm_fit_v4.bin, GNM Head v4, Apache 2.0): the
/// average head at the 663 face points plus all 170 head-shape and 60
/// expression components (10 per eye region, 40 lower face).
///
/// Bench on real photos (tool/face/bench_fitter.py): with only 40
/// head-shape components a person's real face shape leaked into the
/// expression values (relaxed faces read ~9). With 170 components and a
/// strong pull of expression towards 0 ([GnmFitter.priorExpression]),
/// relaxed faces read 1.2–1.8 and a smile or puffed cheeks 2.7–3.2.
///
/// Camera: scaled orthographic (fine for a phone at arm's length):
///   u = s·(R·X)x + tx,  v = −s·(R·X)y + ty   (image y points down)
/// with R = Rz(roll)·Rx(pitch)·Ry(yaw). Solved with Levenberg–Marquardt
/// on all parameters at once, each shape/expression value pulled
/// towards 0 (they are standard-normal in GNM). Checked against
/// synthetic heads made by tool/face/export_fitter_asset.py.
///
/// Uses: head pose (turn, tilt) without 2D guessing, a relaxed-face check
/// (lower-face expression), and pose-free face measures. Nothing here
/// identifies anyone; identity values are never stored.
library;

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart';

class GnmFitModel {
  static const asset = 'assets/face/gnm_fit_v4.bin';

  final int points, identityCount, expressionCount, eyeCount, lowerCount;

  /// Average head, metres, x y z per point.
  final Float64List template;

  /// Components, each points×3: identity first, then expression.
  final Float64List basis;

  GnmFitModel._(this.points, this.identityCount, this.expressionCount, this.eyeCount, this.lowerCount,
      this.template, this.basis);

  int get components => identityCount + expressionCount;

  /// Index of the first lower-face expression component.
  int get lowerStart => identityCount + 2 * eyeCount;

  factory GnmFitModel.parse(ByteData d) {
    if (d.lengthInBytes < 28 ||
        String.fromCharCodes([d.getUint8(0), d.getUint8(1), d.getUint8(2), d.getUint8(3)]) != 'HUXG') {
      throw const FormatException('Not a HUX GNM fit model');
    }
    int u(int i) => d.getUint32(4 + i * 4, Endian.little);
    final version = u(0), n = u(1), ni = u(2), ne = u(3), eye = u(4), low = u(5);
    if (version != 1 || ne != 2 * eye + low) throw const FormatException('Unknown GNM fit model layout');
    final need = 28 + n * 12 + (ni + ne) * n * 3 * 2;
    if (d.lengthInBytes != need) throw const FormatException('GNM fit model size mismatch');
    var o = 28;
    final t = Float64List(n * 3);
    for (var i = 0; i < t.length; i++, o += 4) {
      t[i] = d.getFloat32(o, Endian.little);
    }
    final b = Float64List((ni + ne) * n * 3);
    for (var i = 0; i < b.length; i++, o += 2) {
      b[i] = _half(d.getUint16(o, Endian.little));
    }
    return GnmFitModel._(n, ni, ne, eye, low, t, b);
  }

  static Future<GnmFitModel>? _cached;
  static Future<GnmFitModel> load([AssetBundle? bundle]) =>
      _cached ??= (bundle ?? rootBundle).load(asset).then(GnmFitModel.parse);

  /// IEEE half float → double.
  static double _half(int h) {
    final sign = (h & 0x8000) != 0 ? -1.0 : 1.0;
    final exp = (h >> 10) & 0x1f, frac = h & 0x3ff;
    if (exp == 0) return sign * frac * math.pow(2, -24);
    if (exp == 31) return frac == 0 ? sign * double.infinity : double.nan;
    return sign * (1 + frac / 1024) * math.pow(2, exp - 15);
  }
}

class GnmFit {
  /// Pixels per metre.
  final double scale;
  final double yawDeg, pitchDeg, rollDeg;

  /// Fitted values (identity first, then expression). Kept in memory only.
  final Float64List values;
  final int identityCount, lowerStart;

  /// Root-mean-square distance between the fitted head and the points, px.
  final double rmsPx;

  const GnmFit({
    required this.scale,
    required this.yawDeg,
    required this.pitchDeg,
    required this.rollDeg,
    required this.values,
    required this.identityCount,
    required this.lowerStart,
    required this.rmsPx,
  });

  /// How far the mouth, jaw and cheeks are from a relaxed face (0 = relaxed).
  /// Real photos: relaxed 1.2–1.8, smile / puffed cheeks 2.7+; see
  /// [GnmFitter.relaxedBelow].
  double get lowerFaceActivity {
    var s = 0.0;
    for (var i = lowerStart; i < values.length; i++) {
      s += values[i] * values[i];
    }
    return math.sqrt(s);
  }

  Float64List get identity => Float64List.sublistView(values, 0, identityCount);
}

class GnmFitter {
  final GnmFitModel model;
  const GnmFitter(this.model);

  /// Pull of each value towards 0, in squared crop pixels (fit at a face
  /// about 370 px wide, see [normalise]).
  static const priorIdentity = 4.0, priorExpression = 64.0;

  /// Lower-face activity below this counts as a relaxed face.
  static const relaxedBelow = 2.0;

  /// Points moved to the origin and scaled so the face is about 370 px
  /// wide (a 448 px crop with GNM's 20 % margin), so priors and limits
  /// mean the same on any photo size.
  static List<({double x, double y})> normalise(List<({double x, double y})> pts, int count) {
    var minX = double.infinity, maxX = -double.infinity, sx = 0.0, sy = 0.0;
    final n = math.min(count, pts.length);
    for (var i = 0; i < n; i++) {
      minX = math.min(minX, pts[i].x);
      maxX = math.max(maxX, pts[i].x);
      sx += pts[i].x;
      sy += pts[i].y;
    }
    final w = maxX - minX;
    if (n == 0 || w <= 0) return const [];
    final k = 448 / (w * 1.2), mx = sx / n, my = sy / n;
    return [for (var i = 0; i < n; i++) (x: (pts[i].x - mx) * k, y: (pts[i].y - my) * k)];
  }

  /// Fits [pts] (the first [GnmFitModel.points] GNM face points, image
  /// pixels). [identity]: a head shape from earlier frames to keep fixed
  /// (faster; only pose and expression are solved). Null if it fails.
  GnmFit? fit(
    List<({double x, double y})> pts, {
    Float64List? identity,
    int iterations = 10,
    double prior = priorIdentity,
    double expressionPrior = priorExpression,
  }) {
    final m = model;
    final n = m.points;
    if (pts.length < n) return null;
    final uv = Float64List(n * 2);
    for (var i = 0; i < n; i++) {
      uv[i * 2] = pts[i].x;
      uv[i * 2 + 1] = pts[i].y;
    }
    double lam(int j) => j < m.identityCount ? prior : expressionPrior;
    final fixedId = identity != null && identity.length == m.identityCount;
    final firstFree = fixedId ? m.identityCount : 0;
    final k = m.components;
    final c = Float64List(k);
    if (fixedId) c.setRange(0, m.identityCount, identity);

    final init = _initPose(uv);
    if (init == null) return null;
    var (s, r, tx, ty) = init;

    final x = Float64List(n * 3); // current 3D shape
    void shape(Float64List coef) {
      x.setAll(0, m.template);
      for (var j = 0; j < k; j++) {
        final cj = coef[j];
        if (cj == 0) continue;
        final off = j * n * 3;
        for (var i = 0; i < n * 3; i++) {
          x[i] += cj * m.basis[off + i];
        }
      }
    }

    double cost(double s, List<double> r, double tx, double ty, Float64List coef) {
      shape(coef);
      var e = 0.0;
      for (var i = 0; i < n; i++) {
        final X = x[i * 3], Y = x[i * 3 + 1], Z = x[i * 3 + 2];
        final du = s * (r[0] * X + r[1] * Y + r[2] * Z) + tx - uv[i * 2];
        final dv = -s * (r[3] * X + r[4] * Y + r[5] * Z) + ty - uv[i * 2 + 1];
        e += du * du + dv * dv;
      }
      for (var j = firstFree; j < k; j++) {
        e += lam(j) * coef[j] * coef[j];
      }
      return e;
    }

    final free = k - firstFree;
    final p = 6 + free; // s, wx, wy, wz, tx, ty, free components
    var current = cost(s, r, tx, ty, c);
    var mu = 1.0;
    final ju = Float64List(p), jv = Float64List(p);
    final rb = Float64List(free * 3);

    for (var it = 0; it < iterations; it++) {
      shape(c);
      final h = Float64List(p * p), g = Float64List(p);
      for (var i = 0; i < n; i++) {
        final X = x[i * 3], Y = x[i * 3 + 1], Z = x[i * 3 + 2];
        final y0 = r[0] * X + r[1] * Y + r[2] * Z;
        final y1 = r[3] * X + r[4] * Y + r[5] * Z;
        final y2 = r[6] * X + r[7] * Y + r[8] * Z;
        final ru = uv[i * 2] - (s * y0 + tx);
        final rv = uv[i * 2 + 1] - (-s * y1 + ty);
        ju[0] = y0;
        jv[0] = -y1;
        ju[1] = 0;
        ju[2] = s * y2;
        ju[3] = -s * y1;
        jv[1] = s * y2;
        jv[2] = 0;
        jv[3] = -s * y0;
        ju[4] = 1;
        jv[4] = 0;
        ju[5] = 0;
        jv[5] = 1;
        for (var j = 0; j < free; j++) {
          final off = (firstFree + j) * n * 3 + i * 3;
          final bx = m.basis[off], by = m.basis[off + 1], bz = m.basis[off + 2];
          rb[j * 3] = r[0] * bx + r[1] * by + r[2] * bz;
          rb[j * 3 + 1] = r[3] * bx + r[4] * by + r[5] * bz;
          ju[6 + j] = s * rb[j * 3];
          jv[6 + j] = -s * rb[j * 3 + 1];
        }
        for (var a = 0; a < p; a++) {
          final ua = ju[a], va = jv[a];
          if (ua == 0 && va == 0) continue;
          g[a] += ua * ru + va * rv;
          final row = a * p;
          for (var b = a; b < p; b++) {
            h[row + b] += ua * ju[b] + va * jv[b];
          }
        }
      }
      for (var a = 0; a < p; a++) {
        for (var b = 0; b < a; b++) {
          h[a * p + b] = h[b * p + a];
        }
      }
      for (var j = 0; j < free; j++) {
        final l = lam(firstFree + j);
        h[(6 + j) * p + 6 + j] += l;
        g[6 + j] -= l * c[firstFree + j];
      }
      var improved = false;
      for (var tries = 0; tries < 8 && !improved; tries++) {
        final a = Float64List.fromList(h);
        for (var d = 0; d < p; d++) {
          a[d * p + d] += mu * (h[d * p + d] + 1e-9);
        }
        final step = _solve(a, g, p);
        if (step == null) {
          mu *= 4;
          continue;
        }
        final s2 = s + step[0];
        final r2 = _mul(_rodrigues(step[1], step[2], step[3]), r);
        final tx2 = tx + step[4], ty2 = ty + step[5];
        final c2 = Float64List.fromList(c);
        for (var j = 0; j < free; j++) {
          c2[firstFree + j] += step[6 + j];
        }
        final next = cost(s2, r2, tx2, ty2, c2);
        if (next < current) {
          (s, r, tx, ty) = (s2, r2, tx2, ty2);
          c.setAll(0, c2);
          current = next;
          mu = math.max(mu / 3, 1e-6);
          improved = true;
        } else {
          mu *= 4;
        }
      }
      if (!improved) break;
    }

    // Residual without the prior.
    shape(c);
    var e = 0.0;
    for (var i = 0; i < n; i++) {
      final X = x[i * 3], Y = x[i * 3 + 1], Z = x[i * 3 + 2];
      final du = s * (r[0] * X + r[1] * Y + r[2] * Z) + tx - uv[i * 2];
      final dv = -s * (r[3] * X + r[4] * Y + r[5] * Z) + ty - uv[i * 2 + 1];
      e += du * du + dv * dv;
    }
    if (!s.isFinite || s <= 0) return null;
    const deg = 180 / math.pi;
    return GnmFit(
      scale: s,
      pitchDeg: math.asin(r[7].clamp(-1.0, 1.0)) * deg,
      yawDeg: math.atan2(-r[6], r[8]) * deg,
      rollDeg: math.atan2(-r[1], r[4]) * deg,
      values: c,
      identityCount: m.identityCount,
      lowerStart: m.lowerStart,
      rmsPx: math.sqrt(e / n),
    );
  }

  /// Starting pose: best affine camera for the average head, made a
  /// proper rotation (rows orthonormalised symmetrically).
  (double, List<double>, double, double)? _initPose(Float64List uv) {
    final m = model, n = m.points, t = m.template;
    final a = Float64List(16), bu = Float64List(4), bv = Float64List(4);
    for (var i = 0; i < n; i++) {
      final row = [t[i * 3], t[i * 3 + 1], t[i * 3 + 2], 1.0];
      for (var p = 0; p < 4; p++) {
        bu[p] += row[p] * uv[i * 2];
        bv[p] += row[p] * uv[i * 2 + 1];
        for (var q = 0; q < 4; q++) {
          a[p * 4 + q] += row[p] * row[q];
        }
      }
    }
    final cu = _solve(Float64List.fromList(a), bu, 4), cv = _solve(Float64List.fromList(a), bv, 4);
    if (cu == null || cv == null) return null;
    final r1 = [cu[0], cu[1], cu[2]], r2 = [-cv[0], -cv[1], -cv[2]];
    final l1 = _norm(r1), l2 = _norm(r2);
    if (l1 == 0 || l2 == 0) return null;
    final mm = [for (final v in r1) v / l1], nn = [for (final v in r2) v / l2];
    final d = _unit([for (var i = 0; i < 3; i++) mm[i] + nn[i]]);
    final e = _unit([for (var i = 0; i < 3; i++) mm[i] - nn[i]]);
    final a1 = [for (var i = 0; i < 3; i++) (d[i] + e[i]) / math.sqrt2];
    final a2 = [for (var i = 0; i < 3; i++) (d[i] - e[i]) / math.sqrt2];
    final a3 = [a1[1] * a2[2] - a1[2] * a2[1], a1[2] * a2[0] - a1[0] * a2[2], a1[0] * a2[1] - a1[1] * a2[0]];
    return ((l1 + l2) / 2, [...a1, ...a2, ...a3], cu[3], cv[3]);
  }

  static double _norm(List<double> v) => math.sqrt(v[0] * v[0] + v[1] * v[1] + v[2] * v[2]);
  static List<double> _unit(List<double> v) {
    final l = _norm(v);
    return [for (final x in v) x / l];
  }

  static List<double> _rodrigues(double wx, double wy, double wz) {
    final th = math.sqrt(wx * wx + wy * wy + wz * wz);
    if (th < 1e-12) return [1, 0, 0, 0, 1, 0, 0, 0, 1];
    final kx = wx / th, ky = wy / th, kz = wz / th;
    final c = math.cos(th), s = math.sin(th), v = 1 - c;
    return [
      c + kx * kx * v, kx * ky * v - kz * s, kx * kz * v + ky * s, //
      ky * kx * v + kz * s, c + ky * ky * v, ky * kz * v - kx * s, //
      kz * kx * v - ky * s, kz * ky * v + kx * s, c + kz * kz * v,
    ];
  }

  static List<double> _mul(List<double> a, List<double> b) => [
        for (var i = 0; i < 3; i++)
          for (var j = 0; j < 3; j++) a[i * 3] * b[j] + a[i * 3 + 1] * b[3 + j] + a[i * 3 + 2] * b[6 + j],
      ];

  /// Solves the symmetric positive-definite system A·x = b (Cholesky).
  static Float64List? _solve(Float64List a, Float64List b, int n) {
    for (var j = 0; j < n; j++) {
      var d = a[j * n + j];
      for (var k = 0; k < j; k++) {
        d -= a[j * n + k] * a[j * n + k];
      }
      if (d <= 0 || !d.isFinite) return null;
      final l = math.sqrt(d);
      a[j * n + j] = l;
      for (var i = j + 1; i < n; i++) {
        var v = a[i * n + j];
        for (var k = 0; k < j; k++) {
          v -= a[i * n + k] * a[j * n + k];
        }
        a[i * n + j] = v / l;
      }
    }
    final y = Float64List(n);
    for (var i = 0; i < n; i++) {
      var v = b[i];
      for (var k = 0; k < i; k++) {
        v -= a[i * n + k] * y[k];
      }
      y[i] = v / a[i * n + i];
    }
    final x = Float64List(n);
    for (var i = n - 1; i >= 0; i--) {
      var v = y[i];
      for (var k = i + 1; k < n; k++) {
        v -= a[k * n + i] * x[k];
      }
      x[i] = v / a[i * n + i];
    }
    return x;
  }
}
