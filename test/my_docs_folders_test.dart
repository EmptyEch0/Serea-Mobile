import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:serea/core/config/providers.dart';
import 'package:serea/core/constants/app_constants.dart';
import 'package:serea/core/models/document_entity.dart';
import 'package:serea/core/services/hive_service.dart';
import 'package:serea/features/home/providers/home_providers.dart';
import 'package:serea/features/mydocs/my_docs.dart';
import 'package:serea/features/mydocs/my_docs_folders.dart';

import 'phone_shell_test.dart' show doc;

void main() {
  test('create, rename and delete a folder without losing its documents', () async {
    Hive.init((await Directory.systemTemp.createTemp('folders')).path);
    Hive.registerAdapter(DocumentEntityAdapter());
    final docs = await Hive.openBox<DocumentEntity>(AppConstants.documentsBox);
    await Hive.openBox<dynamic>(AppConstants.settingsBox);
    final c = ProviderContainer(
        overrides: [hiveServiceProvider.overrideWithValue(HiveService())]);
    addTearDown(c.dispose);
    c.listen(myDocsFoldersProvider, (_, __) {});
    final folders = c.read(myDocsFoldersProvider.notifier);
    Future<List<String>> custom() async {
      await c.read(allDocumentsProvider.future);
      return [for (final f in c.read(myDocsFoldersProvider)) if (f.isFolder) f.label];
    }

    final bills = await folders.create(' Bills ');
    expect(await custom(), ['Bills']);
    await docs.put('a', doc('a', tags: withMyDocsTags(['scan'], bills)));
    await docs.put('b', doc('b', tags: ['mydocs', 'mydocs:id']));

    final renamed = await folders.rename(bills, 'House');
    expect(await custom(), ['House']);
    expect(docs.get('a')!.tags, unorderedEquals(['scan', 'mydocs', 'mydocs:House']));

    await folders.remove(renamed);
    expect(await custom(), isEmpty);
    expect(myDocsCategoryOf(docs.get('a')!), MyDocsCategory.other);
    expect(myDocsCategoryOf(docs.get('b')!), MyDocsCategory.id);
  });
}
