/// My Docs: the owner's personal documents (IDs, certificates…), kept as
/// normal library documents tagged `mydocs` + `mydocs:<category>`.
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/providers.dart';
import '../../core/models/document_entity.dart';
import '../../core/theme/app_colors.dart';
import '../../shared/widgets/result_sheet.dart';
import '../home/providers/home_providers.dart';
import '../scanner/presentation/start_scan.dart';
import 'my_docs_folders.dart';

const myDocsTag = 'mydocs';

/// A built-in category or one of the user's own folders.
@immutable
class MyDocsCategory {
  const MyDocsCategory._(this.name, this.label, this.icon);

  /// The user's own folder, known by the name they gave it.
  const MyDocsCategory.folder(String name) : this._(name, name, Icons.folder_rounded);

  /// The category with this [name]: a built-in one, or else a folder.
  factory MyDocsCategory.named(String name) => values.firstWhere(
      (c) => c.name == name,
      orElse: () => MyDocsCategory.folder(name));

  static const id = MyDocsCategory._('id', 'ID cards', Icons.badge_rounded);
  static const education =
      MyDocsCategory._('education', 'Education', Icons.school_rounded);
  static const money = MyDocsCategory._(
      'money', 'Money', Icons.account_balance_wallet_rounded);
  static const other =
      MyDocsCategory._('other', 'Other', Icons.folder_special_rounded);

  /// The built-in ones.
  static const values = [id, education, money, other];

  final String name;
  final String label;
  final IconData icon;
  String get tag => '$myDocsTag:$name';
  bool get isFolder => !values.contains(this);

  @override
  bool operator ==(Object other) => other is MyDocsCategory && other.name == name;

  @override
  int get hashCode => name.hashCode;
}

MyDocsCategory? myDocsCategoryOf(DocumentEntity d) {
  const prefix = '$myDocsTag:';
  for (final t in d.tags) {
    if (t.startsWith(prefix)) return MyDocsCategory.named(t.substring(prefix.length));
  }
  return null;
}

List<String> withoutMyDocsTags(List<String> tags) =>
    tags.where((t) => t != myDocsTag && !t.startsWith('$myDocsTag:')).toList();

List<String> withMyDocsTags(List<String> tags, MyDocsCategory c) =>
    [...withoutMyDocsTags(tags), myDocsTag, c.tag];

Map<MyDocsCategory, int> countByCategory(List<DocumentEntity> docs) {
  final counts = {for (final c in MyDocsCategory.values) c: 0};
  for (final d in docs) {
    final c = myDocsCategoryOf(d);
    if (c != null) counts[c] = (counts[c] ?? 0) + 1;
  }
  return counts;
}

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
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
        child: Consumer(
          builder: (_, ref, __) => SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: Text('Which folder?',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              ),
              for (final c in ref.watch(myDocsFoldersProvider))
                ListTile(
                  leading: Icon(c.icon),
                  title: Text(c.label),
                  onTap: () => Navigator.pop(sheet, c),
                ),
              ListTile(
                leading: const Icon(Icons.create_new_folder_rounded,
                    color: AppColors.accent),
                title: const Text('New folder'),
                onTap: () async {
                  final c = await createMyDocsFolder(sheet, ref);
                  if (c != null && sheet.mounted) Navigator.pop(sheet, c);
                },
              ),
            ]),
          ),
        ),
      ),
    );

/// + Add: pick a folder (unless given), then upload files or scan.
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
          subtitle: const Text('PDF, photo or Office file you already have'),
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
    allowedExtensions: [
      'pdf', 'jpg', 'jpeg', 'png', 'webp', 'docx', 'xlsx', 'pptx', 'txt', 'csv',
    ],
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
