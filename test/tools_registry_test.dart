import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serea/features/tools/tools_registry.dart';

void main() {
  test('tools, android vs windows', () {
    expect(toolsFor(TargetPlatform.android).map((t) => t.id), [
      'scan', 'qr_scan', 'create_qr', 'image_to_pdf', 'word_to_pdf', 'txt_to_pdf', 'html_to_pdf',
      'pdf_to_word', 'pdf_to_jpg', 'lock_pdf', 'unlock_pdf',
      'edit_pdf', 'split_pdf', 'merge_pdf', 'print_pdf',
    ]);
    final windows = toolsFor(TargetPlatform.windows).map((t) => t.id);
    expect(windows, isNot(contains('scan')));
    expect(windows, isNot(contains('html_to_pdf')));
    expect(windows, isNot(contains('qr_scan')));
    expect(windows, contains('create_qr'));
  });
}
