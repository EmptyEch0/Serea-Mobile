/// Builds PDFs from scanned page images with an invisible OCR text layer:
/// the page looks like the photo, but its text can be selected, searched,
/// and read by Serea's AI through the normal PDF text extraction.
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Rect, Size;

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
      build: (_) => _pageContent(page, s, font),
    ));
  }
  return doc.save();
}

/// The photo with its text invisibly on top, [s] points per pixel.
pw.Widget _pageContent(ScanPage page, double s, pw.Font font) =>
    pw.Stack(children: [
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
    ]);

/// Like a photocopy of an ID: front and back (every two [sides]) on one A4
/// page, front on top.
Future<Uint8List> buildIdCardPdf(List<ScanPage> sides,
    {required pw.Font font}) {
  final doc = pw.Document();
  pw.Widget card(ScanPage side) {
    final size = idSideSize(side.widthPx, side.heightPx);
    return pw.SizedBox(
      width: size.width,
      height: size.height,
      child: _pageContent(side, size.width / side.widthPx, font),
    );
  }

  for (var i = 0; i < sides.length; i += 2) {
    doc.addPage(pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(40),
      build: (_) => pw.Center(
        child: pw.Column(mainAxisSize: pw.MainAxisSize.min, children: [
          card(sides[i]),
          if (i + 1 < sides.length) ...[
            pw.SizedBox(height: 40),
            card(sides[i + 1]),
          ],
        ]),
      ),
    ));
  }
  return doc.save();
}

/// Size in points of one side of an ID. Card-shaped photos get the real size
/// of a bank or PAN card (85.6 mm); anything else, like a passport page or an
/// Aadhaar letter, fits half the page.
Size idSideSize(int widthPx, int heightPx) {
  final longest = math.max(widthPx, heightPx);
  final ratio = longest / math.min(widthPx, heightPx);
  // A real card is 1.586; hand-cropped scans are a little off.
  final s = ratio > 1.5 && ratio < 1.7
      ? 85.6 * PdfPageFormat.mm / longest
      : math.min(515 / widthPx, 360 / heightPx);
  return Size(widthPx * s, heightPx * s);
}
