// Semantic Search Screen.
// Allows users to query document contents offline by meaning and concepts.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/config/providers.dart';
import '../../../core/routing/app_router.dart';
import '../../../core/utils/responsive_utils.dart';
import '../../../shared/widgets/search_field.dart';
import '../../rag/domain/chunk_entity.dart';
import '../../../core/services/local_llm_service.dart';
import '../../rag/domain/repositories/vector_db_repository.dart';

/// Semantic search results state notifier provider.
final semanticSearchResultsProvider = StateNotifierProvider<SemanticSearchNotifier, AsyncValue<List<ChunkEntity>>>((ref) {
  final llm = ref.watch(llmServiceProvider);
  final vectorDb = ref.watch(vectorDbRepositoryProvider);
  return SemanticSearchNotifier(llm, vectorDb);
});

class SemanticSearchNotifier extends StateNotifier<AsyncValue<List<ChunkEntity>>> {
  final LocalLlmService _llm;
  final VectorDbRepository _vectorDb;

  SemanticSearchNotifier(this._llm, this._vectorDb) : super(const AsyncValue.data([]));

  Future<void> performSearch(String query) async {
    if (query.trim().isEmpty) {
      state = const AsyncValue.data([]);
      return;
    }

    state = const AsyncValue.loading();
    try {
      final queryEmbedding = await _llm.getEmbedding(query);
      if (queryEmbedding.isEmpty) {
        throw const AiException("The AI search model isn't ready.");
      }
      final results = await _vectorDb.similaritySearch(queryEmbedding, limit: 10);
      state = AsyncValue.data(results);
    } catch (e, stack) {
      state = AsyncValue.error(e, stack);
    }
  }
}

class SemanticSearchScreen extends ConsumerStatefulWidget {
  const SemanticSearchScreen({super.key});

  @override
  ConsumerState<SemanticSearchScreen> createState() => _SemanticSearchScreenState();
}

class _SemanticSearchScreenState extends ConsumerState<SemanticSearchScreen> {
  final _searchController = TextEditingController();

  /// What's happening with documents that can't be found yet, if anything.
  String? _status;

  @override
  void initState() {
    super.initState();
    _addMissingDocuments();
  }

  Future<void> _addMissingDocuments() async {
    final rag = ref.read(ragServiceProvider);
    final search = ref.read(semanticSearchResultsProvider.notifier);
    try {
      var added = false;
      await rag.indexMissing(
        keepGoing: () => mounted,
        onProgress: (done, total) {
          added = true;
          if (mounted) {
            setState(() => _status = 'Reading your documents: $done of $total');
          }
        },
      );
      if (!mounted) return;
      setState(() => _status = null);
      if (added) search.performSearch(_searchController.text);
    } catch (e) {
      if (!mounted) return;
      setState(() => _status = e is AiException
          ? '${e.message} Some documents may be missing from the results.'
          : 'Some documents could not be read.');
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final padding = getPagePadding(context);
    final resultsAsync = ref.watch(semanticSearchResultsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Semantic Search'),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.symmetric(horizontal: padding, vertical: 16),
              child: SearchField(
                controller: _searchController,
                hintText: 'Search by meaning (e.g. "internship details", "invoices")...',
                onChanged: (val) {
                  ref.read(semanticSearchResultsProvider.notifier).performSearch(val);
                },
                onClear: () {
                  ref.read(semanticSearchResultsProvider.notifier).performSearch('');
                },
              ),
            ),
            if (_status != null)
              Padding(
                padding: EdgeInsets.symmetric(horizontal: padding),
                child: Text(
                  _status!,
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: AppColors.textSecondary),
                ),
              ),
            Expanded(
              child: resultsAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => Center(child: Text(e is AiException ? e.message : 'Search failed. Please try again.')),
                data: (results) {
                  if (_searchController.text.trim().isEmpty) {
                    return _buildEmptyState();
                  }

                  if (results.isEmpty) {
                    return _buildNoResultsState();
                  }

                  return ListView.builder(
                    padding: EdgeInsets.symmetric(horizontal: padding, vertical: 8),
                    itemCount: results.length,
                    itemBuilder: (context, index) {
                      final chunk = results[index];
                      return _buildResultCard(context, chunk);
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.saved_search_rounded, size: 64, color: AppColors.secondaryAccent),
            const SizedBox(height: 16),
            Text(
              'Search by Conceptual Meaning',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            Text(
              'Type full phrases to find documents talking about similar ideas, even if the keywords do not match exactly.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.textTertiary),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNoResultsState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.search_off_rounded, size: 48, color: AppColors.iconSecondary),
            const SizedBox(height: 16),
            const Text('No conceptual matches found', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text(
              'Try describing it in different words.',
              style: TextStyle(color: AppColors.textTertiary, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildResultCard(BuildContext context, ChunkEntity chunk) {
    return FutureBuilder(
      future: ref.read(documentRepositoryProvider).getById(chunk.documentId),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.done &&
            snapshot.data == null) {
          return const SizedBox.shrink(); // deleted from the library
        }
        final docName = snapshot.data?.name ?? 'Document';
        final extension = snapshot.data?.extension ?? '.pdf';
        final typeColor = AppColors.colorForExtension(extension);

        return Card(
          margin: const EdgeInsets.only(bottom: 14),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.description_outlined, color: typeColor, size: 18),
                        const SizedBox(width: 8),
                        Text(
                          docName,
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                        ),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        'Page ${chunk.pageNumber}',
                        style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  chunk.text,
                  style: const TextStyle(fontSize: 13, height: 1.5),
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 12),
                const Divider(height: 1),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    TextButton(
                      style: TextButton.styleFrom(
                        padding: EdgeInsets.zero,
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: () {
                        context.push(AppRoutes.previewPath(chunk.documentId));
                      },
                      child: const Text('Open Document', style: TextStyle(fontSize: 12)),
                    ),
                    Row(
                      children: [
                        const Icon(Icons.analytics_outlined, size: 14, color: AppColors.iconSecondary),
                        const SizedBox(width: 4),
                        Text(
                          'Offline Semantic Match',
                          style: Theme.of(context).textTheme.labelSmall?.copyWith(color: AppColors.textTertiary),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
