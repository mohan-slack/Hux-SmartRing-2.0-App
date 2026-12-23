import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hux_app/core/face/glr_engine.dart';
import 'package:hux_app/core/face/glr_frames.dart';

void main() {
  // 3×2 BGRA frame, each pixel's red = 10*x + 100*y (green, blue 0).
  Uint8List bgra() {
    final b = Uint8List(3 * 2 * 4);
    for (var y = 0; y < 2; y++) {
      for (var x = 0; x < 3; x++) {
        b[(y * 3 + x) * 4 + 2] = 10 * x + 100 * y;
      }
    }
    return b;
  }

  int redAt(GlrImage img, int u, int v) => img.rgb[(v * img.width + u) * 3];

  test('BGRA, no rotation: red channel copied', () {
    final img = glrImageFromFrame(bytes: bgra(), width: 3, height: 2, bytesPerRow: 12, format: GlrPixelFormat.bgra, rotation: 0);
    expect((img.width, img.height), (3, 2));
    expect(redAt(img, 2, 1), 120);
  });

  test('rotation 90: frame turned clockwise, width and height swap', () {
    final img = glrImageFromFrame(bytes: bgra(), width: 3, height: 2, bytesPerRow: 12, format: GlrPixelFormat.bgra, rotation: 90);
    expect((img.width, img.height), (2, 3));
    // Source bottom-left (0,1) ends up top-left after a clockwise turn.
    expect(redAt(img, 0, 0), 100);
    // Source top-left (0,0) ends up top-right.
    expect(redAt(img, 1, 0), 0);
    expect(redAt(img, 1, 2), 20);
  });

  test('rotation 180 and 270', () {
    final r180 = glrImageFromFrame(bytes: bgra(), width: 3, height: 2, bytesPerRow: 12, format: GlrPixelFormat.bgra, rotation: 180);
    expect(redAt(r180, 0, 0), 120);
    final r270 = glrImageFromFrame(bytes: bgra(), width: 3, height: 2, bytesPerRow: 12, format: GlrPixelFormat.bgra, rotation: 270);
    expect((r270.width, r270.height), (2, 3));
    // Source top-right (2,0) ends up top-left after turning anticlockwise.
    expect(redAt(r270, 0, 0), 20);
  });

  test('NV21 grey (U = V = 128) gives grey RGB, padded rows respected', () {
    const w = 4, h = 2, stride = 6;
    final b = Uint8List(stride * h + stride * (h ~/ 2));
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        b[y * stride + x] = 90;
      }
    }
    b.fillRange(stride * h, b.length, 128);
    final img = glrImageFromFrame(bytes: b, width: w, height: h, bytesPerRow: stride, format: GlrPixelFormat.nv21, rotation: 0);
    expect(img.rgb.every((c) => c == 90), isTrue);
  });
}
