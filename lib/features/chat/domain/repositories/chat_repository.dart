// Repository contract for local chat session management.
import '../chat_session.dart';
import '../chat_message.dart';

abstract class ChatRepository {
  /// Chats are deleted this many days after their last message; 0 is never.
  int get keepDays;
  Future<void> setKeepDays(int days);

  Future<List<ChatSession>> getSessions();
  Future<List<ChatSession>> getSessionsForDocument(String documentId);
  Future<ChatSession?> getSessionById(String id);
  Future<void> createSession(ChatSession session);
  Future<void> saveSession(ChatSession session);
  Future<void> deleteSession(String id);
  Future<void> addMessage(String sessionId, ChatMessage message);
}
