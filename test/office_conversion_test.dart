import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:archive/archive.dart';
import 'package:excel_plus/excel_plus.dart' as xl;
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:pdf/widgets.dart' as pw;
import 'package:serea/core/services/office_conversion_service.dart';
import 'package:serea/core/services/text_extraction_service.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

import 'helpers/pdf_helpers.dart';

Future<ExtractionResult> extract(Uint8List pdf) async =>
    TextExtractionService().extractText((await writeTemp('o.pdf', pdf)).path, '.pdf');

Uint8List zip(Map<String, String> files) {
  final a = Archive();
  files.forEach((name, text) {
    final bytes = utf8.encode(text);
    a.addFile(ArchiveFile(name, bytes.length, bytes));
  });
  return Uint8List.fromList(ZipEncoder().encode(a)!);
}

String slide(List<String> paragraphs) =>
    '<p:sld xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
    'xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main">'
    '<p:cSld><p:spTree><p:sp><p:txBody>'
    '${paragraphs.map((t) => '<a:p><a:r><a:t>$t</a:t></a:r></a:p>').join()}'
    '</p:txBody></p:sp></p:spTree></p:cSld></p:sld>';

void main() {
  final svc = OfficeConversionService();
  final font = pw.Font.ttf(
      File('assets/fonts/Roboto-Regular.ttf').readAsBytesSync().buffer.asByteData());

  test('excelToPdf contains every cell', () async {
    final book = xl.Excel.createExcel();
    final sheet = book[book.getDefaultSheet()!];
    for (final row in [['Name', 'Marks'], ['Asha', '92'], ['Ravi', '85']]) {
      sheet.appendRow([for (final c in row) xl.TextCellValue(c)]);
    }
    final r = await extract(
        await svc.excelToPdf(Uint8List.fromList(book.encode()!), font: font));
    expect(r.fullText, allOf(contains('Marks'), contains('Asha'), contains('92'),
        contains('Ravi'), contains('85')));
  });

  test('pptxToPdf: one page per slide, numeric order', () async {
    final r = await extract(await svc.pptxToPdf(zip({
      'ppt/slides/slide1.xml': slide(['Cell Biology', 'Mitochondria']),
      'ppt/slides/slide10.xml': slide(['Ecology']),
      'ppt/slides/slide2.xml': slide(['Genetics &amp; DNA']),
    }), font: font));
    expect(r.totalPages, 3);
    expect(r.pages[0].text, allOf(contains('Cell Biology'), contains('Mitochondria')));
    expect(r.pages[1].text, contains('Genetics & DNA'));
    expect(r.pages[2].text, contains('Ecology'));
  });

  test('pdfToExcel rebuilds a simple table', () async {
    final doc = sf.PdfDocument();
    final page = doc.pages.add();
    final f = sf.PdfStandardFont(sf.PdfFontFamily.helvetica, 12);
    const rows = [['Name', 'Marks', 'Grade'], ['Asha', '92', 'A'], ['Ravi Kumar', '85', 'B']];
    for (var r = 0; r < rows.length; r++) {
      for (var c = 0; c < 3; c++) {
        page.graphics.drawString(rows[r][c], f,
            bounds: Rect.fromLTWH(50.0 + c * 150, 100.0 + r * 30, 140, 20));
      }
    }
    final pdf = Uint8List.fromList(doc.saveSync());
    final book = xl.Excel.decodeBytes(await svc.pdfToExcel(pdf));
    final cells = book.tables['Page 1']!.rows
        .map((row) => row.map((d) => d?.value?.toString() ?? '').where((t) => t.isNotEmpty).toList())
        .where((row) => row.isNotEmpty)
        .toList();
    expect(cells, rows);
  });

  test('buildPptxFromImages writes one slide per image', () {
    final jpg = Uint8List.fromList(img.encodeJpg(img.Image(width: 20, height: 10)));
    final a = ZipDecoder().decodeBytes(svc.buildPptxFromImages([jpg, jpg], widthPx: 20, heightPx: 10));
    final names = a.files.map((f) => f.name).toSet();
    expect(names, containsAll(['[Content_Types].xml', 'ppt/presentation.xml',
        'ppt/slides/slide1.xml', 'ppt/slides/slide2.xml',
        'ppt/media/image1.jpg', 'ppt/media/image2.jpg']));
    final pres = utf8.decode(a.findFile('ppt/presentation.xml')!.content as List<int>);
    expect('<p:sldId '.allMatches(pres).length, 2);
  });
}
