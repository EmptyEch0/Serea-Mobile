import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:serea/core/routing/app_router.dart';
import 'package:serea/features/mydocs/my_docs.dart';
import 'package:serea/features/mydocs/my_docs_folders.dart';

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

  test('own folders: saved ones, plus those found on documents', () {
    final docs = [
      doc('a', tags: ['mydocs', 'mydocs:id']),
      doc('b', tags: withMyDocsTags([], const MyDocsCategory.folder('Vehicle'))),
    ];
    final all = allMyDocsCategories(['bills', 'Vehicle'], docs);
    expect(all.map((c) => c.label),
        ['ID cards', 'Education', 'Money', 'Other', 'bills', 'Vehicle']);
    expect(all.last.isFolder, isTrue);
    expect(MyDocsCategory.id.isFolder, isFalse);
    expect(countByCategory(docs)[const MyDocsCategory.folder('Vehicle')], 1);
  });

  test('folder names must be new', () {
    final all = allMyDocsCategories(['Bills'], const []);
    expect(folderNameError(' ', all), isNotNull);
    expect(folderNameError(' bills ', all), isNotNull);
    expect(folderNameError('id cards', all), isNotNull);
    expect(folderNameError('ID', all), isNotNull); // a built-in's tag
    expect(folderNameError('Medical', all), isNull);
  });

  testWidgets('any folder name survives the route', (tester) async {
    for (final name in ['Bills & tax', 'a/b', '50% off?', 'వైద్యం']) {
      String? got;
      final router = GoRouter(
        initialLocation:
            AppRoutes.myDocsCategoryPath(MyDocsCategory.folder(name)),
        routes: [
          GoRoute(
            path: AppRoutes.myDocsCategory,
            builder: (_, state) {
              got = state.pathParameters['category'];
              return const SizedBox();
            },
          ),
        ],
      );
      await tester.pumpWidget(MaterialApp.router(key: ValueKey(name), routerConfig: router));
      await tester.pumpAndSettle();
      expect(got, name);
    }
  });
}
