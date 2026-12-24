// ChatMessage entity representing a message in a conversation.
import 'package:hive_ce/hive.dart';

part 'chat_message.g.dart';

@HiveType(typeId: 3)
class ChatMessage {
  @HiveField(0)
  final String id;

  @HiveField(1)
  final String role; // 'user', 'assistant', 'system'

  @HiveField(2)
  final String content;

  @HiveField(3)
  final DateTime timestamp;

  @HiveField(4)
  final List<String> citations; // e.g., "Page 3: 'text snippet'"

  @HiveField(5)
  final List<int> pageReferences; // e.g. [3, 5]

  ChatMessage({
    required this.id,
    required this.role,
    required this.content,
    required this.timestamp,
    List<String>? citations,
    List<int>? pageReferences,
  })  : citations = citations ?? [],
        pageReferences = pageReferences ?? [];

  bool get isUser => role == 'user';
  bool get isAssistant => role == 'assistant';
}
