/// Favorites section — preview of favorited documents on the home screen.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/routing/app_router.dart';
import '../../../../core/utils/responsive_utils.dart';
import '../../../../shared/widgets/document_card.dart';
import '../../../../shared/widgets/section_header.dart';
import '../../../../shared/widgets/skeleton_loader.dart';
import '../../providers/home_providers.dart';

class FavoritesSection extends ConsumerWidget {
  const FavoritesSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final favAsync = ref.watch(favoriteDocumentsProvider);

    return favAsync.when(
      loading: () => _buildSkeletons(context),
      error: (_, __) => const SizedBox.shrink(),
      data: (docs) {
        if (docs.isEmpty) return const SizedBox.shrink();

        final columns = getGridColumns(context);
        final displayDocs = docs.take(columns * 2).toList();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionHeader(
              title: 'Favorites',
              subtitle: '${docs.length} pinned documents',
              onAction: () => context.go(AppRoutes.favorites),
            ),
            const SizedBox(height: 16),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: columns,
                crossAxisSpacing: 14,
                mainAxisSpacing: 14,
                childAspectRatio: 0.85,
              ),
              itemCount: displayDocs.length,
              itemBuilder: (context, index) {
                final doc = displayDocs[index];
                return DocumentCard(
                  document: doc,
                  onTap: () {
                    ref
                        .read(documentOperationsProvider.notifier)
                        .markAsOpened(doc.id);
                    context.push(AppRoutes.previewPath(doc.id));
                  },
                  onFavorite: () {
                    ref
                        .read(documentOperationsProvider.notifier)
                        .toggleFavorite(doc.id);
                  },
                );
              },
            ),
          ],
        );
      },
    );
  }

  Widget _buildSkeletons(BuildContext context) {
    final columns = getGridColumns(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(title: 'Favorites'),
        const SizedBox(height: 16),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            crossAxisSpacing: 14,
            mainAxisSpacing: 14,
            childAspectRatio: 0.85,
          ),
          itemCount: columns,
          itemBuilder: (_, __) => const DocumentCardSkeleton(),
        ),
      ],
    );
  }
}
