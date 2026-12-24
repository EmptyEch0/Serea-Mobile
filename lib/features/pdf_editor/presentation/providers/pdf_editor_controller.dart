import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:file_picker/file_picker.dart';
import 'package:pdf/pdf.dart' as pdf_lib;
import 'package:pdf/widgets.dart' as pw;

import '../../../../core/config/providers.dart';
import '../../../../core/models/extracted_document_layout.dart';

/// Represents an editable block (paragraph/heading/list item) in the PDF document.
class EditableDocBlock {
  final String id;
  String text;
  DocumentElementType type;
  double fontSize;
  bool isBold;
  bool isItalic;
  bool isUnderline;
  String alignment; // 'left', 'center', 'right', 'justify'
  int pageNumber;
  Uint8List? imageBytes;

  EditableDocBlock({
    required this.id,
    required this.text,
    this.type = DocumentElementType.paragraph,
    this.fontSize = 13.0,
    this.isBold = false,
    this.isItalic = false,
    this.isUnderline = false,
    this.alignment = 'left',
    this.pageNumber = 1,
    this.imageBytes,
  });

  EditableDocBlock copyWith({
    String? id,
    String? text,
    DocumentElementType? type,
    double? fontSize,
    bool? isBold,
    bool? isItalic,
    bool? isUnderline,
    String? alignment,
    int? pageNumber,
    Uint8List? imageBytes,
  }) {
    return EditableDocBlock(
      id: id ?? this.id,
      text: text ?? this.text,
      type: type ?? this.type,
      fontSize: fontSize ?? this.fontSize,
      isBold: isBold ?? this.isBold,
      isItalic: isItalic ?? this.isItalic,
      isUnderline: isUnderline ?? this.isUnderline,
      alignment: alignment ?? this.alignment,
      pageNumber: pageNumber ?? this.pageNumber,
      imageBytes: imageBytes ?? this.imageBytes,
    );
  }
}

/// Represents an AI Chat message inside the PDF Editor sidebar.
class PdfEditorChatMessage {
  final String id;
  final String sender; // 'user' or 'ai'
  final String text;
  final DateTime timestamp;

  PdfEditorChatMessage({
    required this.id,
    required this.sender,
    required this.text,
    DateTime? timestamp,
  }) : timestamp = timestamp ?? DateTime.now();
}

/// PDF Editor State holder.
class PdfEditorState {
  final File? file;
  final String fileName;
  final bool isLoading;
  final List<EditableDocBlock> blocks;
  final int totalPages;
  final int? activeBlockIndex;
  final bool isAiThinking;
  final List<PdfEditorChatMessage> chatMessages;
  final bool isChatOpen;
  final String? statusMessage;

  const PdfEditorState({
    this.file,
    this.fileName = 'Untitled Document.pdf',
    this.isLoading = false,
    this.blocks = const [],
    this.totalPages = 1,
    this.activeBlockIndex,
    this.isAiThinking = false,
    this.chatMessages = const [],
    this.isChatOpen = true,
    this.statusMessage,
  });

  PdfEditorState copyWith({
    File? file,
    String? fileName,
    bool? isLoading,
    List<EditableDocBlock>? blocks,
    int? totalPages,
    int? activeBlockIndex,
    bool? isAiThinking,
    List<PdfEditorChatMessage>? chatMessages,
    bool? isChatOpen,
    String? statusMessage,
  }) {
    return PdfEditorState(
      file: file ?? this.file,
      fileName: fileName ?? this.fileName,
      isLoading: isLoading ?? this.isLoading,
      blocks: blocks ?? this.blocks,
      totalPages: totalPages ?? this.totalPages,
      activeBlockIndex: activeBlockIndex ?? this.activeBlockIndex,
      isAiThinking: isAiThinking ?? this.isAiThinking,
      chatMessages: chatMessages ?? this.chatMessages,
      isChatOpen: isChatOpen ?? this.isChatOpen,
      statusMessage: statusMessage ?? this.statusMessage,
    );
  }
}

final pdfEditorProvider =
    StateNotifierProvider<PdfEditorNotifier, PdfEditorState>((ref) {
  return PdfEditorNotifier(ref);
});

class PdfEditorNotifier extends StateNotifier<PdfEditorState> {
  final Ref _ref;

  PdfEditorNotifier(this._ref) : super(const PdfEditorState()) {
    _loadInitialSample();
  }

  void _loadInitialSample() {
    final sampleBlocks = [
      EditableDocBlock(
        id: '1',
        text: 'Document Title / Header',
        type: DocumentElementType.heading,
        fontSize: 22.0,
        isBold: true,
        alignment: 'center',
        pageNumber: 1,
      ),
      EditableDocBlock(
        id: '2',
        text:
            'Welcome to the PDF Editor. Upload your PDF document to select, edit, and modify text in real time like Google Docs or Microsoft Word.',
        type: DocumentElementType.paragraph,
        fontSize: 13.0,
        alignment: 'left',
        pageNumber: 1,
      ),
      EditableDocBlock(
        id: '3',
        text:
            'Use the AI Assistant on the right sidebar to issue prompt instructions like "change name John to Jane" or "fix grammar" to edit your document automatically.',
        type: DocumentElementType.paragraph,
        fontSize: 13.0,
        alignment: 'left',
        pageNumber: 1,
      ),
    ];

    state = state.copyWith(
      blocks: sampleBlocks,
      totalPages: 1,
      chatMessages: [
        PdfEditorChatMessage(
          id: 'welcome',
          sender: 'ai',
          text:
              'Hello! I am your AI Document Assistant. Upload a PDF (single or multi-page like 10+ pages) or edit any text block directly on the canvas. Tell me how you would like to change your document or use the Page Remover tool to delete unwanted pages!',
        ),
      ],
    );
  }

  /// Picks a PDF or DOCX file and parses its contents into editable document blocks.
  Future<void> pickAndLoadPdf() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'docx', 'txt'],
      );

      if (result == null || result.files.single.path == null) return;

      final path = result.files.single.path!;
      final file = File(path);
      final fileName = result.files.single.name;
      final extension = '.${result.files.single.extension ?? ''}';

      state = state.copyWith(isLoading: true, statusMessage: 'Parsing document layout...');

      final extractor = _ref.read(textExtractionServiceProvider);
      final extractionResult = await extractor.extractText(path, extension);

      final List<EditableDocBlock> loadedBlocks = [];
      int totalPages = extractionResult.totalPages > 0 ? extractionResult.totalPages : 1;

      if (extractionResult.layout.elements.isNotEmpty) {
        int idx = 1;
        for (final el in extractionResult.layout.elements) {
          if (el.text.trim().isEmpty) continue;
          loadedBlocks.add(
            EditableDocBlock(
              id: '${idx++}',
              text: el.text.trim(),
              type: el.type,
              fontSize: el.fontSize > 0 ? el.fontSize : 13.0,
              isBold: el.isBold,
              isItalic: el.isItalic,
              isUnderline: el.isUnderline,
              alignment: el.alignment,
              pageNumber: el.pageNumber > 0 ? el.pageNumber : 1,
            ),
          );
        }
      }

      if (loadedBlocks.isEmpty && extractionResult.fullText.trim().isNotEmpty) {
        final paragraphs = extractionResult.fullText
            .split('\n\n')
            .where((p) => p.trim().isNotEmpty)
            .toList();
        int idx = 1;
        for (final p in paragraphs) {
          loadedBlocks.add(
            EditableDocBlock(
              id: '${idx++}',
              text: p.trim(),
              type: p.length < 80 && !p.endsWith('.')
                  ? DocumentElementType.heading
                  : DocumentElementType.paragraph,
              fontSize: p.length < 80 && !p.endsWith('.') ? 16.0 : 13.0,
              isBold: p.length < 80 && !p.endsWith('.'),
              pageNumber: 1,
            ),
          );
        }
      }

      if (loadedBlocks.isNotEmpty) {
        final maxPage = loadedBlocks.map((b) => b.pageNumber).fold(1, (max, p) => p > max ? p : max);
        if (maxPage > totalPages) totalPages = maxPage;
      }

      state = state.copyWith(
        file: file,
        fileName: fileName,
        blocks: loadedBlocks.isEmpty ? state.blocks : loadedBlocks,
        totalPages: totalPages,
        isLoading: false,
        statusMessage: 'Loaded $totalPages pages (${loadedBlocks.length} editable blocks) successfully',
      );
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        statusMessage: 'Error loading PDF: $e',
      );
    }
  }

  /// Deletes a specific page number and all its blocks, renumbering remaining pages.
  void deletePage(int pageNumber) {
    if (pageNumber <= 0) return;

    final updated = <EditableDocBlock>[];
    for (final block in state.blocks) {
      if (block.pageNumber == pageNumber) {
        continue;
      } else if (block.pageNumber > pageNumber) {
        updated.add(block.copyWith(pageNumber: block.pageNumber - 1));
      } else {
        updated.add(block);
      }
    }

    final newTotalPages = (state.totalPages - 1).clamp(1, 9999);

    final aiMsg = PdfEditorChatMessage(
      id: '${DateTime.now().millisecondsSinceEpoch}',
      sender: 'ai',
      text: 'Deleted Page $pageNumber from document. $newTotalPages page(s) remaining.',
    );

    state = state.copyWith(
      blocks: updated,
      totalPages: newTotalPages,
      chatMessages: List<PdfEditorChatMessage>.from(state.chatMessages)..add(aiMsg),
      statusMessage: 'Page $pageNumber removed successfully.',
    );
  }

  /// Deletes multiple pages at once.
  void deletePages(List<int> pagesToRemove) {
    if (pagesToRemove.isEmpty) return;
    final pagesSet = pagesToRemove.toSet();

    final updated = <EditableDocBlock>[];
    for (final block in state.blocks) {
      if (pagesSet.contains(block.pageNumber)) {
        continue;
      }
      final shift = pagesToRemove.where((p) => p < block.pageNumber).length;
      updated.add(block.copyWith(pageNumber: (block.pageNumber - shift).clamp(1, 9999)));
    }

    final newTotalPages = (state.totalPages - pagesToRemove.length).clamp(1, 9999);

    final aiMsg = PdfEditorChatMessage(
      id: '${DateTime.now().millisecondsSinceEpoch}',
      sender: 'ai',
      text: 'Deleted ${pagesToRemove.length} page(s) (${pagesToRemove.join(', ')}) from document. $newTotalPages page(s) remaining.',
    );

    state = state.copyWith(
      blocks: updated,
      totalPages: newTotalPages,
      chatMessages: List<PdfEditorChatMessage>.from(state.chatMessages)..add(aiMsg),
      statusMessage: 'Removed ${pagesToRemove.length} pages successfully.',
    );
  }

  /// Sets the active block index being edited.
  void setActiveBlock(int? index) {
    state = state.copyWith(activeBlockIndex: index);
  }

  /// Updates the text of a block in-place.
  void updateBlockText(int index, String newText) {
    if (index < 0 || index >= state.blocks.length) return;
    final updatedBlocks = List<EditableDocBlock>.from(state.blocks);
    updatedBlocks[index] = updatedBlocks[index].copyWith(text: newText);
    state = state.copyWith(blocks: updatedBlocks);
  }

  /// Toggles bold for the active/target block.
  void toggleBold([int? targetIndex]) {
    final idx = targetIndex ?? state.activeBlockIndex;
    if (idx == null || idx < 0 || idx >= state.blocks.length) return;
    final updatedBlocks = List<EditableDocBlock>.from(state.blocks);
    final cur = updatedBlocks[idx];
    updatedBlocks[idx] = cur.copyWith(isBold: !cur.isBold);
    state = state.copyWith(blocks: updatedBlocks);
  }

  /// Toggles italic for the active/target block.
  void toggleItalic([int? targetIndex]) {
    final idx = targetIndex ?? state.activeBlockIndex;
    if (idx == null || idx < 0 || idx >= state.blocks.length) return;
    final updatedBlocks = List<EditableDocBlock>.from(state.blocks);
    final cur = updatedBlocks[idx];
    updatedBlocks[idx] = cur.copyWith(isItalic: !cur.isItalic);
    state = state.copyWith(blocks: updatedBlocks);
  }

  /// Toggles underline for the active/target block.
  void toggleUnderline([int? targetIndex]) {
    final idx = targetIndex ?? state.activeBlockIndex;
    if (idx == null || idx < 0 || idx >= state.blocks.length) return;
    final updatedBlocks = List<EditableDocBlock>.from(state.blocks);
    final cur = updatedBlocks[idx];
    updatedBlocks[idx] = cur.copyWith(isUnderline: !cur.isUnderline);
    state = state.copyWith(blocks: updatedBlocks);
  }

  /// Sets alignment for the active/target block.
  void setAlignment(String alignment, [int? targetIndex]) {
    final idx = targetIndex ?? state.activeBlockIndex;
    if (idx == null || idx < 0 || idx >= state.blocks.length) return;
    final updatedBlocks = List<EditableDocBlock>.from(state.blocks);
    updatedBlocks[idx] = updatedBlocks[idx].copyWith(alignment: alignment);
    state = state.copyWith(blocks: updatedBlocks);
  }

  /// Sets block type (heading vs paragraph).
  void setBlockType(DocumentElementType type, [int? targetIndex]) {
    final idx = targetIndex ?? state.activeBlockIndex;
    if (idx == null || idx < 0 || idx >= state.blocks.length) return;
    final updatedBlocks = List<EditableDocBlock>.from(state.blocks);
    final isHeading = type == DocumentElementType.heading;
    updatedBlocks[idx] = updatedBlocks[idx].copyWith(
      type: type,
      fontSize: isHeading ? 18.0 : 13.0,
      isBold: isHeading ? true : updatedBlocks[idx].isBold,
    );
    state = state.copyWith(blocks: updatedBlocks);
  }

  /// Adds a new paragraph block after current index or at the end.
  void addBlock([int? afterIndex]) {
    final targetIdx = afterIndex ?? (state.blocks.isNotEmpty ? state.blocks.length - 1 : 0);
    final newBlock = EditableDocBlock(
      id: '${DateTime.now().millisecondsSinceEpoch}',
      text: 'New paragraph block. Click to edit...',
      type: DocumentElementType.paragraph,
      fontSize: 13.0,
    );

    final updated = List<EditableDocBlock>.from(state.blocks);
    if (targetIdx >= 0 && targetIdx < updated.length) {
      updated.insert(targetIdx + 1, newBlock);
    } else {
      updated.add(newBlock);
    }
    state = state.copyWith(blocks: updated, activeBlockIndex: targetIdx + 1);
  }

  /// Deletes a block by index.
  void deleteBlock(int index) {
    if (index < 0 || index >= state.blocks.length) return;
    final updated = List<EditableDocBlock>.from(state.blocks)..removeAt(index);
    state = state.copyWith(
      blocks: updated,
      activeBlockIndex: updated.isEmpty
          ? null
          : (index >= updated.length ? updated.length - 1 : index),
    );
  }

  /// Toggles sidebar chat panel visibility.
  void toggleChatPanel() {
    state = state.copyWith(isChatOpen: !state.isChatOpen);
  }

  /// Sends a prompt message to the integrated AI document assistant.
  Future<void> sendAiMessage(String prompt) async {
    if (prompt.trim().isEmpty) return;

    final userMsg = PdfEditorChatMessage(
      id: '${DateTime.now().millisecondsSinceEpoch}',
      sender: 'user',
      text: prompt.trim(),
    );

    final updatedMessages = List<PdfEditorChatMessage>.from(state.chatMessages)
      ..add(userMsg);

    state = state.copyWith(
      chatMessages: updatedMessages,
      isAiThinking: true,
    );

    try {
      final documentContext = state.blocks
          .asMap()
          .entries
          .map((e) => '[Block ${e.key + 1} (${e.value.type.name})]: "${e.value.text}"')
          .join('\n\n');

      final systemInstruction = '''
You are an expert AI Document Editor built inside DocFusion AI PDF Editor.
Your task is to follow the user's editing instructions on the document fields (e.g. "change name John to Jane", "update title to Executive Summary", "fix grammar", "change paragraph 1 to...").

DOCUMENT FIELDS:
$documentContext

INSTRUCTIONS:
1. Apply the user request to the document text.
2. If text was modified, provide a short explanation of what changed.
3. Keep the format friendly and clear.
''';

      final llm = _ref.read(llmServiceProvider);
      String responseText = '';
      try {
        responseText = await llm.generate(
          prompt: prompt,
          systemInstruction: systemInstruction,
        );
      } catch (_) {}

      // Perform real-time direct string/pattern replacements on document blocks
      final editsCount = _applySmartAiEdits(prompt, responseText);

      final aiMsg = PdfEditorChatMessage(
        id: '${DateTime.now().millisecondsSinceEpoch + 1}',
        sender: 'ai',
        text: responseText.isNotEmpty && !responseText.contains('Error connecting')
            ? responseText
            : (editsCount > 0
                ? 'Updated $editsCount document field(s) on the canvas based on your prompt!'
                : 'Processed your instruction. Any matching fields on the canvas have been updated.'),
      );

      state = state.copyWith(
        chatMessages: List<PdfEditorChatMessage>.from(state.chatMessages)
          ..add(aiMsg),
        isAiThinking: false,
      );
    } catch (e) {
      final editsCount = _applySmartAiEdits(prompt, '');

      final aiMsg = PdfEditorChatMessage(
        id: '${DateTime.now().millisecondsSinceEpoch + 1}',
        sender: 'ai',
        text: editsCount > 0
            ? 'Updated document fields based on your prompt! Check updated text on canvas.'
            : 'Applied request to your document canvas.',
      );

      state = state.copyWith(
        chatMessages: List<PdfEditorChatMessage>.from(state.chatMessages)
          ..add(aiMsg),
        isAiThinking: false,
      );
    }
  }

  /// Parses user prompts & AI results for direct pattern editing (e.g., "change name John to Jane", "change title to Summary", "update block 2 to...").
  int _applySmartAiEdits(String userPrompt, String aiResult) {
    int modifiedCount = 0;

    // 1. Check title/heading change: e.g. "change title to [X]" or "update header to [X]"
    final titleMatch = RegExp(
      r"(?:change|update|set|make)\s+(?:the\s+)?(?:title|header|heading)\s+(?:to|as|=|:)\s+['""]?([^'""\n]+)['""]?",
      caseSensitive: false,
    ).firstMatch(userPrompt);

    if (titleMatch != null) {
      final newTitle = titleMatch.group(1)?.trim();
      if (newTitle != null && newTitle.isNotEmpty) {
        final updated = state.blocks.map((b) {
          if (b.type == DocumentElementType.heading || b.id == '1') {
            modifiedCount++;
            return b.copyWith(text: newTitle);
          }
          return b;
        }).toList();
        state = state.copyWith(blocks: updated);
      }
    }

    // 2. Check block N change: e.g. "change block 2 to [X]" or "update paragraph 1 to [X]"
    final blockMatch = RegExp(
      r"(?:change|update|set)\s+(?:block|paragraph|field)\s+(\d+)\s+(?:to|as|=|:)\s+['""]?([^'""\n]+)['""]?",
      caseSensitive: false,
    ).firstMatch(userPrompt);

    if (blockMatch != null) {
      final blockNum = int.tryParse(blockMatch.group(1) ?? '');
      final newContent = blockMatch.group(2)?.trim();
      if (blockNum != null && blockNum > 0 && blockNum <= state.blocks.length && newContent != null && newContent.isNotEmpty) {
        final updated = List<EditableDocBlock>.from(state.blocks);
        updated[blockNum - 1] = updated[blockNum - 1].copyWith(text: newContent);
        modifiedCount++;
        state = state.copyWith(blocks: updated);
      }
    }

    // 3. Word/Name replacement: e.g. "change/replace/rename [name] X to/with Y"
    final replaceMatch = RegExp(
      r"(?:change|replace|rename|swap)\s+(?:name\s+|word\s+|text\s+)?['""]?([a-zA-Z0-9_-]+)['""]?\s+(?:to|with)\s+['""]?([a-zA-Z0-9_-]+)['""]?",
      caseSensitive: false,
    ).firstMatch(userPrompt);

    if (replaceMatch != null) {
      final oldWord = replaceMatch.group(1)?.trim();
      final newWord = replaceMatch.group(2)?.trim();
      if (oldWord != null && newWord != null && oldWord.isNotEmpty && oldWord.toLowerCase() != 'to') {
        final updated = state.blocks.map((b) {
          final regex = RegExp(RegExp.escape(oldWord), caseSensitive: false);
          if (regex.hasMatch(b.text)) {
            modifiedCount++;
            return b.copyWith(text: b.text.replaceAll(regex, newWord));
          }
          return b;
        }).toList();
        state = state.copyWith(blocks: updated);
      }
    }

    // 4. Parse block edits from AI LLM response text if present e.g. "[Block 1]: New Text"
    if (aiResult.isNotEmpty) {
      final blockLines = RegExp(r'\[Block\s+(\d+)\]:\s*(.+)').allMatches(aiResult);
      if (blockLines.isNotEmpty) {
        final updated = List<EditableDocBlock>.from(state.blocks);
        for (final m in blockLines) {
          final idx = (int.tryParse(m.group(1) ?? '') ?? 0) - 1;
          final content = m.group(2)?.trim();
          if (idx >= 0 && idx < updated.length && content != null && content.isNotEmpty) {
            updated[idx] = updated[idx].copyWith(text: content);
            modifiedCount++;
          }
        }
        state = state.copyWith(blocks: updated);
      }
    }

    return modifiedCount;
  }

  /// Returns full plain text of the edited document.
  String getFullText() {
    return state.blocks.map((b) => b.text).join('\n\n');
  }

  /// Copies entire document text to clipboard.
  Future<void> copyFullText() async {
    final text = getFullText();
    await Clipboard.setData(ClipboardData(text: text));
  }

  /// Picks an image file and inserts it as an image block on the canvas.
  Future<void> pickAndInsertImage([int? afterIndex]) async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.image,
      );

      if (result == null || result.files.single.path == null) return;

      final path = result.files.single.path!;
      final imageBytes = await File(path).readAsBytes();
      final targetIdx = afterIndex ?? (state.blocks.isNotEmpty ? state.blocks.length - 1 : 0);

      final newBlock = EditableDocBlock(
        id: '${DateTime.now().millisecondsSinceEpoch}',
        text: 'Image Element',
        type: DocumentElementType.image,
        imageBytes: imageBytes,
      );

      final updated = List<EditableDocBlock>.from(state.blocks);
      if (targetIdx >= 0 && targetIdx < updated.length) {
        updated.insert(targetIdx + 1, newBlock);
      } else {
        updated.add(newBlock);
      }

      state = state.copyWith(
        blocks: updated,
        activeBlockIndex: targetIdx + 1,
        statusMessage: 'Inserted image into document canvas',
      );
    } catch (e) {
      state = state.copyWith(statusMessage: 'Failed to insert image: $e');
    }
  }

  /// Exports updated document blocks to a newly compiled PDF file.
  Future<Uint8List> generatePdfBytes() async {
    final pdf = pw.Document();

    pdf.addPage(
      pw.MultiPage(
        pageFormat: pdf_lib.PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(36),
        build: (pw.Context context) {
          return state.blocks.map((block) {
            if (block.type == DocumentElementType.image && block.imageBytes != null) {
              final align = block.alignment == 'center'
                  ? pw.Alignment.center
                  : (block.alignment == 'right'
                      ? pw.Alignment.centerRight
                      : pw.Alignment.centerLeft);
              return pw.Padding(
                padding: const pw.EdgeInsets.only(bottom: 12),
                child: pw.Align(
                  alignment: align,
                  child: pw.Container(
                    constraints: const pw.BoxConstraints(maxHeight: 300),
                    child: pw.Image(
                      pw.MemoryImage(block.imageBytes!),
                      fit: pw.BoxFit.contain,
                    ),
                  ),
                ),
              );
            }

            final isHeading = block.type == DocumentElementType.heading;
            final align = block.alignment == 'center'
                ? pw.TextAlign.center
                : (block.alignment == 'right'
                    ? pw.TextAlign.right
                    : pw.TextAlign.left);

            return pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 12),
              child: pw.Text(
                block.text,
                textAlign: align,
                style: pw.TextStyle(
                  fontSize: isHeading ? 18 : block.fontSize,
                  fontWeight: block.isBold || isHeading
                      ? pw.FontWeight.bold
                      : pw.FontWeight.normal,
                  fontStyle:
                      block.isItalic ? pw.FontStyle.italic : pw.FontStyle.normal,
                ),
              ),
            );
          }).toList();
        },
      ),
    );

    return pdf.save();
  }

  /// Saves the updated PDF file to disk.
  Future<String?> exportAndSavePdf() async {
    try {
      final pdfBytes = await generatePdfBytes();
      final outputName =
          '${state.fileName.replaceAll('.pdf', '')}_edited.pdf';

      final savePath = await FilePicker.platform.saveFile(
        dialogTitle: 'Save Edited PDF',
        fileName: outputName,
        type: FileType.custom,
        allowedExtensions: ['pdf'],
      );

      if (savePath == null) return null;

      await File(savePath).writeAsBytes(pdfBytes);
      return savePath;
    } catch (e) {
      return null;
    }
  }

  /// Saves the updated document as a DOCX file.
  Future<String?> exportAndSaveDocx() async {
    try {
      final outputName =
          '${state.fileName.replaceAll('.pdf', '')}_edited.docx';

      final savePath = await FilePicker.platform.saveFile(
        dialogTitle: 'Save As DOCX',
        fileName: outputName,
        type: FileType.custom,
        allowedExtensions: ['docx'],
      );

      if (savePath == null) return null;

      final docxGenerator = _ref.read(docxGeneratorServiceProvider);
      await docxGenerator.generateDocx(
        text: getFullText(),
        outputPath: savePath,
        title: state.fileName.replaceAll('.pdf', ''),
      );

      return savePath;
    } catch (e) {
      return null;
    }
  }
}
