import 'dart:io';

import 'package:excel_plus/excel_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serea/core/services/docx_generator_service.dart';
import 'package:serea/core/utils/file_utils.dart';
import 'package:serea/features/preview/data/office_pages.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<List<int>> makeDocx(String text) async {
    final dir = await Directory.systemTemp.createTemp('docx');
    final path = '${dir.path}/a.docx';
    await DocxGeneratorService().generateDocx(text: text, outputPath: path);
    return File(path).readAsBytes();
  }

  Future<int?> pages(String name, List<int> bytes) async {
    final dir = await Directory.systemTemp.createTemp('preview');
    final file = await File('${dir.path}/$name').writeAsBytes(bytes);
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final key = (path: file.path, extension: '.${name.split('.').last}');
    container.listen(officePagesProvider(key), (_, __) {});
    final pdf = await container.read(officePagesProvider(key).future);
    return pdf == null ? null : FileUtils.pdfPageCount(pdf);
  }

  test('Word and Excel files become pages', () async {
    final docx = await makeDocx('Hello there. It’s fine.');
    expect(await pages('a.docx', docx), greaterThan(0));
    final book = Excel.createExcel();
    book['Sheet1'].appendRow([TextCellValue('Item'), TextCellValue('₹ 20')]);
    expect(await pages('a.xlsx', book.encode()!), greaterThan(0));
  });

  test('a Word file with other scripts is shown as text', () async {
    expect(canDrawAsPages('Café – “ok” • 100%…'), isTrue);
    expect(canDrawAsPages('నమస్తే'), isFalse);
    expect(await pages('a.docx', await makeDocx('నమస్తే')), isNull);
  });
}
