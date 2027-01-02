// ChatSession entity representing a conversation in DocFusion AI.
import 'package:hive_ce/hive.dart';
import 'chat_message.dart';

part 'chat_session.g.dart';

@HiveType(typeId: 2)
class ChatSession extends HiveObject {
  @HiveField(0)
  final String id;

  @HiveField(1)
  String title;

  @HiveField(2)
  final String? documentId;

  @HiveField(3)
  final DateTime createdAt;

  @HiveField(4)
  DateTime lastMessageAt;

  @HiveField(5)
  List<ChatMessage> messages;

  /// Never deleted automatically.
  @HiveField(6, defaultValue: false)
  bool pinned;

  ChatSession({
    required this.id,
    required this.title,
    this.documentId,
    required this.createdAt,
    DateTime? lastMessageAt,
    List<ChatMessage>? messages,
    this.pinned = false,
  })  : lastMessageAt = lastMessageAt ?? DateTime.now(),
        messages = messages ?? [];

  ChatSession copyWith({
    String? id,
    String? title,
    String? documentId,
    DateTime? createdAt,
    DateTime? lastMessageAt,
    List<ChatMessage>? messages,
    bool? pinned,
  }) {
    return ChatSession(
      id: id ?? this.id,
      title: title ?? this.title,
      documentId: documentId ?? this.documentId,
      createdAt: createdAt ?? this.createdAt,
      lastMessageAt: lastMessageAt ?? this.lastMessageAt,
      messages: messages ?? List.from(this.messages),
      pinned: pinned ?? this.pinned,
    );
  }
}
