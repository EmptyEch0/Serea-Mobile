/// Home: "My Docs" with one card per category and + Add.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/routing/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../home/providers/home_providers.dart';
import '../my_docs.dart';

class MyDocsSection extends ConsumerWidget {
  const MyDocsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final docs = ref.watch(allDocumentsProvider).valueOrNull ?? const [];
    final counts = countByCategory(docs);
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
      Row(children: [
        for (final c in MyDocsCategory.values) ...[
          if (c != MyDocsCategory.values.first) const SizedBox(width: 8),
          Expanded(
            child: Material(
              color: AppColors.card,
              borderRadius: BorderRadius.circular(AppConstants.radiusMD),
              child: InkWell(
                borderRadius: BorderRadius.circular(AppConstants.radiusMD),
                onTap: () => context.push(AppRoutes.myDocsCategoryPath(c)),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(AppConstants.radiusMD),
                    border: Border.all(color: AppColors.divider),
                  ),
                  child: Column(children: [
                    Icon(c.icon, color: AppColors.accent),
                    const SizedBox(height: 6),
                    Text(c.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary)),
                    Text('${counts[c]}',
                        style: const TextStyle(
                            fontSize: 12, color: AppColors.textSecondary)),
                  ]),
                ),
              ),
            ),
          ),
        ],
      ]),
    ]);
  }
}
