import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serea/features/tools/tools_registry.dart';

void main() {
  test('existing tools, android vs windows', () {
    expect(toolsFor(TargetPlatform.android).map((t) => t.id), [
      'scan', 'image_to_pdf', 'word_to_pdf', 'pdf_to_word',
      'edit_pdf', 'split_pdf', 'merge_pdf', 'print_pdf',
    ]);
    expect(toolsFor(TargetPlatform.windows).map((t) => t.id),
        isNot(contains('scan')));
  });
}
