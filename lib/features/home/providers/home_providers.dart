/// Riverpod providers for the home screen.
///
/// Provides reactive access to recent documents, favorites, search results,
/// and document operations (favorite toggle, delete, rename).
import 'dart:io';
import 'package:crypto/crypto.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/providers.dart';
import '../../../core/models/document_entity.dart';
import '../../../core/services/file_service.dart';

/// All documents, sorted by last opened.
final allDocumentsProvider = FutureProvider<List<DocumentEntity>>((ref) async {
  final repo = ref.watch(documentRepositoryProvider);
  return repo.getAll();
});

/// Recent documents (limited to 10 for home display).
final recentDocumentsProvider =
    FutureProvider<List<DocumentEntity>>((ref) async {
  final repo = ref.watch(documentRepositoryProvider);
  return repo.getRecent(limit: 10);
});

/// Favorite documents.
final favoriteDocumentsProvider =
    FutureProvider<List<DocumentEntity>>((ref) async {
  final repo = ref.watch(documentRepositoryProvider);
  return repo.getFavorites();
});

/// Search query state.
final searchQueryProvider = StateProvider<String>((ref) => '');

/// Search results based on current query.
final searchResultsProvider =
    FutureProvider<List<DocumentEntity>>((ref) async {
  final query = ref.watch(searchQueryProvider);
  if (query.trim().isEmpty) return [];
  final repo = ref.watch(documentRepositoryProvider);
  return repo.search(query);
});

/// Document count.
final documentCountProvider = FutureProvider<int>((ref) async {
  final repo = ref.watch(documentRepositoryProvider);
  return repo.count();
});

/// Document operations notifier — handles mutations and invalidates caches.
class DocumentOperationsNotifier extends Notifier<void> {
  @override
  void build() {}

  /// Toggles the favorite status of a document.
  Future<void> toggleFavorite(String id) async {
    final repo = ref.read(documentRepositoryProvider);
    await repo.toggleFavorite(id);
    refreshLists();
  }

  /// Deletes a document (metadata + file).
  Future<void> deleteDocument(String id) async {
    final repo = ref.read(documentRepositoryProvider);
    final fileService = ref.read(fileServiceProvider);
    final doc = await repo.getById(id);
    if (doc != null) {
      await fileService.deleteFile(doc.path);
      await repo.delete(id);
      await ref.read(vectorDbRepositoryProvider).deleteChunksForDocument(id);
    }
    refreshLists();
  }

  /// Renames a document.
  Future<void> renameDocument(String id, String newName) async {
    final repo = ref.read(documentRepositoryProvider);
    await repo.rename(id, newName);
    refreshLists();
  }

  /// Imports a file and adds it to the repository.
  Future<DocumentEntity> importDocument(File file) async {
    final fileService = ref.read(fileServiceProvider);
    final repo = ref.read(documentRepositoryProvider);

    // Calculate SHA-256 content hash
    final stream = file.openRead();
    final hash = (await sha256.bind(stream).first).toString();

    // Check if document already exists
    final existingDoc = await repo.getById(hash);
    if (existingDoc != null) {
      return existingDoc;
    }

    // Import using the content hash as the ID
    final doc = await fileService.importFile(file, customId: hash);
    await repo.add(doc);
    refreshLists();
    return doc;
  }

  /// Updates last opened timestamp.
  Future<void> markAsOpened(String id) async {
    final repo = ref.read(documentRepositoryProvider);
    final doc = await repo.getById(id);
    if (doc != null) {
      doc.lastOpenedAt = DateTime.now();
      await repo.update(doc);
      refreshLists();
    }
  }

  /// Reloads every document list, e.g. after a restore.
  void refreshLists() {
    ref.invalidate(allDocumentsProvider);
    ref.invalidate(recentDocumentsProvider);
    ref.invalidate(favoriteDocumentsProvider);
    ref.invalidate(searchResultsProvider);
    ref.invalidate(documentCountProvider);
  }
}

final documentOperationsProvider =
    NotifierProvider<DocumentOperationsNotifier, void>(
        DocumentOperationsNotifier.new);
