/// Abstract collection repository contract.
///
/// Defines CRUD operations for document collections (folders/groups).
import '../models/collection_entity.dart';

abstract class CollectionRepository {
  /// Retrieves all collections.
  Future<List<CollectionEntity>> getAll();

  /// Retrieves a single collection by [id].
  Future<CollectionEntity?> getById(String id);

  /// Creates a new collection.
  Future<void> add(CollectionEntity collection);

  /// Updates an existing collection.
  Future<void> update(CollectionEntity collection);

  /// Deletes a collection by [id].
  /// Documents in the collection are NOT deleted, only unlinked.
  Future<void> delete(String id);

  /// Returns the number of documents in a collection.
  Future<int> documentCount(String collectionId);
}
