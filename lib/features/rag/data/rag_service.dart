// RAG pipeline service for chunking, indexing, and context-aware LLM query generation.
import 'package:uuid/uuid.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../domain/chunk_entity.dart';
import '../domain/repositories/vector_db_repository.dart';
import '../../../core/services/local_llm_service.dart';
import '../../../core/services/text_extraction_service.dart';
import '../../cache/data/services/cache_services.dart';
import '../../cache/data/services/performance_monitor.dart';
import 'chunking_helper.dart';

class RagService {
  final LocalLlmService _llmService;
  final VectorDbRepository _vectorDb;
  final EmbeddingCacheService _embeddingCache;
  final QueryCacheService _queryCache;
  final Ref _ref;

  RagService(
    this._llmService,
    this._vectorDb,
    this._embeddingCache,
    this._queryCache,
    this._ref,
  );

  /// Indexes a local document: extracts text, chunks it, embeds each chunk, and saves to Vector DB.
  Future<void> indexDocument({
    required String documentId,
    required String filePath,
    required String fileExtension,
    int chunkSize = 600,
    int chunkOverlap = 150,
    Function(double progress)? onProgress,
  }) async {
    // 1. Extract text from file
    final text = await _extractText(filePath, fileExtension);
    if (text.trim().isEmpty) return;

    // 2. Clear any existing chunks for this document
    await _vectorDb.deleteChunksForDocument(documentId);

    // 3. Chunk text
    final textChunks = ChunkingHelper.chunkText(
      text,
      chunkSize: chunkSize,
      chunkOverlap: chunkOverlap,
    );

    if (textChunks.isEmpty) return;

    // 4. Generate embeddings and save
    final List<ChunkEntity> chunks = [];
    final uuid = const Uuid();

    for (int i = 0; i < textChunks.length; i++) {
      final chunkText = textChunks[i];
      
      // Check Layer 3 Embedding Cache
      List<double>? embedding = await _embeddingCache.getEmbedding(documentId, chunkText);
      if (embedding == null) {
        embedding = await _llmService.getEmbedding(chunkText);
        await _embeddingCache.putEmbedding(documentId, chunkText, embedding);
      }

      // Estimate page number based on character offset
      final estimatedPage = 1 + (i * (chunkSize - chunkOverlap) ~/ 2000);

      chunks.add(
        ChunkEntity(
          id: uuid.v4(),
          documentId: documentId,
          pageNumber: estimatedPage,
          text: chunkText,
          embedding: embedding,
        ),
      );

      if (onProgress != null) {
        onProgress((i + 1) / textChunks.length);
      }
    }

    await _vectorDb.saveChunks(chunks);
  }

  /// Queries the vector DB for context and returns a complete RAG-augmented prompt.
  Future<String> queryWithContext({
    required String query,
    required String documentId,
    int limit = 4,
  }) async {
    final lookupStopwatch = Stopwatch()..start();
    // Check Layer 5 Prompt/Query Cache
    final cachedPrompt = await _queryCache.getQueryResponse(documentId, query);
    _ref.read(performanceMonitorProvider.notifier).updateCacheLookupTime(lookupStopwatch.elapsedMilliseconds);
    
    if (cachedPrompt != null) {
      return cachedPrompt;
    }

    // 1. Get embedding for the query
    final embedStopwatch = Stopwatch()..start();
    final queryEmbedding = await _llmService.getEmbedding(query);
    _ref.read(performanceMonitorProvider.notifier).updateEmbeddingTime(embedStopwatch.elapsedMilliseconds);

    // 2. Search relevant chunks
    final retrievalStopwatch = Stopwatch()..start();
    final relevantChunks = await _vectorDb.similaritySearch(
      queryEmbedding,
      limit: limit,
      documentId: documentId,
    );
    _ref.read(performanceMonitorProvider.notifier).updateRetrievalTime(retrievalStopwatch.elapsedMilliseconds);

    if (relevantChunks.isEmpty) {
      return query;
    }

    // 3. Build RAG prompt with enhanced instructions
    final buffer = StringBuffer();
    buffer.writeln('You are DocFusion AI, a precise offline document assistant.');
    buffer.writeln('Answer the user query based ONLY and EXCLUSIVELY on the provided document excerpts below.');
    buffer.writeln('STRICT RULES:');
    buffer.writeln('1. Use clear Markdown headers (e.g. ## Key Insights) and bullet points.');
    buffer.writeln('2. Always cite page numbers at the end of relevant facts, e.g. [Page X].');
    buffer.writeln('3. If the answer is not present in the excerpts, state: "The provided document does not contain this information."');
    buffer.writeln('4. Never invent facts or refer to external knowledge outside these excerpts.\n');
    buffer.writeln('=== DOCUMENT EXCERPTS ===');
    for (final chunk in relevantChunks) {
      buffer.writeln('[Page ${chunk.pageNumber}]: ${chunk.text}\n');
    }
    buffer.writeln('=========================');
    buffer.writeln('User Query: $query');

    final generatedPrompt = buffer.toString();

    // Cache the constructed RAG prompt
    await _queryCache.putQueryResponse(documentId, query, generatedPrompt);

    return generatedPrompt;
  }

  /// Extracts text using the centralized TextExtractionService.
  ///
  /// This replaces the old regex-based approach that produced garbage text
  /// from PDF files, which was the root cause of poor chat/RAG responses.
  Future<String> _extractText(String filePath, String ext) async {
    final extractor = TextExtractionService();
    final result = await extractor.extractText(filePath, ext);
    return result.fullText;
  }
}

