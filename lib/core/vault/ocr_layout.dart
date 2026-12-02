/// Turns text-recognition output (lines with boxes) back into table rows.
///
/// On-phone text recognition returns a lab report's columns as separate
/// blocks ("Haemoglobin" … later "13.5" … later "g/dL"). Lab parsing
/// needs them on one line, so lines whose vertical centres line up are
/// joined left to right with a wide gap.
library;

class OcrLine {
  final String text;
  final double left;
  final double top;
  final double right;
  final double bottom;

  const OcrLine(this.text, {required this.left, required this.top, required this.right, required this.bottom});

  double get height => bottom - top;
  double get centerY => (top + bottom) / 2;
}

class OcrLayout {
  const OcrLayout._();

  /// Rows of text, top to bottom; columns separated by three spaces.
  static String rows(List<OcrLine> lines) {
    final items = [for (final l in lines) if (l.text.trim().isNotEmpty && l.height > 0) l]
      ..sort((a, b) => a.centerY.compareTo(b.centerY));
    if (items.isEmpty) return '';
    final heights = items.map((l) => l.height).toList()..sort();
    final typical = heights[heights.length ~/ 2];

    final rows = <List<OcrLine>>[];
    for (final l in items) {
      final row = rows.isEmpty ? null : rows.last;
      if (row != null) {
        final c = row.map((r) => r.centerY).reduce((a, b) => a + b) / row.length;
        // Same row when centres are within about half a text line.
        if ((l.centerY - c).abs() <= typical * 0.55) {
          row.add(l);
          continue;
        }
      }
      rows.add([l]);
    }
    return [
      for (final row in rows) (row..sort((a, b) => a.left.compareTo(b.left))).map((l) => l.text.trim()).join('   '),
    ].join('\n');
  }
}
