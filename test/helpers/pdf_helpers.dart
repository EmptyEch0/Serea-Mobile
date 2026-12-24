import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

/// One page per string, Helvetica 12 at (20, 20).
Uint8List makePdf(List<String> pageTexts) {
  final doc = sf.PdfDocument();
  for (final t in pageTexts) {
    doc.pages.add().graphics.drawString(
          t,
          sf.PdfStandardFont(sf.PdfFontFamily.helvetica, 12),
          bounds: const Rect.fromLTWH(20, 20, 400, 40),
        );
  }
  final bytes = Uint8List.fromList(doc.saveSync());
  doc.dispose();
  return bytes;
}

Future<File> writeTemp(String name, List<int> bytes) async {
  final dir = await Directory.systemTemp.createTemp('serea_test');
  final f = File('${dir.path}${Platform.pathSeparator}$name');
  await f.writeAsBytes(bytes);
  return f;
}

/// One page per entry at that exact size (margins 0), label drawn at (10, 10).
Uint8List makeSizedPdf(List<(Size, String)> pages) {
  final doc = sf.PdfDocument();
  final font = sf.PdfStandardFont(sf.PdfFontFamily.helvetica, 12);
  for (final (size, label) in pages) {
    final section = doc.sections!.add();
    section.pageSettings.margins.all = 0;
    // Syncfusion swaps width/height to match orientation, so set it first.
    section.pageSettings.orientation = size.width > size.height
        ? sf.PdfPageOrientation.landscape
        : sf.PdfPageOrientation.portrait;
    section.pageSettings.size = size;
    section.pages.add().graphics.drawString(label, font,
        bounds: const Rect.fromLTWH(10, 10, 200, 20));
  }
  final bytes = Uint8List.fromList(doc.saveSync());
  doc.dispose();
  return bytes;
}
