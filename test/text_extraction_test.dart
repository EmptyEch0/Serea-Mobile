import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:serea/core/services/text_extraction_service.dart';
import 'package:serea/core/utils/file_utils.dart';

import 'helpers/pdf_helpers.dart';

void main() {
  test('extension without leading dot reads the PDF', () async {
    final f = await writeTemp('a.pdf', makePdf(['Syllabus Unit 1']));
    for (final ext in ['pdf', 'PDF', '.pdf']) {
      final r = await TextExtractionService().extractText(f.path, ext);
      expect(r.fullText, contains('Syllabus Unit 1'), reason: 'ext=$ext');
    }
  });

  test('pdfPageCount returns the real count', () {
    expect(FileUtils.pdfPageCount(makePdf(['a', 'b', 'c'])), 3);
    expect(FileUtils.pdfPageCount(Uint8List.fromList([1, 2, 3])), 1);
  });
}
