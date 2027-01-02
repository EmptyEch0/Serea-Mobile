/// DocChat Screen — Interactive document editing through chat.
///
/// Allows users to upload a document (PDF/DOCX) and chat with it
/// to make edits like "change the name to X" or "update the date".
/// The LLM processes the edit instruction against the document text
/// and generates a modified version that can be downloaded.
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:file_picker/file_picker.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/theme/app_colors.dart';
import '../../../core/config/providers.dart';
import '../../../core/services/text_extraction_service.dart';
import '../../../core/models/extracted_document_layout.dart';
import '../../../core/services/local_llm_service.dart';
import '../../../core/utils/fit_text.dart';
import '../../../core/routing/app_router.dart';
import '../../../shared/ai_done.dart';
import '../../../shared/widgets/ai_activity.dart';
import '../../../shared/widgets/markdown_text.dart';
import '../../cache/data/services/cache_services.dart';
import '../domain/chat_message.dart';

class DocChatScreen extends ConsumerStatefulWidget {
  const DocChatScreen({super.key, required this.documentId, this.initialPrompt});

  final String documentId;

  /// Sent automatically once the document has loaded (one-tap AI prompts).
  final String? initialPrompt;

  @override
  ConsumerState<DocChatScreen> createState() => _DocChatScreenState();
}

class _DocChatScreenState extends ConsumerState<DocChatScreen> {
  final _textController = TextEditingController();
  final _scrollController = ScrollController();
  final _uuid = const Uuid();

  // ── State ──
  bool _isProcessing = false;
  bool _isEditing = false;
  String _answerSoFar = '';
  AnswerStop? _stop;
  bool _isExtracting = false;
  String _documentText = '';
  String _documentName = '';
  String? _documentId; // null for a file picked here

  // ── Chat Messages ──
  final List<ChatMessage> _messages = [];

  // ── Modified document state ──
  String? _modifiedText;

  @override
  void initState() {
    super.initState();
    if (widget.documentId != 'new') {
      _loadDocument();
    }
  }

  @override
  void dispose() {
    _textController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  /// Loads a document from the repository using its ID.
  Future<void> _loadDocument() async {
    setState(() => _isExtracting = true);

    try {
      final llm = ref.read(llmServiceProvider);
      final extractor = ref.read(textExtractionServiceProvider);
      final docRepo = ref.read(documentRepositoryProvider);
      final doc = await docRepo.getById(widget.documentId);

      if (doc == null) {
        _addSystemMessage('Document not found. Please pick a file manually.');
        setState(() => _isExtracting = false);
        return;
      }

      _documentName = doc.name;

      final result = await extractor.extractText(doc.path, doc.extension);
      if (!mounted) return;

      if (result.isEmpty) {
        _addSystemMessage(
            'Could not extract text from this document. It may be scanned/image-based.');
        setState(() => _isExtracting = false);
        return;
      }

      _documentText = result.fullText;
      _documentId = widget.documentId;
      // Load the model while the user reads and types.
      llm.checkConnection();
      _addSystemMessage(
        'Document loaded: $_documentName\n'
        '${result.totalPages} page(s) • ${_documentText.split(RegExp(r'\s+')).length} words\n\n'
        'You can now ask questions or give editing instructions like:\n'
        '• "Change the name John to Michael"\n'
        '• "Update the date to July 2026"\n'
        '• "Summarize this document"\n'
        '• "Add a conclusion paragraph"',
      );
    } catch (e) {
      _addSystemMessage('Error loading document: $e');
    } finally {
      if (mounted) setState(() => _isExtracting = false);
    }
    if (widget.initialPrompt != null && _documentText.isNotEmpty && mounted) {
      _textController.text = widget.initialPrompt!;
      await _sendMessage();
    }
  }

  /// Pick a new file for DocChat.
  Future<void> _pickFile() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'docx', 'txt'],
      );

      if (result != null && result.files.single.path != null) {
        setState(() => _isExtracting = true);

        final path = result.files.single.path!;
        final name = result.files.single.name;
        final ext = '.${result.files.single.extension ?? ''}';

        _documentName = name;

        final extractor = ref.read(textExtractionServiceProvider);
        final extractResult = await extractor.extractText(path, ext);
        if (!mounted) return;

        if (extractResult.isEmpty) {
          _addSystemMessage(
              'Could not extract text from this file. It may be scanned/image-based.');
          setState(() => _isExtracting = false);
          return;
        }

        _documentText = extractResult.fullText;
        _documentId = null;
        _modifiedText = null;
        _messages.clear();

        _addSystemMessage(
          'Document loaded: $name\n'
          '${extractResult.totalPages} page(s) • ${_documentText.split(RegExp(r'\s+')).length} words\n\n'
          'You can give editing commands or ask questions about the document.',
        );

        setState(() => _isExtracting = false);
      }
    } catch (e) {
      _showSnackBar('Error picking file: $e', isError: true);
      setState(() => _isExtracting = false);
    }
  }

  void _addSystemMessage(String content) {
    if (!mounted) return;
    setState(() {
      _messages.add(ChatMessage(
        id: _uuid.v4(),
        role: 'assistant',
        content: content,
        timestamp: DateTime.now(),
      ));
    });
  }

  /// Sends a message and processes it as either a Q&A or edit command.
  Future<void> _sendMessage() async {
    final text = _textController.text.trim();
    if (text.isEmpty || _isProcessing) return;
    if (_documentText.isEmpty) {
      _showSnackBar('Please upload a document first', isError: true);
      return;
    }

    _textController.clear();

    // Add user message
    setState(() {
      _messages.add(ChatMessage(
        id: _uuid.v4(),
        role: 'user',
        content: text,
        timestamp: DateTime.now(),
      ));
      _isProcessing = true;
      _isEditing = _isEditIntent(text);
      _answerSoFar = '';
    });
    _scrollToBottom();
    final stop = _stop = AnswerStop();
    final router = GoRouter.maybeOf(context);
    final cache = ref.read(responseCacheServiceProvider);
    // An answer about the saved document can be kept, and opened again later.
    final keep = widget.documentId != 'new' &&
        widget.documentId == _documentId &&
        _modifiedText == null;
    final path = AppRoutes.docChatPath(widget.documentId, prompt: text);

    try {
      final llm = ref.read(llmServiceProvider);
      final currentText = _modifiedText ?? _documentText;

      final budget = documentBudget(llm);

      String response;

      if (_isEditing && currentText.length > budget) {
        // The AI has to write the whole document again. Sending only part of
        // it would save a document with the rest missing.
        _addSystemMessage(
            'This document is too long for the AI to edit on this device. '
            'You can still ask questions about it, or change it in the PDF Editor.');
      } else if (_isEditing) {
        // ── Edit Mode: Send document + instruction to LLM ──
        final editPrompt = '''You are a precise document editor. The user wants to modify a document.

CURRENT DOCUMENT TEXT:
---
$currentText
---

USER INSTRUCTION: $text

Apply the user's requested change to the document text above. Return ONLY the complete modified document text with the changes applied. Do not add any explanations, comments, or formatting markers — return only the raw modified document content.''';

        response = await stop.orStop(
          (onText) => llm.generate(
            prompt: editPrompt,
            systemInstruction:
                'You are a document editor. Apply changes precisely and return only the modified document text.',
            onText: onText,
          ),
          onText: (_) => mounted,
        );
        if (!mounted) return;
        if (stop.pressed) {
          // Half an edit would be a document with the rest missing.
          _addSystemMessage("Stopped. Your document wasn't changed.");
          return;
        }

        // Store modified text
        if (response.trim().isNotEmpty &&
            !isLlmError(response)) {
          _modifiedText = response.trim();

          // Add a success message with action buttons
          setState(() {
            _messages.add(ChatMessage(
              id: _uuid.v4(),
              role: 'assistant',
              content:
                  '✅ Document modified successfully!\n\nChanges applied based on your instruction: "$text"\n\nUse the buttons below to download the modified document or copy the text.',
              timestamp: DateTime.now(),
            ));
          });
        } else {
          _addSystemMessage(
              'Could not process the edit. Please try rephrasing your instruction.\n\n$response');
        }
      } else {
        // ── Q&A Mode: Answer questions about the document ──
        final excerpts = excerptsFor(currentText, text, budget);
        final qaPrompt = '''Answer the following question based on the document content below.

DOCUMENT:
---
$excerpts
---

QUESTION: $text

Provide a helpful, accurate answer based only on the document content.''';

        final saved =
            keep ? await cache.getResponse(widget.documentId, 'docchat_$text') : null;
        response = saved is String
            ? saved
            : await stop.orStop(
                (onText) => llm.generate(prompt: qaPrompt, onText: onText),
                onText: (soFar) => _showAnswer(soFar) || keep);
        if (stop.pressed && response.trim().isEmpty) return;
        if (keep && !stop.pressed) {
          await cache.putResponse(widget.documentId, 'docchat_$text', response);
          if (!mounted) {
            notifyAiDone(
                router,
                isLlmError(response)
                    ? 'Serea couldn\'t answer "$text"'
                    : 'Serea answered "$text"',
                path);
          }
        }
        final partial =
            excerpts.length < currentText.length && !isLlmError(response);
        _addSystemMessage(partial
            ? '$response\n\nThis is a long document, so I read the most '
                'relevant parts and not every page.'
            : response);
      }
    } catch (e) {
      _addSystemMessage('Something went wrong. Please try again.');
    } finally {
      if (mounted) setState(() => _isProcessing = false);
      _scrollToBottom();
    }
  }

  /// False once the screen has closed.
  bool _showAnswer(String soFar) {
    if (!mounted) return false;
    final atBottom = !_scrollController.hasClients ||
        _scrollController.position.extentAfter < 80;
    setState(() => _answerSoFar = soFar);
    // Follow the text, unless the user has scrolled up to read.
    if (atBottom) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollController.hasClients) {
          _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
        }
      });
    }
    return true;
  }

  /// Detects whether the user message is an edit instruction vs a question.
  bool _isEditIntent(String text) {
    final lower = text.toLowerCase();
    final editKeywords = [
      'change',
      'replace',
      'update',
      'modify',
      'edit',
      'rename',
      'add',
      'remove',
      'delete',
      'insert',
      'append',
      'prepend',
      'rewrite',
      'fix',
      'correct',
      'set',
      'make it',
      'turn it',
      'swap',
    ];
    // Whole words: "address" is not "add".
    return editKeywords.any((kw) => RegExp('\\b$kw\\b').hasMatch(lower));
  }

  /// Downloads the modified document as PDF.
  Future<void> _downloadAsPdf() async {
    if (_modifiedText == null) return;

    final outputName = '${_documentName.split('.').first}_edited.pdf';
    final savePath = await FilePicker.platform.saveFile(
      dialogTitle: 'Save Modified PDF',
      fileName: outputName,
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );

    if (savePath == null) return;

    final pdf = pw.Document();
    final ExtractedDocumentLayout layout = TextExtractionService().buildBasicLayout(_modifiedText!);

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(54),
        header: (context) => pw.Container(
          alignment: pw.Alignment.centerRight,
          margin: const pw.EdgeInsets.only(bottom: 20),
          decoration: const pw.BoxDecoration(
            border: pw.Border(
                bottom: pw.BorderSide(color: PdfColors.grey300, width: 0.5)),
          ),
          padding: const pw.EdgeInsets.only(bottom: 4),
          child: pw.Text(
            _documentName,
            style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey500),
          ),
        ),
        footer: (context) => pw.Container(
          alignment: pw.Alignment.centerRight,
          margin: const pw.EdgeInsets.only(top: 20),
          decoration: const pw.BoxDecoration(
            border: pw.Border(
                top: pw.BorderSide(color: PdfColors.grey300, width: 0.5)),
          ),
          padding: const pw.EdgeInsets.only(top: 4),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text('Edited via Serea',
                  style: const pw.TextStyle(
                      fontSize: 8, color: PdfColors.grey400)),
              pw.Text(
                  'Page ${context.pageNumber} of ${context.pagesCount}',
                  style: const pw.TextStyle(
                      fontSize: 8, color: PdfColors.grey600)),
            ],
          ),
        ),
        build: (context) => [
          pw.Header(
            level: 0,
            child: pw.Text(
              _documentName.split('.').first.toUpperCase(),
              style:
                  pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold),
            ),
          ),
          pw.SizedBox(height: 12),
          ...layout.elements.map((el) {
            if (el.isHeading) {
              return pw.Paragraph(
                text: el.text,
                style: pw.TextStyle(
                  fontSize: el.fontSize,
                  fontWeight: pw.FontWeight.bold,
                ),
                margin: const pw.EdgeInsets.only(top: 14, bottom: 6),
              );
            } else {
              return pw.Paragraph(
                text: el.text,
                style: pw.TextStyle(
                  fontSize: el.fontSize,
                  fontWeight: el.isBold ? pw.FontWeight.bold : pw.FontWeight.normal,
                  fontStyle: el.isItalic ? pw.FontStyle.italic : pw.FontStyle.normal,
                ),
                margin: const pw.EdgeInsets.only(bottom: 8),
              );
            }
          }),
        ],
      ),
    );

    await File(savePath).writeAsBytes(await pdf.save());
    _showSnackBar('Saved edited PDF to $savePath');
  }

  /// Downloads the modified document as DOCX.
  Future<void> _downloadAsDocx() async {
    if (_modifiedText == null) return;

    final outputName = '${_documentName.split('.').first}_edited.docx';
    final savePath = await FilePicker.platform.saveFile(
      dialogTitle: 'Save Modified DOCX',
      fileName: outputName,
      type: FileType.custom,
      allowedExtensions: ['docx'],
    );

    if (savePath == null) return;

    final docxGenerator = ref.read(docxGeneratorServiceProvider);
    final ExtractedDocumentLayout layout = TextExtractionService().buildBasicLayout(_modifiedText!);
    
    await docxGenerator.generateDocx(
      text: _modifiedText!,
      outputPath: savePath,
      title: _documentName.split('.').first,
      layout: layout,
    );

    _showSnackBar('Saved edited DOCX to $savePath');
  }

  /// Copies modified text to clipboard.
  void _copyModifiedText() {
    if (_modifiedText == null) return;
    Clipboard.setData(ClipboardData(text: _modifiedText!));
    _showSnackBar('Modified text copied to clipboard!');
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

  void _showSnackBar(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? AppColors.error : AppColors.success,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_documentName.isNotEmpty
            ? 'DocChat: $_documentName'
            : 'DocChat'),
        actions: [
          // Pick a new file
          IconButton(
            icon: const Icon(Icons.upload_file_rounded),
            tooltip: 'Upload Document',
            onPressed: _isExtracting ? null : _pickFile,
          ),
          // Show download options if modified
          if (_modifiedText != null)
            PopupMenuButton<String>(
              icon: const Icon(Icons.download_rounded,
                  color: AppColors.accent),
              tooltip: 'Download Modified',
              onSelected: (value) {
                switch (value) {
                  case 'pdf':
                    _downloadAsPdf();
                    break;
                  case 'docx':
                    _downloadAsDocx();
                    break;
                  case 'copy':
                    _copyModifiedText();
                    break;
                }
              },
              itemBuilder: (context) => [
                const PopupMenuItem(
                  value: 'pdf',
                  child: Row(
                    children: [
                      Icon(Icons.picture_as_pdf_rounded,
                          size: 18, color: AppColors.pdfColor),
                      SizedBox(width: 10),
                      Text('Download as PDF'),
                    ],
                  ),
                ),
                const PopupMenuItem(
                  value: 'docx',
                  child: Row(
                    children: [
                      Icon(Icons.description_outlined,
                          size: 18, color: AppColors.docxColor),
                      SizedBox(width: 10),
                      Text('Download as DOCX'),
                    ],
                  ),
                ),
                const PopupMenuItem(
                  value: 'copy',
                  child: Row(
                    children: [
                      Icon(Icons.copy_rounded,
                          size: 18, color: AppColors.iconSecondary),
                      SizedBox(width: 10),
                      Text('Copy Modified Text'),
                    ],
                  ),
                ),
              ],
            ),
        ],
      ),
      body: _isExtracting ? _buildExtractionScreen() : Column(
        children: [
          // Modified document banner
          if (_modifiedText != null) _buildModifiedBanner(),

          // Chat messages
          Expanded(
            child: _messages.isEmpty
                ? _buildEmptyState()
                : ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 20),
                    itemCount: _messages.length + (_isProcessing ? 1 : 0),
                    itemBuilder: (context, index) {
                      if (index == _messages.length) {
                        return AiActivity(
                          label: _isEditing
                              ? 'Editing your document'
                              : 'Reading your document',
                          answer: _answerSoFar,
                        );
                      }
                      final msg = _messages[index];
                      return _buildMessageBubble(msg, index);
                    },
                  ),
          ),

          // Input bar
          _buildInputBar(),
        ],
      ),
    );
  }

  Widget _buildExtractionScreen() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.auto_awesome, size: 64, color: AppColors.accent),
            const SizedBox(height: 24),
            Text(
              'Extracting Document Text',
              style: Theme.of(context)
                  .textTheme
                  .titleMedium
                  ?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Text(
              'Reading and parsing the document for editing...',
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: AppColors.textSecondary),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            const SizedBox(
              width: 200,
              child: LinearProgressIndicator(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildModifiedBanner() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      color: AppColors.success.withValues(alpha: 0.1),
      child: Row(
        children: [
          const Icon(Icons.edit_document, size: 18, color: AppColors.success),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Document has been modified • Tap the download button to save',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.success,
                    fontWeight: FontWeight.w500,
                  ),
            ),
          ),
          TextButton.icon(
            onPressed: () {
              setState(() => _modifiedText = null);
              _addSystemMessage(
                  'Changes discarded. Document reset to original.');
            },
            icon: const Icon(Icons.undo_rounded, size: 16),
            label: const Text('Undo'),
            style: TextButton.styleFrom(
              foregroundColor: AppColors.error,
              textStyle: const TextStyle(fontSize: 12),
            ),
          ),
        ],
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
            const Icon(Icons.edit_note_rounded,
                size: 60, color: AppColors.secondaryAccent),
            const SizedBox(height: 16),
            Text(
              _documentText.isEmpty
                  ? 'Upload a document to start editing'
                  : 'Ask questions or give editing instructions',
              style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              _documentText.isEmpty
                  ? 'Tap the upload button in the top right'
                  : 'e.g., "Change the name to John" or "Update the date"',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.textSecondary,
                  ),
              textAlign: TextAlign.center,
            ),
            if (_documentText.isNotEmpty) ...[
              const SizedBox(height: 20),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  _buildPromptChip('Summarize this document'),
                  _buildPromptChip('List all names mentioned'),
                  _buildPromptChip('Change the title'),
                ],
              ),
            ],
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

  Widget _buildMessageBubble(ChatMessage msg, int index) {
    final isUser = msg.isUser;

    // Check if this is an edit-success message (has action buttons)
    final isEditSuccess = !isUser && msg.content.startsWith('✅');

    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 8),
        constraints:
            BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.78),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isUser
              ? AppColors.accent
              : isEditSuccess
                  ? AppColors.success.withValues(alpha: 0.08)
                  : AppColors.surface,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(20),
            topRight: const Radius.circular(20),
            bottomLeft: Radius.circular(isUser ? 20 : 4),
            bottomRight: Radius.circular(isUser ? 4 : 20),
          ),
          border: isEditSuccess
              ? Border.all(
                  color: AppColors.success.withValues(alpha: 0.2),
                  width: 1)
              : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (isUser)
              SelectableText(
                msg.content,
                style: const TextStyle(color: AppColors.textOnAccent, height: 1.5),
              )
            else
              MarkdownText(msg.content, dense: true),
            // Copy button for AI messages
            if (!isUser) ...[
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  IconButton(
                    icon: const Icon(Icons.copy_rounded,
                        size: 14, color: AppColors.iconSecondary),
                    tooltip: 'Copy',
                    onPressed: () {
                      Clipboard.setData(
                          ClipboardData(text: msg.content));
                      _showSnackBar('Copied!');
                    },
                    constraints: const BoxConstraints(),
                    padding: const EdgeInsets.all(4),
                  ),
                ],
              ),
            ],
            // Action buttons for edit-success messages
            if (isEditSuccess && _modifiedText != null) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _ActionChipButton(
                    icon: Icons.picture_as_pdf_rounded,
                    label: 'Save as PDF',
                    color: AppColors.pdfColor,
                    onPressed: _downloadAsPdf,
                  ),
                  _ActionChipButton(
                    icon: Icons.description_outlined,
                    label: 'Save as DOCX',
                    color: AppColors.docxColor,
                    onPressed: _downloadAsDocx,
                  ),
                  _ActionChipButton(
                    icon: Icons.copy_rounded,
                    label: 'Copy Text',
                    color: AppColors.iconSecondary,
                    onPressed: _copyModifiedText,
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildInputBar() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.card,
        border:
            Border(top: BorderSide(color: AppColors.divider, width: 0.5)),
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
                      !HardwareKeyboard.instance.isShiftPressed &&
                      !_isProcessing &&
                      _documentText.isNotEmpty) {
                    _sendMessage();
                  }
                },
                child: TextField(
                  controller: _textController,
                  minLines: 1,
                  maxLines: 4,
                  onSubmitted: (_) {
                    if (!_isProcessing && _documentText.isNotEmpty) {
                      _sendMessage();
                    }
                  },
                  textInputAction: TextInputAction.send,
                  decoration: InputDecoration(
                    hintText: _documentText.isEmpty
                        ? 'Upload a document first...'
                        : 'Ask a question or give an edit...',
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                  ),
                  enabled: _documentText.isNotEmpty,
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filled(
              icon: Icon(
                  _isProcessing ? Icons.stop_rounded : Icons.send_rounded,
                  color: Colors.white),
              tooltip: _isProcessing ? 'Stop' : 'Send',
              style:
                  IconButton.styleFrom(backgroundColor: AppColors.accent),
              onPressed: _isProcessing
                  ? () => _stop?.press()
                  : _documentText.isEmpty
                      ? null
                      : _sendMessage,
            ),
          ],
        ),
      ),
    );
  }
}

/// Small action button used inside edit-success chat bubbles.
class _ActionChipButton extends StatelessWidget {
  const _ActionChipButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onPressed,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color.withValues(alpha: 0.2)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
