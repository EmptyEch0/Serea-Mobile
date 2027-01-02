/// Hive initialization and box management service.
///
/// Centralizes all Hive setup so the rest of the app simply opens
/// pre-registered boxes by name.
import 'package:hive_ce_flutter/hive_flutter.dart';

import '../constants/app_constants.dart';
import '../models/document_entity.dart';
import '../models/collection_entity.dart';

import '../../features/chat/domain/chat_session.dart';
import '../../features/chat/domain/chat_message.dart';
import '../../features/rag/domain/chunk_entity.dart';
import '../../features/cache/domain/models/cache_entry.dart';

class HiveService {
  bool _initialized = false;

  /// Initialize Hive, register all type adapters, and open required boxes.
  Future<void> init() async {
    if (_initialized) return;

    await Hive.initFlutter();

    // Register type adapters
    if (!Hive.isAdapterRegistered(0)) {
      Hive.registerAdapter(DocumentEntityAdapter());
    }
    if (!Hive.isAdapterRegistered(1)) {
      Hive.registerAdapter(CollectionEntityAdapter());
    }
    if (!Hive.isAdapterRegistered(2)) {
      Hive.registerAdapter(ChatSessionAdapter());
    }
    if (!Hive.isAdapterRegistered(3)) {
      Hive.registerAdapter(ChatMessageAdapter());
    }
    if (!Hive.isAdapterRegistered(4)) {
      Hive.registerAdapter(ChunkEntityAdapter());
    }
    if (!Hive.isAdapterRegistered(5)) {
      Hive.registerAdapter(CacheEntryAdapter());
    }

    // Open all required boxes
    await Future.wait([
      Hive.openBox<DocumentEntity>(AppConstants.documentsBox),
      Hive.openBox<CollectionEntity>(AppConstants.collectionsBox),
      Hive.openBox<dynamic>(AppConstants.settingsBox),
      Hive.openBox<ChatSession>(AppConstants.chatsBox),
      Hive.openBox<ChunkEntity>(AppConstants.vectorChunksBox),
      Hive.openBox<CacheEntry>(AppConstants.cacheBox),
      Hive.openBox<String>(AppConstants.studyBooksBox),
    ]);

    // Older versions could store made-up search data and page numbers. It is
    // made again from the documents when it's needed.
    if (settingsBox.get('indexVersion') != 2) {
      await vectorChunksBox.clear();
      await settingsBox.put('indexVersion', 2);
    }

    _initialized = true;
  }

  /// Returns the study books box.
  Box<String> get studyBooksBox =>
      Hive.box<String>(AppConstants.studyBooksBox);

  /// Returns the documents box.
  Box<DocumentEntity> get documentsBox =>
      Hive.box<DocumentEntity>(AppConstants.documentsBox);

  /// Returns the collections box.
  Box<CollectionEntity> get collectionsBox =>
      Hive.box<CollectionEntity>(AppConstants.collectionsBox);

  /// Returns the settings box.
  Box<dynamic> get settingsBox =>
      Hive.box<dynamic>(AppConstants.settingsBox);

  /// Returns the chats box.
  Box<ChatSession> get chatsBox =>
      Hive.box<ChatSession>(AppConstants.chatsBox);

  /// Returns the vector chunks box.
  Box<ChunkEntity> get vectorChunksBox =>
      Hive.box<ChunkEntity>(AppConstants.vectorChunksBox);

  /// Returns the cache box.
  Box<CacheEntry> get cacheBox =>
      Hive.box<CacheEntry>(AppConstants.cacheBox);

  /// Closes all boxes. Call on app exit.
  Future<void> close() async {
    await Hive.close();
  }

  /// Clears all data (for development/debugging).
  Future<void> clearAll() async {
    await documentsBox.clear();
    await collectionsBox.clear();
    await settingsBox.clear();
    await chatsBox.clear();
    await vectorChunksBox.clear();
    await cacheBox.clear();
  }
}
