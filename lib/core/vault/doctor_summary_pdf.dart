/// Draws a [DoctorSummary] as an A4 PDF (pdf package).
///
/// Latin text uses the built-in Helvetica. Text in Indian scripts
/// (Hindi, Telugu, Tamil, Kannada, Malayalam…) needs proper shaping —
/// joined letters and vowel signs — which the PDF library can't do, so
/// such text is drawn by the phone's own text engine and fonts
/// ([TextRasterizer]) and placed in the PDF as a crisp image.
library;

import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'doctor_summary.dart';

/// Draws [text] as a PNG at [fontSize] points (rendered at a higher
/// resolution), wrapping at [maxWidth] points. Returns the PNG and its
/// size in points.
typedef TextRasterizer = Future<({Uint8List png, double width, double height})> Function(
  String text, {
  required double fontSize,
  required bool bold,
  required double maxWidth,
});

class DoctorSummaryPdf {
  const DoctorSummaryPdf._();

  static const _ink = PdfColor.fromInt(0xFF1B1925);
  static const _muted = PdfColor.fromInt(0xFF5F5A6E);
  static const _accent = PdfColor.fromInt(0xFF4453D6);

  static const _swaps = {
    '–': '-', '—': '-', '−': '-', '…': '...', '‘': "'", '’': "'", '“': '"', '”': '"',
    '·': ' - ', '•': '-', '₹': 'Rs ', 'µ': 'u', 'μ': 'u', '≤': '<=', '≥': '>=', '½': '1/2',
  };

  /// True when [s] has letters the built-in font can't show.
  static bool needsShaping(String s) {
    for (final r in s.runes) {
      if (r > 0xFF && !_swaps.containsKey(String.fromCharCode(r))) return true;
    }
    return false;
  }

  /// The built-in PDF font covers Latin-1 only: swap common symbols and
  /// drop anything else, so no box characters appear.
  static String clean(String s) {
    final b = StringBuffer();
    for (final r in s.runes) {
      final ch = String.fromCharCode(r);
      final swap = _swaps[ch];
      if (swap != null) {
        b.write(swap);
      } else if (r <= 0xFF) {
        b.write(ch);
      } else {
        b.write('?');
      }
    }
    return b.toString();
  }

  static Future<Uint8List> render(DoctorSummary s, {TextRasterizer? rasterize}) async {
    // Pre-draw every Indian-script string (the PDF is built synchronously).
    final images = <String, pw.MemoryImage>{};
    final sizes = <String, (double, double)>{};
    String key(String t, double size, bool bold) => '$size|$bold|$t';
    Future<void> prep(String t, double size, bool bold, double maxWidth) async {
      final r = rasterize;
      if (r == null || !needsShaping(t) || images.containsKey(key(t, size, bold))) return;
      try {
        final out = await r(t, fontSize: size, bold: bold, maxWidth: maxWidth);
        images[key(t, size, bold)] = pw.MemoryImage(out.png);
        sizes[key(t, size, bold)] = (out.width, out.height);
      } catch (_) {
        // Falls back to cleaned text.
      }
    }

    const cellW = 150.0;
    if (s.name != null) await prep(s.name!, 11, false, 400);
    for (final t in s.tables) {
      for (final h in t.headers) {
        await prep(h, 9, true, cellW);
      }
      for (final row in t.rows) {
        for (final c in row) {
          await prep(c, 9, false, cellW);
        }
      }
    }

    pw.Widget txt(String t, pw.TextStyle style, {double size = 9, bool bold = false}) {
      final k = key(t, size, bold);
      final img = images[k];
      if (img != null) {
        final (w, h) = sizes[k]!;
        return pw.Image(img, width: w, height: h);
      }
      return pw.Text(clean(t), style: style);
    }

    pw.Widget table(SummaryTable t) {
      const head = pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: _ink);
      const body = pw.TextStyle(fontSize: 9, color: _ink);
      pw.Widget cell(pw.Widget child) => pw.Padding(padding: const pw.EdgeInsets.all(4), child: child);
      return pw.Table(
        border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.5),
        children: [
          pw.TableRow(
            decoration: const pw.BoxDecoration(color: PdfColors.grey200),
            children: [for (final h in t.headers) cell(txt(h, head, bold: true))],
          ),
          for (final r in t.rows) pw.TableRow(children: [for (final c in r) cell(txt(c, body))]),
        ],
      );
    }

    final doc = pw.Document(title: 'Health summary', author: 'HUX', creator: 'HUX');
    final made = DoctorSummaryDate.format(s.made);
    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(36, 36, 36, 40),
      footer: (ctx) => pw.Container(
        alignment: pw.Alignment.centerRight,
        margin: const pw.EdgeInsets.only(top: 8),
        child: pw.Text(
          clean('Made with HUX on $made  -  page ${ctx.pageNumber} of ${ctx.pagesCount}'),
          style: const pw.TextStyle(fontSize: 8, color: _muted),
        ),
      ),
      build: (ctx) => [
        pw.Text('Health summary', style: const pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold, color: _ink)),
        pw.SizedBox(height: 4),
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.center,
          children: [
            if (s.name != null) ...[
              txt(s.name!, const pw.TextStyle(fontSize: 11, color: _muted), size: 11),
              pw.Text('  -  ', style: const pw.TextStyle(fontSize: 11, color: _muted)),
            ],
            pw.Text('Made $made', style: const pw.TextStyle(fontSize: 11, color: _muted)),
          ],
        ),
        pw.SizedBox(height: 8),
        pw.Container(
          padding: const pw.EdgeInsets.all(8),
          decoration: pw.BoxDecoration(border: pw.Border.all(color: _muted, width: 0.5)),
          child: pw.Text(clean(DoctorSummary.disclaimer), style: const pw.TextStyle(fontSize: 9, color: _muted)),
        ),
        for (final t in s.tables) ...[
          pw.SizedBox(height: 16),
          pw.Text(clean(t.title), style: const pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold, color: _accent)),
          if (t.note != null) pw.Text(clean(t.note!), style: const pw.TextStyle(fontSize: 9, color: _muted)),
          pw.SizedBox(height: 4),
          table(t),
        ],
      ],
    ));
    return doc.save();
  }
}

/// Date formatting shared with the summary text.
class DoctorSummaryDate {
  const DoctorSummaryDate._();
  static String format(DateTime d) {
    const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${d.day} ${m[d.month - 1]} ${d.year}';
  }
}
