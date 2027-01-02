// Local chat repository implementation using Hive.
import 'package:hive_ce/hive.dart';
import '../domain/chat_session.dart';
import '../domain/chat_message.dart';
import '../domain/repositories/chat_repository.dart';

class ChatRepositoryImpl implements ChatRepository {
  final Box<ChatSession> _box;
  final Box<dynamic> _settings;

  ChatRepositoryImpl(this._box, this._settings);

  static const _keepDaysKey = 'chatKeepDays';

  @override
  int get keepDays => _settings.get(_keepDaysKey, defaultValue: 30) as int;

  @override
  Future<void> setKeepDays(int days) => _settings.put(_keepDaysKey, days);

  static int _pinnedThenNewest(ChatSession a, ChatSession b) =>
      a.pinned == b.pinned
          ? b.lastMessageAt.compareTo(a.lastMessageAt)
          : (a.pinned ? -1 : 1);

  void _purgeExpiredSessionsAndMessages() {
    final days = keepDays;
    if (days <= 0) return;
    final now = DateTime.now();
    bool expired(DateTime time) => now.difference(time).inDays >= days;
    final keysToDelete = <dynamic>[];

    for (final session in _box.values) {
      if (session.pinned) continue;
      if (expired(session.lastMessageAt)) {
        keysToDelete.add(session.id);
      } else {
        session.messages.removeWhere((m) => expired(m.timestamp));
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
    list.sort(_pinnedThenNewest);
    return list;
  }

  @override
  Future<List<ChatSession>> getSessionsForDocument(String documentId) async {
    _purgeExpiredSessionsAndMessages();
    final list = _box.values.where((s) => s.documentId == documentId).toList();
    list.sort(_pinnedThenNewest);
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
