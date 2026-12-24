import 'dart:io';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:serea/core/services/pdf_organizer_service.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

import 'helpers/pdf_helpers.dart';

const _small = Size(300, 500);
const _landscape = Size(842, 595);
const _a4 = Size(595, 842);

void expectSize(PdfPage page, Size s) {
  expect(page.size.width, closeTo(s.width, 1));
  expect(page.size.height, closeTo(s.height, 1));
}

void main() {
  late Directory tmp;
  setUp(() async => tmp = await Directory.systemTemp.createTemp('org'));

  test('source helper builds pages at the requested sizes', () {
    final doc = PdfDocument(
        inputBytes: makeSizedPdf([(_small, 'Alpha'), (_landscape, 'Bravo')]));
    expectSize(doc.pages[0], _small);
    expectSize(doc.pages[1], _landscape);
  });

  test('merge keeps each source page size and content position', () async {
    final a = await writeTemp('a.pdf', makeSizedPdf([(_small, 'Alpha')]));
    final b = await writeTemp('b.pdf', makeSizedPdf([(_landscape, 'Bravo')]));
    final out = await PdfOrganizerService()
        .mergePdfs([a.path, b.path], '${tmp.path}/m.pdf');
    final doc = PdfDocument(inputBytes: File(out).readAsBytesSync());
    expect(doc.pages.count, 2);
    expectSize(doc.pages[0], _small);
    expectSize(doc.pages[1], _landscape);
    final lines = PdfTextExtractor(doc)
        .extractTextLines(startPageIndex: 0, endPageIndex: 0);
    final alpha = lines.firstWhere((l) => l.text.contains('Alpha'));
    expect(alpha.bounds.left, lessThan(20));
  });

  test('split keeps page sizes', () async {
    final src = await writeTemp('s.pdf',
        makeSizedPdf([(_a4, 'One'), (_small, 'Two'), (_landscape, 'Three')]));
    final parts = await PdfOrganizerService().splitPdf(src.path, [
      [1, 1],
      [2, 3]
    ], tmp.path);
    final part2 = PdfDocument(inputBytes: File(parts[1]).readAsBytesSync());
    expect(part2.pages.count, 2);
    expectSize(part2.pages[0], _small);
    expectSize(part2.pages[1], _landscape);
  });

  test('reorder keeps page sizes', () async {
    final src = await writeTemp('r.pdf',
        makeSizedPdf([(_a4, 'One'), (_small, 'Two'), (_landscape, 'Three')]));
    final out = await PdfOrganizerService()
        .reorderPdfPages(src.path, [3, 1, 2], '${tmp.path}/r2.pdf');
    final doc = PdfDocument(inputBytes: File(out).readAsBytesSync());
    expectSize(doc.pages[0], _landscape);
    expectSize(doc.pages[1], _a4);
    expectSize(doc.pages[2], _small);
  });
}
