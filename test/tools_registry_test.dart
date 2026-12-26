import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serea/features/tools/tools_registry.dart';

void main() {
  test('tools, android vs windows', () {
    expect(toolsFor(TargetPlatform.android).map((t) => t.id), [
      'scan', 'id_card', 'qr_scan', 'create_qr', 'image_to_pdf', 'word_to_pdf',
      'excel_to_pdf', 'ppt_to_pdf', 'txt_to_pdf', 'html_to_pdf',
      'pdf_to_word', 'pdf_to_excel', 'pdf_to_jpg', 'pdf_to_ppt',
      'lock_pdf', 'unlock_pdf', 'edit_pdf', 'split_pdf', 'merge_pdf',
      'compress', 'print_pdf',
    ]);
    expect(toolsFor(TargetPlatform.windows).length, 17);
    final windows = toolsFor(TargetPlatform.windows).map((t) => t.id);
    expect(windows, isNot(contains('scan')));
    expect(windows, isNot(contains('id_card')));
    expect(windows, isNot(contains('html_to_pdf')));
    expect(windows, isNot(contains('qr_scan')));
    expect(windows, contains('create_qr'));
  });
}
