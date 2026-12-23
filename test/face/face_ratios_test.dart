import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hux_app/core/face/face_ratios.dart';
import 'package:hux_app/core/face/glr_landmarks.dart';
import 'package:hux_app/core/face/gnm_fitter.dart';

void main() {
  final model = GnmFitModel.parse(ByteData.sublistView(File(GnmFitModel.asset).readAsBytesSync()));
  final roles = GlrRoles.fromJson(jsonDecode(File(GlrRoles.asset).readAsStringSync()) as Map<String, dynamic>);
  final points = FaceRatioPoints.pick(model, roles);

  test('average head gives plausible proportions', () {
    final r = points.of(Float64List.fromList(model.template))!;
    expect(r.cheekWidth, inInclusiveRange(1.3, 1.9));
    expect(r.jawWidth, inInclusiveRange(0.6, 1.2));
    expect(r.fullness.isFinite, isTrue);
    expect(points.upperCheeks.length, greaterThan(4));
    expect(points.foreheadArea.length, greaterThan(4));
  });

  test('ratios ignore size: a bigger head reads the same', () {
    final big = Float64List.fromList([for (final v in model.template) v * 1.3]);
    final a = points.of(Float64List.fromList(model.template))!, b = points.of(big)!;
    expect(b.cheekWidth, closeTo(a.cheekWidth, 1e-9));
    expect(b.jawWidth, closeTo(a.jawWidth, 1e-9));
    expect(b.fullness, closeTo(a.fullness, 1e-9));
  });

  test('wider cheeks raise cheek width; forward cheeks raise fullness', () {
    final base = points.of(Float64List.fromList(model.template))!;
    final s = Float64List.fromList(model.template);
    s[points.cheekLeft * 3] += 0.003;
    s[points.cheekRight * 3] -= 0.003;
    for (final i in points.upperCheeks) {
      s[i * 3 + 2] += 0.002;
    }
    final r = points.of(s)!;
    expect(r.cheekWidth, greaterThan(base.cheekWidth));
    expect(r.fullness, greaterThan(base.fullness));
  });

  test('neutral head: identity only, expression ignored', () {
    final none = FaceRatioPoints.neutral(model, Float64List(model.identityCount));
    expect(none, model.template);
  });

  test('median, spread, JSON and CSV', () {
    final all = [const FaceRatios(1.5, 0.8, -0.4), const FaceRatios(1.6, 0.9, -0.3), const FaceRatios(1.7, 1.0, -0.2)];
    final med = FaceRatios.median(all);
    expect(med.cheekWidth, 1.6);
    expect(FaceRatios.spread(all).cheekWidth, closeTo(0.1, 1e-9));
    final s = AccuracySession(
      at: DateTime(2026, 12, 23, 9),
      participant: 'P1, "x"',
      ratios: med,
      spread: FaceRatios.spread(all),
      frames: 5,
      iphoneCheekMm: 141.2,
    );
    final back = AccuracySession.fromJson(s.toJson())!;
    expect(back.ratios.jawWidth, closeTo(0.9, 1e-5));
    expect(back.iphoneCheekMm, 141.2);
    expect(back.iphoneJawMm, isNull);
    final row = s.toCsv();
    expect(row.split(',').length, AccuracySession.csvHeader.split(',').length);
    expect(row, contains(',P1x,'), reason: 'participant code is cleaned for CSV');
  });
}
