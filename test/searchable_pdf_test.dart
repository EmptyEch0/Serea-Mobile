import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:pdf/widgets.dart' as pw;
import 'package:serea/core/services/text_extraction_service.dart';
import 'package:serea/features/scanner/data/searchable_pdf_builder.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

import 'helpers/pdf_helpers.dart';

void main() {
  final font = pw.Font.ttf(
      File('assets/fonts/Roboto-Regular.ttf').readAsBytesSync().buffer.asByteData());
  final white = Uint8List.fromList(img.encodeJpg(
      img.Image(width: 1000, height: 1414)..clear(img.ColorRgb8(255, 255, 255))));

  ScanPage page(List<OcrLine> lines) =>
      ScanPage(imageBytes: white, widthPx: 1000, heightPx: 1414, lines: lines);

  const lines = [
    OcrLine('Photosynthesis converts light energy', Rect.fromLTWH(100, 120, 700, 40)),
    OcrLine('Total ₹1,250 — “paid”', Rect.fromLTWH(100, 200, 600, 40)),
  ];

  Future<ExtractionResult> extract(Uint8List bytes) async =>
      TextExtractionService().extractText((await writeTemp('s.pdf', bytes)).path, '.pdf');

  test('OCR text is extractable through TextExtractionService', () async {
    final r = await extract(await buildSearchablePdf([page(lines)], font: font));
    expect(r.fullText, contains('Photosynthesis converts light energy'));
    expect(r.fullText, contains('₹1,250'));
    expect(r.fullText, contains('“paid”'));
    expect(r.totalPages, 1);
  });

  test('page size and line position map from pixels to points', () async {
    final doc = PdfDocument(inputBytes: await buildSearchablePdf([page(lines)], font: font));
    expect(doc.pages[0].size.width, closeTo(595, 1));
    expect(doc.pages[0].size.height, closeTo(841.6, 1));
    final line = PdfTextExtractor(doc)
        .extractTextLines()
        .firstWhere((l) => l.text.contains('Photosynthesis'));
    expect(line.bounds.top, closeTo(120 * 0.595, 6));
  });

  test('page with no OCR lines is still one valid page', () async {
    final bytes = await buildSearchablePdf([page(const [])], font: font);
    final doc = PdfDocument(inputBytes: bytes);
    expect(doc.pages.count, 1);
    // No text layer at all. (Going through TextExtractionService would hit
    // the desktop OCR placeholder, which the spec deliberately keeps.)
    expect(PdfTextExtractor(doc).extractText().trim(), isEmpty);
  });

  test('multiple pages keep their order', () async {
    final names = ['Page one', 'Page two', 'Page three'];
    final r = await extract(await buildSearchablePdf([
      for (final n in names) page([OcrLine(n, const Rect.fromLTWH(100, 100, 500, 40))])
    ], font: font));
    for (var i = 0; i < 3; i++) {
      expect(r.pages[i].text, contains(names[i]));
    }
  });
}
