/// Face proportions from the fitted 3D head, for the Phase 4 accuracy
/// sessions (and, if they pass, an Android Face check estimate).
///
/// A phone photo has no true scale, so every measure is divided by the
/// distance between the outer eye corners: the numbers stay the same
/// whether the phone is near or far. Measured on the NEUTRAL head
/// (average head + fitted head shape, no expression), so a smile or an
/// open jaw does not change them.
///
/// Measures (chosen to mirror the iPhone Face check):
/// - cheek width: across the face at nose-tip height,
/// - lower-face width: across the face 4.5 cm above the chin (GNM's face
///   points stop short of the jaw angle, so this sits inside the jaw line),
/// - cheek fullness: how far the upper cheeks stand forward of the lower
///   forehead (negative: cheeks sit behind it; a rise = fuller).
/// Points are picked once from GNM's average head. Pure Dart, tested.
library;

import 'dart:math' as math;
import 'dart:typed_data';

import 'glr_landmarks.dart';
import 'gnm_fitter.dart';

class FaceRatios {
  final double cheekWidth, jawWidth, fullness;
  const FaceRatios(this.cheekWidth, this.jawWidth, this.fullness);

  List<double> get values => [cheekWidth, jawWidth, fullness];

  static FaceRatios median(List<FaceRatios> all) {
    double med(Iterable<double> v) {
      final s = v.toList()..sort();
      return s.length.isOdd ? s[s.length ~/ 2] : (s[s.length ~/ 2 - 1] + s[s.length ~/ 2]) / 2;
    }

    return FaceRatios(
      med(all.map((r) => r.cheekWidth)),
      med(all.map((r) => r.jawWidth)),
      med(all.map((r) => r.fullness)),
    );
  }

  /// Standard deviation of each measure across [all] (0 for fewer than 2).
  static FaceRatios spread(List<FaceRatios> all) {
    double sd(Iterable<double> v) {
      final l = v.toList();
      if (l.length < 2) return 0;
      final m = l.reduce((a, b) => a + b) / l.length;
      return math.sqrt(l.fold(0.0, (a, x) => a + (x - m) * (x - m)) / (l.length - 1));
    }

    return FaceRatios(sd(all.map((r) => r.cheekWidth)), sd(all.map((r) => r.jawWidth)), sd(all.map((r) => r.fullness)));
  }
}

class FaceRatioPoints {
  final int eyeLeft, eyeRight, cheekLeft, cheekRight, jawLeft, jawRight;
  final List<int> upperCheeks;
  final List<int> foreheadArea;

  const FaceRatioPoints._(this.eyeLeft, this.eyeRight, this.cheekLeft, this.cheekRight, this.jawLeft, this.jawRight,
      this.upperCheeks, this.foreheadArea);

  /// Picks the points on GNM's average head (metres; +x = person's left).
  factory FaceRatioPoints.pick(GnmFitModel m, GlrRoles roles) {
    final t = m.template;
    double x(int i) => t[i * 3];
    double y(int i) => t[i * 3 + 1];
    final n = m.points;
    int extreme(bool Function(int) inBand, bool left) {
      int? best;
      for (var i = 0; i < n; i++) {
        if (!inBand(i)) continue;
        if (best == null || (left ? x(i) > x(best) : x(i) < x(best))) best = i;
      }
      if (best == null) throw StateError('no point in band');
      return best;
    }

    final noseY = y(roles.noseTip), chinY = y(roles.chin);
    final eyeY = (y(roles.leftEyeOuter) + y(roles.rightEyeOuter)) / 2;
    bool cheekBand(int i) => (y(i) - noseY).abs() < 0.008;
    bool jawBand(int i) => (y(i) - (chinY + 0.045)).abs() < 0.008;
    return FaceRatioPoints._(
      roles.leftEyeOuter,
      roles.rightEyeOuter,
      extreme(cheekBand, true),
      extreme(cheekBand, false),
      extreme(jawBand, true),
      extreme(jawBand, false),
      [
        for (var i = 0; i < n; i++)
          if (x(i).abs() > 0.03 && x(i).abs() < 0.055 && y(i) > noseY && y(i) < eyeY - 0.01) i,
      ],
      [
        for (var i = 0; i < n; i++)
          if (x(i).abs() < 0.025 && y(i) > eyeY + 0.02 && y(i) < eyeY + 0.045) i,
      ],
    );
  }

  /// The neutral head: average head + [identity] (no expression).
  static Float64List neutral(GnmFitModel m, Float64List identity) {
    final s = Float64List.fromList(m.template);
    final n3 = m.points * 3;
    for (var j = 0; j < m.identityCount && j < identity.length; j++) {
      final c = identity[j];
      if (c == 0) continue;
      for (var i = 0; i < n3; i++) {
        s[i] += c * m.basis[j * n3 + i];
      }
    }
    return s;
  }

  /// Ratios of a 3D shape (points × xyz); null if it is degenerate.
  FaceRatios? of(Float64List s) {
    double dist(int a, int b) {
      final dx = s[a * 3] - s[b * 3], dy = s[a * 3 + 1] - s[b * 3 + 1], dz = s[a * 3 + 2] - s[b * 3 + 2];
      return math.sqrt(dx * dx + dy * dy + dz * dz);
    }

    double meanZ(List<int> idx) => idx.fold(0.0, (a, i) => a + s[i * 3 + 2]) / idx.length;
    final eye = dist(eyeLeft, eyeRight);
    if (eye <= 0 || upperCheeks.isEmpty || foreheadArea.isEmpty) return null;
    return FaceRatios(
      dist(cheekLeft, cheekRight) / eye,
      dist(jawLeft, jawRight) / eye,
      (meanZ(upperCheeks) - meanZ(foreheadArea)) / eye,
    );
  }
}

/// One accuracy session: a few good frames from one person, one sitting.
/// Numbers only (no photos, points or face shape). Participant is a code
/// such as "P1", never a name.
class AccuracySession {
  final DateTime at;
  final String participant;
  final FaceRatios ratios;

  /// Spread of the frames within this session (steadiness inside a sitting).
  final FaceRatios spread;
  final int frames;

  /// Same-day iPhone Face check, mm (null on Android or when none today).
  final double? iphoneCheekMm, iphoneJawMm, iphoneFullnessMm;

  const AccuracySession({
    required this.at,
    required this.participant,
    required this.ratios,
    required this.spread,
    required this.frames,
    this.iphoneCheekMm,
    this.iphoneJawMm,
    this.iphoneFullnessMm,
  });

  static double _r(double v) => (v * 100000).round() / 100000;

  Map<String, Object?> toJson() => {
        'at': at.toUtc().toIso8601String(),
        'p': participant,
        'r': [for (final v in ratios.values) _r(v)],
        'sd': [for (final v in spread.values) _r(v)],
        'n': frames,
        if (iphoneCheekMm != null) 'ic': iphoneCheekMm,
        if (iphoneJawMm != null) 'ij': iphoneJawMm,
        if (iphoneFullnessMm != null) 'if': iphoneFullnessMm,
      };

  static AccuracySession? fromJson(Map<String, Object?> j) {
    final at = DateTime.tryParse((j['at'] as String?) ?? '');
    final r = (j['r'] as List?)?.cast<num>(), sd = (j['sd'] as List?)?.cast<num>();
    if (at == null || r == null || sd == null || r.length != 3 || sd.length != 3) return null;
    return AccuracySession(
      at: at.toLocal(),
      participant: (j['p'] as String?) ?? '?',
      ratios: FaceRatios(r[0].toDouble(), r[1].toDouble(), r[2].toDouble()),
      spread: FaceRatios(sd[0].toDouble(), sd[1].toDouble(), sd[2].toDouble()),
      frames: (j['n'] as num?)?.toInt() ?? 0,
      iphoneCheekMm: (j['ic'] as num?)?.toDouble(),
      iphoneJawMm: (j['ij'] as num?)?.toDouble(),
      iphoneFullnessMm: (j['if'] as num?)?.toDouble(),
    );
  }

  static const csvHeader =
      'date,participant,cheek_ratio,jaw_ratio,fullness_ratio,cheek_sd,jaw_sd,fullness_sd,frames,iphone_cheek_mm,iphone_jaw_mm,iphone_fullness_mm';

  String toCsv() {
    String f(double? v) => v == null ? '' : v.toStringAsFixed(5);
    final p = participant.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '');
    return [
      at.toIso8601String(),
      p,
      ...ratios.values.map(f),
      ...spread.values.map(f),
      '$frames',
      f(iphoneCheekMm),
      f(iphoneJawMm),
      f(iphoneFullnessMm),
    ].join(',');
  }

  static String csv(List<AccuracySession> all) => [csvHeader, for (final s in all) s.toCsv()].join('\n');
}
