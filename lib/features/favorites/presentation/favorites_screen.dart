/// Favorites screen — pinned documents and collections.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/routing/app_router.dart';
import '../../../core/utils/responsive_utils.dart';
import '../../../shared/widgets/document_card.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/section_header.dart';
import '../../../shared/widgets/rename_dialog.dart';
import '../../home/providers/home_providers.dart';

class FavoritesScreen extends ConsumerWidget {
  const FavoritesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final favAsync = ref.watch(favoriteDocumentsProvider);
    final padding = getPagePadding(context);

    return Scaffold(
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            // ── Header ─────────────────────────────────────────
            SliverPadding(
              padding: EdgeInsets.fromLTRB(padding, 24, padding, 0),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Favorites',
                      style: Theme.of(context)
                          .textTheme
                          .headlineSmall
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Your pinned documents',
                      style: Theme.of(context)
                          .textTheme
                          .bodySmall
                          ?.copyWith(color: AppColors.textTertiary),
                    ),
                  ],
                ),
              ),
            ),

            const SliverToBoxAdapter(child: SizedBox(height: 24)),

            // ── Favorites Grid ─────────────────────────────────
            favAsync.when(
              loading: () => const SliverFillRemaining(
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (e, _) => SliverFillRemaining(
                child: Center(child: Text('Error: $e')),
              ),
              data: (docs) {
                if (docs.isEmpty) {
                  return const SliverFillRemaining(
                    child: EmptyState(
                      icon: Icons.star_outline_rounded,
                      title: 'No favorites yet',
                      subtitle:
                          'Star documents to pin them here for quick access',
                    ),
                  );
                }

                final columns = getGridColumns(context);
                return SliverPadding(
                  padding: EdgeInsets.symmetric(horizontal: padding),
                  sliver: SliverGrid(
                    gridDelegate:
                        SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: columns,
                      crossAxisSpacing: 14,
                      mainAxisSpacing: 14,
                      childAspectRatio: 0.82,
                    ),
                    delegate: SliverChildBuilderDelegate(
                      (context, index) {
                        final doc = docs[index];
                        return DocumentCard(
                          document: doc,
                          onTap: () {
                            ref
                                .read(
                                    documentOperationsProvider.notifier)
                                .markAsOpened(doc.id);
                            context.push(
                                AppRoutes.previewPath(doc.id));
                          },
                          onFavorite: () {
                            ref
                                .read(
                                    documentOperationsProvider.notifier)
                                .toggleFavorite(doc.id);
                          },
                          onRename: () async {
                            final newName = await showRenameDialog(
                              context: context,
                              currentName: doc.name,
                              extension: doc.extension,
                            );
                            if (newName != null) {
                              ref
                                  .read(documentOperationsProvider
                                      .notifier)
                                  .renameDocument(doc.id, newName);
                            }
                          },
                        );
                      },
                      childCount: docs.length,
                    ),
                  ),
                );
              },
            ),

            const SliverToBoxAdapter(child: SizedBox(height: 100)),
          ],
        ),
      ),
    );
  }
}
