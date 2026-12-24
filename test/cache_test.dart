import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serea/features/cache/data/memory_cache.dart';
import 'package:serea/features/cache/domain/models/cache_entry.dart';

void main() {
  group('MemoryCache LRU & TTL Eviction Tests', () {
    test('LRU eviction works correctly when capacity is exceeded', () {
      final cache = MemoryCache<String, String>(capacity: 2);
      cache.put('key1', 'val1');
      cache.put('key2', 'val2');
      
      // Access key1 to make it most recently used (MRU)
      cache.get('key1');
      
      // Add key3, which exceeds capacity, so key2 should be evicted (as it is LRU)
      cache.put('key3', 'val3');
      
      expect(cache.get('key1'), equals('val1'));
      expect(cache.get('key2'), isNull);
      expect(cache.get('key3'), equals('val3'));
    });

    test('TTL Expiration logic is correct', () {
      final entry = CacheEntry(
        key: 'test',
        value: 'data',
        createdAt: DateTime.now(),
        lastAccessedAt: DateTime.now(),
        expiresAt: DateTime.now().subtract(const Duration(seconds: 1)),
      );
      expect(entry.isExpired, isTrue);
    });

    test('Hit count increments correctly on access', () {
      final entry = CacheEntry(
        key: 'test',
        value: 'data',
        createdAt: DateTime.now(),
        lastAccessedAt: DateTime.now(),
      );
      expect(entry.hitCount, equals(0));
      entry.incrementHit();
      expect(entry.hitCount, equals(1));
    });
  });

  group('Hashing Utility Tests', () {
    test('String SHA-256 is deterministic', () {
      const input = 'hello-world';
      final bytes = utf8.encode(input);
      final hash1 = sha256.convert(bytes).toString();
      final hash2 = sha256.convert(bytes).toString();
      
      expect(hash1, equals(hash2));
      expect(hash1, equals('afa27b44d43b02a9fea41d13cedc2e4016cfcf87c5dbf990e593669aa8ce286d'));
    });
  });
}
