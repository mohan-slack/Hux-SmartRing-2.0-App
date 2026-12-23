/// Mirror view: glows land on the right part and side, and stay steady.
import 'package:flutter_test/flutter_test.dart';
import 'package:hux_app/core/vault/mirror_anchors.dart';
import 'package:hux_app/core/vault/vault_models.dart';

void main() {
  // A person facing the camera, already mirrored: their left is on the
  // right of the picture.
  final pts = <String, BodyPoint>{
    'nose': const BodyPoint(Offset(0.5, 0.1), 0.99),
    'leftShoulder': const BodyPoint(Offset(0.6, 0.25), 0.99),
    'rightShoulder': const BodyPoint(Offset(0.4, 0.25), 0.99),
    'leftElbow': const BodyPoint(Offset(0.65, 0.4), 0.9),
    'leftWrist': const BodyPoint(Offset(0.66, 0.52), 0.9),
    'leftHip': const BodyPoint(Offset(0.57, 0.55), 0.95),
    'rightHip': const BodyPoint(Offset(0.43, 0.55), 0.95),
    'leftKnee': const BodyPoint(Offset(0.57, 0.75), 0.9),
    'rightKnee': const BodyPoint(Offset(0.43, 0.75), 0.2), // hidden
    'leftAnkle': const BodyPoint(Offset(0.57, 0.95), 0.9),
  };

  test('joints use the person\'s own side', () {
    expect(MirrorAnchors.body(pts, BodyPart.knee, BodySide.left), [const Offset(0.57, 0.75)]);
    expect(MirrorAnchors.body(pts, BodyPart.elbow, BodySide.left), [const Offset(0.65, 0.4)]);
  });

  test('segments sit between their joints', () {
    final shin = MirrorAnchors.body(pts, BodyPart.leg, BodySide.left).single;
    expect(shin.dx, closeTo(0.57, 1e-9));
    expect(shin.dy, closeTo(0.85, 1e-9));
  });

  test('low-confidence points are not lit', () {
    expect(MirrorAnchors.body(pts, BodyPart.knee, BodySide.right), isEmpty);
    // No side: only the side the camera can see.
    expect(MirrorAnchors.body(pts, BodyPart.knee, null), [const Offset(0.57, 0.75)]);
  });

  test('torso parts come from the shoulder and hip lines', () {
    final chest = MirrorAnchors.body(pts, BodyPart.chest, null).single;
    expect(chest.dx, closeTo(0.5, 1e-9));
    expect(chest.dy, closeTo(0.325, 1e-9));
    final heart = MirrorAnchors.body(pts, BodyPart.heart, null).single;
    expect(heart.dx, greaterThan(0.5)); // towards their left
    expect(MirrorAnchors.body(pts, BodyPart.head, null), [const Offset(0.5, 0.1)]);
    expect(MirrorAnchors.bodyScale(pts), closeTo(0.2, 1e-9));
  });

  test('face parts from the mesh', () {
    final lm = List<Offset>.filled(478, const Offset(0.5, 0.5));
    lm[MirrorAnchors.forehead] = const Offset(0.5, 0.2);
    lm[MirrorAnchors.chin] = const Offset(0.5, 0.6);
    lm[MirrorAnchors.noseBridge] = const Offset(0.5, 0.35);
    lm[MirrorAnchors.noseTip] = const Offset(0.5, 0.45);
    lm[MirrorAnchors.rightFaceEdge] = const Offset(0.35, 0.4);
    lm[MirrorAnchors.leftFaceEdge] = const Offset(0.65, 0.4);
    final nose = MirrorAnchors.face(lm, BodyPart.nose).single;
    expect(nose.dx, closeTo(0.5, 1e-9));
    expect(nose.dy, closeTo(0.4, 1e-9));
    expect(MirrorAnchors.face(lm, BodyPart.ears), [const Offset(0.35, 0.4), const Offset(0.65, 0.4)]);
    expect(MirrorAnchors.faceWidth(lm), closeTo(0.3, 1e-9));
    final neck = MirrorAnchors.face(lm, BodyPart.neck).single;
    expect(neck.dy, greaterThan(0.6));
    expect(MirrorAnchors.face(const [], BodyPart.nose), isEmpty);
  });

  test('smoothing calms jitter but follows real moves', () {
    final f = OneEuroFilter(minCutoff: 1.0, beta: 0.0);
    var t = Duration.zero;
    double last = 0;
    for (var i = 0; i < 30; i++) {
      t += const Duration(milliseconds: 33);
      last = f.filter(i.isEven ? 0.51 : 0.49, t);
    }
    expect((last - 0.5).abs(), lessThan(0.006)); // jitter of ±0.01 shrinks
    for (var i = 0; i < 60; i++) {
      t += const Duration(milliseconds: 33);
      last = f.filter(0.8, t);
    }
    expect(last, closeTo(0.8, 0.01)); // a real move is followed
  });
}
