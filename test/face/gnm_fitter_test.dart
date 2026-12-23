import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hux_app/core/face/gnm_fitter.dart';

void main() {
  final model = GnmFitModel.parse(ByteData.sublistView(File(GnmFitModel.asset).readAsBytesSync()));
  final cases = ((jsonDecode(File('test/face/fixtures/gnm_fit_synthetic.json').readAsStringSync()) as Map)['cases'] as List)
      .cast<Map<String, dynamic>>();
  List<({double x, double y})> points(Map<String, dynamic> c) {
    final p = (c['points'] as List).cast<num>();
    return [for (var i = 0; i < p.length; i += 2) (x: p[i].toDouble(), y: p[i + 1].toDouble())];
  }

  test('model: 663 points, 170 shape + 60 expression components', () {
    expect(model.points, 663);
    expect((model.identityCount, model.expressionCount, model.lowerStart), (170, 60, 190));
  });

  test('refuses a file that is not the fit model', () {
    expect(() => GnmFitModel.parse(ByteData(40)), throwsFormatException);
  });

  test('recovers head pose and scale of synthetic heads', () {
    for (final c in cases) {
      final f = GnmFitter(model).fit(points(c))!;
      expect(f.yawDeg, closeTo((c['yawDeg'] as num).toDouble(), 0.5), reason: 'yaw');
      expect(f.pitchDeg, closeTo((c['pitchDeg'] as num).toDouble(), 0.5), reason: 'pitch');
      expect(f.rollDeg, closeTo((c['rollDeg'] as num).toDouble(), 0.5), reason: 'roll');
      expect(f.scale / (c['scale'] as num) - 1, closeTo(0, 0.01), reason: 'scale');
      expect(f.rmsPx, lessThan(1.2), reason: 'fits to the noise level');
    }
  });

  test('a moving mouth or jaw shows as lower-face activity; relaxed faces stay low', () {
    final fitter = GnmFitter(model);
    final relaxed = <double>[], moving = <double>[];
    for (final c in cases) {
      final act = fitter.fit(points(c))!.lowerFaceActivity;
      final trueLower = (c['expression'] as List).cast<num>().skip(20).fold(0.0, (a, v) => a + v * v);
      (trueLower == 0 ? relaxed : moving).add(act);
    }
    expect(relaxed.reduce((a, b) => a > b ? a : b), lessThan(0.6));
    expect(moving.reduce((a, b) => a < b ? a : b), greaterThan(1.5));
  });

  test('with the head shape fixed, pose is still recovered', () {
    final fitter = GnmFitter(model);
    final c = cases.first;
    final full = fitter.fit(points(c))!;
    final quick = fitter.fit(points(c), identity: Float64List.fromList(full.identity))!;
    expect(quick.yawDeg, closeTo(full.yawDeg, 0.2));
    expect(quick.rmsPx, lessThan(1.2));
  });

  test('too few points gives no fit', () {
    expect(GnmFitter(model).fit(const []), isNull);
  });

  test('normalise: centred, face about 370 px wide, size-independent', () {
    final small = [for (var i = 0; i < 10; i++) (x: 100.0 + i * 10, y: 50.0 + i)];
    final big = [for (final p in small) (x: p.x * 5, y: p.y * 5)];
    final a = GnmFitter.normalise(small, 10), b = GnmFitter.normalise(big, 10);
    expect(a.first.x, closeTo(b.first.x, 1e-9));
    expect(a.last.x - a.first.x, closeTo(448 / 1.2, 1e-9));
    expect(a.fold(0.0, (s, p) => s + p.x), closeTo(0, 1e-9));
  });
}
