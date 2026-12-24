// ChunkEntity represents a text segment and its corresponding vector embedding.
import 'package:hive_ce/hive.dart';

part 'chunk_entity.g.dart';

@HiveType(typeId: 4)
class ChunkEntity extends HiveObject {
  @HiveField(0)
  final String id;

  @HiveField(1)
  final String documentId;

  @HiveField(2)
  final int pageNumber;

  @HiveField(3)
  final String text;

  @HiveField(4)
  final List<double> embedding;

  ChunkEntity({
    required this.id,
    required this.documentId,
    required this.pageNumber,
    required this.text,
    required this.embedding,
  });
}
