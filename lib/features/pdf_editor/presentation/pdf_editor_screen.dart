import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/models/extracted_document_layout.dart';
import '../../../core/utils/responsive_utils.dart';
import 'providers/pdf_editor_controller.dart';

class PdfEditorScreen extends ConsumerStatefulWidget {
  const PdfEditorScreen({super.key});

  @override
  ConsumerState<PdfEditorScreen> createState() => _PdfEditorScreenState();
}

class _PdfEditorScreenState extends ConsumerState<PdfEditorScreen> {
  final TextEditingController _chatController = TextEditingController();
  final ScrollController _canvasScrollController = ScrollController();
  final ScrollController _chatScrollController = ScrollController();

  @override
  void dispose() {
    _chatController.dispose();
    _canvasScrollController.dispose();
    _chatScrollController.dispose();
    super.dispose();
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
    final theme = Theme.of(context);
    final editorState = ref.watch(pdfEditorProvider);
    final editorNotifier = ref.read(pdfEditorProvider.notifier);
    final phone = !isDesktopLayout(context);

    return Scaffold(
      backgroundColor: const Color(0xFFF0F2F5),
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        elevation: 1,
        title: Row(
          children: [
            if (!phone) ...[
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppColors.accent.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(
                Icons.picture_as_pdf_rounded,
                color: AppColors.accent,
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    editorState.fileName,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: AppColors.textPrimary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    'Interactive PDF & Document Editor',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 11,
                      color: AppColors.textTertiary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          // Upload PDF Button (icon only on a phone, where the bar is narrow)
          if (phone)
            IconButton(
              tooltip: 'Upload PDF',
              icon: const Icon(Icons.upload_file_rounded, color: AppColors.accent),
              onPressed: () => editorNotifier.pickAndLoadPdf(),
            )
          else
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.accent,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              ),
              icon: const Icon(Icons.upload_file_rounded, size: 18),
              label: const Text(
                'Upload PDF',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
              ),
              onPressed: () async {
                await editorNotifier.pickAndLoadPdf();
              },
            ),
          ),
          if (!phone) const SizedBox(width: 8),

          // Page Remover Tool Button
          IconButton(
            tooltip: 'Page Remover Tool (${editorState.totalPages} pages)',
            icon: Badge(
              label: Text('${editorState.totalPages}'),
              backgroundColor: AppColors.accent,
              child: const Icon(Icons.layers_clear_outlined, color: AppColors.accent),
            ),
            onPressed: () => _showPageRemoverDialog(context, editorState, editorNotifier),
          ),

          // Copy Text
          IconButton(
            tooltip: 'Copy Full Document Text',
            icon: const Icon(Icons.copy_rounded),
            onPressed: () async {
              await editorNotifier.copyFullText();
              _showSnackBar('Copied document text to clipboard!');
            },
          ),

          // Save Menu
          PopupMenuButton<String>(
            tooltip: 'Save / Download Document',
            icon: phone
                ? const Icon(Icons.download_rounded, color: AppColors.accent)
                : Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppColors.divider),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.download_rounded, size: 16, color: AppColors.accent),
                  SizedBox(width: 6),
                  Text(
                    'Save',
                    style: TextStyle(
                      color: AppColors.accent,
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
            onSelected: (val) async {
              if (val == 'pdf') {
                final path = await editorNotifier.exportAndSavePdf();
                if (path != null) _showSnackBar('Saved PDF to $path');
              } else if (val == 'docx') {
                final path = await editorNotifier.exportAndSaveDocx();
                if (path != null) _showSnackBar('Saved DOCX to $path');
              }
            },
            itemBuilder: (context) => [
              const PopupMenuItem(
                value: 'pdf',
                child: Row(
                  children: [
                    Icon(Icons.picture_as_pdf_rounded, color: AppColors.error, size: 18),
                    SizedBox(width: 10),
                    Text('Save as PDF (.pdf)'),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'docx',
                child: Row(
                  children: [
                    Icon(Icons.description_rounded, color: AppColors.accent, size: 18),
                    SizedBox(width: 10),
                    Text('Save as Word (.docx)'),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(width: 8),
          // Toggle AI Sidebar
          IconButton(
            tooltip: editorState.isChatOpen ? 'Close AI Chat' : 'Open AI Chat',
            icon: Icon(
              Icons.auto_awesome,
              color: editorState.isChatOpen
                  ? AppColors.accent
                  : AppColors.iconSecondary,
            ),
            onPressed: () {
              editorNotifier.toggleChatPanel();
            },
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: Column(
        children: [
          // ── Formatting Toolbar (MS Word / Google Docs style) ──
          _buildFormattingToolbar(editorState, editorNotifier),

          // ── Editor Body (Paper Canvas + AI Assistant Panel) ──
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 1. Google Docs Style Paper Canvas
                // (on a phone the AI chat takes the whole width while open)
                if (!(phone && editorState.isChatOpen))
                Expanded(
                  child: SingleChildScrollView(
                    controller: _canvasScrollController,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 24, vertical: 32),
                    child: Center(
                      child: Container(
                        constraints:
                            const BoxConstraints(maxWidth: 820, minHeight: 1000),
                        padding: const EdgeInsets.all(48),
                        decoration: BoxDecoration(
                          color: AppColors.card,
                          borderRadius: BorderRadius.circular(4),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x1A000000),
                              blurRadius: 20,
                              offset: Offset(0, 4),
                            ),
                          ],
                        ),
                        child: editorState.isLoading
                            ? const Padding(
                                padding: EdgeInsets.all(80.0),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    CircularProgressIndicator(),
                                    SizedBox(height: 16),
                                    Text('Loading document pages...'),
                                  ],
                                ),
                              )
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  // Document Top Action Header (Upload PDF & Page Remover Info)
                                  Container(
                                    margin: const EdgeInsets.only(bottom: 24),
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: AppColors.accent.withValues(alpha: 0.06),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: AppColors.accent.withValues(alpha: 0.2),
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        const Icon(
                                          Icons.picture_as_pdf_rounded,
                                          color: AppColors.accent,
                                          size: 24,
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                editorState.fileName,
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 14,
                                                  color: AppColors.textPrimary,
                                                ),
                                              ),
                                              Text(
                                                '${editorState.totalPages} Page(s) • ${editorState.blocks.length} Fields • Multi-page support active',
                                                style: const TextStyle(
                                                  fontSize: 11,
                                                  color: AppColors.textTertiary,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        OutlinedButton.icon(
                                          onPressed: () => _showPageRemoverDialog(context, editorState, editorNotifier),
                                          icon: const Icon(Icons.layers_clear_outlined, size: 16, color: AppColors.error),
                                          label: const Text(
                                            'Page Remover',
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.bold,
                                              color: AppColors.error,
                                            ),
                                          ),
                                          style: OutlinedButton.styleFrom(
                                            side: const BorderSide(color: AppColors.error),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        ElevatedButton.icon(
                                          onPressed: () => editorNotifier.pickAndLoadPdf(),
                                          icon: const Icon(Icons.file_upload_outlined, size: 16),
                                          label: const Text(
                                            'Upload PDF',
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor: AppColors.accent,
                                            foregroundColor: Colors.white,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),

                                  for (int i = 0; i < editorState.blocks.length; i++) ...[
                                    if (i == 0 || editorState.blocks[i].pageNumber != editorState.blocks[i - 1].pageNumber)
                                      _buildPageDivider(
                                        editorState.blocks[i].pageNumber,
                                        editorState.totalPages,
                                        editorNotifier,
                                      ),
                                    _buildEditableBlock(
                                      context,
                                      i,
                                      editorState.blocks[i],
                                      editorState.activeBlockIndex == i,
                                      editorNotifier,
                                    ),
                                  ],
                                  const SizedBox(height: 24),
                                  Center(
                                    child: TextButton.icon(
                                      onPressed: () => editorNotifier.addBlock(),
                                      icon: const Icon(Icons.add_circle_outline),
                                      label: const Text('Add Paragraph Block'),
                                    ),
                                  ),
                                ],
                              ),
                      ),
                    ),
                  ),
                ),

                // 2. Integrated AI Assistant Chat Sidebar
                if (editorState.isChatOpen)
                  phone
                      ? Expanded(
                          child: _buildAiChatSidebar(
                              theme, editorState, editorNotifier))
                      : _buildAiChatSidebar(theme, editorState, editorNotifier),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Builds the Google Docs/MS Word style formatting toolbar.
  Widget _buildFormattingToolbar(
    PdfEditorState state,
    PdfEditorNotifier notifier,
  ) {
    final activeIdx = state.activeBlockIndex;
    final activeBlock =
        (activeIdx != null && activeIdx >= 0 && activeIdx < state.blocks.length)
            ? state.blocks[activeIdx]
            : null;

    final isBold = activeBlock?.isBold ?? false;
    final isItalic = activeBlock?.isItalic ?? false;
    final isUnderline = activeBlock?.isUnderline ?? false;
    final align = activeBlock?.alignment ?? 'left';
    final isHeading = activeBlock?.type == DocumentElementType.heading;

    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border(
          bottom: BorderSide(
            color: AppColors.divider.withValues(alpha: 0.5),
          ),
        ),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            // Upload PDF Quick Toolbar Action
            TextButton.icon(
              onPressed: () => notifier.pickAndLoadPdf(),
              icon: const Icon(Icons.upload_file_outlined, color: AppColors.accent, size: 18),
              label: const Text(
                'Upload PDF',
                style: TextStyle(
                  color: AppColors.accent,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const VerticalDivider(indent: 10, endIndent: 10),

            // Block Type Selector
            DropdownButtonHideUnderline(
              child: DropdownButton<DocumentElementType>(
                value: isHeading
                    ? DocumentElementType.heading
                    : DocumentElementType.paragraph,
                items: const [
                  DropdownMenuItem(
                    value: DocumentElementType.paragraph,
                    child: Text('Normal Text', style: TextStyle(fontSize: 13)),
                  ),
                  DropdownMenuItem(
                    value: DocumentElementType.heading,
                    child: Text('Heading Title',
                        style: TextStyle(
                            fontSize: 13, fontWeight: FontWeight.bold)),
                  ),
                ],
                onChanged: (val) {
                  if (val != null) notifier.setBlockType(val);
                },
              ),
            ),
            const VerticalDivider(indent: 10, endIndent: 10),

            // Bold
            IconButton(
              icon: Icon(Icons.format_bold_rounded,
                  color: isBold ? AppColors.accent : AppColors.iconSecondary,
                  size: 20),
              tooltip: 'Bold',
              onPressed: () => notifier.toggleBold(),
            ),

            // Italic
            IconButton(
              icon: Icon(Icons.format_italic_rounded,
                  color: isItalic ? AppColors.accent : AppColors.iconSecondary,
                  size: 20),
              tooltip: 'Italic',
              onPressed: () => notifier.toggleItalic(),
            ),

            // Underline
            IconButton(
              icon: Icon(Icons.format_underlined_rounded,
                  color:
                      isUnderline ? AppColors.accent : AppColors.iconSecondary,
                  size: 20),
              tooltip: 'Underline',
              onPressed: () => notifier.toggleUnderline(),
            ),

            const VerticalDivider(indent: 10, endIndent: 10),

            // Align Left
            IconButton(
              icon: Icon(Icons.format_align_left_rounded,
                  color: align == 'left'
                      ? AppColors.accent
                      : AppColors.iconSecondary,
                  size: 20),
              tooltip: 'Align Left',
              onPressed: () => notifier.setAlignment('left'),
            ),

            // Align Center
            IconButton(
              icon: Icon(Icons.format_align_center_rounded,
                  color: align == 'center'
                      ? AppColors.accent
                      : AppColors.iconSecondary,
                  size: 20),
              tooltip: 'Align Center',
              onPressed: () => notifier.setAlignment('center'),
            ),

            // Align Right
            IconButton(
              icon: Icon(Icons.format_align_right_rounded,
                  color: align == 'right'
                      ? AppColors.accent
                      : AppColors.iconSecondary,
                  size: 20),
              tooltip: 'Align Right',
              onPressed: () => notifier.setAlignment('right'),
            ),

            const VerticalDivider(indent: 10, endIndent: 10),

            // Add Block
            IconButton(
              icon: const Icon(Icons.playlist_add_rounded,
                  color: AppColors.accent, size: 20),
              tooltip: 'Insert Paragraph Below',
              onPressed: () => notifier.addBlock(activeIdx),
            ),

            // Insert Image Block
            IconButton(
              icon: const Icon(Icons.add_photo_alternate_rounded,
                  color: AppColors.accent, size: 20),
              tooltip: 'Insert Image Element',
              onPressed: () => notifier.pickAndInsertImage(activeIdx),
            ),

            // Delete Block
            if (activeIdx != null)
              IconButton(
                icon: const Icon(Icons.delete_outline_rounded,
                    color: AppColors.error, size: 20),
                tooltip: 'Delete Block',
                onPressed: () => notifier.deleteBlock(activeIdx),
              ),
          ],
        ),
      ),
    );
  }

  /// Builds each individual editable block on the paper canvas.
  Widget _buildEditableBlock(
    BuildContext context,
    int index,
    EditableDocBlock block,
    bool isActive,
    PdfEditorNotifier notifier,
  ) {
    if (block.type == DocumentElementType.image && block.imageBytes != null) {
      Alignment imgAlign = Alignment.centerLeft;
      if (block.alignment == 'center') imgAlign = Alignment.center;
      if (block.alignment == 'right') imgAlign = Alignment.centerRight;

      return GestureDetector(
        onTap: () => notifier.setActiveBlock(index),
        child: AnimatedContainer(
          duration: AppConstants.animFast,
          margin: const EdgeInsets.only(bottom: 16),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: isActive
                  ? AppColors.accent
                  : AppColors.divider.withValues(alpha: 0.4),
              width: isActive ? 1.8 : 1.0,
            ),
            color: isActive
                ? AppColors.accent.withValues(alpha: 0.04)
                : Colors.transparent,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.image_outlined, size: 14, color: AppColors.accent),
                  const SizedBox(width: 6),
                  Text(
                    'Image Element ${index + 1}',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: isActive ? AppColors.accent : AppColors.textTertiary,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.delete_outline, size: 16, color: AppColors.error),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    onPressed: () => notifier.deleteBlock(index),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Align(
                alignment: imgAlign,
                child: Container(
                  constraints: const BoxConstraints(maxHeight: 280),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: Image.memory(
                      block.imageBytes!,
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              TextFormField(
                key: ValueKey('img_caption_$index'),
                initialValue: block.text,
                style: const TextStyle(fontSize: 11, fontStyle: FontStyle.italic, color: AppColors.textSecondary),
                decoration: const InputDecoration(
                  hintText: 'Add image caption...',
                  border: InputBorder.none,
                  isDense: true,
                ),
                onChanged: (val) => notifier.updateBlockText(index, val),
              ),
            ],
          ),
        ),
      );
    }

    final isHeading = block.type == DocumentElementType.heading;
    TextAlign align = TextAlign.left;
    if (block.alignment == 'center') align = TextAlign.center;
    if (block.alignment == 'right') align = TextAlign.right;

    return GestureDetector(
      onTap: () => notifier.setActiveBlock(index),
      child: AnimatedContainer(
        duration: AppConstants.animFast,
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isActive
                ? AppColors.accent
                : AppColors.divider.withValues(alpha: 0.4),
            width: isActive ? 1.8 : 1.0,
          ),
          color: isActive
              ? AppColors.accent.withValues(alpha: 0.04)
              : Colors.transparent,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Text(
                  isHeading
                      ? 'Heading Field ${index + 1}'
                      : 'Paragraph Field ${index + 1}',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: isActive ? AppColors.accent : AppColors.textTertiary,
                    letterSpacing: 0.5,
                  ),
                ),
                const Spacer(),
                if (isActive)
                  const Text(
                    'Editing Active',
                    style: TextStyle(
                      fontSize: 9,
                      color: AppColors.accent,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            TextFormField(
              key: ValueKey('${block.id}_${block.text}_${block.alignment}_${block.isBold}_${block.isItalic}_${block.isUnderline}_$index'),
              initialValue: block.text,
              maxLines: null,
              textAlign: align,
              style: TextStyle(
                fontSize: isHeading ? 20.0 : block.fontSize,
                fontWeight: block.isBold || isHeading
                    ? FontWeight.bold
                    : FontWeight.normal,
                fontStyle: block.isItalic ? FontStyle.italic : FontStyle.normal,
                decoration: block.isUnderline
                    ? TextDecoration.underline
                    : TextDecoration.none,
                color: AppColors.textPrimary,
                height: 1.5,
              ),
              decoration: const InputDecoration(
                border: InputBorder.none,
                isDense: true,
                contentPadding: EdgeInsets.zero,
              ),
              onChanged: (val) => notifier.updateBlockText(index, val),
              onTap: () => notifier.setActiveBlock(index),
            ),
          ],
        ),
      ),
    );
  }

  /// Builds the side-by-side AI Document Assistant panel.
  Widget _buildAiChatSidebar(
    ThemeData theme,
    PdfEditorState state,
    PdfEditorNotifier notifier,
  ) {
    return Container(
      width: 360,
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border(
          left: BorderSide(
            color: AppColors.divider.withValues(alpha: 0.5),
          ),
        ),
      ),
      child: Column(
        children: [
          // Sidebar Header
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.card,
              border: Border(
                bottom: BorderSide(
                  color: AppColors.divider.withValues(alpha: 0.5),
                ),
              ),
            ),
            child: Row(
              children: [
                const Icon(Icons.auto_awesome,
                    color: AppColors.accent, size: 18),
                const SizedBox(width: 8),
                Text(
                  'AI Document Assistant',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: () => notifier.toggleChatPanel(),
                ),
              ],
            ),
          ),

          // Messages List
          Expanded(
            child: ListView.builder(
              controller: _chatScrollController,
              padding: const EdgeInsets.all(16),
              itemCount: state.chatMessages.length,
              itemBuilder: (context, index) {
                final msg = state.chatMessages[index];
                final isUser = msg.sender == 'user';

                return Align(
                  alignment:
                      isUser ? Alignment.centerRight : Alignment.centerLeft,
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(12),
                    constraints: const BoxConstraints(maxWidth: 280),
                    decoration: BoxDecoration(
                      color: isUser ? AppColors.accent : AppColors.card,
                      borderRadius: BorderRadius.circular(12),
                      border: isUser
                          ? null
                          : Border.all(
                              color: AppColors.divider.withValues(alpha: 0.5)),
                    ),
                    child: Text(
                      msg.text,
                      style: TextStyle(
                        fontSize: 13,
                        color: isUser ? Colors.white : AppColors.textPrimary,
                        height: 1.4,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),

          // AI Thinking Indicator
          if (state.isAiThinking)
            const Padding(
              padding: EdgeInsets.all(8.0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  SizedBox(width: 8),
                  Text('AI updating document text...',
                      style: TextStyle(fontSize: 12, color: AppColors.textTertiary)),
                ],
              ),
            ),

          // Quick Prompt Chips
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                _PromptChip(
                  label: 'Change name...',
                  onTap: () {
                    _chatController.text = 'Change name John to Jane';
                  },
                ),
                _PromptChip(
                  label: 'Fix grammar',
                  onTap: () {
                    _chatController.text = 'Fix grammar and typos in document';
                  },
                ),
                _PromptChip(
                  label: 'Summarize title',
                  onTap: () {
                    _chatController.text = 'Summarize title block';
                  },
                ),
              ],
            ),
          ),

          // Chat Text Input
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.card,
              border: Border(
                top: BorderSide(
                  color: AppColors.divider.withValues(alpha: 0.5),
                ),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _chatController,
                    decoration: const InputDecoration(
                      hintText: 'Tell AI e.g. "change name to Jane"...',
                      border: InputBorder.none,
                      isDense: true,
                    ),
                    style: const TextStyle(fontSize: 13),
                    onSubmitted: (val) {
                      if (val.trim().isNotEmpty) {
                        notifier.sendAiMessage(val);
                        _chatController.clear();
                      }
                    },
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.send_rounded,
                      color: AppColors.accent, size: 18),
                  onPressed: () {
                    if (_chatController.text.trim().isNotEmpty) {
                      notifier.sendAiMessage(_chatController.text);
                      _chatController.clear();
                    }
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Builds a visual Page Break Divider between pages with 1-click Page Removal.
  Widget _buildPageDivider(int pageNumber, int totalPages, PdfEditorNotifier notifier) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 20),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: AppColors.divider),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: AppColors.accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              'PAGE $pageNumber OF $totalPages',
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 11,
                color: AppColors.accent,
                letterSpacing: 1.0,
              ),
            ),
          ),
          const Expanded(
            child: Divider(indent: 12, endIndent: 12, height: 1),
          ),
          TextButton.icon(
            onPressed: () {
              notifier.deletePage(pageNumber);
              _showSnackBar('Removed Page $pageNumber from document');
            },
            icon: const Icon(Icons.delete_sweep_rounded, color: AppColors.error, size: 16),
            label: const Text(
              'Delete Page',
              style: TextStyle(color: AppColors.error, fontSize: 11, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  /// Modal dialog for selecting and removing single or multiple pages from the PDF.
  void _showPageRemoverDialog(
    BuildContext context,
    PdfEditorState state,
    PdfEditorNotifier notifier,
  ) {
    final selectedPages = <int>{};

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return Container(
              height: MediaQuery.of(context).size.height * 0.75,
              decoration: const BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
              ),
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.layers_clear_rounded, color: AppColors.error, size: 24),
                      const SizedBox(width: 12),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Page Remover Tool',
                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                          ),
                          Text(
                            'Select pages to delete from ${state.fileName} (${state.totalPages} pages total)',
                            style: const TextStyle(fontSize: 12, color: AppColors.textTertiary),
                          ),
                        ],
                      ),
                      const Spacer(),
                      IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () => Navigator.pop(context),
                      ),
                    ],
                  ),
                  const Divider(height: 24),

                  Expanded(
                    child: GridView.builder(
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2,
                        childAspectRatio: 1.6,
                        crossAxisSpacing: 12,
                        mainAxisSpacing: 12,
                      ),
                      itemCount: state.totalPages,
                      itemBuilder: (context, idx) {
                        final pageNum = idx + 1;
                        final isSelected = selectedPages.contains(pageNum);
                        final pageBlocks = state.blocks.where((b) => b.pageNumber == pageNum).toList();
                        final previewText = pageBlocks.map((b) => b.text).join(' ');

                        return InkWell(
                          onTap: () {
                            setModalState(() {
                              if (isSelected) {
                                selectedPages.remove(pageNum);
                              } else {
                                selectedPages.add(pageNum);
                              }
                            });
                          },
                          borderRadius: BorderRadius.circular(10),
                          child: AnimatedContainer(
                            duration: AppConstants.animFast,
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? AppColors.error.withValues(alpha: 0.08)
                                  : AppColors.card,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: isSelected
                                    ? AppColors.error
                                    : AppColors.divider,
                                width: isSelected ? 2.0 : 1.0,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Checkbox(
                                      value: isSelected,
                                      activeColor: AppColors.error,
                                      onChanged: (val) {
                                        setModalState(() {
                                          if (val == true) {
                                            selectedPages.add(pageNum);
                                          } else {
                                            selectedPages.remove(pageNum);
                                          }
                                        });
                                      },
                                    ),
                                    Text(
                                      'Page $pageNum',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 14,
                                        color: isSelected ? AppColors.error : AppColors.textPrimary,
                                      ),
                                    ),
                                    const Spacer(),
                                    IconButton(
                                      icon: const Icon(Icons.delete_outline_rounded, size: 18, color: AppColors.error),
                                      tooltip: 'Delete Page $pageNum',
                                      onPressed: () {
                                        notifier.deletePage(pageNum);
                                        Navigator.pop(context);
                                        _showSnackBar('Removed Page $pageNum');
                                      },
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Expanded(
                                  child: Text(
                                    previewText.isNotEmpty ? previewText : 'Empty Page',
                                    maxLines: 3,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),

                  const SizedBox(height: 16),
                  ElevatedButton.icon(
                    onPressed: selectedPages.isEmpty
                        ? null
                        : () {
                            notifier.deletePages(selectedPages.toList());
                            Navigator.pop(context);
                            _showSnackBar('Removed ${selectedPages.length} page(s) successfully');
                          },
                    icon: const Icon(Icons.delete_forever_rounded),
                    label: Text(
                      selectedPages.isEmpty
                          ? 'Select pages to delete'
                          : 'Delete ${selectedPages.length} Selected Page(s)',
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.error,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class _PromptChip extends StatelessWidget {
  const _PromptChip({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: ActionChip(
        label: Text(label, style: const TextStyle(fontSize: 11)),
        onPressed: onTap,
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: AppColors.divider.withValues(alpha: 0.5)),
        ),
      ),
    );
  }
}
