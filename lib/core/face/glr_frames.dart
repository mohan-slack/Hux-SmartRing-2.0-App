/// Camera frame → upright RGB [GlrImage] for GNM's face-point model.
/// Pure Dart (unit-tested). Frames stay in memory, never saved.
library;

import 'dart:typed_data';

import 'glr_engine.dart';

enum GlrPixelFormat { nv21, bgra }

/// [rotation]: degrees to turn the frame clockwise to make it upright
/// (the camera's sensor orientation), 0 / 90 / 180 / 270.
GlrImage glrImageFromFrame({
  required Uint8List bytes,
  required int width,
  required int height,
  required int bytesPerRow,
  required GlrPixelFormat format,
  required int rotation,
}) {
  final r = ((rotation % 360) + 360) % 360;
  final upW = (r == 90 || r == 270) ? height : width;
  final upH = (r == 90 || r == 270) ? width : height;
  final out = Uint8List(upW * upH * 3);
  final uvStart = bytesPerRow * height;
  var o = 0;
  for (var v = 0; v < upH; v++) {
    for (var u = 0; u < upW; u++) {
      // Upright (u, v) ← source (x, y).
      final int x, y;
      switch (r) {
        case 90:
          x = v;
          y = height - 1 - u;
        case 180:
          x = width - 1 - u;
          y = height - 1 - v;
        case 270:
          x = width - 1 - v;
          y = u;
        default:
          x = u;
          y = v;
      }
      int red, green, blue;
      if (format == GlrPixelFormat.bgra) {
        final i = y * bytesPerRow + x * 4;
        blue = bytes[i];
        green = bytes[i + 1];
        red = bytes[i + 2];
      } else {
        final yy = bytes[y * bytesPerRow + x];
        final uv = uvStart + (y >> 1) * bytesPerRow + (x & ~1);
        final vv = bytes[uv] - 128, uu = bytes[uv + 1] - 128;
        red = (yy + 1.402 * vv).round();
        green = (yy - 0.344136 * uu - 0.714136 * vv).round();
        blue = (yy + 1.772 * uu).round();
      }
      out[o++] = red.clamp(0, 255);
      out[o++] = green.clamp(0, 255);
      out[o++] = blue.clamp(0, 255);
    }
  }
  return GlrImage(upW, upH, out);
}
