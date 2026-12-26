import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart' show PdfPageFormat;
import 'package:pdf/widgets.dart' as pw;
import 'package:serea/core/services/text_extraction_service.dart';
import 'package:serea/features/mydocs/my_docs.dart';
import 'package:serea/features/scanner/data/scan_session.dart';
import 'package:serea/features/scanner/data/searchable_pdf_builder.dart';
import 'package:serea/features/scanner/presentation/review_scan_screen.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

import 'helpers/pdf_helpers.dart';

ScanPage side(String text, {int w = 1012, int h = 638}) => ScanPage(
      imageBytes: img.encodeJpg(img.Image(width: w, height: h)),
      widthPx: w,
      heightPx: h,
      lines: [OcrLine(text, const Rect.fromLTWH(100, 100, 600, 60))],
    );

void main() {
  final font = pw.Font.ttf(File('assets/fonts/Roboto-Regular.ttf')
      .readAsBytesSync()
      .buffer
      .asByteData());

  test('front and back share one A4 page and both stay readable', () async {
    final pdf = await buildIdCardPdf([side('Front name'), side('Back address')],
        font: font);
    final doc = PdfDocument(inputBytes: pdf);
    expect(doc.pages.count, 1);
    expect(doc.pages[0].size.width, closeTo(PdfPageFormat.a4.width, 1));
    expect(doc.pages[0].size.height, closeTo(PdfPageFormat.a4.height, 1));
    final lines = PdfTextExtractor(doc).extractTextLines();
    expect(lines.first.bounds.top, lessThan(lines.last.bounds.top));

    final f = await writeTemp('id.pdf', pdf);
    final text = (await TextExtractionService().extractText(f.path, '.pdf')).fullText;
    expect(text, allOf(contains('Front name'), contains('Back address')));
  });

  test('two cards give two pages; an odd side gets its own page', () async {
    Future<int> pages(int n) async => PdfDocument(
            inputBytes: await buildIdCardPdf(
                [for (var i = 0; i < n; i++) side('Side $i')],
                font: font))
        .pages
        .count;
    expect(await pages(1), 1);
    expect(await pages(3), 2);
    expect(await pages(4), 2);
  });

  test('cards print at real size, other shapes fit half a page', () {
    // 85.6 mm wide card.
    expect(idSideSize(1012, 638).width, closeTo(242.6, 1));
    expect(idSideSize(638, 1012).height, closeTo(242.6, 1)); // upright card
    final letter = idSideSize(1240, 1754); // A4-shaped
    expect(letter.height, greaterThan(300));
    expect(letter.height * 2, lessThan(PdfPageFormat.a4.height));
    expect(letter.width / letter.height, closeTo(1240 / 1754, 0.01));
  });

  Future<void> pumpReview(WidgetTester tester, MyDocsCategory? category) async {
    tester.view.physicalSize = const Size(360 * 3, 780 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final session = (await tester.runAsync(() async {
      final root = await Directory.systemTemp.createTemp('scans');
      final src = await writeTemp('a.jpg', img.encodeJpg(img.Image(width: 9, height: 6)));
      final s = await ScanSession.create(root);
      await s.addPages([src.path, src.path]);
      return s;
    }))!;
    await tester.pumpWidget(ProviderScope(
      child: MaterialApp(
        home: ReviewScanScreen(session: session, myDocsCategory: category),
      ),
    ));
    await tester.pump();
  }

  bool idSwitch(WidgetTester tester) =>
      tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value;

  testWidgets('ID card switch: on for My Docs > ID cards', (tester) async {
    await pumpReview(tester, MyDocsCategory.id);
    expect(idSwitch(tester), isTrue);
  });

  testWidgets('ID card switch: off for a normal scan, hidden for JPG',
      (tester) async {
    await pumpReview(tester, null);
    expect(idSwitch(tester), isFalse);
    await tester.tap(find.text('JPG'));
    await tester.pump();
    expect(find.byType(SwitchListTile), findsNothing);
  });
}
