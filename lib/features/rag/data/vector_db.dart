// Hive-backed Vector Database implementation with cosine similarity search.
import 'dart:math';
import 'package:hive_ce/hive.dart';
import '../domain/chunk_entity.dart';
import '../domain/repositories/vector_db_repository.dart';

class HiveVectorDbRepository implements VectorDbRepository {
  final Box<ChunkEntity> _box;

  HiveVectorDbRepository(this._box);

  @override
  Future<void> saveChunks(List<ChunkEntity> chunks) async {
    final Map<String, ChunkEntity> map = {
      for (final chunk in chunks) chunk.id: chunk
    };
    await _box.putAll(map);
  }

  @override
  Future<List<ChunkEntity>> similaritySearch(
    List<double> queryVector, {
    required int limit,
    String? documentId,
  }) async {
    // No vector means no search model, not "everything matches equally".
    if (queryVector.isEmpty) return const [];
    final allChunks = _box.values.toList();
    final List<_SimilarityResult> results = [];

    for (final chunk in allChunks) {
      if (documentId != null && chunk.documentId != documentId) {
        continue;
      }
      final similarity = _calculateCosineSimilarity(queryVector, chunk.embedding);
      results.add(_SimilarityResult(chunk: chunk, similarity: similarity));
    }

    // Sort descending by similarity
    results.sort((a, b) => b.similarity.compareTo(a.similarity));

    return results.take(limit).map((res) => res.chunk).toList();
  }

  @override
  Future<void> deleteChunksForDocument(String documentId) async {
    final keysToDelete = <String>[];
    for (final key in _box.keys) {
      final chunk = _box.get(key);
      if (chunk != null && chunk.documentId == documentId) {
        keysToDelete.add(key as String);
      }
    }
    await _box.deleteAll(keysToDelete);
  }

  @override
  Future<void> clearAll() async {
    await _box.clear();
  }

  @override
  Future<int> count() async {
    return _box.length;
  }

  @override
  Future<Set<String>> indexedDocumentIds() async =>
      {for (final chunk in _box.values) chunk.documentId};

  double _calculateCosineSimilarity(List<double> vecA, List<double> vecB) {
    if (vecA.isEmpty || vecB.isEmpty || vecA.length != vecB.length) {
      return 0.0;
    }

    double dotProduct = 0.0;
    double normA = 0.0;
    double normB = 0.0;

    for (int i = 0; i < vecA.length; i++) {
      final a = vecA[i];
      final b = vecB[i];
      dotProduct += a * b;
      normA += a * a;
      normB += b * b;
    }

    if (normA == 0.0 || normB == 0.0) return 0.0;
    return dotProduct / (sqrt(normA) * sqrt(normB));
  }
}

class _SimilarityResult {
  final ChunkEntity chunk;
  final double similarity;

  _SimilarityResult({required this.chunk, required this.similarity});
}
