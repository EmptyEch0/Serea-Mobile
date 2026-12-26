/// Small PDF tools: lock, unlock, TXT/HTML to PDF, PDF to JPG.
import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart' show PdfPageFormat;
import 'package:pdf/widgets.dart' as pw;
import 'package:pdfrx/pdfrx.dart' as pdfrx;
import 'package:printing/printing.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

/// A password problem with a clear, user-facing [message].
class PdfPasswordException implements Exception {
  const PdfPasswordException(this.message);
  final String message;

  @override
  String toString() => message;
}

typedef PageJpg = ({Uint8List bytes, int width, int height});

/// Off the main thread, so the progress spinner keeps moving.
Future<Uint8List> _encodeJpg(
        ByteBuffer rgba, int width, int height, int quality) =>
    Isolate.run(() => img.encodeJpg(
        img.Image.fromBytes(
            width: width,
            height: height,
            bytes: rgba,
            numChannels: 4,
            order: img.ChannelOrder.rgba),
        quality: quality));

class PdfToolsService {
  Future<Uint8List> lockPdf(Uint8List pdf, String password) async {
    final PdfDocument doc;
    try {
      doc = PdfDocument(inputBytes: pdf);
    } catch (_) {
      throw const PdfPasswordException('This PDF already has a password.');
    }
    doc.security
      ..algorithm = PdfEncryptionAlgorithm.aesx256Bit
      ..userPassword = password
      ..ownerPassword = password;
    return _save(doc);
  }

  Future<Uint8List> unlockPdf(Uint8List pdf, String password) async {
    final PdfDocument doc;
    try {
      doc = PdfDocument(inputBytes: pdf, password: password);
    } catch (_) {
      throw const PdfPasswordException('Wrong password.');
    }
    doc.security
      ..userPassword = ''
      ..ownerPassword = '';
    return _save(doc);
  }

  Future<Uint8List> txtToPdf(String text, {required pw.Font font}) {
    final doc = pw.Document(theme: pw.ThemeData.withFont(base: font));
    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      build: (_) => [
        for (final line in text.split('\n'))
          line.trim().isEmpty
              ? pw.SizedBox(height: 11)
              : pw.Text(line, style: const pw.TextStyle(fontSize: 11)),
      ],
    ));
    return doc.save();
  }

  /// Android only (uses the system WebView).
  Future<Uint8List> htmlToPdf(String html) =>
      Printing.convertHtml(format: PdfPageFormat.a4, html: html);

  /// One JPG per page, rendered at 2x.
  Future<List<Uint8List>> pdfToJpgs(String pdfPath) async =>
      [await for (final jpg in pageJpgs(pdfPath)) jpg.bytes];

  /// Renders pages one at a time, so a caller can stop early.
  Stream<PageJpg> pageJpgs(String pdfPath,
      {double scale = 2, int quality = 90}) async* {
    await pdfrx.pdfrxFlutterInitialize();
    final doc = await pdfrx.PdfDocument.openFile(pdfPath);
    try {
      for (final page in doc.pages) {
        final w = page.width * scale, h = page.height * scale;
        final rendered = await page.render(
            width: w.toInt(),
            height: h.toInt(),
            fullWidth: w,
            fullHeight: h,
            backgroundColor: 0xffffffff);
        if (rendered == null) continue;
        final image = await rendered.createImage();
        rendered.dispose();
        final rgba = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
        final width = image.width, height = image.height;
        image.dispose();
        yield (
          bytes: await _encodeJpg(rgba!.buffer, width, height, quality),
          width: width,
          height: height,
        );
      }
    } finally {
      await doc.dispose();
    }
  }

  Future<Uint8List> _save(PdfDocument doc) async {
    final bytes = Uint8List.fromList(await doc.save());
    doc.dispose();
    return bytes;
  }
}
