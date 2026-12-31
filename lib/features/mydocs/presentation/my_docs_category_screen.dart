/// One My Docs folder: preview, share in one tap, move, remove, delete.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/models/document_entity.dart';
import '../../../core/routing/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/file_utils.dart';
import '../../../shared/widgets/result_sheet.dart';
import '../../home/providers/home_providers.dart';
import '../my_docs.dart';
import '../my_docs_folders.dart';

class MyDocsCategoryScreen extends ConsumerWidget {
  const MyDocsCategoryScreen({super.key, required this.category});

  final MyDocsCategory category;

  Future<void> _folderMenu(BuildContext context, WidgetRef ref, String action) async {
    final folders = ref.read(myDocsFoldersProvider.notifier);
    if (action == 'rename') {
      final others = ref.read(myDocsFoldersProvider).where((c) => c != category);
      final name = await askFolderName(context, others.toList(),
          title: 'Rename folder', initial: category.label);
      if (name == null || name == category.name) return;
      final renamed = await folders.rename(category, name);
      if (context.mounted) {
        context.pushReplacement(AppRoutes.myDocsCategoryPath(renamed));
      }
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('Delete the folder "${category.label}"?'),
        content: const Text('Its documents are kept. They move to Other.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(d, true),
              child: const Text('Delete folder')),
        ],
      ),
    );
    if (ok != true) return;
    await folders.remove(category);
    if (context.mounted) context.pop();
  }

  Future<void> _menu(BuildContext context, WidgetRef ref, DocumentEntity doc,
      String action) async {
    switch (action) {
      case 'save':
        await saveToPhone(doc);
      case 'move':
        final c = await pickMyDocsCategory(context);
        if (c != null) await addToMyDocs(ref, doc, c);
      case 'remove':
        await setMyDocsTags(ref, doc, withoutMyDocsTags(doc.tags));
      case 'delete':
        final ok = await showDialog<bool>(
          context: context,
          builder: (d) => AlertDialog(
            title: Text('Delete "${doc.name}"?'),
            content: const Text('This removes the file from Serea.'),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(d, false),
                  child: const Text('Cancel')),
              FilledButton(
                  onPressed: () => Navigator.pop(d, true),
                  child: const Text('Delete')),
            ],
          ),
        );
        if (ok == true) {
          await ref.read(documentOperationsProvider.notifier).deleteDocument(doc.id);
        }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final docs = (ref.watch(allDocumentsProvider).valueOrNull ?? const [])
        .where((d) => myDocsCategoryOf(d) == category)
        .toList();
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(category.label),
        actions: [
          IconButton(
            tooltip: 'Add',
            icon: const Icon(Icons.add_rounded),
            onPressed: () => showAddToMyDocs(context, ref, category: category),
          ),
          if (category.isFolder)
            PopupMenuButton<String>(
              tooltip: 'Folder options',
              onSelected: (a) => _folderMenu(context, ref, a),
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'rename', child: Text('Rename folder')),
                PopupMenuItem(value: 'delete', child: Text('Delete folder')),
              ],
            ),
        ],
      ),
      body: docs.isEmpty
          ? const Center(
              child: Text('No documents yet. Tap + to add one.',
                  style: TextStyle(color: AppColors.textSecondary)))
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: docs.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, i) {
                final doc = docs[i];
                return Material(
                  color: AppColors.card,
                  borderRadius: BorderRadius.circular(12),
                  child: ListTile(
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                    leading: Icon(category.icon, color: AppColors.accent),
                    title: Text('${doc.name}${doc.extension}',
                        maxLines: 2, overflow: TextOverflow.ellipsis),
                    subtitle: Text(FileUtils.formatFileSize(doc.size)),
                    onTap: () => context.push(AppRoutes.previewPath(doc.id)),
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      IconButton(
                        tooltip: 'Preview',
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.visibility_rounded),
                        onPressed: () => context.push(AppRoutes.previewPath(doc.id)),
                      ),
                      IconButton(
                        tooltip: 'Share',
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.share_rounded),
                        onPressed: () => Share.shareXFiles([XFile(doc.path)]),
                      ),
                      PopupMenuButton<String>(
                        onSelected: (a) => _menu(context, ref, doc, a),
                        itemBuilder: (_) => const [
                          PopupMenuItem(value: 'save', child: Text('Save to phone')),
                          PopupMenuItem(value: 'move', child: Text('Move to…')),
                          PopupMenuItem(value: 'remove', child: Text('Remove from My Docs')),
                          PopupMenuItem(value: 'delete', child: Text('Delete')),
                        ],
                      ),
                    ]),
                  ),
                );
              },
            ),
    );
  }
}
