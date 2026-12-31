/// Home: "My Docs" with one card per folder, + New folder and + Add.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/routing/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../home/providers/home_providers.dart';
import '../my_docs.dart';
import '../my_docs_folders.dart';

class MyDocsSection extends ConsumerWidget {
  const MyDocsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final docs = ref.watch(allDocumentsProvider).valueOrNull ?? const [];
    final counts = countByCategory(docs);
    final folders = ref.watch(myDocsFoldersProvider);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        const Expanded(
          child: Text('My Docs',
              style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary)),
        ),
        TextButton.icon(
          onPressed: () => showAddToMyDocs(context, ref),
          icon: const Icon(Icons.add_rounded, size: 18),
          label: const Text('Add'),
        ),
      ]),
      const SizedBox(height: 8),
      LayoutBuilder(builder: (context, box) {
        const gap = 8.0;
        final width = (box.maxWidth - 3 * gap) / 4; // four to a row
        return Wrap(spacing: gap, runSpacing: gap, children: [
          for (final c in folders)
            SizedBox(
              width: width,
              child: _FolderCard(
                icon: c.icon,
                label: c.label,
                detail: '${counts[c] ?? 0}',
                onTap: () => context.push(AppRoutes.myDocsCategoryPath(c)),
              ),
            ),
          SizedBox(
            width: width,
            child: _FolderCard(
              icon: Icons.create_new_folder_rounded,
              label: 'New',
              detail: 'folder',
              onTap: () => createMyDocsFolder(context, ref),
            ),
          ),
        ]);
      }),
    ]);
  }
}

class _FolderCard extends StatelessWidget {
  const _FolderCard({
    required this.icon,
    required this.label,
    required this.detail,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String detail;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(AppConstants.radiusMD),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppConstants.radiusMD),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppConstants.radiusMD),
              border: Border.all(color: AppColors.divider),
            ),
            child: Column(children: [
              Icon(icon, color: AppColors.accent),
              const SizedBox(height: 6),
              Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary)),
              Text(detail,
                  style: const TextStyle(
                      fontSize: 12, color: AppColors.textSecondary)),
            ]),
          ),
        ),
      );
}
