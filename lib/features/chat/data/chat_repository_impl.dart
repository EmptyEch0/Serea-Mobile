// Local chat repository implementation using Hive.
import 'package:hive_ce/hive.dart';
import '../domain/chat_session.dart';
import '../domain/chat_message.dart';
import '../domain/repositories/chat_repository.dart';

class ChatRepositoryImpl implements ChatRepository {
  final Box<ChatSession> _box;

  ChatRepositoryImpl(this._box);

  void _purgeExpiredSessionsAndMessages() {
    final now = DateTime.now();
    final keysToDelete = <dynamic>[];

    for (final session in _box.values) {
      if (now.difference(session.lastMessageAt).inHours >= 24) {
        keysToDelete.add(session.id);
      } else {
        session.messages.removeWhere((m) => now.difference(m.timestamp).inHours >= 24);
      }
    }

    for (final key in keysToDelete) {
      _box.delete(key);
    }
  }

  @override
  Future<List<ChatSession>> getSessions() async {
    _purgeExpiredSessionsAndMessages();
    final list = _box.values.toList();
    list.sort((a, b) => b.lastMessageAt.compareTo(a.lastMessageAt));
    return list;
  }

  @override
  Future<List<ChatSession>> getSessionsForDocument(String documentId) async {
    _purgeExpiredSessionsAndMessages();
    final list = _box.values.where((s) => s.documentId == documentId).toList();
    list.sort((a, b) => b.lastMessageAt.compareTo(a.lastMessageAt));
    return list;
  }

  @override
  Future<ChatSession?> getSessionById(String id) async {
    _purgeExpiredSessionsAndMessages();
    try {
      final session = _box.get(id);
      if (session != null) {
        session.messages.removeWhere((m) =>
          m.content.contains('Error connecting to local Ollama server') ||
          m.content.contains('The remote computer refused the network connection') ||
          m.content.contains("It seems like you're having trouble connecting")
        );
      }
      return session;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> createSession(ChatSession session) async {
    await _box.put(session.id, session);
  }

  @override
  Future<void> saveSession(ChatSession session) async {
    await _box.put(session.id, session);
  }

  @override
  Future<void> deleteSession(String id) async {
    await _box.delete(id);
  }

  @override
  Future<void> addMessage(String sessionId, ChatMessage message) async {
    final session = _box.get(sessionId);
    if (session != null) {
      session.messages.add(message);
      session.lastMessageAt = DateTime.now();
      await session.save();
    }
  }
}
