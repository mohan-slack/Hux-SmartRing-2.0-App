/// Camera / gallery capture and on-phone text reading for the Vault.
///
/// - Capture: the system document scanner (Google ML Kit on Android,
///   Apple VisionKit on iPhone) — edge detection, auto-crop, several
///   pages, and the user can turn the flash on in the scanner.
/// - Reading: Google ML Kit text recognition, fully offline (Latin
///   script in this version).
/// - Pages are shrunk to at most 2000 px and re-encoded as JPEG (which
///   also drops location and other EXIF data) before they are
///   encrypted; the scanner's own temporary files are then removed.
library;

import 'dart:io';

import 'package:cunning_document_scanner/cunning_document_scanner.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image/image.dart' as img;
import 'package:printing/printing.dart';

import 'hindi_text.dart';
import 'ocr_layout.dart';

class ScannedPages {
  /// JPEG bytes, page order.
  final List<Uint8List> pages;

  /// Text read on the phone, rows rebuilt (ocr_layout.dart).
  final String text;

  const ScannedPages(this.pages, this.text);
}

enum ScanSource { camera, gallery, pdf }

abstract class DocScanner {
  /// Null when the user cancels.
  Future<ScannedPages?> scan(ScanSource source);

  /// A PDF or photo shared into HUX from another app (WhatsApp, Files,
  /// email). Null when this scanner can't read files.
  Future<ScannedPages?> fromFile(String path) async => null;
}

class DocScanException implements Exception {
  final String message;
  const DocScanException(this.message);
  @override
  String toString() => message;
}

class DeviceDocScanner implements DocScanner {
  static const maxPages = 8;

  /// Largest PDF HUX will open, bytes.
  static const maxPdfBytes = 25 * 1024 * 1024;

  /// Photos HUX accepts from other apps (by file extension).
  static const imageExtensions = {'jpg', 'jpeg', 'png', 'webp'};

  @override
  Future<ScannedPages?> fromFile(String path) async {
    final file = File(path);
    if (!await file.exists()) return null;
    if (await file.length() > maxPdfBytes) {
      throw const DocScanException('That file is too big (over 25 MB).');
    }
    final ext = path.split('.').last.toLowerCase();
    if (ext == 'pdf') return _pdfBytes(await file.readAsBytes());
    if (!imageExtensions.contains(ext)) {
      throw const DocScanException('HUX can read PDFs and photos of reports.');
    }
    final reader = PageReader();
    try {
      final text = await reader.read(path);
      final page = await compute(shrinkPage, await file.readAsBytes());
      return ScannedPages([page], text);
    } finally {
      await reader.close();
    }
  }

  @override
  Future<ScannedPages?> scan(ScanSource source) async {
    if (source == ScanSource.pdf) return _pdf();
    final ScanResult? result;
    try {
      result = await CunningDocumentScanner.scanDocuments(
        noOfPages: maxPages,
        scannerSource: source == ScanSource.camera ? ScannerSource.camera : ScannerSource.gallery,
      );
    } on CunningDocumentScannerException catch (e) {
      throw DocScanException(e.code == 'permission_denied'
          ? 'HUX needs camera access to scan. You can allow it in Settings.'
          : "The scanner couldn't start. Try again.");
    }
    if (result == null || result.images.isEmpty) return null;

    final reader = PageReader();
    final pages = <Uint8List>[];
    final texts = <String>[];
    try {
      for (final path in result.images) {
        texts.add(await reader.read(path));
        final raw = await File(path).readAsBytes();
        pages.add(await compute(shrinkPage, raw));
      }
    } finally {
      await reader.close();
      for (final path in result.images) {
        try {
          await File(path).delete();
        } catch (_) {}
      }
    }
    return ScannedPages(pages, texts.join('\n\n'));
  }
}

extension on DeviceDocScanner {
  /// A PDF from the phone's files (lab portals, hospital email): each
  /// page is drawn to an image, read on the phone, then kept like a scan.
  Future<ScannedPages?> _pdf() async {
    final file = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['pdf']);
    if (file == null) return null;
    if ((await file.length() ?? 0) > DeviceDocScanner.maxPdfBytes) {
      throw const DocScanException('That PDF is too big (over 25 MB).');
    }
    return _pdfBytes(await file.readAsBytes());
  }

  Future<ScannedPages> _pdfBytes(Uint8List bytes) async {
    final reader = PageReader();
    final pages = <Uint8List>[];
    final texts = <String>[];
    final tmp = await Directory.systemTemp.createTemp('hux_pdf');
    try {
      var i = 0;
      await for (final raster in Printing.raster(bytes, dpi: 200)) {
        if (i >= DeviceDocScanner.maxPages) break;
        final jpeg = await compute(shrinkPage, await raster.toPng());
        final path = '${tmp.path}/p$i.jpg';
        await File(path).writeAsBytes(jpeg, flush: true);
        texts.add(await reader.read(path));
        pages.add(jpeg);
        i++;
      }
    } on DocScanException {
      rethrow;
    } catch (_) {
      throw const DocScanException("HUX couldn't open that PDF. If it has a password, save a copy without one.");
    } finally {
      await reader.close();
      try {
        await tmp.delete(recursive: true);
      } catch (_) {}
    }
    if (pages.isEmpty) throw const DocScanException('That PDF has no pages HUX can read.');
    return ScannedPages(pages, texts.join('\n\n'));
  }
}

/// Reads one page image on the phone with two text models: Latin
/// (English) and Devanagari (Hindi, which also reads English). The Hindi
/// result is used when the page has Hindi on it.
class PageReader {
  final _latin = TextRecognizer(script: TextRecognitionScript.latin);
  final _hindi = TextRecognizer(script: TextRecognitionScript.devanagiri);

  static String _rows(RecognizedText r) => OcrLayout.rows([
        for (final block in r.blocks)
          for (final line in block.lines)
            OcrLine(
              line.text,
              left: line.boundingBox.left,
              top: line.boundingBox.top,
              right: line.boundingBox.right,
              bottom: line.boundingBox.bottom,
            ),
      ]);

  Future<String> read(String path) async {
    final image = InputImage.fromFilePath(path);
    final latin = _rows(await _latin.processImage(image));
    try {
      final hindi = _rows(await _hindi.processImage(image));
      return HindiText.hasHindi(hindi) ? hindi : latin;
    } catch (_) {
      // Hindi model missing on this build: English only.
      return latin;
    }
  }

  Future<void> close() async {
    await _latin.close();
    await _hindi.close();
  }
}

/// Upright, at most 2000 px on the long side, JPEG 82, no EXIF.
Uint8List shrinkPage(Uint8List bytes) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) return bytes;
  var page = img.bakeOrientation(decoded);
  const maxSide = 2000;
  if (page.width > maxSide || page.height > maxSide) {
    page = page.width >= page.height ? img.copyResize(page, width: maxSide) : img.copyResize(page, height: maxSide);
  }
  page.exif = img.ExifData();
  return img.encodeJpg(page, quality: 82);
}
