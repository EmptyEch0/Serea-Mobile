/// Document entity for DocFusion AI.
///
/// This is the core domain model representing a document in the system.
/// Uses manual immutability (instead of Freezed code-gen) to avoid
/// build_runner dependency at this stage while maintaining the same API.
import 'package:hive_ce/hive.dart';

part 'document_entity.g.dart';

@HiveType(typeId: 0)
class DocumentEntity extends HiveObject {
  @HiveField(0)
  final String id;

  @HiveField(1)
  String name;

  @HiveField(2)
  final String path;

  @HiveField(3)
  final String extension;

  @HiveField(4)
  final int size;

  @HiveField(5)
  final int pageCount;

  @HiveField(6)
  final String language;

  @HiveField(7)
  final String readingTime;

  @HiveField(8)
  final DateTime modifiedDate;

  @HiveField(9)
  final DateTime createdAt;

  @HiveField(10)
  bool isFavorite;

  @HiveField(11)
  List<String> tags;

  @HiveField(12)
  final String? thumbnailPath;

  @HiveField(13)
  final String? collectionId;

  @HiveField(14)
  DateTime lastOpenedAt;

  @HiveField(15)
  final int wordCount;

  DocumentEntity({
    required this.id,
    required this.name,
    required this.path,
    required this.extension,
    required this.size,
    this.pageCount = 0,
    this.language = 'Unknown',
    this.readingTime = '',
    required this.modifiedDate,
    required this.createdAt,
    this.isFavorite = false,
    List<String>? tags,
    this.thumbnailPath,
    this.collectionId,
    DateTime? lastOpenedAt,
    this.wordCount = 0,
  })  : tags = tags ?? [],
        lastOpenedAt = lastOpenedAt ?? DateTime.now();

  /// Creates a copy with the given fields replaced.
  DocumentEntity copyWith({
    String? id,
    String? name,
    String? path,
    String? extension,
    int? size,
    int? pageCount,
    String? language,
    String? readingTime,
    DateTime? modifiedDate,
    DateTime? createdAt,
    bool? isFavorite,
    List<String>? tags,
    String? thumbnailPath,
    String? collectionId,
    DateTime? lastOpenedAt,
    int? wordCount,
  }) {
    return DocumentEntity(
      id: id ?? this.id,
      name: name ?? this.name,
      path: path ?? this.path,
      extension: extension ?? this.extension,
      size: size ?? this.size,
      pageCount: pageCount ?? this.pageCount,
      language: language ?? this.language,
      readingTime: readingTime ?? this.readingTime,
      modifiedDate: modifiedDate ?? this.modifiedDate,
      createdAt: createdAt ?? this.createdAt,
      isFavorite: isFavorite ?? this.isFavorite,
      tags: tags ?? List.from(this.tags),
      thumbnailPath: thumbnailPath ?? this.thumbnailPath,
      collectionId: collectionId ?? this.collectionId,
      lastOpenedAt: lastOpenedAt ?? this.lastOpenedAt,
      wordCount: wordCount ?? this.wordCount,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is DocumentEntity && other.id == id;

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() => 'DocumentEntity(id: $id, name: $name, ext: $extension)';
}
