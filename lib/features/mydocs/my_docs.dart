/// My Docs: the owner's personal documents (IDs, certificates…), kept as
/// normal library documents tagged `mydocs` + `mydocs:<category>`.
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/providers.dart';
import '../../core/models/document_entity.dart';
import '../../shared/widgets/result_sheet.dart';
import '../home/providers/home_providers.dart';
import '../scanner/presentation/start_scan.dart';

const myDocsTag = 'mydocs';

enum MyDocsCategory {
  id('ID cards', Icons.badge_rounded),
  education('Education', Icons.school_rounded),
  money('Money', Icons.account_balance_wallet_rounded),
  other('Other', Icons.folder_special_rounded);

  const MyDocsCategory(this.label, this.icon);
  final String label;
  final IconData icon;
  String get tag => 'mydocs:$name';
}

MyDocsCategory? myDocsCategoryOf(DocumentEntity d) {
  for (final c in MyDocsCategory.values) {
    if (d.tags.contains(c.tag)) return c;
  }
  return null;
}

List<String> withoutMyDocsTags(List<String> tags) =>
    tags.where((t) => t != myDocsTag && !t.startsWith('$myDocsTag:')).toList();

List<String> withMyDocsTags(List<String> tags, MyDocsCategory c) =>
    [...withoutMyDocsTags(tags), myDocsTag, c.tag];

Map<MyDocsCategory, int> countByCategory(List<DocumentEntity> docs) => {
      for (final c in MyDocsCategory.values)
        c: docs.where((d) => myDocsCategoryOf(d) == c).length,
    };

Future<void> setMyDocsTags(WidgetRef ref, DocumentEntity doc, List<String> tags) async {
  await ref.read(documentRepositoryProvider).update(doc.copyWith(tags: tags));
  ref.invalidate(allDocumentsProvider);
}

Future<void> addToMyDocs(WidgetRef ref, DocumentEntity doc, MyDocsCategory c) =>
    setMyDocsTags(ref, doc, withMyDocsTags(doc.tags, c));

Future<MyDocsCategory?> pickMyDocsCategory(BuildContext context) =>
    showModalBottomSheet<MyDocsCategory>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: Text('Which category?',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          ),
          for (final c in MyDocsCategory.values)
            ListTile(
              leading: Icon(c.icon),
              title: Text(c.label),
              onTap: () => Navigator.pop(sheet, c),
            ),
        ]),
      ),
    );

/// + Add: pick a category (unless given), then upload files or scan.
Future<void> showAddToMyDocs(BuildContext context, WidgetRef ref,
    {MyDocsCategory? category}) async {
  final c = category ?? await pickMyDocsCategory(context);
  if (c == null || !context.mounted) return;
  final scan = await showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    builder: (sheet) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(
          leading: const Icon(Icons.upload_file_rounded),
          title: const Text('Upload a file'),
          subtitle: const Text('PDF, photo or Word file you already have'),
          onTap: () => Navigator.pop(sheet, false),
        ),
        if (Platform.isAndroid)
          ListTile(
            leading: const Icon(Icons.document_scanner_rounded),
            title: const Text('Scan with camera'),
            subtitle: const Text('Or take a photo: drag the corners out'),
            onTap: () => Navigator.pop(sheet, true),
          ),
      ]),
    ),
  );
  if (scan == null || !context.mounted) return;
  if (scan) {
    await startScan(context, ref, myDocsCategory: c);
    return;
  }
  final picked = await FilePicker.platform.pickFiles(
    type: FileType.custom,
    allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png', 'docx'],
    allowMultiple: true,
  );
  final paths = picked?.files.map((f) => f.path).whereType<String>().toList();
  if (paths == null || paths.isEmpty) return;
  final ops = ref.read(documentOperationsProvider.notifier);
  final docs = <DocumentEntity>[];
  for (final path in paths) {
    final doc = await ops.importDocument(File(path));
    await addToMyDocs(ref, doc, c);
    docs.add(doc);
  }
  if (context.mounted) await showResultSheet(context, docs: docs);
}
