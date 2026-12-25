import 'package:flutter_test/flutter_test.dart';
import 'package:serea/core/models/document_entity.dart';
import 'package:serea/features/recent/presentation/recent_screen.dart';
import 'package:serea/shared/widgets/adaptive_scaffold.dart';

DocumentEntity doc(String id, {List<String>? tags, bool fav = false}) =>
    DocumentEntity(
      id: id,
      name: id,
      path: '/x/$id.pdf',
      extension: '.pdf',
      size: 1,
      modifiedDate: DateTime(2026),
      createdAt: DateTime(2026),
      tags: tags,
      isFavorite: fav,
    );

void main() {
  test('tab index for pushed routes', () {
    expect(phoneTabIndexFor('/'), 0);
    expect(phoneTabIndexFor('/settings'), 0);
    expect(phoneTabIndexFor('/pdf-editor'), 1);
    expect(phoneTabIndexFor('/tools'), 1);
    expect(phoneTabIndexFor('/question-paper-generator'), 2);
    expect(phoneTabIndexFor('/favorites'), 3);
    expect(phoneTabIndexFor('/nope'), 0);
  });

  test('filterDocs', () {
    final docs = [doc('a', tags: ['scan']), doc('b', fav: true), doc('c')];
    expect(filterDocs(docs, FilesFilter.all).map((d) => d.id), ['a', 'b', 'c']);
    expect(filterDocs(docs, FilesFilter.scans).map((d) => d.id), ['a']);
    expect(filterDocs(docs, FilesFilter.favorites).map((d) => d.id), ['b']);
  });

  test('filterDocs myDocs', () {
    final docs = [doc('a', tags: ['mydocs', 'mydocs:id']), doc('b', tags: ['scan'])];
    expect(filterDocs(docs, FilesFilter.myDocs).map((d) => d.id), ['a']);
  });
}
