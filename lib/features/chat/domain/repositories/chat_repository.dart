// Repository contract for local chat session management.
import '../chat_session.dart';
import '../chat_message.dart';

abstract class ChatRepository {
  Future<List<ChatSession>> getSessions();
  Future<List<ChatSession>> getSessionsForDocument(String documentId);
  Future<ChatSession?> getSessionById(String id);
  Future<void> createSession(ChatSession session);
  Future<void> saveSession(ChatSession session);
  Future<void> deleteSession(String id);
  Future<void> addMessage(String sessionId, ChatMessage message);
}
