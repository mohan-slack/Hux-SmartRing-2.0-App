/// Runs GNM's small face-point model (GLR edge_xxs) on the phone with
/// LiteRT (flutter_litert). Frames stay in memory; nothing is saved or
/// sent. The pure parts ([GlrImage], [glrCrop], [GlrOutputs]) are
/// unit-tested; [GlrEngine] needs the model file (GlrModelStore).
library;

import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'dart:ui' show Rect;

import 'package:flutter_litert/flutter_litert.dart';

import 'glr_landmarks.dart';

/// An RGB photo or camera frame, 3 bytes per pixel, rows packed.
class GlrImage {
  final int width, height;
  final Uint8List rgb;

  GlrImage(this.width, this.height, this.rgb) {
    if (rgb.length != width * height * 3) throw ArgumentError('rgb length ${rgb.length} != $width×$height×3');
  }
}

/// The model's input: the square [roi] of [img] resized to roi.size,
/// bilinear, black outside the photo (GNM: warpAffine, INTER_LINEAR,
/// BORDER_CONSTANT). Big downscales first average blocks of pixels, as
/// GNM's INTER_AREA pre-shrink does, so the crop isn't grainy.
Uint8List glrCrop(GlrImage img, GlrRoi roi) {
  final n = roi.size;
  final out = Uint8List(n * n * 3);
  final scale = roi.scale; // photo pixels per crop pixel
  // Average over a block when one crop pixel covers more than 2 photo pixels.
  final block = math.max(1, (scale / 2).floor());
  final w = img.width, h = img.height, src = img.rgb;
  final left = roi.source.left, top = roi.source.top;

  int sample(double x, double y, int c) {
    // Bilinear at (x, y) in photo pixels (pixel centres at +0.5); 0 outside.
    final fx = x - 0.5, fy = y - 0.5;
    final x0 = fx.floor(), y0 = fy.floor();
    final ax = fx - x0, ay = fy - y0;
    double px(int xi, int yi) => (xi < 0 || yi < 0 || xi >= w || yi >= h) ? 0 : src[(yi * w + xi) * 3 + c].toDouble();
    final upper = px(x0, y0) * (1 - ax) + px(x0 + 1, y0) * ax;
    final lower = px(x0, y0 + 1) * (1 - ax) + px(x0 + 1, y0 + 1) * ax;
    return (upper * (1 - ay) + lower * ay).round().clamp(0, 255);
  }

  for (var j = 0; j < n; j++) {
    for (var i = 0; i < n; i++) {
      final cx = left + (i + 0.5) * scale, cy = top + (j + 0.5) * scale;
      final o = (j * n + i) * 3;
      for (var c = 0; c < 3; c++) {
        if (block == 1) {
          out[o + c] = sample(cx, cy, c);
        } else {
          var sum = 0;
          for (var by = 0; by < block; by++) {
            for (var bx = 0; bx < block; bx++) {
              sum += sample(cx + (bx - (block - 1) / 2), cy + (by - (block - 1) / 2), c);
            }
          }
          out[o + c] = (sum / (block * block)).round();
        }
      }
    }
  }
  return out;
}

/// Which output tensor is which: points [1, N, 2], variances [1, N, 1]
/// (matched by shape, so tensor naming in the file doesn't matter).
class GlrOutputs {
  final int points, variances, count;
  const GlrOutputs(this.points, this.variances, this.count);

  static GlrOutputs? fromShapes(List<List<int>> shapes) {
    int? p, v;
    for (var i = 0; i < shapes.length; i++) {
      final s = shapes[i];
      if (s.length == 3 && s[0] == 1 && s[2] == 2) p = i;
      if ((s.length == 3 && s[0] == 1 && s[2] == 1) || (s.length == 2 && s[0] == 1)) v = i;
    }
    if (p == null || v == null || shapes[p][1] != shapes[v][1]) return null;
    return GlrOutputs(p, v, shapes[p][1]);
  }
}

class GlrEngine {
  final Interpreter _interpreter;
  final IsolateInterpreter _isolate;
  final GlrOutputs _outputs;
  final GlrRoles roles;

  GlrEngine._(this._interpreter, this._isolate, this._outputs, this.roles);

  /// Opens the checked model file; null if it can't run here (then
  /// check-ins keep using MediaPipe).
  static Future<GlrEngine?> open(File model, GlrRoles roles) async {
    Interpreter? interpreter;
    try {
      interpreter = Interpreter.fromFile(model, options: InterpreterOptions()..threads = 2);
      final input = interpreter.getInputTensor(0).shape;
      if (input.length != 4 || input[1] != roles.inputSize || input[2] != roles.inputSize || input[3] != 3) {
        throw StateError('unexpected input $input');
      }
      final outputs = GlrOutputs.fromShapes([for (final t in interpreter.getOutputTensors()) t.shape]);
      if (outputs == null || outputs.count != roles.points) throw StateError('unexpected outputs');
      final isolate = await IsolateInterpreter.create(address: interpreter.address);
      return GlrEngine._(interpreter, isolate, outputs, roles);
    } catch (_) {
      interpreter?.close();
      return null;
    }
  }

  /// The model on one crop of [img]; points in photo pixels.
  Future<GlrPoints?> run(GlrImage img, GlrRoi roi) async {
    try {
      // Cropping touches every pixel: do it off the UI thread.
      final input = await _crop(img, roi);
      final pts = Float32List(_outputs.count * 2);
      final vars = Float32List(_outputs.count);
      await _isolate.runForMultipleInputs([input], {_outputs.points: pts.buffer, _outputs.variances: vars.buffer});
      return GlrPoints.fromModel(pts, vars, roi);
    } catch (_) {
      return null;
    }
  }

  /// In a static helper so the isolate closure captures only its arguments.
  static Future<Uint8List> _crop(GlrImage img, GlrRoi roi) => Isolate.run(() => glrCrop(img, roi));

  /// Face points for a whole photo or frame (see [GlrLocator]). With a
  /// [hint] box (last frame's face) one run is usually enough.
  Future<GlrPoints?> locate(GlrImage img, {Rect? hint}) =>
      GlrLocator(roles, (roi) => run(img, roi), maxSteps: hint == null ? 3 : 1)
          .locate(img.width.toDouble(), img.height.toDouble(), hint: hint);

  Future<void> close() async {
    await _isolate.close();
    _interpreter.close();
  }
}
