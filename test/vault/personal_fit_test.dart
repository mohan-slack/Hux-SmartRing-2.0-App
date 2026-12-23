/// Personal fit: guided capture measures the person; bad frames are
/// refused; the fit catches impossible bone lengths.
import 'package:flutter_test/flutter_test.dart';
import 'package:hux_app/core/vault/mirror_anchors.dart';
import 'package:hux_app/core/vault/personal_fit.dart';

/// A simple face: [turn] moves the nose tip sideways, [tilt] moves it down.
List<Offset> face({double turn = 0, double tilt = 0, double size = 0.3, Offset at = const Offset(0.5, 0.45)}) {
  final lm = List<Offset>.filled(478, at);
  Offset p(double x, double y) => at + Offset(x * size, y * size);
  lm[MirrorAnchors.rightFaceEdge] = p(-0.5, 0);
  lm[MirrorAnchors.leftFaceEdge] = p(0.5, 0);
  lm[MirrorAnchors.forehead] = p(0, -0.6);
  lm[MirrorAnchors.chin] = p(0, 0.6);
  lm[MirrorAnchors.rightEyeOuter] = p(-0.35, -0.15);
  lm[MirrorAnchors.rightEyeInner] = p(-0.15, -0.15);
  lm[MirrorAnchors.leftEyeOuter] = p(0.35, -0.15);
  lm[MirrorAnchors.leftEyeInner] = p(0.15, -0.15);
  lm[MirrorAnchors.noseBridge] = p(turn, -0.05);
  lm[MirrorAnchors.noseTip] = p(turn, 0.15 + tilt);
  // Iris rings, 0.1 face widths across.
  for (final (c, ring) in [(p(-0.25, -0.15), [469, 470, 471, 472]), (p(0.25, -0.15), [474, 475, 476, 477])]) {
    lm[ring[0]] = c + Offset(0.05 * size, 0);
    lm[ring[2]] = c - Offset(0.05 * size, 0);
    lm[ring[1]] = c + Offset(0, 0.05 * size);
    lm[ring[3]] = c - Offset(0, 0.05 * size);
  }
  return lm;
}

void main() {
  test('head turn and tilt', () {
    expect(FacePose.of(face())!.turn, closeTo(0.5, 1e-9));
    expect(FacePose.of(face(turn: 0.2))!.turn, closeTo(0.7, 1e-9));
    expect(FacePose.of(face(tilt: 0.1))!.tilt, greaterThan(FacePose.of(face())!.tilt));
  });

  test('guided face capture: five views, then a fit with real size from the iris', () {
    final s = FaceFitSession();
    void run(List<Offset> lm, int n) {
      for (var i = 0; i < n; i++) {
        s.feed(lm, brightness: 120);
      }
    }

    run(face(), FaceFitSession.framesPerView);
    expect(s.step, FaceStep.sideA);
    run(face(turn: 0.2), FaceFitSession.framesPerView);
    expect(s.step, FaceStep.sideB);
    run(face(turn: 0.2), 5); // same side again does not count
    expect(s.step, FaceStep.sideB);
    run(face(turn: -0.2), FaceFitSession.framesPerView);
    expect(s.step, FaceStep.up);
    run(face(tilt: -0.15), FaceFitSession.framesPerView);
    run(face(tilt: 0.15), FaceFitSession.framesPerView);
    expect(s.done, isTrue);

    final fit = s.result()!;
    expect(fit.eyeSpacing, closeTo(0.5, 1e-6));
    expect(fit.noseLength, closeTo(0.2, 1e-6));
    expect(fit.faceHeight, closeTo(1.2, 1e-6));
    // Iris is 0.1 of face width = 11.7 mm, so the face is 117 mm.
    expect(fit.faceWidthMm, closeTo(117, 0.01));
    expect(fit.turnRange, greaterThan(0.3));
  });

  test('bad frames are refused with a reason', () {
    final s = FaceFitSession();
    expect(s.feed(face(), brightness: 20).text, contains('dark'));
    expect(s.feed(face(size: 0.1), brightness: 120).text, contains('closer'));
    expect(s.feed(const [], brightness: 120).text, contains('face'));
    expect(s.progress, 0);
  });

  Map<String, BodyPoint> body({double shin = 0.2}) {
    BodyPoint b(double x, double y) => BodyPoint(Offset(x, y), 0.95);
    return {
      'leftShoulder': b(0.6, 0.2),
      'rightShoulder': b(0.4, 0.2),
      'leftElbow': b(0.65, 0.35),
      'rightElbow': b(0.35, 0.35),
      'leftWrist': b(0.67, 0.48),
      'rightWrist': b(0.33, 0.48),
      'leftHip': b(0.56, 0.5),
      'rightHip': b(0.44, 0.5),
      'leftKnee': b(0.56, 0.7),
      'rightKnee': b(0.44, 0.7),
      'leftAnkle': b(0.56, 0.7 + shin),
      'rightAnkle': b(0.44, 0.9),
    };
  }

  test('body capture stores bone ratios; impossible stretches are dropped', () {
    final s = BodyFitSession();
    for (var i = 0; i < BodyFitSession.frames; i++) {
      s.feed(body(), brightness: 120);
    }
    final fit = s.result()!;
    expect(fit.ratios['leftShin'], closeTo(1.0, 1e-6)); // 0.2 / 0.2 shoulder width
    expect(fit.ratios['leftThigh'], closeTo(1.0, 1e-6));

    final jump = fit.plausible(body(shin: 0.45));
    expect(jump.containsKey('leftAnkle'), isFalse);
    expect(jump.containsKey('rightAnkle'), isTrue);
    // A shorter-looking bone (pointing at the camera) is fine.
    expect(fit.plausible(body(shin: 0.1)).containsKey('leftAnkle'), isTrue);
  });

  test('fit, nudges and refit date survive a round trip', () {
    final at = DateTime(2026, 11, 18);
    final fit = PersonalFit(
      face: const FaceFit(eyeSpacing: 0.5, noseLength: 0.2, faceHeight: 1.2, faceWidthMm: 140),
      body: const BodyFit({'leftShin': 1.0}),
      faceNudge: const MirrorNudge(dx: 0.05, dy: -0.02, size: 1.2),
      at: at,
    );
    final back = PersonalFit.fromJson(fit.toJson())!;
    expect(back.face!.faceWidthMm, 140);
    expect(back.body!.ratios['leftShin'], 1.0);
    expect(back.faceNudge.dx, 0.05);
    expect(back.faceNudge.size, 1.2);
    expect(back.isStale(at.add(const Duration(days: 10))), isFalse);
    expect(back.isStale(at.add(const Duration(days: 31))), isTrue);
    expect(MirrorNudge.fromJson({'dx': 9, 'size': 9}).dx, 0.5); // clamped
  });
}
