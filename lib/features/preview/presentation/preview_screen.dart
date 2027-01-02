/// Preview screen — PDF viewer, text viewer with toolbar.
///
/// Supports zoom, search, page navigation, fullscreen, and print.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:printing/printing.dart';
import 'package:serea/core/utils/docx_to_text_util.dart';

import '../../../core/services/local_llm_service.dart';
import '../../../core/utils/fit_text.dart';
import '../../../shared/widgets/markdown_text.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/responsive_utils.dart';
import '../../../shared/widgets/ai_quick_prompts.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/models/document_entity.dart';
import '../../../core/utils/file_utils.dart';
import '../../../core/utils/date_utils.dart';
import '../../../core/config/providers.dart';
import '../../../shared/widgets/info_card.dart';
import '../../home/providers/home_providers.dart';
import '../../cache/data/services/cache_services.dart';
import '../../cache/data/cache_manager.dart';
import '../data/office_pages.dart';

/// Provider to fetch a single document by ID.
final previewDocumentProvider =
    FutureProvider.family<DocumentEntity?, String>((ref, id) async {
  final repo = ref.watch(documentRepositoryProvider);
  return repo.getById(id);
});

class PreviewScreen extends ConsumerStatefulWidget {
  const PreviewScreen({super.key, required this.documentId});

  final String documentId;

  @override
  ConsumerState<PreviewScreen> createState() => _PreviewScreenState();
}

class _PreviewScreenState extends ConsumerState<PreviewScreen> {
  bool _isFullscreen = false;
  bool _showInfo = false;
  bool _showSidebar = false;
  String? _selectedText;
  String _sidebarResponse = '';
  bool _isSidebarLoading = false;
  
  final _searchController = TextEditingController();
  final _sidebarChatController = TextEditingController();
  final _sidebarScrollController = ScrollController();
  PdfViewerController? _pdfController;

  @override
  void initState() {
    super.initState();
    _pdfController = PdfViewerController();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _sidebarChatController.dispose();
    _sidebarScrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final docAsync = ref.watch(previewDocumentProvider(widget.documentId));

    return docAsync.when(
      loading: () => const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => Scaffold(
        appBar: AppBar(),
        body: Center(child: Text('Error loading document: $e')),
      ),
      data: (doc) {
        if (doc == null) {
          return Scaffold(
            appBar: AppBar(),
            body: const Center(child: Text('Document not found')),
          );
        }
        return _buildPreview(context, doc);
      },
    );
  }

  Widget _buildPreview(BuildContext context, DocumentEntity doc) {
    final phone = !isDesktopLayout(context);
    return Scaffold(
      appBar: _isFullscreen
          ? null
          : AppBar(
              leading: IconButton(
                icon: const Icon(Icons.arrow_back_rounded),
                onPressed: () => context.pop(),
              ),
              title: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    doc.name,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                  Text(
                    '${doc.extension.replaceFirst('.', '').toUpperCase()} • ${FileUtils.formatFileSize(doc.size)}',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AppColors.textTertiary,
                          fontSize: 11,
                        ),
                  ),
                ],
              ),
              bottom: PreferredSize(
                preferredSize: const Size.fromHeight(48),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: AiQuickPrompts(documentId: doc.id),
                ),
              ),
              actions: [
                // AI Reading Companion Toggle
                IconButton(
                  icon: const Icon(Icons.auto_awesome_outlined, color: AppColors.accent),
                  tooltip: 'AI Reading Companion',
                  onPressed: () => setState(() => _showSidebar = !_showSidebar),
                ),
                // Info toggle
                IconButton(
                  icon: Icon(
                    _showInfo
                        ? Icons.info_rounded
                        : Icons.info_outline_rounded,
                  ),
                  tooltip: 'Document Info',
                  onPressed: () => setState(() => _showInfo = !_showInfo),
                ),
                // Print
                IconButton(
                  icon: const Icon(Icons.print_outlined),
                  tooltip: 'Print',
                  onPressed: () => _printDocument(doc),
                ),
                // Fullscreen
                IconButton(
                  icon: const Icon(Icons.fullscreen_rounded),
                  tooltip: 'Fullscreen',
                  onPressed: () => setState(() => _isFullscreen = true),
                ),
                // Favorite
                IconButton(
                  icon: Icon(
                    doc.isFavorite
                        ? Icons.star_rounded
                        : Icons.star_outline_rounded,
                    color: doc.isFavorite ? AppColors.warning : null,
                  ),
                  tooltip: doc.isFavorite
                      ? 'Remove from favorites'
                      : 'Add to favorites',
                  onPressed: () {
                    ref
                        .read(documentOperationsProvider.notifier)
                        .toggleFavorite(doc.id);
                    ref.invalidate(
                        previewDocumentProvider(widget.documentId));
                  },
                ),
              ],
            ),
      body: _isFullscreen
          ? Stack(
              children: [
                _buildDocumentViewer(doc),
                Positioned(
                  top: 16,
                  right: 16,
                  child: SafeArea(
                    child: IconButton.filled(
                      style: IconButton.styleFrom(
                        backgroundColor: Colors.black54,
                      ),
                      icon: const Icon(Icons.fullscreen_exit_rounded,
                          color: Colors.white),
                      onPressed: () =>
                          setState(() => _isFullscreen = false),
                    ),
                  ),
                ),
              ],
            )
          : Row(
              children: [
                // On a phone the AI sidebar takes the whole width while open.
                if (!(phone && _showSidebar))
                Expanded(
                  child: _showInfo
                      ? _buildInfoPanel(context, doc)
                      : GestureDetector(
                          onSecondaryTapDown: (details) => _showContextMenu(context, details, doc),
                          child: _buildDocumentViewer(doc),
                        ),
                ),
                if (_showSidebar) ...[
                  if (!phone) const VerticalDivider(width: 1, thickness: 1),
                  phone
                      ? Expanded(child: _buildSidebar(context, doc))
                      : _buildSidebar(context, doc),
                ],
              ],
            ),
    );
  }

  void _handleContextAction(String action, DocumentEntity doc) {
    setState(() {
      _showSidebar = true;
    });
    switch (action) {
      case 'explain':
        _explainSelection(doc);
        break;
      case 'simplify':
        _simplifySelection(doc);
        break;
      case 'translate':
        _translateSelection(doc, 'Spanish');
        break;
      case 'quiz':
        _generateQuiz(doc);
        break;
      case 'notes':
        _generateNotes(doc);
        break;
      case 'similar':
        _findSimilarPages(doc);
        break;
    }
  }

  Future<void> _runSidebarAiTask(String taskName, Future<String> Function() taskRunner) async {
    setState(() {
      _isSidebarLoading = true;
      _sidebarResponse = 'AI is analyzing...';
    });
    try {
      final res = await taskRunner();
      if (!mounted) return;
      setState(() {
        _sidebarResponse = res;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _sidebarResponse =
            e is AiException ? e.message : 'Something went wrong. Please try again.';
      });
    } finally {
      if (mounted) setState(() => _isSidebarLoading = false);
    }
  }

  void _explainSelection(DocumentEntity doc) {
    final text = _selectedText?.trim() ?? '';
    if (text.isEmpty) {
      _runSidebarAiTask('Explain', () async {
        return 'Please highlight text in the document first to explain it.';
      });
      return;
    }
    
    _runSidebarAiTask('Explain', () async {
      final cache = ref.read(responseCacheServiceProvider);
      final cacheKey = 'explain_${ref.read(cacheManagerProvider).calculateStringSha256(text)}';
      final cached = await cache.getResponse(doc.id, cacheKey);
      if (cached != null) return cached as String;

      final llm = ref.read(llmServiceProvider);
      final prompt = 'Explain the following text or concept in clear and simple terms. Provide context if necessary:\n\n"$text"';
      final response = await generateOrThrow(llm, prompt);
      
      await cache.putResponse(doc.id, cacheKey, response);
      return response;
    });
  }

  void _simplifySelection(DocumentEntity doc) {
    final text = _selectedText?.trim() ?? '';
    if (text.isEmpty) {
      _runSidebarAiTask('Simplify', () async {
        return 'Please highlight text in the document first to simplify it.';
      });
      return;
    }
    
    _runSidebarAiTask('Simplify', () async {
      final cache = ref.read(responseCacheServiceProvider);
      final cacheKey = 'simplify_${ref.read(cacheManagerProvider).calculateStringSha256(text)}';
      final cached = await cache.getResponse(doc.id, cacheKey);
      if (cached != null) return cached as String;

      final llm = ref.read(llmServiceProvider);
      final prompt = 'Rewrite the following text to make it simpler, more concise, and easier to understand. Keep the original meaning:\n\n"$text"';
      final response = await generateOrThrow(llm, prompt);
      
      await cache.putResponse(doc.id, cacheKey, response);
      return response;
    });
  }

  void _translateSelection(DocumentEntity doc, String targetLang) {
    final text = _selectedText?.trim() ?? '';
    if (text.isEmpty) {
      _runSidebarAiTask('Translate', () async {
        return 'Please highlight text in the document first to translate it.';
      });
      return;
    }
    
    _runSidebarAiTask('Translate', () async {
      final cache = ref.read(responseCacheServiceProvider);
      final cacheKey = 'translate_${targetLang}_${ref.read(cacheManagerProvider).calculateStringSha256(text)}';
      final cached = await cache.getResponse(doc.id, cacheKey);
      if (cached != null) return cached as String;

      final llm = ref.read(llmServiceProvider);
      final prompt = 'Translate the following text to $targetLang. Output ONLY the translated text, no preamble:\n\n"$text"';
      final response = await generateOrThrow(llm, prompt);
      
      await cache.putResponse(doc.id, cacheKey, response);
      return response;
    });
  }

  void _generateQuiz(DocumentEntity doc) {
    final text = _selectedText?.trim() ?? '';
    _runSidebarAiTask('Generate Quiz', () async {
      final cache = ref.read(responseCacheServiceProvider);
      final contextText = text.isNotEmpty ? text : doc.name;
      final cacheKey = 'quiz_v2_${ref.read(cacheManagerProvider).calculateStringSha256(contextText)}';
      final cached = await cache.getResponse(doc.id, cacheKey);
      if (cached != null) return cached as String;

      final llm = ref.read(llmServiceProvider);
      String promptContext = text;
      if (promptContext.isEmpty) {
        promptContext = excerptsFor(
            await ref.read(ragServiceProvider).documentText(doc.id), '', documentBudget(llm));
      }

      final prompt = 'Based on the following context, generate a 3-question multiple choice quiz (MCQ). '
          'Provide options A, B, C, D and explicitly state the correct answer at the end of each question:\n\n=== CONTEXT ===\n$promptContext\n===';
      final response = await generateOrThrow(llm, prompt);
      
      await cache.putResponse(doc.id, cacheKey, response);
      return response;
    });
  }

  void _generateNotes(DocumentEntity doc) {
    final text = _selectedText?.trim() ?? '';
    _runSidebarAiTask('Generate Notes', () async {
      final cache = ref.read(responseCacheServiceProvider);
      final contextText = text.isNotEmpty ? text : doc.name;
      final cacheKey = 'notes_v2_${ref.read(cacheManagerProvider).calculateStringSha256(contextText)}';
      final cached = await cache.getResponse(doc.id, cacheKey);
      if (cached != null) return cached as String;

      final llm = ref.read(llmServiceProvider);
      String promptContext = text;
      if (promptContext.isEmpty) {
        promptContext = excerptsFor(
            await ref.read(ragServiceProvider).documentText(doc.id), '', documentBudget(llm));
      }

      final prompt = 'Extract key bulleted notes, responsibilities, and main takeaways from this text:\n\n=== CONTEXT ===\n$promptContext\n===';
      final response = await generateOrThrow(llm, prompt);
      
      await cache.putResponse(doc.id, cacheKey, response);
      return response;
    });
  }

  void _findSimilarPages(DocumentEntity doc) {
    final text = _selectedText?.trim() ?? '';
    if (text.isEmpty) {
      _runSidebarAiTask('Find Similar Pages', () async {
        return 'Please highlight text in the document first to find similar segments.';
      });
      return;
    }

    _runSidebarAiTask('Find Similar Pages', () async {
      final cache = ref.read(responseCacheServiceProvider);
      final cacheKey = 'similar_v2_${ref.read(cacheManagerProvider).calculateStringSha256(text)}';
      final cached = await cache.getResponse(doc.id, cacheKey);
      if (cached != null) return cached as String;

      final llm = ref.read(llmServiceProvider);
      final vectorDb = ref.read(vectorDbRepositoryProvider);

      // Generate embedding for selected text
      final embedding = await llm.getEmbedding(text);
      if (embedding.isEmpty) {
        throw const AiException("The AI search model isn't ready.");
      }

      // Similarity search matching chunks in document
      final chunks = await vectorDb.similaritySearch(embedding, limit: 3, documentId: doc.id);
      if (chunks.isEmpty) {
        return 'No similar matching segments found in the document.';
      }

      final buffer = StringBuffer();
      buffer.writeln('Here are the most similar segments found in the document:\n');
      for (int i = 0; i < chunks.length; i++) {
        final chunk = chunks[i];
        buffer.writeln('**Match ${i + 1} (Page ${chunk.pageNumber})**:');
        buffer.writeln('> ${chunk.text}\n');
      }
      final response = buffer.toString();
      await cache.putResponse(doc.id, cacheKey, response);
      return response;
    });
  }

  void _askSidebarAI(DocumentEntity doc, String query) {
    if (query.trim().isEmpty) return;
    _sidebarChatController.clear();
    
    _runSidebarAiTask('Ask AI', () async {
      final llm = ref.read(llmServiceProvider);
      final rag = ref.read(ragServiceProvider);

      // RAG search context
      final promptWithContext = await rag.queryWithContext(query: query, documentId: doc.id);
      final response = await generateOrThrow(llm, promptWithContext);
      return response;
    });
  }

  void _showContextMenu(BuildContext context, TapDownDetails details, DocumentEntity doc) {
    final offset = details.globalPosition;
    showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(
        offset.dx,
        offset.dy,
        offset.dx + 1,
        offset.dy + 1,
      ),
      color: AppColors.card,
      elevation: 8,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: AppColors.divider.withValues(alpha: 0.2)),
      ),
      items: [
        PopupMenuItem(
          value: 'explain',
          child: Row(
            children: const [
              Icon(Icons.lightbulb_outline_rounded, size: 18, color: AppColors.accent),
              SizedBox(width: 10),
              Text('Explain Selection', style: TextStyle(fontSize: 13, color: AppColors.textPrimary)),
            ],
          ),
        ),
        PopupMenuItem(
          value: 'simplify',
          child: Row(
            children: const [
              Icon(Icons.waves_rounded, size: 18, color: AppColors.accent),
              SizedBox(width: 10),
              Text('Simplify Language', style: TextStyle(fontSize: 13, color: AppColors.textPrimary)),
            ],
          ),
        ),
        PopupMenuItem(
          value: 'translate',
          child: Row(
            children: const [
              Icon(Icons.translate_rounded, size: 18, color: AppColors.accent),
              SizedBox(width: 10),
              Text('Translate Selection', style: TextStyle(fontSize: 13, color: AppColors.textPrimary)),
            ],
          ),
        ),
        const PopupMenuDivider(),
        PopupMenuItem(
          value: 'quiz',
          child: Row(
            children: const [
              Icon(Icons.quiz_outlined, size: 18, color: AppColors.accent),
              SizedBox(width: 10),
              Text('Generate Quiz', style: TextStyle(fontSize: 13, color: AppColors.textPrimary)),
            ],
          ),
        ),
        PopupMenuItem(
          value: 'notes',
          child: Row(
            children: const [
              Icon(Icons.assignment_outlined, size: 18, color: AppColors.accent),
              SizedBox(width: 10),
              Text('Generate Notes', style: TextStyle(fontSize: 13, color: AppColors.textPrimary)),
            ],
          ),
        ),
        PopupMenuItem(
          value: 'similar',
          child: Row(
            children: const [
              Icon(Icons.find_in_page_outlined, size: 18, color: AppColors.accent),
              SizedBox(width: 10),
              Text('Find Similar Pages', style: TextStyle(fontSize: 13, color: AppColors.textPrimary)),
            ],
          ),
        ),
      ],
    ).then((value) {
      if (value != null) {
        _handleContextAction(value, doc);
      }
    });
  }

  Widget _buildSidebar(BuildContext context, DocumentEntity doc) {
    return Container(
      width: 380,
      color: AppColors.secondaryBackground,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: Row(
              children: [
                const Icon(Icons.auto_awesome, color: AppColors.accent, size: 20),
                const SizedBox(width: 8),
                Text(
                  'AI Reading Companion',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.close_rounded, size: 20),
                  onPressed: () => setState(() => _showSidebar = false),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (_selectedText != null && _selectedText!.isNotEmpty) ...[
                  Text(
                    'Selected Text',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: AppColors.textTertiary,
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.card,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppColors.divider.withValues(alpha: 0.2)),
                    ),
                    child: Text(
                      _selectedText!,
                      maxLines: 4,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            fontStyle: FontStyle.italic,
                            color: AppColors.textSecondary,
                          ),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                Text(
                  'AI Companion Actions',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: AppColors.textTertiary,
                        fontWeight: FontWeight.bold,
                      ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ActionChip(
                      avatar: const Icon(Icons.lightbulb_outline_rounded, size: 14),
                      label: const Text('Explain'),
                      onPressed: () => _explainSelection(doc),
                    ),
                    ActionChip(
                      avatar: const Icon(Icons.waves_rounded, size: 14),
                      label: const Text('Simplify'),
                      onPressed: () => _simplifySelection(doc),
                    ),
                    ActionChip(
                      avatar: const Icon(Icons.translate_rounded, size: 14),
                      label: const Text('Translate'),
                      onPressed: () => _translateSelection(doc, 'Spanish'),
                    ),
                    ActionChip(
                      avatar: const Icon(Icons.quiz_outlined, size: 14),
                      label: const Text('Quiz'),
                      onPressed: () => _generateQuiz(doc),
                    ),
                    ActionChip(
                      avatar: const Icon(Icons.assignment_outlined, size: 14),
                      label: const Text('Notes'),
                      onPressed: () => _generateNotes(doc),
                    ),
                    ActionChip(
                      avatar: const Icon(Icons.find_in_page_outlined, size: 14),
                      label: const Text('Find Similar'),
                      onPressed: () => _findSimilarPages(doc),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                Text(
                  'AI Response',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: AppColors.textTertiary,
                        fontWeight: FontWeight.bold,
                      ),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(16),
                  constraints: const BoxConstraints(minHeight: 180),
                  decoration: BoxDecoration(
                    color: AppColors.card,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.divider.withValues(alpha: 0.2)),
                  ),
                  child: _isSidebarLoading
                      ? const Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              CircularProgressIndicator(strokeWidth: 2),
                              SizedBox(height: 12),
                              Text('AI is analyzing...', style: TextStyle(fontSize: 12)),
                            ],
                          ),
                        )
                      : _sidebarResponse.isNotEmpty
                      ? MarkdownText(_sidebarResponse, dense: true)
                      : SelectableText(
                          'Highlight document text and select an action or ask a question below.',
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                height: 1.6,
                                color: AppColors.textPrimary,
                              ),
                        ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _sidebarChatController,
                    decoration: InputDecoration(
                      hintText: 'Ask AI about this document...',
                      hintStyle: const TextStyle(fontSize: 12),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(20),
                        borderSide: BorderSide(color: AppColors.divider.withValues(alpha: 0.3)),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(20),
                        borderSide: BorderSide(color: AppColors.divider.withValues(alpha: 0.3)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(20),
                        borderSide: const BorderSide(color: AppColors.accent),
                      ),
                    ),
                    style: const TextStyle(fontSize: 13),
                    onSubmitted: (val) => _askSidebarAI(doc, val),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  style: IconButton.styleFrom(backgroundColor: AppColors.accent),
                  icon: const Icon(Icons.send_rounded, size: 16, color: Colors.white),
                  onPressed: () => _askSidebarAI(doc, _sidebarChatController.text),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDocumentViewer(DocumentEntity doc) {
    switch (doc.extension.toLowerCase()) {
      case '.pdf':
        return _PdfViewer(
          filePath: doc.path,
          controller: _pdfController!,
          onTextSelected: (text) => setState(() => _selectedText = text),
        );
      case '.docx':
      case '.xlsx':
      case '.xls':
      case '.pptx':
        return _OfficeViewer(
          doc: doc,
          controller: _pdfController!,
          onTextSelected: (text) => setState(() => _selectedText = text),
        );
      case '.txt':
      case '.csv':
      case '.rtf':
        return _TextViewer(
          filePath: doc.path,
          onTextSelected: (text) => setState(() => _selectedText = text),
        );
      case '.doc':
      case '.odt':
        return _TextViewer(
          filePath: doc.path,
          onTextSelected: (text) => setState(() => _selectedText = text),
          isBinary: true,
          extension: doc.extension,
        );
      case '.jpg':
      case '.jpeg':
      case '.png':
      case '.webp':
        return InteractiveViewer(child: Center(child: Image.file(File(doc.path))));
      default:
        return const Center(
          child: Text('Unsupported file type for preview'),
        );
    }
  }

  Widget _buildInfoPanel(BuildContext context, DocumentEntity doc) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Document Information',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
          ),
          const SizedBox(height: 20),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              SizedBox(
                width: 180,
                child: InfoCard(
                  label: 'File Name',
                  value: doc.name,
                  icon: Icons.description_outlined,
                ),
              ),
              SizedBox(
                width: 180,
                child: InfoCard(
                  label: 'File Type',
                  value: doc.extension
                      .replaceFirst('.', '')
                      .toUpperCase(),
                  icon: Icons.category_outlined,
                ),
              ),
              SizedBox(
                width: 180,
                child: InfoCard(
                  label: 'File Size',
                  value: FileUtils.formatFileSize(doc.size),
                  icon: Icons.straighten_outlined,
                ),
              ),
              SizedBox(
                width: 180,
                child: InfoCard(
                  label: 'Pages',
                  value: '${doc.pageCount}',
                  icon: Icons.auto_stories_outlined,
                ),
              ),
              SizedBox(
                width: 180,
                child: InfoCard(
                  label: 'Reading Time',
                  value: doc.readingTime.isEmpty ? 'N/A' : doc.readingTime,
                  icon: Icons.schedule_outlined,
                ),
              ),
              SizedBox(
                width: 180,
                child: InfoCard(
                  label: 'Language',
                  value: doc.language,
                  icon: Icons.language_outlined,
                ),
              ),
              SizedBox(
                width: 180,
                child: InfoCard(
                  label: 'Modified',
                  value: AppDateUtils.formatDate(doc.modifiedDate),
                  icon: Icons.edit_calendar_outlined,
                ),
              ),
              SizedBox(
                width: 180,
                child: InfoCard(
                  label: 'Imported',
                  value: AppDateUtils.formatDate(doc.createdAt),
                  icon: Icons.cloud_download_outlined,
                ),
              ),
            ],
          ),
          const SizedBox(height: 32),
          OutlinedButton.icon(
            onPressed: () => setState(() => _showInfo = false),
            icon: const Icon(Icons.visibility_outlined, size: 18),
            label: const Text('View Document'),
          ),
        ],
      ),
    );
  }

  Future<void> _printDocument(DocumentEntity doc) async {
    if (doc.extension.toLowerCase() == '.pdf') {
      final file = File(doc.path);
      if (await file.exists()) {
        await Printing.layoutPdf(
          onLayout: (_) => file.readAsBytes(),
          name: doc.name,
        );
      }
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Print is currently supported for PDF files only'),
          ),
        );
      }
    }
  }
}

// ── Office Viewer ───────────────────────────────────────────────────

/// Word, Excel and PowerPoint as pages; a Word file that can't be drawn
/// shows its text instead.
class _OfficeViewer extends ConsumerWidget {
  const _OfficeViewer({
    required this.doc,
    required this.controller,
    required this.onTextSelected,
  });

  final DocumentEntity doc;
  final PdfViewerController controller;
  final ValueChanged<String?> onTextSelected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pages =
        ref.watch(officePagesProvider((path: doc.path, extension: doc.extension)));
    if (pages.isLoading) {
      return const Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          CircularProgressIndicator(),
          SizedBox(height: 12),
          Text('Preparing preview…'),
        ]),
      );
    }
    final pdf = pages.valueOrNull;
    if (pdf != null) {
      return _PdfViewer(
        filePath: doc.path,
        bytes: pdf,
        controller: controller,
        onTextSelected: onTextSelected,
      );
    }
    if (doc.extension.toLowerCase() == '.docx') {
      return _TextViewer(
        filePath: doc.path,
        onTextSelected: onTextSelected,
        isBinary: true,
        extension: doc.extension,
      );
    }
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Text("Serea can't show this file. It may be damaged, "
            'password-protected or in an old format.',
            textAlign: TextAlign.center),
      ),
    );
  }
}

// ── PDF Viewer ──────────────────────────────────────────────────────

class _PdfViewer extends StatelessWidget {
  const _PdfViewer({
    required this.filePath,
    required this.controller,
    required this.onTextSelected,
    this.bytes,
  });

  final String filePath;

  /// The PDF to show, when it isn't the file itself.
  final Uint8List? bytes;
  final PdfViewerController controller;
  final ValueChanged<String?> onTextSelected;

  @override
  Widget build(BuildContext context) {
    final params = PdfViewerParams(
      backgroundColor: AppColors.background,
      textSelectionParams: PdfTextSelectionParams(
        onTextSelectionChange: (selection) async {
          if (!selection.hasSelectedText) {
            onTextSelected(null);
          } else {
            final fullText = await selection.getSelectedText();
            onTextSelected(fullText.trim().isEmpty ? null : fullText);
          }
        },
      ),
      pageOverlaysBuilder: (context, pageRect, page) {
        // Page number overlay
        return [
          Align(
            alignment: Alignment.bottomCenter,
            child: Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 4,
              ),
              decoration: BoxDecoration(
                color: Colors.black54,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                'Page ${page.pageNumber}',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
        ];
      },
    );
    final pdf = bytes;
    return pdf == null
        ? PdfViewer.file(filePath, controller: controller, params: params)
        : PdfViewer.data(pdf,
            sourceName: filePath, controller: controller, params: params);
  }
}

// ── Text Viewer ─────────────────────────────────────────────────────

class _TextViewer extends StatefulWidget {
  const _TextViewer({
    required this.filePath,
    required this.onTextSelected,
    this.isBinary = false,
    this.extension,
  });

  final String filePath;
  final ValueChanged<String?> onTextSelected;
  final bool isBinary;
  final String? extension;

  @override
  State<_TextViewer> createState() => _TextViewerState();
}

class _TextViewerState extends State<_TextViewer> {
  String _content = '';
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadContent();
  }

  Future<void> _loadContent() async {
    try {
      final file = File(widget.filePath);
      final extLower = widget.extension?.toLowerCase();
      if (extLower == '.docx') {
        final bytes = await file.readAsBytes();
        final text = docxToText(bytes);
        setState(() {
          _content = text;
          _loading = false;
        });
      } else if (widget.isBinary) {
        // For DOC/ODT — show a message about future support
        setState(() {
          _content =
              'Rich document preview for ${widget.extension?.toUpperCase() ?? 'this format'} files '
              'will be available in a future update.\n\n'
              'The document has been imported and is stored locally.';
          _loading = false;
        });
      } else {
        final content = await file.readAsString();
        setState(() {
          _content = content;
          _loading = false;
        });
      }
    } catch (e) {
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'Failed to load document:\n$_error',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: AppColors.error,
                ),
          ),
        ),
      );
    }

    return Scrollbar(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: SelectableText(
          _content,
          onSelectionChanged: (selection, cause) {
            if (selection.start >= 0 && selection.end > selection.start) {
              final text = _content.substring(selection.start, selection.end);
              widget.onTextSelected(text);
            } else {
              widget.onTextSelected(null);
            }
          },
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                height: 1.8,
                letterSpacing: 0.3,
              ),
        ),
      ),
    );
  }
}
