import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:hux_app/core/face/glr_engine.dart';
import 'package:hux_app/core/face/glr_landmarks.dart';

void main() {
  test('crop: inside the photo copies pixels, outside is black', () {
    // 4×4 photo, pixel value = 10 * (x + y) in every channel.
    final rgb = Uint8List(4 * 4 * 3);
    for (var y = 0; y < 4; y++) {
      for (var x = 0; x < 4; x++) {
        rgb.fillRange((y * 4 + x) * 3, (y * 4 + x) * 3 + 3, 10 * (x + y));
      }
    }
    final img = GlrImage(4, 4, rgb);
    // Crop exactly the photo at 1:1.
    final same = glrCrop(img, const GlrRoi(Rect.fromLTWH(0, 0, 4, 4), 4));
    expect(same, rgb);
    // A crop twice the size, centred: the outer ring is black.
    final big = glrCrop(img, const GlrRoi(Rect.fromLTWH(-2, -2, 8, 8), 8));
    expect(big.sublist(0, 3), [0, 0, 0]);
    expect(big[((4 * 8) + 4) * 3], greaterThan(0));
  });

  test('crop: large downscale averages instead of skipping pixels', () {
    // Stripes 1 px wide: a plain sample would hit only black or only white.
    const w = 64;
    final rgb = Uint8List(w * w * 3);
    for (var y = 0; y < w; y++) {
      for (var x = 0; x < w; x++) {
        if (x.isEven) rgb.fillRange((y * w + x) * 3, (y * w + x) * 3 + 3, 200);
      }
    }
    final out = glrCrop(GlrImage(w, w, rgb), const GlrRoi(Rect.fromLTWH(0, 0, w + 0.0, w + 0.0), 8));
    final mid = out[(4 * 8 + 4) * 3];
    expect(mid, inInclusiveRange(60, 140));
  });

  test('outputs are matched by shape, in any order', () {
    expect(GlrOutputs.fromShapes([
      [1, 729, 1],
      [1, 729, 2]
    ])!.points, 1);
    final o = GlrOutputs.fromShapes([
      [1, 729, 2],
      [1, 729, 1]
    ])!;
    expect((o.points, o.variances, o.count), (0, 1, 729));
    expect(GlrOutputs.fromShapes([
      [1, 729, 2]
    ]), isNull);
  });

  test('image size is checked', () {
    expect(() => GlrImage(2, 2, Uint8List(5)), throwsArgumentError);
  });
}
