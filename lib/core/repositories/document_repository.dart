/// Abstract document repository contract.
///
/// Defines all operations on documents. Implementations handle the storage
/// backend (Hive in Phase 1, cloud sync in Phase 2+).
import '../models/document_entity.dart';

abstract class DocumentRepository {
  /// Retrieves all documents sorted by most recently opened.
  Future<List<DocumentEntity>> getAll();

  /// Retrieves a single document by [id].
  Future<DocumentEntity?> getById(String id);

  /// Adds a new document to the repository.
  Future<void> add(DocumentEntity document);

  /// Updates an existing document.
  Future<void> update(DocumentEntity document);

  /// Deletes a document by [id].
  Future<void> delete(String id);

  /// Returns only favorite documents.
  Future<List<DocumentEntity>> getFavorites();

  /// Returns the most recently opened documents, limited to [limit].
  Future<List<DocumentEntity>> getRecent({int limit = 20});

  /// Searches documents by [query] across name, extension, and tags.
  Future<List<DocumentEntity>> search(String query);

  /// Toggles the favorite status of a document.
  Future<void> toggleFavorite(String id);

  /// Returns documents belonging to a specific collection.
  Future<List<DocumentEntity>> getByCollection(String collectionId);

  /// Renames a document.
  Future<void> rename(String id, String newName);

  /// Returns the total count of documents.
  Future<int> count();

  /// Returns the total storage size of all documents in bytes.
  Future<int> totalSize();
}
