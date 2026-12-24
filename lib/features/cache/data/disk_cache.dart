import 'dart:convert';
import 'dart:io';
import 'package:hive_ce/hive.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import '../domain/models/cache_entry.dart';

/// Layer 2: Persistent Disk Cache backed by Hive CE.
///
/// Ensures cache entries survive application restarts.
class DiskCache {
  final Box<CacheEntry> _box;

  DiskCache(this._box);

  CacheEntry? get(String key) {
    if (!_box.containsKey(key)) return null;
    final entry = _box.get(key);
    if (entry != null) {
      if (entry.isExpired) {
        _box.delete(key);
        return null;
      }
      entry.incrementHit();
      entry.save();
    }
    return entry;
  }

  Future<void> put(String key, CacheEntry entry) async {
    await _box.put(key, entry);
  }

  Future<void> remove(String key) async {
    await _box.delete(key);
  }

  Future<void> clear() async {
    await _box.clear();
  }

  int get length => _box.length;

  List<CacheEntry> getAll() {
    return _box.values.where((entry) => !entry.isExpired).toList();
  }

  /// Calculates total size of the cache on disk.
  Future<int> calculateTotalSize() async {
    try {
      final appDir = await getApplicationDocumentsDirectory();
      // Hive CE stores boxes as <boxName>.hive
      final file = File(p.join(appDir.path, 'cache.hive'));
      if (await file.exists()) {
        return await file.length();
      }
    } catch (_) {
      // Ignored, fallback to estimation
    }

    // Fallback estimation
    int size = 0;
    for (final key in _box.keys) {
      final val = _box.get(key);
      if (val != null) {
        size += key.toString().length;
        size += jsonEncode(val.value).length;
      }
    }
    return size;
  }
}
