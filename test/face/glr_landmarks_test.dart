import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:hux_app/core/face/glr_landmarks.dart';

void main() {
  final roles = GlrRoles.fromJson(jsonDecode(File(GlrRoles.asset).readAsStringSync()) as Map<String, dynamic>);

  test('bundled roles: 729 points, 663 face, 245 mirror pairs, all in range', () {
    expect(roles.points, 729);
    expect(roles.facePoints, 663);
    expect(roles.inputSize, 448);
    expect(roles.mirrorPairs.length, 245);
    final used = {for (final (a, b) in roles.mirrorPairs) ...[a, b]};
    expect(used.length, 490, reason: 'no point in two pairs');
    expect({roles.noseTip, roles.chin, roles.forehead, roles.noseBridge}.length, 4);
  });

  test('crop follows GNM: square, never shrinks, +20 %, same centre', () {
    final roi = GlrRoi.fromBox(const Rect.fromLTWH(100, 50, 100, 200), size: 448, expansion: 0.2);
    expect(roi.source.width, closeTo(240, 1e-9));
    expect(roi.source.height, closeTo(240, 1e-9));
    expect(roi.source.center, const Offset(150, 150));
    expect(roi.scale, closeTo(240 / 448, 1e-12));
    expect(roi.toImage(0, 0), roi.source.topLeft);
    expect(roi.toImage(448, 448).dx, closeTo(roi.source.right, 1e-9));
    final whole = GlrRoi.wholeImage(800, 600, size: 448);
    expect(whole.source.width, 800);
    expect(whole.source.center, const Offset(400, 300));
  });

  test('model output: crop pixels to photo pixels, variance to sigma', () {
    final roi = GlrRoi.fromBox(const Rect.fromLTWH(0, 0, 224, 224), size: 448, expansion: 0);
    final p = GlrPoints.fromModel([448, 224, 0, 0], [16, -1], roi);
    expect(p.points[0], const Offset(224, 112));
    expect(p.sigmas[0], closeTo(2, 1e-12)); // sqrt(16) * 0.5
    expect(p.sigmas[1], 0, reason: 'negative variance clamps to 0');
  });

  // A face of known size: points spread over [face] whatever crop is asked.
  GlrPoints fakeFace(Rect face) {
    final rnd = math.Random(1);
    return GlrPoints(
      [for (var i = 0; i < 729; i++) Offset(face.left + rnd.nextDouble() * face.width, face.top + rnd.nextDouble() * face.height)],
      List.filled(729, 1.0),
    );
  }

  test('locator settles on the face from the whole photo', () async {
    const face = Rect.fromLTWH(300, 200, 180, 240);
    var calls = 0;
    final rois = <GlrRoi>[];
    final loc = GlrLocator(roles, (roi) async {
      calls++;
      rois.add(roi);
      return fakeFace(face);
    });
    final p = await loc.locate(1000, 1500);
    expect(p, isNotNull);
    expect(calls, lessThanOrEqualTo(3));
    expect(rois.first.source.width, 1500, reason: 'starts from the whole photo');
    expect(rois.last.source.center.dx, closeTo(face.center.dx, 15));
  });

  test('locator gives up cleanly when there is no face', () async {
    final loc = GlrLocator(roles, (_) async => null);
    expect(await loc.locate(1000, 1000), isNull);
    final offImage = GlrLocator(roles, (_) async => fakeFace(const Rect.fromLTWH(-500, -500, 50, 50)));
    expect(await offImage.locate(1000, 1000), isNull);
  });

  List<Offset> symmetricFace({double noseShift = 0}) {
    final lm = List.filled(729, const Offset(200, 200));
    final rnd = math.Random(2);
    for (final (r, l) in roles.mirrorPairs) {
      final y = 120 + rnd.nextDouble() * 180, d = 10 + rnd.nextDouble() * 90;
      lm[r] = Offset(200 - d, y);
      lm[l] = Offset(200 + d, y);
    }
    lm[roles.forehead] = const Offset(200, 100);
    lm[roles.chin] = const Offset(200, 320);
    lm[roles.noseBridge] = const Offset(200, 170);
    lm[roles.noseTip] = Offset(200 + noseShift, 220);
    lm[roles.rightFaceEdge] = const Offset(110, 220);
    lm[roles.leftFaceEdge] = const Offset(290, 220);
    return lm;
  }

  test('measures: an even face facing the camera', () {
    final g = GlrMeasures(roles);
    final lm = symmetricFace();
    expect(g.turn(lm), closeTo(0.5, 1e-9));
    expect(g.facing(lm), isTrue);
    expect(g.noseLine(lm), closeTo(0, 1e-9));
    expect(g.balance(lm), closeTo(100, 1e-9));
  });

  test('measures: a turned head is not counted, a bent nose shows', () {
    final g = GlrMeasures(roles);
    final turned = symmetricFace(noseShift: 20); // turn ≈ 0.61
    expect(g.facing(turned), isFalse);
    final bent = symmetricFace(noseShift: 5);
    expect(g.facing(bent), isTrue);
    expect(g.noseLine(bent)!.abs(), greaterThan(4));
  });
}
