import 'package:flutter_test/flutter_test.dart';
import 'package:serea/features/mydocs/my_docs.dart';

import 'phone_shell_test.dart' show doc;

void main() {
  test('withMyDocsTags replaces the category and keeps other tags', () {
    expect(withMyDocsTags(['scan', 'mydocs', 'mydocs:money'], MyDocsCategory.id),
        unorderedEquals(['scan', 'mydocs', 'mydocs:id']));
    expect(withoutMyDocsTags(['scan', 'mydocs', 'mydocs:id']), ['scan']);
  });

  test('myDocsCategoryOf and countByCategory', () {
    final docs = [
      doc('a', tags: ['mydocs', 'mydocs:id']),
      doc('b', tags: ['mydocs', 'mydocs:id']),
      doc('c', tags: ['mydocs', 'mydocs:education']),
      doc('d', tags: ['scan']),
    ];
    expect(myDocsCategoryOf(docs[0]), MyDocsCategory.id);
    expect(myDocsCategoryOf(docs[3]), isNull);
    expect(countByCategory(docs), {
      MyDocsCategory.id: 2,
      MyDocsCategory.education: 1,
      MyDocsCategory.money: 0,
      MyDocsCategory.other: 0,
    });
  });
}
