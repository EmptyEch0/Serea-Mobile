/// Hive-backed implementation of [DocumentRepository].
///
/// All document metadata is persisted locally using Hive boxes.
/// The repository is stateless — it reads/writes directly to the Hive box.
import '../models/document_entity.dart';
import '../repositories/document_repository.dart';
import 'hive_service.dart';

class DocumentRepositoryImpl implements DocumentRepository {
  final HiveService _hiveService;

  DocumentRepositoryImpl(this._hiveService);

  @override
  Future<List<DocumentEntity>> getAll() async {
    final box = _hiveService.documentsBox;
    final docs = box.values.toList();
    // Sort by most recently opened
    docs.sort((a, b) => b.lastOpenedAt.compareTo(a.lastOpenedAt));
    return docs;
  }

  @override
  Future<DocumentEntity?> getById(String id) async {
    final box = _hiveService.documentsBox;
    try {
      return box.values.firstWhere((doc) => doc.id == id);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> add(DocumentEntity document) async {
    final box = _hiveService.documentsBox;
    await box.put(document.id, document);
  }

  @override
  Future<void> update(DocumentEntity document) async {
    final box = _hiveService.documentsBox;
    await box.put(document.id, document);
  }

  @override
  Future<void> delete(String id) async {
    final box = _hiveService.documentsBox;
    await box.delete(id);
  }

  @override
  Future<List<DocumentEntity>> getFavorites() async {
    final box = _hiveService.documentsBox;
    return box.values.where((doc) => doc.isFavorite).toList()
      ..sort((a, b) => b.lastOpenedAt.compareTo(a.lastOpenedAt));
  }

  @override
  Future<List<DocumentEntity>> getRecent({int limit = 20}) async {
    final box = _hiveService.documentsBox;
    final docs = box.values.toList()
      ..sort((a, b) => b.lastOpenedAt.compareTo(a.lastOpenedAt));
    return docs.take(limit).toList();
  }

  @override
  Future<List<DocumentEntity>> search(String query) async {
    if (query.trim().isEmpty) return [];

    final box = _hiveService.documentsBox;
    final lowerQuery = query.toLowerCase();

    return box.values.where((doc) {
      return doc.name.toLowerCase().contains(lowerQuery) ||
          doc.extension.toLowerCase().contains(lowerQuery) ||
          doc.tags.any((tag) => tag.toLowerCase().contains(lowerQuery));
    }).toList()
      ..sort((a, b) => b.lastOpenedAt.compareTo(a.lastOpenedAt));
  }

  @override
  Future<void> toggleFavorite(String id) async {
    final doc = await getById(id);
    if (doc != null) {
      doc.isFavorite = !doc.isFavorite;
      await doc.save();
    }
  }

  @override
  Future<List<DocumentEntity>> getByCollection(String collectionId) async {
    final box = _hiveService.documentsBox;
    return box.values
        .where((doc) => doc.collectionId == collectionId)
        .toList()
      ..sort((a, b) => b.lastOpenedAt.compareTo(a.lastOpenedAt));
  }

  @override
  Future<void> rename(String id, String newName) async {
    final doc = await getById(id);
    if (doc != null) {
      doc.name = newName;
      await doc.save();
    }
  }

  @override
  Future<int> count() async {
    return _hiveService.documentsBox.length;
  }

  @override
  Future<int> totalSize() async {
    final box = _hiveService.documentsBox;
    return box.values.fold<int>(0, (sum, doc) => sum + doc.size);
  }
}
