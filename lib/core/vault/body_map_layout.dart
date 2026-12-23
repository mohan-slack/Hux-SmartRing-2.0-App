/// Where each body part sits on the Body Map figure, front and back.
///
/// Coordinates are in a 100 × 200 design box (the screen scales it).
/// Front view shows the person facing you, so their RIGHT side is on the
/// screen's LEFT; the back view is the other way round. Pure Dart, so the
/// hit-testing is unit-tested.
library;

import 'dart:ui';

import 'vault_models.dart';

class BodyRegion {
  final BodyPart part;
  final BodySide? side;
  final bool front;
  final Rect rect;

  /// Drawn and hit-tested as an oval (head, joints) instead of a box.
  final bool oval;

  const BodyRegion(this.part, this.rect, {this.side, required this.front, this.oval = false});

  Offset get center => rect.center;

  bool contains(Offset p) {
    if (!oval) return rect.contains(p);
    final c = rect.center;
    final rx = rect.width / 2;
    final ry = rect.height / 2;
    final dx = (p.dx - c.dx) / rx;
    final dy = (p.dy - c.dy) / ry;
    return dx * dx + dy * dy <= 1;
  }

  String get label => part.paired && side != null ? '${side!.label} ${part.label.toLowerCase()}' : part.label;
}

class BodyMapLayout {
  const BodyMapLayout._();

  static const width = 100.0;
  static const height = 200.0;

  /// Parts drawn on both views, keyed by (screen-left box, screen-right box).
  static const _pairs = <BodyPart, (Rect, Rect, bool)>{
    BodyPart.shoulder: (Rect.fromLTRB(25, 38, 39, 49), Rect.fromLTRB(61, 38, 75, 49), true),
    BodyPart.upperArm: (Rect.fromLTRB(23, 49, 34, 70), Rect.fromLTRB(66, 49, 77, 70), false),
    BodyPart.elbow: (Rect.fromLTRB(21, 70, 32, 79), Rect.fromLTRB(68, 70, 79, 79), true),
    BodyPart.forearm: (Rect.fromLTRB(19, 79, 30, 96), Rect.fromLTRB(70, 79, 81, 96), false),
    BodyPart.wrist: (Rect.fromLTRB(18, 96, 29, 102), Rect.fromLTRB(71, 96, 82, 102), true),
    BodyPart.hand: (Rect.fromLTRB(15, 102, 30, 117), Rect.fromLTRB(70, 102, 85, 117), true),
    BodyPart.hip: (Rect.fromLTRB(36, 84, 50, 97), Rect.fromLTRB(50, 84, 64, 97), false),
    BodyPart.thigh: (Rect.fromLTRB(37, 97, 49.5, 130), Rect.fromLTRB(50.5, 97, 63, 130), false),
    BodyPart.knee: (Rect.fromLTRB(37, 130, 49.5, 141), Rect.fromLTRB(50.5, 130, 63, 141), true),
    BodyPart.leg: (Rect.fromLTRB(38, 141, 49, 175), Rect.fromLTRB(51, 141, 62, 175), false),
    BodyPart.ankle: (Rect.fromLTRB(38, 175, 49, 181), Rect.fromLTRB(51, 175, 62, 181), true),
    BodyPart.foot: (Rect.fromLTRB(34, 181, 49, 192), Rect.fromLTRB(51, 181, 66, 192), true),
  };

  static final List<BodyRegion> regions = _build();

  static List<BodyRegion> _build() {
    final out = <BodyRegion>[
      // Front: head and face.
      const BodyRegion(BodyPart.eyes, Rect.fromLTRB(41, 12, 59, 18), front: true),
      const BodyRegion(BodyPart.nose, Rect.fromLTRB(46.5, 17, 53.5, 24), front: true),
      const BodyRegion(BodyPart.mouth, Rect.fromLTRB(44, 24.5, 56, 29.5), front: true),
      const BodyRegion(BodyPart.ears, Rect.fromLTRB(34, 13, 38.5, 24), front: true),
      const BodyRegion(BodyPart.ears, Rect.fromLTRB(61.5, 13, 66, 24), front: true),
      const BodyRegion(BodyPart.face, Rect.fromLTRB(38, 4, 62, 33), front: true, oval: true),
      const BodyRegion(BodyPart.neck, Rect.fromLTRB(44, 32, 56, 39), front: true),
      const BodyRegion(BodyPart.heart, Rect.fromLTRB(50.5, 46, 57.5, 55), front: true, oval: true),
      const BodyRegion(BodyPart.chest, Rect.fromLTRB(36, 39, 64, 63), front: true),
      const BodyRegion(BodyPart.abdomen, Rect.fromLTRB(37, 63, 63, 84), front: true),
      // Back.
      const BodyRegion(BodyPart.head, Rect.fromLTRB(38, 4, 62, 33), front: false, oval: true),
      const BodyRegion(BodyPart.neck, Rect.fromLTRB(44, 32, 56, 39), front: false),
      const BodyRegion(BodyPart.spine, Rect.fromLTRB(47.5, 39, 52.5, 84), front: false),
      const BodyRegion(BodyPart.upperBack, Rect.fromLTRB(36, 39, 64, 63), front: false),
      const BodyRegion(BodyPart.lowerBack, Rect.fromLTRB(37, 63, 63, 84), front: false),
    ];
    for (final e in _pairs.entries) {
      final (left, right, oval) = e.value;
      // Front: screen-left is the person's right.
      out.add(BodyRegion(e.key, left, side: BodySide.right, front: true, oval: oval));
      out.add(BodyRegion(e.key, right, side: BodySide.left, front: true, oval: oval));
      // Back: screen-left is the person's left.
      out.add(BodyRegion(e.key, left, side: BodySide.left, front: false, oval: oval));
      out.add(BodyRegion(e.key, right, side: BodySide.right, front: false, oval: oval));
    }
    return out;
  }

  /// Parts with no place on the figure: picked from a list instead.
  static const offFigure = [BodyPart.lungs, BodyPart.skin, BodyPart.wholeBody];

  static List<BodyRegion> view({required bool front}) => [for (final r in regions) if (r.front == front) r];

  /// The smallest region under [p] (so the nose wins over the face, and
  /// the spine over the back), or null.
  static BodyRegion? hit(Offset p, {required bool front}) {
    BodyRegion? best;
    for (final r in view(front: front)) {
      if (!r.contains(p)) continue;
      if (best == null || r.rect.width * r.rect.height < best.rect.width * best.rect.height) best = r;
    }
    return best;
  }

  /// Where a part (and side) is drawn on a view, or null if not there.
  static BodyRegion? find(BodyPart part, BodySide? side, {required bool front}) {
    for (final r in view(front: front)) {
      if (r.part != part) continue;
      if (!part.paired || side == null || side == BodySide.both || r.side == side) return r;
    }
    return null;
  }
}
