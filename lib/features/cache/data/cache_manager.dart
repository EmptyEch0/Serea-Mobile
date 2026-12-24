import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/config/providers.dart';
import '../domain/models/cache_entry.dart';
import '../domain/models/cache_statistics.dart';
import 'memory_cache.dart';
import 'disk_cache.dart';

/// Riverpod provider for CacheManager.
final cacheManagerProvider = Provider<CacheManager>((ref) {
  final hiveService = ref.watch(hiveServiceProvider);
  return CacheManager(hiveService.cacheBox);
});

/// Central coordinator for the Multi-Layer Cache System.
///
/// Integrates Memory (L1) and Disk (L2) caching, offering deterministic key
/// generation, TTL support, and hashing utilities.
class CacheManager {
  late final MemoryCache<String, CacheEntry> _memoryCache;
  late final DiskCache _diskCache;

  int _hits = 0;
  int _misses = 0;

  CacheManager(dynamic cacheBox) {
    // L1 Memory cache initialized with a capacity of 100 entries
    _memoryCache = MemoryCache<String, CacheEntry>(capacity: 100);
    // L2 Disk cache initialized with Hive Box
    _diskCache = DiskCache(cacheBox);
  }

  int get hits => _hits;
  int get misses => _misses;

  /// Retrieves a value from cache (memory first, then disk).
  Future<T?> get<T>(String key) async {
    // 1. Check L1 Memory Cache
    final memEntry = _memoryCache.get(key);
    if (memEntry != null) {
      if (memEntry.isExpired) {
        _memoryCache.remove(key);
        await _diskCache.remove(key);
        _misses++;
        return null;
      }
      _hits++;
      return memEntry.value as T?;
    }

    // 2. Check L2 Disk Cache
    final diskEntry = _diskCache.get(key);
    if (diskEntry != null) {
      if (diskEntry.isExpired) {
        await _diskCache.remove(key);
        _misses++;
        return null;
      }
      // Populate memory cache for future accesses
      _memoryCache.put(key, diskEntry);
      _hits++;
      return diskEntry.value as T?;
    }

    _misses++;
    return null;
  }

  /// Inserts a value into both memory and disk caches.
  Future<void> put(
    String key,
    dynamic value, {
    Duration? ttl,
    String? modelVersion,
    String? embeddingVersion,
  }) async {
    final expiresAt = ttl != null ? DateTime.now().add(ttl) : null;
    
    final entry = CacheEntry(
      key: key,
      value: value,
      createdAt: DateTime.now(),
      lastAccessedAt: DateTime.now(),
      expiresAt: expiresAt,
      modelVersion: modelVersion,
      embeddingVersion: embeddingVersion,
    );

    // Save to L1 Memory Cache
    _memoryCache.put(key, entry);
    // Save to L2 Disk Cache
    await _diskCache.put(key, entry);
  }

  /// Invalidates (deletes) a specific cache key.
  Future<void> invalidate(String key) async {
    _memoryCache.remove(key);
    await _diskCache.remove(key);
  }

  /// Invalidates all entries matching a specific document hash prefix/pattern.
  Future<void> invalidateForDocument(String documentHash) async {
    // Invalidate Memory Cache
    final memKeys = _memoryCache.keys;
    for (final k in memKeys) {
      if (k.startsWith(documentHash)) {
        _memoryCache.remove(k);
      }
    }

    // Invalidate Disk Cache
    final allEntries = _diskCache.getAll();
    for (final entry in allEntries) {
      if (entry.key.startsWith(documentHash)) {
        await _diskCache.remove(entry.key);
      }
    }
  }

  /// Clears both in-memory and on-disk caches.
  Future<void> clearAll() async {
    _memoryCache.clear();
    await _diskCache.clear();
    _hits = 0;
    _misses = 0;
  }

  /// Clears specific sub-types of caches based on prefix.
  Future<void> clearByPrefix(String prefix) async {
    final memKeys = _memoryCache.keys;
    for (final k in memKeys) {
      if (k.startsWith(prefix)) {
        _memoryCache.remove(k);
      }
    }

    final allEntries = _diskCache.getAll();
    for (final entry in allEntries) {
      if (entry.key.startsWith(prefix)) {
        await _diskCache.remove(entry.key);
      }
    }
  }

  /// Calculates a SHA-256 file hash.
  Future<String> calculateFileSha256(File file) async {
    if (!await file.exists()) return '';
    final stream = file.openRead();
    final hash = await sha256.bind(stream).first;
    return hash.toString();
  }

  /// Calculates a SHA-256 string hash.
  String calculateStringSha256(String input) {
    final bytes = utf8.encode(input);
    return sha256.convert(bytes).toString();
  }

  /// Collects statistics for the cache dashboard.
  Future<CacheStatistics> getStatistics() async {
    final diskBytes = await _diskCache.calculateTotalSize();
    final allEntries = _diskCache.getAll();
    
    int embeddingCount = 0;
    int responseCount = 0;
    int searchCount = 0;
    int ocrCount = 0;
    int thumbnailCount = 0;
    int conversationCount = 0;
    int previewCount = 0;
    int metadataCount = 0;
    int queryCount = 0;
    int vectorCount = 0;

    for (final entry in allEntries) {
      final key = entry.key;
      if (key.startsWith('embed_')) {
        embeddingCount++;
      } else if (key.startsWith('resp_')) {
        responseCount++;
      } else if (key.startsWith('search_')) {
        searchCount++;
      } else if (key.startsWith('ocr_')) {
        ocrCount++;
      } else if (key.startsWith('thumb_')) {
        thumbnailCount++;
      } else if (key.startsWith('chat_')) {
        conversationCount++;
      } else if (key.startsWith('prev_')) {
        previewCount++;
      } else if (key.startsWith('meta_')) {
        metadataCount++;
      } else if (key.startsWith('query_')) {
        queryCount++;
      } else if (key.startsWith('vector_')) {
        vectorCount++;
      }
    }

    return CacheStatistics(
      memoryCount: _memoryCache.length,
      diskCount: _diskCache.length,
      diskSizeInBytes: diskBytes,
      hits: _hits,
      misses: _misses,
      embeddingCount: embeddingCount,
      responseCount: responseCount,
      searchCount: searchCount,
      ocrCount: ocrCount,
      thumbnailCount: thumbnailCount,
      conversationCount: conversationCount,
      previewCount: previewCount,
      metadataCount: metadataCount,
      queryCount: queryCount,
      vectorCount: vectorCount,
    );
  }
}
