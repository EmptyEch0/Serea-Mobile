// Chat Screen with local RAG index support and voice Text-to-Speech playback.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/config/providers.dart';
import '../../../core/routing/app_router.dart';
import '../../../core/utils/responsive_utils.dart';
import '../domain/chat_session.dart';
import '../domain/chat_message.dart';
import '../domain/repositories/chat_repository.dart';
import '../../cache/data/services/cache_services.dart';
import '../../cache/data/services/performance_monitor.dart';
import '../../../core/models/document_entity.dart';

/// Provider managing active chat messages in state.
final activeMessagesProvider = StateNotifierProvider.family<ActiveMessagesNotifier, List<ChatMessage>, String>((ref, sessionId) {
  final chatRepo = ref.watch(chatRepositoryProvider);
  return ActiveMessagesNotifier(chatRepo, sessionId);
});

class ActiveMessagesNotifier extends StateNotifier<List<ChatMessage>> {
  final ChatRepository _chatRepo;
  final String _sessionId;

  ActiveMessagesNotifier(this._chatRepo, this._sessionId) : super([]) {
    _loadMessages();
  }

  Future<void> _loadMessages() async {
    final session = await _chatRepo.getSessionById(_sessionId);
    if (session != null) {
      state = session.messages;
    }
  }

  Future<void> appendMessage(ChatMessage msg) async {
    state = [...state, msg];
    await _chatRepo.addMessage(_sessionId, msg);
  }

  Future<void> clearSession() async {
    state = [];
    await _chatRepo.deleteSession(_sessionId);
  }
}

class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key, required this.documentId});

  final String documentId;

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _textController = TextEditingController();
  final _scrollController = ScrollController();
  late String _sessionId;
  bool _isIndexing = false;
  double _indexProgress = 0.0;
  bool _isAiThinking = false;
  String? _currentlyPlayingId;
  double _voiceSpeed = 0.5;
  bool _showSidebar = true;

  @override
  void initState() {
    super.initState();
    _sessionId = widget.documentId == 'general' ? 'general_chat' : 'chat_${widget.documentId}';
    _setupChatSession();
  }

  @override
  void dispose() {
    _textController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _setupChatSession() async {
    final chatRepo = ref.read(chatRepositoryProvider);
    var session = await chatRepo.getSessionById(_sessionId);
    
    if (session == null) {
      session = ChatSession(
        id: _sessionId,
        title: widget.documentId == 'general' ? 'General AI Chat' : 'Chat with Document',
        documentId: widget.documentId == 'general' ? null : widget.documentId,
        createdAt: DateTime.now(),
      );
      await chatRepo.createSession(session);
    }

    if (widget.documentId != 'general') {
      await _checkAndIndexDocument();
    }
  }

  Future<void> _checkAndIndexDocument() async {
    final repo = ref.read(documentRepositoryProvider);
    final doc = await repo.getById(widget.documentId);
    if (doc == null) return;

    // To prevent unnecessary indexing, check if the vector DB has chunks
    final vectorDb = ref.read(vectorDbRepositoryProvider);
    final chunks = await vectorDb.similaritySearch(List.filled(384, 0.0), limit: 1, documentId: widget.documentId);
    
    if (chunks.isEmpty) {
      setState(() {
        _isIndexing = true;
        _indexProgress = 0.0;
      });

      final rag = ref.read(ragServiceProvider);
      await rag.indexDocument(
        documentId: widget.documentId,
        filePath: doc.path,
        fileExtension: doc.extension,
        onProgress: (p) => setState(() => _indexProgress = p),
      );

      setState(() => _isIndexing = false);
    }
  }

  Future<void> _sendMessage() async {
    final text = _textController.text.trim();
    if (text.isEmpty || _isAiThinking) return;

    _textController.clear();
    final uuid = const Uuid();

    final userMsg = ChatMessage(
      id: uuid.v4(),
      role: 'user',
      content: text,
      timestamp: DateTime.now(),
    );

    // Save and append user message
    await ref.read(activeMessagesProvider(_sessionId).notifier).appendMessage(userMsg);
    _scrollToBottom();

    setState(() => _isAiThinking = true);

    try {
      final llm = ref.read(llmServiceProvider);
      final responseCache = ref.read(responseCacheServiceProvider);
      String aiResponse = '';

      final totalStopwatch = Stopwatch()..start();

      // Check Layer 6 LLM Response Cache (skip cache for general chat or error results)
      final cachedResponse = widget.documentId == 'general'
          ? null
          : await responseCache.getResponse(widget.documentId, text);

      if (cachedResponse != null) {
        aiResponse = cachedResponse as String;
        ref.read(performanceMonitorProvider.notifier).updateCacheLookupTime(totalStopwatch.elapsedMilliseconds);
        ref.read(performanceMonitorProvider.notifier).updateLlmGenTime(0);
      } else {
        if (widget.documentId == 'general') {
          // Direct LLM conversation — filter out any previous error messages
          final rawMessages = ref.read(activeMessagesProvider(_sessionId));
          final cleanMessages = rawMessages.where((m) =>
            !m.content.contains('Error connecting to local Ollama server') &&
            !m.content.contains('The remote computer refused the network connection')
          ).toList();

          final messagesList = cleanMessages.map((m) => {
            'role': m.role,
            'content': m.content,
          }).toList();
          
          final llmStopwatch = Stopwatch()..start();
          aiResponse = await llm.chat(messagesList);
          ref.read(performanceMonitorProvider.notifier).updateLlmGenTime(llmStopwatch.elapsedMilliseconds);
        } else {
          // RAG context retrieval
          final rag = ref.read(ragServiceProvider);
          final promptWithContext = await rag.queryWithContext(query: text, documentId: widget.documentId);
          
          final llmStopwatch = Stopwatch()..start();
          aiResponse = await llm.generate(prompt: promptWithContext);
          ref.read(performanceMonitorProvider.notifier).updateLlmGenTime(llmStopwatch.elapsedMilliseconds);
        }

        // Cache the newly generated response if valid (not an error)
        if (!aiResponse.contains('Error connecting to local Ollama server')) {
          await responseCache.putResponse(widget.documentId, text, aiResponse);
        }
      }

      ref.read(performanceMonitorProvider.notifier).updateResponseTime(totalStopwatch.elapsedMilliseconds);

      // Extract citations if present
      final citations = <String>[];
      final pageRefs = <int>[];
      final pageMatches = RegExp(r'\[Page\s+(\d+)\]').allMatches(aiResponse);
      for (final match in pageMatches) {
        final pageNumStr = match.group(1);
        if (pageNumStr != null) {
          final pageNum = int.tryParse(pageNumStr);
          if (pageNum != null && !pageRefs.contains(pageNum)) {
            pageRefs.add(pageNum);
            citations.add('Page $pageNum');
          }
        }
      }

      final assistantMsg = ChatMessage(
        id: uuid.v4(),
        role: 'assistant',
        content: aiResponse,
        timestamp: DateTime.now(),
        citations: citations,
        pageReferences: pageRefs,
      );

      await ref.read(activeMessagesProvider(_sessionId).notifier).appendMessage(assistantMsg);
    } catch (e) {
      final errorMsg = ChatMessage(
        id: uuid.v4(),
        role: 'assistant',
        content: 'Error generating response: $e',
        timestamp: DateTime.now(),
      );
      await ref.read(activeMessagesProvider(_sessionId).notifier).appendMessage(errorMsg);
    } finally {
      setState(() => _isAiThinking = false);
      _scrollToBottom();
    }
  }

  void _scrollToBottom() {
    Future.delayed(const Duration(milliseconds: 100), () {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _handleTts(ChatMessage msg) async {
    final voiceService = ref.read(voiceServiceProvider);
    if (_currentlyPlayingId == msg.id) {
      await voiceService.stop();
      setState(() => _currentlyPlayingId = null);
    } else {
      setState(() => _currentlyPlayingId = msg.id);
      // Strip markdown/citations for cleaner audio narration
      final cleanText = msg.content.replaceAll(RegExp(r'\[Page\s+\d+\]'), '').replaceAll(RegExp(r'[*#`]'), '');
      await voiceService.speak(cleanText, rate: _voiceSpeed);
      setState(() => _currentlyPlayingId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final messages = ref.watch(activeMessagesProvider(_sessionId));
    // On a phone the history slides in over the chat instead of beside it.
    final phone = !isDesktopLayout(context);
    final sidebarOpen = !phone && _showSidebar;

    return Scaffold(
      drawer: phone ? Drawer(child: SafeArea(child: _buildSidebar(context))) : null,
      appBar: AppBar(
        leading: const BackButton(), // a drawer would put a menu button here
        title: Text(widget.documentId == 'general' ? 'General AI Chat' : 'DocChat RAG Assistant'),
        actions: [
          Builder(
            builder: (context) => IconButton(
              icon: Icon(sidebarOpen ? Icons.vertical_split_rounded : Icons.history_rounded),
              tooltip: sidebarOpen ? 'Hide Sidebar' : 'Show Chat History & Document Details',
              onPressed: () => phone
                  ? Scaffold.of(context).openDrawer()
                  : setState(() => _showSidebar = !_showSidebar),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.delete_sweep_rounded),
            tooltip: 'Clear Chat History',
            onPressed: () async {
              await ref.read(activeMessagesProvider(_sessionId).notifier).clearSession();
            },
          ),
          // DocChat (Edit Mode) button — only for document chats
          if (widget.documentId != 'general')
            IconButton(
              icon: const Icon(Icons.edit_note_rounded),
              tooltip: 'Edit Document (DocChat)',
              onPressed: () {
                context.push(AppRoutes.docChatPath(widget.documentId));
              },
            ),
          if (_currentlyPlayingId != null)
            IconButton(
              icon: const Icon(Icons.volume_off_rounded, color: AppColors.error),
              onPressed: () {
                ref.read(voiceServiceProvider).stop();
                setState(() => _currentlyPlayingId = null);
              },
            ),
        ],
      ),
      body: Row(
        children: [
          if (sidebarOpen) _buildSidebar(context),
          Expanded(
            child: _isIndexing ? _buildIndexingScreen() : Column(
              children: [
                Expanded(
                  child: messages.isEmpty ? _buildEmptyState() : ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
                    itemCount: messages.length,
                    itemBuilder: (context, index) {
                      final msg = messages[index];
                      return _buildMessageBubble(msg);
                    },
                  ),
                ),
                if (_isAiThinking) _buildThinkingIndicator(),
                _buildInputBar(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildIndexingScreen() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.auto_awesome, size: 64, color: AppColors.accent),
            const SizedBox(height: 24),
            Text(
              'Preparing Offline Index',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Text(
              'Extracting text, chunking and embedding local vectors...',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: 200,
              child: LinearProgressIndicator(value: _indexProgress),
            ),
            const SizedBox(height: 8),
            Text(
              '${(_indexProgress * 100).toStringAsFixed(0)}%',
              style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.accent),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.forum_outlined, size: 60, color: AppColors.secondaryAccent),
            const SizedBox(height: 16),
            Text(
              widget.documentId == 'general' ? 'Ask anything completely offline!' : 'Ask questions about this document',
              style: const TextStyle(fontWeight: FontWeight.w600, color: AppColors.textPrimary),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                _buildPromptChip('Summarize this document'),
                _buildPromptChip('What are the key points?'),
                _buildPromptChip('List the action items'),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPromptChip(String label) {
    return ActionChip(
      label: Text(label),
      onPressed: () {
        _textController.text = label;
      },
    );
  }

  Widget _buildMessageBubble(ChatMessage msg) {
    final isUser = msg.isUser;
    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 8),
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.75),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isUser ? AppColors.accent : AppColors.surface,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(20),
            topRight: const Radius.circular(20),
            bottomLeft: Radius.circular(isUser ? 20 : 4),
            bottomRight: Radius.circular(isUser ? 4 : 20),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              msg.content,
              style: TextStyle(
                color: isUser ? AppColors.textOnAccent : AppColors.textPrimary,
                height: 1.5,
              ),
            ),
            if (msg.citations.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: msg.citations.map((c) {
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.card.withValues(alpha: 0.8),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.bookmark_outline_rounded, size: 12, color: AppColors.accent),
                        const SizedBox(width: 4),
                        Text(
                          c,
                          style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: AppColors.accent),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
            ],
            if (!isUser) ...[
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  // Copy button
                  IconButton(
                    icon: const Icon(Icons.copy_rounded,
                        size: 14, color: AppColors.iconSecondary),
                    tooltip: 'Copy',
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: msg.content));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Copied to clipboard!'),
                          backgroundColor: AppColors.success,
                          behavior: SnackBarBehavior.floating,
                          duration: Duration(seconds: 1),
                        ),
                      );
                    },
                    constraints: const BoxConstraints(),
                    padding: const EdgeInsets.all(4),
                  ),
                  const SizedBox(width: 4),
                  // TTS button
                  IconButton(
                    icon: Icon(
                      _currentlyPlayingId == msg.id ? Icons.stop_rounded : Icons.volume_up_rounded,
                      size: 16,
                      color: AppColors.iconSecondary,
                    ),
                    onPressed: () => _handleTts(msg),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildThinkingIndicator() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Row(
              children: [
                SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                SizedBox(width: 12),
                Text('AI is generating response...', style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInputBar() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.card,
        border: Border(top: BorderSide(color: AppColors.divider, width: 0.5)),
      ),
      child: SafeArea(
        child: Row(
          children: [
            Expanded(
              child: KeyboardListener(
                focusNode: FocusNode(),
                onKeyEvent: (event) {
                  if (event is KeyDownEvent &&
                      event.logicalKey == LogicalKeyboardKey.enter &&
                      !HardwareKeyboard.instance.isShiftPressed) {
                    _sendMessage();
                  }
                },
                child: TextField(
                  controller: _textController,
                  minLines: 1,
                  maxLines: 4,
                  onSubmitted: (_) => _sendMessage(),
                  textInputAction: TextInputAction.send,
                  decoration: const InputDecoration(
                    hintText: 'Type your message (Press Enter to send)...',
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filled(
              icon: const Icon(Icons.send_rounded, color: Colors.white),
              style: IconButton.styleFrom(backgroundColor: AppColors.accent),
              onPressed: _isAiThinking ? null : _sendMessage,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSidebar(BuildContext context) {
    final chatRepo = ref.watch(chatRepositoryProvider);
    final docRepo = ref.watch(documentRepositoryProvider);

    return Container(
      width: 290,
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border(right: BorderSide(color: AppColors.divider, width: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Sidebar Header
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Row(
              children: [
                const Icon(Icons.history_toggle_off_rounded, size: 20, color: AppColors.accent),
                const SizedBox(width: 8),
                Text(
                  'Chat History',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: AppColors.accent.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Text(
                    '24h Auto-Purge',
                    style: TextStyle(fontSize: 9, fontWeight: FontWeight.w600, color: AppColors.accent),
                  ),
                ),
              ],
            ),
          ),
          const Divider(),

          // Active Document Information Card
          if (widget.documentId != 'general')
            FutureBuilder<DocumentEntity?>(
              future: docRepo.getById(widget.documentId),
              builder: (context, snapshot) {
                final doc = snapshot.data;
                if (doc == null) return const SizedBox.shrink();
                final extColor = AppColors.colorForExtension(doc.extension);

                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  child: Card(
                    elevation: 0,
                    color: AppColors.card,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(color: extColor.withValues(alpha: 0.3), width: 1),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(6),
                                decoration: BoxDecoration(
                                  color: extColor.withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Icon(Icons.description_outlined, size: 18, color: extColor),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  doc.name,
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: extColor,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  doc.extension.toUpperCase(),
                                  style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '${doc.wordCount} words · ${doc.readingTime}',
                                style: const TextStyle(fontSize: 10, color: AppColors.textSecondary),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),

          const Padding(
            padding: EdgeInsets.fromLTRB(16, 12, 16, 6),
            child: Text(
              'Recent Threads (Purged after 24 hrs):',
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.textTertiary),
            ),
          ),

          // Sessions List
          Expanded(
            child: FutureBuilder<List<ChatSession>>(
              future: chatRepo.getSessions(),
              builder: (context, snapshot) {
                if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
                final sessions = snapshot.data!;
                if (sessions.isEmpty) {
                  return const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('No active threads within 24h.', style: TextStyle(fontSize: 11, color: AppColors.textSecondary)),
                  );
                }

                return ListView.builder(
                  itemCount: sessions.length,
                  itemBuilder: (context, index) {
                    final session = sessions[index];
                    final isSelected = session.id == _sessionId;

                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      child: Material(
                        color: isSelected ? AppColors.accent.withValues(alpha: 0.1) : Colors.transparent,
                        borderRadius: BorderRadius.circular(10),
                        clipBehavior: Clip.antiAlias,
                        child: ListTile(
                          dense: true,
                          leading: Icon(
                            session.documentId == null ? Icons.chat_bubble_outline_rounded : Icons.description_outlined,
                            size: 18,
                            color: isSelected ? AppColors.accent : AppColors.iconSecondary,
                          ),
                          title: Text(
                            session.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                              color: isSelected ? AppColors.accent : AppColors.textPrimary,
                            ),
                          ),
                          subtitle: Text(
                            '${session.messages.length} msgs · ${session.lastMessageAt.hour}:${session.lastMessageAt.minute.toString().padLeft(2, '0')}',
                            style: const TextStyle(fontSize: 10),
                          ),
                          trailing: IconButton(
                            icon: const Icon(Icons.close_rounded, size: 14),
                            onPressed: () async {
                              await chatRepo.deleteSession(session.id);
                              setState(() {});
                            },
                          ),
                          onTap: () {
                            if (!isDesktopLayout(context)) Navigator.pop(context); // the drawer
                            if (isSelected) return;
                            if (session.documentId == null) {
                              context.pushReplacement(AppRoutes.chatPath('general'));
                            } else {
                              context.pushReplacement(AppRoutes.chatPath(session.documentId!));
                            }
                          },
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
