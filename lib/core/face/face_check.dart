/// Face check: a weekly 3-second scan with the iPhone's Face ID depth
/// camera that shows how the face's shape changed, in millimetres.
///
/// Why millimetres and not "face fat %": no clinic measures face fat as a
/// percentage, so such a number can't be checked. Shape change can: the
/// TrueDepth camera comes within about 1 mm of a clinical 3D scanner
/// (Andrews 2023), and people only notice a face change after about
/// 1.3 BMI units (Re et al. 2013) — so HUX can show progress early.
///
/// Measures (ARKit's 1,220-point face model, face frame, metres):
/// - cheek width: across the face at cheek level,
/// - jaw width: across the face just above the jaw line,
/// - cheek fullness: how far the cheeks stand forward of the forehead.
///
/// Each scan is two back-to-back halves (native capture, split mode).
/// Their difference is the repeat check: within 1 mm = reliable.
///
/// Pure Dart, unit-tested. Wording rules: neutral words ("slimmer",
/// "fuller", "steady"), never a beauty score, never a verdict from one
/// scan, puffiness causes named.
library;

import 'dart:math' as math;

import '../vault/face3d.dart';

/// Face areas for the colour map: one depth number each (mm, forward of
/// the forehead). Boxes are in ARKit's face frame (metres, x + = the
/// person's left). Only these numbers are kept, never the face shape.
enum FaceZone {
  leftTemple('Left temple', 0.045, 0.065, 0.020, 0.045),
  rightTemple('Right temple', -0.065, -0.045, 0.020, 0.045),
  leftUpperCheek('Left upper cheek', 0.030, 0.058, -0.025, -0.005),
  rightUpperCheek('Right upper cheek', -0.058, -0.030, -0.025, -0.005),
  leftLowerCheek('Left lower cheek', 0.030, 0.058, -0.045, -0.025),
  rightLowerCheek('Right lower cheek', -0.058, -0.030, -0.045, -0.025),
  leftJaw('Left jaw', 0.035, 0.065, -0.085, -0.060),
  rightJaw('Right jaw', -0.065, -0.035, -0.085, -0.060),
  chin('Chin', -0.015, 0.015, -0.100, -0.075);

  final String label;
  final double x0, x1, y0, y1;
  const FaceZone(this.label, this.x0, this.x1, this.y0, this.y1);
}

class FaceMetrics {
  final double cheekWidthMm;
  final double jawWidthMm;
  final double fullnessMm;

  /// Per-area depth for the colour map (missing areas left out; empty for
  /// scans saved before the map existed).
  final Map<FaceZone, double> zones;

  const FaceMetrics({
    required this.cheekWidthMm,
    required this.jawWidthMm,
    required this.fullnessMm,
    this.zones = const {},
  });

  /// Null when the mesh isn't a usable face (too few points in a band).
  static FaceMetrics? of(FaceScan3D scan) {
    if (scan.length < 100) return null;
    final cheek = _width(scan, y0: -0.045, y1: -0.005);
    final jaw = _width(scan, y0: -0.085, y1: -0.060);
    final l = scan.cheek(left: true), r = scan.cheek(left: false);
    if (cheek == null || jaw == null || l == null || r == null) return null;
    return FaceMetrics(
      cheekWidthMm: cheek,
      jawWidthMm: jaw,
      fullnessMm: (l + r) / 2,
      zones: {
        for (final z in FaceZone.values)
          if (scan.depthAt(x0: z.x0, x1: z.x1, y0: z.y0, y1: z.y1) case final d?) z: d,
      },
    );
  }

  /// Widest x span (mm) of the points between heights [y0] and [y1].
  static double? _width(FaceScan3D s, {required double y0, required double y1}) {
    var lo = double.infinity, hi = -double.infinity, n = 0;
    for (var i = 0; i + 2 < s.xyz.length; i += 3) {
      final y = s.xyz[i + 1];
      if (y < y0 || y > y1) continue;
      final x = s.xyz[i];
      lo = math.min(lo, x);
      hi = math.max(hi, x);
      n++;
    }
    return n < 6 ? null : (hi - lo) * 1000;
  }

  static FaceMetrics mean(FaceMetrics a, FaceMetrics b) => FaceMetrics(
        cheekWidthMm: (a.cheekWidthMm + b.cheekWidthMm) / 2,
        jawWidthMm: (a.jawWidthMm + b.jawWidthMm) / 2,
        fullnessMm: (a.fullnessMm + b.fullnessMm) / 2,
        zones: {
          for (final z in FaceZone.values)
            if (a.zones[z] case final x?)
              if (b.zones[z] case final y?) z: (x + y) / 2,
        },
      );

  /// Largest difference between two measurements of the same face, mm.
  static double spread(FaceMetrics a, FaceMetrics b) => [
        (a.cheekWidthMm - b.cheekWidthMm).abs(),
        (a.jawWidthMm - b.jawWidthMm).abs(),
        (a.fullnessMm - b.fullnessMm).abs(),
      ].reduce(math.max);

  Map<String, Object?> toJson() => {
        'cw': _r(cheekWidthMm),
        'jw': _r(jawWidthMm),
        'fu': _r(fullnessMm),
        if (zones.isNotEmpty) 'z': {for (final e in zones.entries) e.key.name: _r(e.value)},
      };

  static FaceMetrics? fromJson(Map<String, Object?> j) {
    final cw = j['cw'], jw = j['jw'], fu = j['fu'];
    if (cw is! num || jw is! num || fu is! num) return null;
    final z = j['z'];
    return FaceMetrics(
      cheekWidthMm: cw.toDouble(),
      jawWidthMm: jw.toDouble(),
      fullnessMm: fu.toDouble(),
      zones: {
        if (z is Map)
          for (final f in FaceZone.values)
            if (z[f.name] case final num v) f: v.toDouble(),
      },
    );
  }

  static double _r(double v) => (v * 100).round() / 100;
}

enum FaceQuality { reliable, fair, retake }

class FaceCheck {
  final DateTime at;
  final FaceMetrics metrics;

  /// Repeat check: how far the two halves of the scan disagreed, mm.
  final double repeatMm;

  /// Last night's sleep was short (puffiness can hide change).
  final bool shortSleep;

  const FaceCheck({required this.at, required this.metrics, required this.repeatMm, this.shortSleep = false});

  /// Within 1 mm: reliable. Within 2 mm: usable. Worse: scan again.
  static const reliableMm = 1.0;
  static const fairMm = 2.0;

  FaceQuality get quality => repeatMm <= reliableMm
      ? FaceQuality.reliable
      : repeatMm <= fairMm
          ? FaceQuality.fair
          : FaceQuality.retake;

  /// From the two halves of one capture. Null if either half isn't a face.
  static FaceCheck? fromHalves(FaceScan3D a, FaceScan3D b, {required DateTime at, bool shortSleep = false}) {
    final ma = FaceMetrics.of(a), mb = FaceMetrics.of(b);
    if (ma == null || mb == null) return null;
    return FaceCheck(at: at, metrics: FaceMetrics.mean(ma, mb), repeatMm: FaceMetrics.spread(ma, mb), shortSleep: shortSleep);
  }

  Map<String, Object?> toJson() => {
        'at': at.toUtc().toIso8601String(),
        'm': metrics.toJson(),
        'rp': (repeatMm * 100).round() / 100,
        if (shortSleep) 'ss': true,
      };

  static FaceCheck? fromJson(Map<String, Object?> j) {
    final at = DateTime.tryParse((j['at'] as String?) ?? '');
    final m = j['m'] is Map ? FaceMetrics.fromJson((j['m'] as Map).cast<String, Object?>()) : null;
    final rp = j['rp'];
    if (at == null || m == null || rp is! num) return null;
    return FaceCheck(at: at.toLocal(), metrics: m, repeatMm: rp.toDouble(), shortSleep: j['ss'] == true);
  }
}

enum FaceTrend { slimmer, fuller, steady }

/// One measure's change between two scans.
class FaceChange {
  final String label;
  final double deltaMm;
  const FaceChange(this.label, this.deltaMm);
}

class FaceCheckSeries {
  /// Oldest first.
  final List<FaceCheck> checks;
  const FaceCheckSeries(this.checks);

  /// Changes smaller than this are within measuring noise.
  static const noiseMm = 1.0;

  /// A trend needs this many scans; one scan is never a verdict.
  static const trendAfter = 3;

  /// Days between scans (the reminder).
  static const everyDays = 7;

  FaceCheck? get first => checks.isEmpty ? null : checks.first;
  FaceCheck? get latest => checks.isEmpty ? null : checks.last;
  FaceCheck? get previous => checks.length < 2 ? null : checks[checks.length - 2];

  static List<FaceChange> changes(FaceCheck from, FaceCheck to) => [
        FaceChange('Cheek width', to.metrics.cheekWidthMm - from.metrics.cheekWidthMm),
        FaceChange('Jaw width', to.metrics.jawWidthMm - from.metrics.jawWidthMm),
        FaceChange('Cheek fullness', to.metrics.fullnessMm - from.metrics.fullnessMm),
      ];

  /// Per-area change for the colour map, mm (negative = slimmer). Only
  /// areas both scans measured.
  static Map<FaceZone, double> zoneChanges(FaceCheck from, FaceCheck to) => {
        for (final z in FaceZone.values)
          if (from.metrics.zones[z] case final a?)
            if (to.metrics.zones[z] case final b?) z: b - a,
      };

  /// Average of the three changes, mm (negative = slimmer).
  static double overall(FaceCheck from, FaceCheck to) {
    final c = changes(from, to);
    return c.map((x) => x.deltaMm).reduce((a, b) => a + b) / c.length;
  }

  /// Noise floor for a comparison: 1 mm, or more when either scan was shaky.
  static double floor(FaceCheck a, FaceCheck b) => math.max(noiseMm, math.max(a.repeatMm, b.repeatMm));

  static FaceTrend trendOf(FaceCheck from, FaceCheck to) {
    final d = overall(from, to);
    final f = floor(from, to);
    if (d <= -f) return FaceTrend.slimmer;
    if (d >= f) return FaceTrend.fuller;
    return FaceTrend.steady;
  }

  /// The one plain line on the result screen for [check] (not yet saved).
  String headline(FaceCheck check) {
    final prev = latest;
    if (prev == null) return 'Week 1 saved. Scan again in $everyDays days to see your change.';
    final d = overall(prev, check);
    final mm = d.abs().toStringAsFixed(1);
    return switch (trendOf(prev, check)) {
      FaceTrend.slimmer => 'About $mm mm slimmer than your last scan.',
      FaceTrend.fuller => 'About $mm mm fuller than your last scan.',
      FaceTrend.steady => 'Steady since your last scan (within ${floor(prev, check).toStringAsFixed(1)} mm).',
    };
  }

  /// Since week 1, once there are enough scans for a trend; else null.
  String? sinceStart(FaceCheck check) {
    final start = first;
    if (start == null || checks.length + 1 < trendAfter) return null;
    final d = overall(start, check);
    final mm = d.abs().toStringAsFixed(1);
    return switch (trendOf(start, check)) {
      FaceTrend.slimmer => 'Since week 1: about $mm mm slimmer over ${checks.length + 1} scans.',
      FaceTrend.fuller => 'Since week 1: about $mm mm fuller over ${checks.length + 1} scans.',
      FaceTrend.steady => 'Since week 1: steady over ${checks.length + 1} scans.',
    };
  }

  /// Why this scan may look fuller than the body really changed.
  static String? puffinessNote(FaceCheck check) {
    if (check.shortSleep) {
      return 'You slept less than 6 hours last night. Short sleep, salt and alcohol can make the face look '
          'fuller for a few hours, so this scan may hide some change.';
    }
    return null;
  }

  static String qualityLine(FaceCheck c) => switch (c.quality) {
        FaceQuality.reliable => 'Repeat check: the two halves agreed within ${c.repeatMm.toStringAsFixed(1)} mm. Reliable.',
        FaceQuality.fair => 'Repeat check: ${c.repeatMm.toStringAsFixed(1)} mm apart. Usable, but small changes may be noise.',
        FaceQuality.retake =>
          'Repeat check: ${c.repeatMm.toStringAsFixed(1)} mm apart, too far to trust. Scan again, relaxed and still.',
      };
}
