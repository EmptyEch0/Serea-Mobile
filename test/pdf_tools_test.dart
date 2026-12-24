import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:serea/core/services/pdf_tools_service.dart';
import 'package:serea/core/services/text_extraction_service.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

import 'helpers/pdf_helpers.dart';

void main() {
  final svc = PdfToolsService();
  final font = pw.Font.ttf(
      File('assets/fonts/Roboto-Regular.ttf').readAsBytesSync().buffer.asByteData());

  test('lock → unlock round trip', () async {
    final locked = await svc.lockPdf(makePdf(['Secret marks 92']), '1234');
    expect(() => PdfDocument(inputBytes: locked), throwsA(anything));
    final open = await svc.unlockPdf(locked, '1234');
    expect(PdfTextExtractor(PdfDocument(inputBytes: open)).extractText(),
        contains('Secret marks 92'));
  });

  test('wrong password', () async {
    final locked = await svc.lockPdf(makePdf(['x']), '1234');
    await expectLater(
        svc.unlockPdf(locked, '9999'),
        throwsA(isA<PdfPasswordException>()
            .having((e) => e.message, 'message', 'Wrong password.')));
  });

  test('locking a locked PDF', () async {
    final locked = await svc.lockPdf(makePdf(['x']), '1234');
    await expectLater(
        svc.lockPdf(locked, '5678'),
        throwsA(isA<PdfPasswordException>().having(
            (e) => e.message, 'message', 'This PDF already has a password.')));
  });

  test('txtToPdf keeps all lines incl. ₹ across pages', () async {
    final text = List.generate(200, (i) => 'Line ${i + 1} ₹').join('\n');
    final f = await writeTemp('t.pdf', await svc.txtToPdf(text, font: font));
    final r = await TextExtractionService().extractText(f.path, '.pdf');
    expect(r.fullText, allOf(contains('Line 1 ₹'), contains('Line 200 ₹')));
    expect(r.totalPages, greaterThan(1));
  });
}
