// RAG pipeline service for chunking, indexing, and context-aware LLM query generation.
import 'package:uuid/uuid.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../domain/chunk_entity.dart';
import '../domain/repositories/vector_db_repository.dart';
import '../../../core/services/local_llm_service.dart';
import '../../../core/repositories/document_repository.dart';
import '../../../core/services/text_extraction_service.dart';
import '../../../core/utils/fit_text.dart';
import '../../cache/data/services/cache_services.dart';
import '../../cache/data/services/performance_monitor.dart';
import 'chunking_helper.dart';

class RagService {
  final LocalLlmService _llmService;
  final VectorDbRepository _vectorDb;
  final EmbeddingCacheService _embeddingCache;
  final QueryCacheService _queryCache;
  final Ref _ref;
  final DocumentRepository _documents;
  final TextExtractionService _extractor;

  RagService(
    this._llmService,
    this._vectorDb,
    this._embeddingCache,
    this._queryCache,
    this._ref,
    this._documents,
    this._extractor,
  );

  /// Documents with no text in them, so each search doesn't read them again.
  final _noText = <String>{};

  /// What the document says, read from the file itself. Throws an
  /// [AiException] when there is nothing to read: with no text, the AI would
  /// make something up.
  Future<String> documentText(String documentId) async {
    final doc = await _documents.getById(documentId);
    if (doc == null) {
      throw const AiException('This document is no longer in your library.');
    }
    final result = await _extractor.extractText(doc.path, doc.extension);
    // A failed read has the error as its text, and no pages.
    if (result.isEmpty || result.pages.isEmpty) {
      throw AiException('Serea found no text to read in "${doc.name}".');
    }
    return result.fullText;
  }

  final _writing = <String, Future<String>>{};

  /// What the AI writes about a document for one of the AI tools. It carries on
  /// when the tool is closed, so opening it again shows the saved answer, or
  /// waits for the one being written.
  Future<String> writeAbout(
    String documentId, {
    required String cacheKey,
    required String Function(String text) prompt,
    required bool Function(String answer) isUsable,
    bool again = false,
  }) async {
    final cache = _ref.read(responseCacheServiceProvider);
    final saved = again ? null : await cache.getResponse(documentId, cacheKey);
    if (saved is String && isUsable(saved)) return saved;

    Future<String> write() async {
      final text = excerptsFor(
          await documentText(documentId), '', documentBudget(_llmService));
      final answer = await generateOrThrow(_llmService, prompt(text));
      if (!isUsable(answer)) {
        throw const AiException(
            "The AI's answer couldn't be used. Please try again.");
      }
      await cache.putResponse(documentId, cacheKey, answer);
      return answer;
    }

    final key = '$documentId $cacheKey';
    return _writing[key] ??= write().whenComplete(() {
      _writing.remove(key);
    });
  }

  /// Makes every document in the library findable by [VectorDbRepository.similaritySearch].
  Future<void> indexMissing({
    required void Function(int done, int total) onProgress,
    required bool Function() keepGoing,
  }) async {
    final indexed = await _vectorDb.indexedDocumentIds();
    final missing = [
      for (final doc in await _documents.getAll())
        if (!indexed.contains(doc.id) && !_noText.contains(doc.id)) doc,
    ];
    for (var i = 0; i < missing.length && keepGoing(); i++) {
      onProgress(i, missing.length);
      final doc = missing[i];
      final found = await indexDocument(
        documentId: doc.id,
        filePath: doc.path,
        fileExtension: doc.extension,
      );
      if (!found) _noText.add(doc.id);
    }
  }

  /// Indexes a local document: extracts text, chunks it, embeds each chunk, and saves to Vector DB.
  /// False when the document has no text.
  Future<bool> indexDocument({
    required String documentId,
    required String filePath,
    required String fileExtension,
    int chunkSize = 600,
    int chunkOverlap = 150,
    Function(double progress)? onProgress,
  }) async {
    // 1. Extract text from file
    final result = await _extractor.extractText(filePath, fileExtension);

    // 2. Chunk each page on its own, so "[Page 3]" is really page 3
    final textChunks = [
      for (final page in result.pages)
        for (final text in ChunkingHelper.chunkText(
          page.text,
          chunkSize: chunkSize,
          chunkOverlap: chunkOverlap,
        ))
          (page.pageNumber, text),
    ];
    if (textChunks.isEmpty) return false;

    // 3. Generate embeddings and save
    final List<ChunkEntity> chunks = [];
    final uuid = const Uuid();

    for (int i = 0; i < textChunks.length; i++) {
      final (pageNumber, chunkText) = textChunks[i];
      
      // Check Layer 3 Embedding Cache
      List<double>? embedding = await _embeddingCache.getEmbedding(documentId, chunkText);
      if (embedding == null) {
        embedding = await _llmService.getEmbedding(chunkText);
        if (embedding.isEmpty) {
          throw const AiException("The AI search model isn't ready.");
        }
        await _embeddingCache.putEmbedding(documentId, chunkText, embedding);
      }

      chunks.add(
        ChunkEntity(
          id: uuid.v4(),
          documentId: documentId,
          pageNumber: pageNumber,
          text: chunkText,
          embedding: embedding,
        ),
      );

      if (onProgress != null) {
        onProgress((i + 1) / textChunks.length);
      }
    }

    // 4. Replace what was there
    await _vectorDb.deleteChunksForDocument(documentId);
    await _vectorDb.saveChunks(chunks);
    return true;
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

    // Without the search model, pick the parts by the words in the question.
    final excerpts = relevantChunks.isNotEmpty
        ? relevantChunks
            .map((chunk) => '[Page ${chunk.pageNumber}]: ${chunk.text}\n')
            .join('\n')
        : excerptsFor(
            await documentText(documentId), query, documentBudget(_llmService));

    // 3. Build RAG prompt with enhanced instructions
    final buffer = StringBuffer();
    buffer.writeln('You are Serea, a precise offline document assistant.');
    buffer.writeln('Answer the user query based ONLY and EXCLUSIVELY on the provided document excerpts below.');
    buffer.writeln('STRICT RULES:');
    buffer.writeln('1. Use clear Markdown headers (e.g. ## Key Insights) and bullet points.');
    buffer.writeln('2. Always cite page numbers at the end of relevant facts, e.g. [Page X].');
    buffer.writeln('3. If the answer is not present in the excerpts, state: "The provided document does not contain this information."');
    buffer.writeln('4. Never invent facts or refer to external knowledge outside these excerpts.\n');
    buffer.writeln('=== DOCUMENT EXCERPTS ===');
    buffer.writeln(excerpts);
    buffer.writeln('=========================');
    buffer.writeln('User Query: $query');

    final generatedPrompt = buffer.toString();

    // Cache the constructed RAG prompt
    await _queryCache.putQueryResponse(documentId, query, generatedPrompt);

    return generatedPrompt;
  }
}
