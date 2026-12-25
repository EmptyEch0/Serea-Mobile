/// Home screen — the main landing page of DocFusion AI.
///
/// Displays greeting, search bar, quick actions, recent documents,
/// and favorites in a scrollable layout with an upload FAB.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:file_picker/file_picker.dart';

import '../../mydocs/presentation/my_docs_section.dart';
import '../../scanner/presentation/start_scan.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/routing/app_router.dart';
import '../../../core/utils/responsive_utils.dart';
import '../../../shared/widgets/document_card.dart';
import '../../../shared/widgets/search_field.dart';
import '../../../shared/widgets/primary_button.dart';
import '../providers/home_providers.dart';
import 'widgets/greeting_header.dart';
import 'widgets/quick_actions_grid.dart';
import 'widgets/recent_documents_section.dart';
import 'widgets/favorites_section.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  final _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _pickAndUpload() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: AppConstants.supportedExtensions,
      allowMultiple: true,
    );

    if (result == null || result.files.isEmpty) return;

    for (final file in result.files) {
      if (file.path == null) continue;
      await ref
          .read(documentOperationsProvider.notifier)
          .importDocument(File(file.path!));
    }

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${result.files.length} document${result.files.length > 1 ? 's' : ''} imported',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final padding = getPagePadding(context);
    final isDesktop = isDesktopLayout(context);
    final searchQuery = ref.watch(searchQueryProvider);
    final searchResults = ref.watch(searchResultsProvider);

    return Scaffold(
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: EdgeInsets.fromLTRB(padding, 24, padding, 0),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // ── Greeting ──────────────────────────────────
                    const GreetingHeader(),
                    const SizedBox(height: 24),

                    // ── Search Bar ───────────────────────────────
                    SearchField(
                      controller: _searchController,
                      onChanged: (query) {
                        ref.read(searchQueryProvider.notifier).state = query;
                      },
                      onClear: () {
                        ref.read(searchQueryProvider.notifier).state = '';
                      },
                    ),
                    const SizedBox(height: 28),

                    // ── Search Results or Main Content ───────────
                    if (searchQuery.isNotEmpty) ...[
                      _buildSearchResults(context, searchResults),
                    ] else ...[
                      // My Docs (personal documents)
                      const MyDocsSection(),
                      const SizedBox(height: 28),

                      // Quick Actions
                      QuickActionsGrid(
                        onUpload: _pickAndUpload,
                        onScan: Platform.isAndroid
                            ? () => startScan(context, ref)
                            : null,
                      ),
                      const SizedBox(height: 32),

                      // Recent Documents
                      const RecentDocumentsSection(),
                      const SizedBox(height: 32),

                      // Favorites
                      const FavoritesSection(),
                      const SizedBox(height: 100),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
      floatingActionButton: searchQuery.isEmpty
          ? UploadButton(
              onPressed: _pickAndUpload,
              extended: !isDesktop,
            )
          : null,
    );
  }

  Widget _buildSearchResults(
    BuildContext context,
    AsyncValue<List<dynamic>> searchResults,
  ) {
    return searchResults.when(
      loading: () => const Padding(
        padding: EdgeInsets.only(top: 40),
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (_, __) => const Center(child: Text('Search failed')),
      data: (docs) {
        if (docs.isEmpty) {
          return Padding(
            padding: const EdgeInsets.only(top: 60),
            child: Center(
              child: Column(
                children: [
                  Icon(
                    Icons.search_off_rounded,
                    size: 48,
                    color: Colors.grey.shade300,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'No documents found',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: Colors.grey.shade400,
                        ),
                  ),
                ],
              ),
            ),
          );
        }

        final columns = getGridColumns(context);
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            crossAxisSpacing: 14,
            mainAxisSpacing: 14,
            childAspectRatio: 0.85,
          ),
          itemCount: docs.length,
          itemBuilder: (context, index) {
            final doc = docs[index];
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
        );
      },
    );
  }
}
