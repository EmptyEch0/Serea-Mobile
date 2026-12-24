import 'package:hive_ce/hive.dart';

part 'cache_entry.g.dart';

@HiveType(typeId: 5)
class CacheEntry extends HiveObject {
  @override
  @HiveField(0)
  final String key;

  @HiveField(1)
  final dynamic value;

  @HiveField(2)
  final String version;

  @HiveField(3)
  final DateTime createdAt;

  @HiveField(4)
  DateTime lastAccessedAt;

  @HiveField(5)
  final DateTime? expiresAt;

  @HiveField(6)
  int hitCount;

  @HiveField(7)
  final String? modelVersion;

  @HiveField(8)
  final String? embeddingVersion;

  CacheEntry({
    required this.key,
    required this.value,
    this.version = '1.0.0',
    required this.createdAt,
    required this.lastAccessedAt,
    this.expiresAt,
    this.hitCount = 0,
    this.modelVersion,
    this.embeddingVersion,
  });

  bool get isExpired {
    if (expiresAt == null) return false;
    return DateTime.now().isAfter(expiresAt!);
  }

  void incrementHit() {
    hitCount++;
    lastAccessedAt = DateTime.now();
  }
}
