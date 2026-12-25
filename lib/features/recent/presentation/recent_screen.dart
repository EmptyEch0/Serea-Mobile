/// Recent screen — grid/list view of recently accessed documents.
///
/// Supports toggling between grid and list view with sort options.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/routing/app_router.dart';
import '../../../core/utils/responsive_utils.dart';
import '../../../core/config/providers.dart';
import '../../../core/models/document_entity.dart';
import '../../../shared/widgets/document_card.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/rename_dialog.dart';
import '../../../shared/widgets/animated_dialog.dart';
import '../../home/providers/home_providers.dart';
import '../../device_files/presentation/device_files_view.dart';
import '../../mydocs/my_docs.dart';

/// View mode: grid or list.
final recentViewModeProvider = StateProvider<bool>((ref) => true); // true=grid

enum FilesFilter { all, scans, favorites, myDocs }

final filesFilterProvider = StateProvider<FilesFilter>(
  (ref) => FilesFilter.all,
);

/// Files tab segment: Serea's library (false) or the phone's storage (true).
final filesOnPhoneProvider = StateProvider<bool>((ref) => false);

/// Keeps input order.
List<DocumentEntity> filterDocs(List<DocumentEntity> docs, FilesFilter f) =>
    switch (f) {
      FilesFilter.all => docs,
      FilesFilter.scans => docs.where((d) => d.tags.contains('scan')).toList(),
      FilesFilter.favorites => docs.where((d) => d.isFavorite).toList(),
      FilesFilter.myDocs => docs.where((d) => d.tags.contains(myDocsTag)).toList(),
    };

class RecentScreen extends ConsumerWidget {
  const RecentScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final docsAsync = ref.watch(allDocumentsProvider);
    final isGrid = ref.watch(recentViewModeProvider);
    final filter = ref.watch(filesFilterProvider);
    final onPhone = ref.watch(filesOnPhoneProvider);
    final padding = getPagePadding(context);

    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          // Phone: documents already on the device, besides Serea's library.
          if (Platform.isAndroid)
            Padding(
              padding: EdgeInsets.fromLTRB(padding, 12, padding, 0),
              child: SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: false, label: Text('In Serea')),
                  ButtonSegment(value: true, label: Text('On this phone')),
                ],
                selected: {onPhone},
                onSelectionChanged: (s) =>
                    ref.read(filesOnPhoneProvider.notifier).state = s.first,
              ),
            ),
          Expanded(
            child: onPhone
                ? const DeviceFilesView()
                : CustomScrollView(
          slivers: [
            // ── Header ─────────────────────────────────────────
            SliverPadding(
              padding: EdgeInsets.fromLTRB(padding, 24, padding, 0),
              sliver: SliverToBoxAdapter(
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isDesktopLayout(context)
                                ? 'Recent Documents'
                                : 'Files',
                            style: Theme.of(context).textTheme.headlineSmall
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 4),
                          docsAsync.whenOrNull(
                                data: (docs) => Text(
                                  '${docs.length} documents',
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(color: AppColors.textTertiary),
                                ),
                              ) ??
                              const SizedBox.shrink(),
                        ],
                      ),
                    ),
                    // View toggle
                    Container(
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _ViewToggleButton(
                            icon: Icons.grid_view_rounded,
                            isActive: isGrid,
                            onTap: () =>
                                ref
                                        .read(recentViewModeProvider.notifier)
                                        .state =
                                    true,
                          ),
                          _ViewToggleButton(
                            icon: Icons.view_list_rounded,
                            isActive: !isGrid,
                            onTap: () =>
                                ref
                                        .read(recentViewModeProvider.notifier)
                                        .state =
                                    false,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            SliverPadding(
              padding: EdgeInsets.fromLTRB(padding, 16, padding, 16),
              sliver: SliverToBoxAdapter(
                child: Wrap(
                  spacing: 8,
                  children: [
                    for (final (f, label) in const [
                      (FilesFilter.all, 'All'),
                      (FilesFilter.scans, 'Scans'),
                      (FilesFilter.favorites, 'Favorites'),
                    (FilesFilter.myDocs, 'My Docs'),
                    ])
                      ChoiceChip(
                        label: Text(label),
                        selected: filter == f,
                        onSelected: (_) =>
                            ref.read(filesFilterProvider.notifier).state = f,
                      ),
                  ],
                ),
              ),
            ),

            // ── Document Grid/List ─────────────────────────────
            docsAsync.when(
              loading: () => const SliverFillRemaining(
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (e, _) =>
                  SliverFillRemaining(child: Center(child: Text('Error: $e'))),
              data: (allDocs) {
                final docs = filterDocs(allDocs, filter);
                if (docs.isEmpty) {
                  return SliverFillRemaining(
                    child: allDocs.isEmpty
                        ? const EmptyState(
                            icon: Icons.description_outlined,
                            title: 'No documents yet',
                            subtitle:
                                'Upload your first document to see it here',
                          )
                        : const EmptyState(
                            icon: Icons.filter_list_rounded,
                            title: 'Nothing here yet',
                            subtitle: 'No documents match this filter',
                          ),
                  );
                }

                if (isGrid) {
                  final columns = getGridColumns(context);
                  return SliverPadding(
                    padding: EdgeInsets.symmetric(horizontal: padding),
                    sliver: SliverGrid(
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: columns,
                        crossAxisSpacing: 14,
                        mainAxisSpacing: 14,
                        childAspectRatio: 0.82,
                      ),
                      delegate: SliverChildBuilderDelegate(
                        (context, index) => _buildDocCard(
                          context,
                          ref,
                          docs[index],
                          isGrid: true,
                        ),
                        childCount: docs.length,
                      ),
                    ),
                  );
                }

                return SliverPadding(
                  padding: EdgeInsets.symmetric(horizontal: padding),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (context, index) => _buildDocCard(
                        context,
                        ref,
                        docs[index],
                        isGrid: false,
                      ),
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
        ]),
      ),
    );
  }

  Widget _buildDocCard(
    BuildContext context,
    WidgetRef ref,
    DocumentEntity doc, {
    required bool isGrid,
  }) {
    return DocumentCard(
      document: doc,
      isGridView: isGrid,
      onTap: () {
        ref.read(documentOperationsProvider.notifier).markAsOpened(doc.id);
        context.push(AppRoutes.previewPath(doc.id));
      },
      onFavorite: () {
        ref.read(documentOperationsProvider.notifier).toggleFavorite(doc.id);
      },
      onRename: () async {
        final newName = await showRenameDialog(
          context: context,
          currentName: doc.name,
          extension: doc.extension,
        );
        if (newName != null) {
          ref
              .read(documentOperationsProvider.notifier)
              .renameDocument(doc.id, newName);
        }
      },
      onDelete: () async {
        final confirmed = await showAnimatedDialog<bool>(
          context: context,
          builder: (ctx) => StyledDialog(
            title: 'Delete Document',
            icon: Icons.delete_outline_rounded,
            iconColor: AppColors.error,
            content: Text(
              'Are you sure you want to delete "${doc.name}"?\n'
              'This action cannot be undone.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.error,
                ),
                child: const Text('Delete'),
              ),
            ],
          ),
        );
        if (confirmed == true) {
          ref.read(documentOperationsProvider.notifier).deleteDocument(doc.id);
        }
      },
      onShare: () {
        Share.shareXFiles([XFile(doc.path)], text: doc.name);
      },
    );
  }
}

class _ViewToggleButton extends StatelessWidget {
  const _ViewToggleButton({
    required this.icon,
    required this.isActive,
    required this.onTap,
  });

  final IconData icon;
  final bool isActive;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: AppConstants.animFast,
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: isActive ? AppColors.card : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          boxShadow: isActive
              ? [
                  const BoxShadow(
                    color: AppColors.shadowLight,
                    blurRadius: 4,
                    offset: Offset(0, 1),
                  ),
                ]
              : null,
        ),
        child: Icon(
          icon,
          size: 20,
          color: isActive ? AppColors.accent : AppColors.iconSecondary,
        ),
      ),
    );
  }
}
