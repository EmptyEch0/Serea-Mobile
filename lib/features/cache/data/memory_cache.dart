/// Layer 1: LRU In-Memory Cache.
///
/// Keeps frequently accessed items in memory for microsecond lookups.
/// Uses a LinkedHashMap to achieve O(1) LRU eviction policy.
class MemoryCache<K, V> {
  final int capacity;
  final _map = <K, V>{};

  MemoryCache({required this.capacity});

  V? get(K key) {
    if (!_map.containsKey(key)) return null;
    // Move accessed item to the end (most recently used)
    final val = _map.remove(key);
    if (val != null) {
      _map[key] = val;
    }
    return val;
  }

  void put(K key, V value) {
    if (_map.containsKey(key)) {
      _map.remove(key);
    } else if (_map.length >= capacity && _map.isNotEmpty) {
      // Evict Least Recently Used (first element)
      final lruKey = _map.keys.first;
      _map.remove(lruKey);
    }
    _map[key] = value;
  }

  void remove(K key) {
    _map.remove(key);
  }

  void clear() {
    _map.clear();
  }

  int get length => _map.length;
  
  List<K> get keys => _map.keys.toList();
}
