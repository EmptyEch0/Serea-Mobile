import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/services/local_llm_service.dart';
import '../cache_manager.dart';

// Providers for each caching service
final documentCacheServiceProvider = Provider<DocumentCacheService>((ref) {
  final cacheManager = ref.watch(cacheManagerProvider);
  return DocumentCacheService(cacheManager);
});

final embeddingCacheServiceProvider = Provider<EmbeddingCacheService>((ref) {
  final cacheManager = ref.watch(cacheManagerProvider);
  return EmbeddingCacheService(cacheManager);
});

final queryCacheServiceProvider = Provider<QueryCacheService>((ref) {
  final cacheManager = ref.watch(cacheManagerProvider);
  return QueryCacheService(cacheManager);
});

final responseCacheServiceProvider = Provider<ResponseCacheService>((ref) {
  final cacheManager = ref.watch(cacheManagerProvider);
  return ResponseCacheService(cacheManager);
});

final summaryCacheServiceProvider = Provider<SummaryCacheService>((ref) {
  final cacheManager = ref.watch(cacheManagerProvider);
  return SummaryCacheService(cacheManager);
});

final semanticSearchCacheServiceProvider = Provider<SemanticSearchCacheService>((ref) {
  final cacheManager = ref.watch(cacheManagerProvider);
  return SemanticSearchCacheService(cacheManager);
});

final thumbnailCacheServiceProvider = Provider<ThumbnailCacheService>((ref) {
  final cacheManager = ref.watch(cacheManagerProvider);
  return ThumbnailCacheService(cacheManager);
});

final ocrCacheServiceProvider = Provider<OCRCacheService>((ref) {
  final cacheManager = ref.watch(cacheManagerProvider);
  return OCRCacheService(cacheManager);
});

final previewCacheServiceProvider = Provider<PreviewCacheService>((ref) {
  final cacheManager = ref.watch(cacheManagerProvider);
  return PreviewCacheService(cacheManager);
});

final metadataCacheServiceProvider = Provider<MetadataCacheService>((ref) {
  final cacheManager = ref.watch(cacheManagerProvider);
  return MetadataCacheService(cacheManager);
});

final conversationCacheServiceProvider = Provider<ConversationCacheService>((ref) {
  final cacheManager = ref.watch(cacheManagerProvider);
  return ConversationCacheService(cacheManager);
});

// ── 1. Document Cache Service ─────────────────────────────────────────
class DocumentCacheService {
  final CacheManager _cacheManager;
  DocumentCacheService(this._cacheManager);

  Future<void> invalidateDocumentCache(String documentHash) async {
    await _cacheManager.invalidateForDocument(documentHash);
  }
}

// ── 2. Embedding Cache Service (Layer 3) ──────────────────────────────
class EmbeddingCacheService {
  final CacheManager _cacheManager;
  EmbeddingCacheService(this._cacheManager);

  Future<List<double>?> getEmbedding(String documentHash, String text) async {
    final subKey = _cacheManager.calculateStringSha256(text);
    final key = 'embed2_${documentHash}_$subKey';
    final result = await _cacheManager.get<List<dynamic>>(key);
    return result?.map((e) => (e as num).toDouble()).toList();
  }

  Future<void> putEmbedding(String documentHash, String text, List<double> embedding) async {
    final subKey = _cacheManager.calculateStringSha256(text);
    final key = 'embed2_${documentHash}_$subKey';
    await _cacheManager.put(key, embedding);
  }
}

// ── 3. Query Cache Service (Layer 5) ──────────────────────────────────
class QueryCacheService {
  final CacheManager _cacheManager;
  QueryCacheService(this._cacheManager);

  Future<String?> getQueryResponse(String documentHash, String query) async {
    final subKey = _cacheManager.calculateStringSha256(query);
    final key = 'query_${documentHash}_$subKey';
    return await _cacheManager.get<String>(key);
  }

  Future<void> putQueryResponse(String documentHash, String query, String response) async {
    final subKey = _cacheManager.calculateStringSha256(query);
    final key = 'query_${documentHash}_$subKey';
    await _cacheManager.put(key, response, ttl: const Duration(hours: 12));
  }
}

// ── 4. Response Cache Service (Layer 6) ───────────────────────────────
class ResponseCacheService {
  final CacheManager _cacheManager;
  ResponseCacheService(this._cacheManager);

  Future<dynamic> getResponse(String documentHash, String actionType) async {
    final key = 'resp_${documentHash}_$actionType';
    final cached = await _cacheManager.get<dynamic>(key);
    // Older versions stored failures too.
    return cached is String && isLlmError(cached) ? null : cached;
  }

  Future<void> putResponse(String documentHash, String actionType, dynamic data) async {
    // A failure must not come back as the answer for the next 7 days.
    if (data is String && (data.trim().isEmpty || isLlmError(data))) return;
    final key = 'resp_${documentHash}_$actionType';
    await _cacheManager.put(key, data, ttl: const Duration(days: 7));
  }
}

// ── 5. Summary Cache Service ──────────────────────────────────────────
class SummaryCacheService {
  final CacheManager _cacheManager;
  SummaryCacheService(this._cacheManager);

  Future<String?> getSummary(String documentHash) async {
    final key = 'resp_${documentHash}_summary';
    return await _cacheManager.get<String>(key);
  }

  Future<void> putSummary(String documentHash, String summary) async {
    final key = 'resp_${documentHash}_summary';
    await _cacheManager.put(key, summary, ttl: const Duration(days: 30));
  }
}

// ── 6. Semantic Search Cache Service (Layer 4) ───────────────────────
class SemanticSearchCacheService {
  final CacheManager _cacheManager;
  SemanticSearchCacheService(this._cacheManager);

  Future<List<dynamic>?> getSearchResults(String documentHash, String query) async {
    final subKey = _cacheManager.calculateStringSha256(query);
    final key = 'search_${documentHash}_$subKey';
    return await _cacheManager.get<List<dynamic>>(key);
  }

  Future<void> putSearchResults(String documentHash, String query, List<dynamic> results) async {
    final subKey = _cacheManager.calculateStringSha256(query);
    final key = 'search_${documentHash}_$subKey';
    await _cacheManager.put(key, results, ttl: const Duration(hours: 4));
  }
}

// ── 7. Thumbnail Cache Service (Layer 8) ──────────────────────────────
class ThumbnailCacheService {
  final CacheManager _cacheManager;
  ThumbnailCacheService(this._cacheManager);

  Future<String?> getThumbnailPath(String documentHash) async {
    final key = 'thumb_$documentHash';
    return await _cacheManager.get<String>(key);
  }

  Future<void> putThumbnailPath(String documentHash, String path) async {
    final key = 'thumb_$documentHash';
    await _cacheManager.put(key, path);
  }
}

// ── 8. OCR Cache Service (Layer 9) ────────────────────────────────────
class OCRCacheService {
  final CacheManager _cacheManager;
  OCRCacheService(this._cacheManager);

  Future<String?> getOcrText(String documentHash) async {
    final key = 'ocr_$documentHash';
    return await _cacheManager.get<String>(key);
  }

  Future<void> putOcrText(String documentHash, String text) async {
    final key = 'ocr_$documentHash';
    await _cacheManager.put(key, text);
  }
}

// ── 9. Preview Cache Service ──────────────────────────────────────────
class PreviewCacheService {
  final CacheManager _cacheManager;
  PreviewCacheService(this._cacheManager);

  Future<String?> getPreviewText(String documentHash) async {
    final key = 'prev_$documentHash';
    return await _cacheManager.get<String>(key);
  }

  Future<void> putPreviewText(String documentHash, String text) async {
    final key = 'prev_$documentHash';
    await _cacheManager.put(key, text);
  }
}

// ── 10. Metadata Cache Service (Layer 10) ─────────────────────────────
class MetadataCacheService {
  final CacheManager _cacheManager;
  MetadataCacheService(this._cacheManager);

  Future<Map<String, dynamic>?> getMetadata(String documentHash) async {
    final key = 'meta_$documentHash';
    final result = await _cacheManager.get<Map<dynamic, dynamic>>(key);
    return result?.cast<String, dynamic>();
  }

  Future<void> putMetadata(String documentHash, Map<String, dynamic> metadata) async {
    final key = 'meta_$documentHash';
    await _cacheManager.put(key, metadata);
  }
}

// ── 11. Conversation Cache Service (Layer 7) ──────────────────────────
class ConversationCacheService {
  final CacheManager _cacheManager;
  ConversationCacheService(this._cacheManager);

  Future<List<dynamic>?> getConversation(String sessionId) async {
    final key = 'chat_$sessionId';
    return await _cacheManager.get<List<dynamic>>(key);
  }

  Future<void> putConversation(String sessionId, List<dynamic> messages) async {
    final key = 'chat_$sessionId';
    await _cacheManager.put(key, messages, ttl: const Duration(days: 14));
  }
}
