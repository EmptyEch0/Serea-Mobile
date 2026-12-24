import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../cache_manager.dart';
import '../../../../core/config/providers.dart';
import '../../../../core/services/hive_service.dart';

final cacheCleanupServiceProvider = Provider<CacheCleanupService>((ref) {
  final cacheManager = ref.watch(cacheManagerProvider);
  final hiveService = ref.watch(hiveServiceProvider);
  return CacheCleanupService(cacheManager, hiveService);
});

class CacheCleanupService {
  final CacheManager _cacheManager;
  final HiveService _hiveService;

  CacheCleanupService(this._cacheManager, this._hiveService);

  /// Scans for and removes expired entries, then compacts Hive storage.
  Future<void> runCleanup() async {
    final box = _hiveService.cacheBox;
    final keysToDelete = <String>[];
    
    for (final key in box.keys) {
      final entry = box.get(key);
      if (entry != null && entry.isExpired) {
        keysToDelete.add(key.toString());
      }
    }

    for (final key in keysToDelete) {
      await _cacheManager.invalidate(key);
    }

    // Force compaction on Hive box to clean up deleted records from disk
    await box.compact();
  }

  /// Clears all AI-generated response, query, search, and chat caches.
  Future<void> clearAiCache() async {
    await _cacheManager.clearByPrefix('resp_');
    await _cacheManager.clearByPrefix('query_');
    await _cacheManager.clearByPrefix('search_');
    await _cacheManager.clearByPrefix('chat_');
  }

  /// Clears vector embeddings cache.
  Future<void> clearEmbeddings() async {
    await _cacheManager.clearByPrefix('embed_');
  }

  /// Clears generated thumbnail images.
  Future<void> clearThumbnails() async {
    await _cacheManager.clearByPrefix('thumb_');
  }

  /// Clears cached OCR results.
  Future<void> clearOcr() async {
    await _cacheManager.clearByPrefix('ocr_');
  }

  /// Clears document text previews.
  Future<void> clearPreviews() async {
    await _cacheManager.clearByPrefix('prev_');
  }
}
