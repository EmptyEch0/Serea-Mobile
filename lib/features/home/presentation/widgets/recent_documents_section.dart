/// Recent documents section — horizontal scrolling card list.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/routing/app_router.dart';
import '../../../../shared/widgets/document_card.dart';
import '../../../../shared/widgets/section_header.dart';
import '../../../../shared/widgets/skeleton_loader.dart';
import '../../../../shared/widgets/empty_state.dart';
import '../../providers/home_providers.dart';

class RecentDocumentsSection extends ConsumerWidget {
  const RecentDocumentsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final recentAsync = ref.watch(recentDocumentsProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          title: 'Recent Documents',
          subtitle: 'Pick up where you left off',
          onAction: () => context.go(AppRoutes.recent),
        ),
        const SizedBox(height: 16),
        recentAsync.when(
          loading: () => _buildSkeletons(),
          error: (_, __) => const SizedBox.shrink(),
          data: (docs) {
            if (docs.isEmpty) {
              return const SizedBox(
                height: 160,
                child: Center(
                  child: EmptyState(
                    icon: Icons.description_outlined,
                    title: 'No documents yet',
                    subtitle: 'Upload your first document to get started',
                  ),
                ),
              );
            }
            return SizedBox(
              height: 190,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: docs.length,
                separatorBuilder: (_, __) => const SizedBox(width: 14),
                itemBuilder: (context, index) {
                  final doc = docs[index];
                  return SizedBox(
                    width: 170,
                    child: DocumentCard(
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
                    ),
                  );
                },
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildSkeletons() {
    return SizedBox(
      height: 190,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: 4,
        separatorBuilder: (_, __) => const SizedBox(width: 14),
        itemBuilder: (_, __) => const SizedBox(
          width: 170,
          child: DocumentCardSkeleton(),
        ),
      ),
    );
  }
}
