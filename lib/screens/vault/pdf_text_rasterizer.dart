/// Draws text in any Indian script with the phone's own fonts and text
/// shaping (what the PDF library can't do), as a PNG for the doctor PDF.
library;

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

/// [TextRasterizer] for DoctorSummaryPdf.render.
Future<({Uint8List png, double width, double height})> rasterizePdfText(
  String text, {
  required double fontSize,
  required bool bold,
  required double maxWidth,
}) async {
  // 4× points ≈ 288 dpi: sharp when printed.
  const scale = 4.0;
  final builder = ui.ParagraphBuilder(ui.ParagraphStyle(
    fontSize: fontSize * scale,
    fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
    height: 1.25,
  ))
    ..pushStyle(ui.TextStyle(color: const Color(0xFF1B1925)))
    ..addText(text);
  final paragraph = builder.build()..layout(ui.ParagraphConstraints(width: maxWidth * scale));
  final w = math.max(1, math.min(paragraph.maxIntrinsicWidth, maxWidth * scale).ceil());
  final h = math.max(1, paragraph.height.ceil());
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawParagraph(paragraph, Offset.zero);
  final image = await recorder.endRecording().toImage(w, h);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  paragraph.dispose();
  return (png: data!.buffer.asUint8List(), width: w / scale, height: h / scale);
}
