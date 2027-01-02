// Vector Database repository contract.
// Provides abstractions for embedding storage and similarity search.
import '../chunk_entity.dart';

abstract class VectorDbRepository {
  Future<void> saveChunks(List<ChunkEntity> chunks);
  Future<List<ChunkEntity>> similaritySearch(List<double> queryVector, {required int limit, String? documentId});
  Future<void> deleteChunksForDocument(String documentId);
  Future<void> clearAll();
  Future<int> count();

  /// The documents that [similaritySearch] can find.
  Future<Set<String>> indexedDocumentIds();
}
