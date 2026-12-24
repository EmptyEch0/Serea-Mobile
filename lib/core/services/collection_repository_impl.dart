/// Hive-backed implementation of [CollectionRepository].
import '../models/collection_entity.dart';
import '../repositories/collection_repository.dart';
import 'hive_service.dart';

class CollectionRepositoryImpl implements CollectionRepository {
  final HiveService _hiveService;

  CollectionRepositoryImpl(this._hiveService);

  @override
  Future<List<CollectionEntity>> getAll() async {
    final box = _hiveService.collectionsBox;
    final collections = box.values.toList();
    collections.sort((a, b) => b.modifiedAt.compareTo(a.modifiedAt));
    return collections;
  }

  @override
  Future<CollectionEntity?> getById(String id) async {
    final box = _hiveService.collectionsBox;
    try {
      return box.values.firstWhere((c) => c.id == id);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> add(CollectionEntity collection) async {
    final box = _hiveService.collectionsBox;
    await box.put(collection.id, collection);
  }

  @override
  Future<void> update(CollectionEntity collection) async {
    final box = _hiveService.collectionsBox;
    await box.put(collection.id, collection);
  }

  @override
  Future<void> delete(String id) async {
    final box = _hiveService.collectionsBox;
    await box.delete(id);
  }

  @override
  Future<int> documentCount(String collectionId) async {
    final docBox = _hiveService.documentsBox;
    return docBox.values
        .where((doc) => doc.collectionId == collectionId)
        .length;
  }
}
