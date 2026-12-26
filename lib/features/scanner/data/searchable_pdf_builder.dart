/// Builds PDFs from scanned page images with an invisible OCR text layer:
/// the page looks like the photo, but its text can be selected, searched,
/// and read by Serea's AI through the normal PDF text extraction.
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

class OcrLine {
  const OcrLine(this.text, this.box);
  final String text;

  /// Bounding box in image pixels.
  final Rect box;
}

class ScanPage {
  const ScanPage({
    required this.imageBytes,
    required this.widthPx,
    required this.heightPx,
    this.widthPt = kScanPageWidthPt,
    this.lines = const [],
  });

  final Uint8List imageBytes;
  final int widthPx;
  final int heightPx;

  /// Page width in the PDF; the height follows the image's shape.
  final double widthPt;
  final List<OcrLine> lines;
}

const double kScanPageWidthPt = 595;

Future<Uint8List> buildSearchablePdf(List<ScanPage> pages,
    {required pw.Font font}) {
  final doc = pw.Document();
  for (final page in pages) {
    final s = page.widthPt / page.widthPx;
    doc.addPage(pw.Page(
      pageFormat:
          PdfPageFormat(page.widthPt, page.heightPx * s, marginAll: 0),
      build: (_) => pw.Stack(children: [
        pw.Positioned.fill(
          child: pw.Image(pw.MemoryImage(page.imageBytes), fit: pw.BoxFit.fill),
        ),
        for (final line in page.lines)
          pw.Positioned(
            left: line.box.left * s,
            top: line.box.top * s,
            child: pw.Text(
              line.text,
              softWrap: false,
              style: pw.TextStyle(
                font: font,
                fontSize: math.max(4, line.box.height * s * 0.8),
                renderingMode: PdfTextRenderingMode.invisible,
              ),
            ),
          ),
      ]),
    ));
  }
  return doc.save();
}
