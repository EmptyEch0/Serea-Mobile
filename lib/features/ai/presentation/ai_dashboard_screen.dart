import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/config/providers.dart';
import '../../../core/routing/app_router.dart';
import '../../../core/utils/responsive_utils.dart';
import '../../../shared/widgets/section_header.dart';
import '../../home/providers/home_providers.dart';
import '../data/model_downloads.dart';
import 'ai_settings_sheet.dart';
import 'package:file_picker/file_picker.dart';
import 'package:uuid/uuid.dart';
import '../../../core/models/document_entity.dart';

/// Provider for LLM connection status.
final llmStatusProvider = FutureProvider<bool>((ref) async {
  final llm = ref.watch(llmServiceProvider);
  return llm.checkConnection();
});

/// Provider for list of installed models.
final llmModelsProvider = FutureProvider<List<String>>((ref) async {
  final llm = ref.watch(llmServiceProvider);
  return llm.getInstalledModels();
});

class AiDashboardScreen extends ConsumerWidget {
  const AiDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final padding = getPagePadding(context);
    final phone = !isDesktopLayout(context);
    final gap = SizedBox(height: phone ? 16 : 28);
    final isOnlineAsync = ref.watch(llmStatusProvider);
    final modelsAsync = ref.watch(llmModelsProvider);
    final docsAsync = ref.watch(allDocumentsProvider);
    final download = ref.watch(modelDownloadProvider).valueOrNull;
    // The models finished downloading since the last check: start the AI.
    ref.listen(modelDownloadProvider, (previous, next) {
      if (next.valueOrNull?.state == ModelState.done &&
          previous?.valueOrNull?.state != ModelState.done &&
          ref.read(llmStatusProvider).valueOrNull == false) {
        ref.invalidate(llmStatusProvider);
      }
    });

    return Scaffold(
      appBar: AppBar(
        title: const Text('AI Assistant'),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            tooltip: 'AI Settings',
            onPressed: () {
              showModalBottomSheet(
                context: context,
                isScrollControlled: true,
                builder: (_) => const AiSettingsSheet(),
              );
            },
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(llmStatusProvider);
            ref.invalidate(llmModelsProvider);
          },
          child: ListView(
            padding: EdgeInsets.fromLTRB(padding, phone ? 8 : 24, padding, phone ? 24 : 100),
            children: [
              // ── Status Card ──────────────────────────────────────
              isOnlineAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (_, __) => _buildStatusCard(context, false, [], download),
                data: (isOnline) => modelsAsync.when(
                  loading: () => _buildStatusCard(context, isOnline, [], download),
                  error: (_, __) => _buildStatusCard(context, isOnline, [], download),
                  data: (models) => _buildStatusCard(context, isOnline, models, download),
                ),
              ),

              gap,
              if (phone) ...[_buildAskCard(context), gap],

              // ── Quick Semantic Search Banner ────────────────────
              _buildSemanticSearchBanner(context),

              const SizedBox(height: 28),

              // ── Quick AI Actions ────────────────────────────────
              const SectionHeader(
                title: 'Quick AI Actions',
                subtitle: 'Automated helpers for any document',
              ),
              const SizedBox(height: 16),
              _buildQuickActionsGrid(context, ref, docsAsync),

              const SizedBox(height: 28),

              // ── Suggested Documents ──────────────────────────────
              const SectionHeader(
                title: 'Select a Document to Begin',
                subtitle: 'Chat, summarize, or extract insights',
              ),
              const SizedBox(height: 16),
              _buildSuggestedDocs(context, ref, docsAsync),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatusCard(BuildContext context, bool isOnline,
      List<String> models, ModelDownload? download) {
    if (isOnline && !isDesktopLayout(context)) return _buildReadyLine(context);
    final downloading = !isOnline && download != null && download.active;
    final isMobile = Platform.isAndroid || Platform.isIOS;
    final statusTitle = downloading
        ? 'Downloading AI models: ${(download.fraction * 100).toStringAsFixed(0)}%'
        : isMobile
        ? (isOnline ? 'Local On-Device AI Active' : 'On-Device AI Models Missing')
        : (isOnline ? 'Ollama Offline Server Connected' : 'Ollama Offline Server Disconnected');

    final statusDesc = downloading
        ? (download.state == ModelState.waiting
            ? download.message
            : 'You can close Serea. The download continues in the background.')
        : isMobile
        ? (isOnline
            ? 'All AI workloads are running completely on this mobile device. Your data never leaves your phone.'
            : 'To run AI search, summarization, and chat offline, we need to download local Qwen and MiniLM models on this device.')
        : (isOnline
            ? 'All AI workloads are running completely on this device. Your data never leaves your machine.'
            : 'Serea uses Ollama to run models locally. Please start the Ollama application on your system to enable local AI features.');

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(AppConstants.radiusLG),
        border: Border.all(
          color: AppColors.divider.withValues(alpha: 0.5),
          width: 0.5,
        ),
        boxShadow: const [
          BoxShadow(
            color: AppColors.shadowLight,
            blurRadius: 10,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 14,
                height: 14,
                decoration: BoxDecoration(
                  color: isOnline
                      ? AppColors.success
                      : downloading
                          ? AppColors.accent
                          : AppColors.error,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  statusTitle,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: isOnline
                            ? AppColors.success
                            : downloading
                                ? AppColors.accent
                                : AppColors.error,
                      ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            statusDesc,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.textSecondary,
                  height: 1.5,
                ),
          ),
          if (isMobile && !isOnline) ...[
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: () => context.go(AppRoutes.aiSetup),
              icon: const Icon(Icons.download_for_offline),
              label: Text(downloading
                  ? 'See progress'
                  : 'Download Local AI Models (~1.1 GB)'),
            ),
          ],
          if (isOnline && models.isNotEmpty) ...[
            const SizedBox(height: 16),
            const Divider(),
            const SizedBox(height: 12),
            Text(
              'Available Local Models:',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: AppColors.textTertiary,
                    fontWeight: FontWeight.w600,
                  ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: models.map((m) {
                return Chip(
                  avatar: const Icon(Icons.auto_awesome, size: 12, color: AppColors.accent),
                  label: Text(m),
                  backgroundColor: AppColors.surface,
                );
              }).toList(),
            ),
          ],
        ],
      ),
    );
  }

  /// On a phone, a working AI needs one line and not half the screen. The
  /// models are in the settings.
  Widget _buildReadyLine(BuildContext context) {
    return Row(
      children: [
        const SizedBox(width: 4),
        const Icon(Icons.check_circle_rounded, size: 18, color: AppColors.success),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            'AI is ready. Everything stays on this device.',
            style: Theme.of(context)
                .textTheme
                .bodySmall
                ?.copyWith(color: AppColors.textSecondary),
          ),
        ),
      ],
    );
  }

  Widget _buildAskCard(BuildContext context) {
    final radius = BorderRadius.circular(AppConstants.radiusLG);
    final text = Theme.of(context).textTheme;
    return Material(
      color: Colors.transparent,
      child: Ink(
        decoration: BoxDecoration(
          borderRadius: radius,
          gradient: const LinearGradient(
            colors: [AppColors.accentGradientStart, AppColors.accentGradientEnd],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          boxShadow: const [
            BoxShadow(
                color: AppColors.shadowGlow, blurRadius: 16, offset: Offset(0, 6)),
          ],
        ),
        child: InkWell(
          borderRadius: radius,
          onTap: () => context.push(AppRoutes.chatPath('general')),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Ask AI',
                    style: text.titleLarge?.copyWith(
                        color: Colors.white, fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text('Works without the internet',
                    style: text.bodySmall?.copyWith(color: Colors.white)),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 6, 6, 6),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text('Ask anything...',
                            style: text.bodyMedium
                                ?.copyWith(color: AppColors.textSecondary)),
                      ),
                      const CircleAvatar(
                        radius: 18,
                        backgroundColor: AppColors.accent,
                        child: Icon(Icons.arrow_upward_rounded,
                            size: 20, color: Colors.white),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Two equal cards a row, edge to edge with the cards above. An odd last
  /// one gets the whole row.
  Widget _buildActionRows(BuildContext context, List<_ActionItem> items) {
    final text = Theme.of(context).textTheme;
    Widget card(_ActionItem item) => Expanded(
          child: Card(
            margin: EdgeInsets.zero,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: const BorderSide(color: AppColors.divider),
            ),
            child: InkWell(
              onTap: item.onTap,
              borderRadius: BorderRadius.circular(20),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: AppColors.accent.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(item.icon, size: 22, color: AppColors.accent),
                    ),
                    const SizedBox(height: 12),
                    Text(item.shortLabel ?? item.label,
                        style: text.titleSmall
                            ?.copyWith(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 2),
                    Text(item.shortDescription,
                        style: text.bodySmall
                            ?.copyWith(color: AppColors.textSecondary)),
                  ],
                ),
              ),
            ),
          ),
        );
    return Column(
      children: [
        for (var i = 0; i < items.length; i += 2)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : 12),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  card(items[i]),
                  if (i + 1 < items.length) ...[
                    const SizedBox(width: 12),
                    card(items[i + 1]),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildSemanticSearchBanner(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppConstants.radiusLG),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => context.go(AppRoutes.semanticSearch),
          borderRadius: BorderRadius.circular(AppConstants.radiusLG),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              children: [
                const Icon(Icons.search_rounded, size: 28, color: AppColors.accent),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Semantic Search',
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Search files by concept or meaning instead of just filename',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: AppColors.textSecondary,
                            ),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.arrow_forward_rounded, color: AppColors.iconSecondary),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildQuickActionsGrid(BuildContext context, WidgetRef ref, AsyncValue<List<dynamic>> docsAsync) {
    final options = [
      _ActionItem(
        icon: Icons.chat_bubble_outline_rounded,
        label: 'General Chat',
        shortDescription: 'Ask anything',
        description: 'Ask AI anything completely offline',
        onTap: () => context.push(AppRoutes.chatPath('general')),
      ),
      _ActionItem(
        icon: Icons.manage_search_rounded,
        label: 'DocChat (Upload & Vector Search)',
        shortLabel: 'Ask a Document',
        shortDescription: 'Chat with a PDF or Word file',
        description: 'Upload PDF/DOCX & search or chat with AI brain',
        onTap: () => _showDocSelector(context, ref, docsAsync, (id) {
          context.push(AppRoutes.chatPath(id));
        }),
      ),
      _ActionItem(
        icon: Icons.quiz_outlined,
        label: 'Study Guide',
        shortDescription: 'Flashcards and quizzes',
        description: 'Generate flashcards & MCQ quizzes',
        onTap: () => _showDocSelector(context, ref, docsAsync, (id) {
          context.push(AppRoutes.studyModePath(id));
        }),
      ),
      _ActionItem(
        icon: Icons.auto_stories_rounded,
        label: 'Study Book Generator',
        shortLabel: 'Study Book',
        shortDescription: 'Make a printable guide',
        description: 'Compile printable A4 offline study guides',
        onTap: () => context.push(AppRoutes.studyBookGenerator),
      ),
      _ActionItem(
        icon: Icons.assignment_turned_in_outlined,
        label: 'Question Paper Generator',
        shortLabel: 'Question Paper',
        shortDescription: 'Make an exam from a syllabus',
        description: 'Upload syllabus & generate exam papers via AI Chat (PDF/Word Export)',
        onTap: () => context.push(AppRoutes.questionPaperGenerator),
      ),
      _ActionItem(
        icon: Icons.merge_type_rounded,
        label: 'PDF Page Organizer',
        shortLabel: 'Organize PDF',
        shortDescription: 'Merge, split and reorder',
        description: 'Merge, split, and drag-and-drop reorder PDF pages',
        onTap: () => context.push(AppRoutes.pdfOrganizer),
      ),
      _ActionItem(
        icon: Icons.document_scanner_rounded,
        label: 'Scanned OCR Extractor',
        shortLabel: 'Scan to Text',
        shortDescription: 'Read text from scans',
        description: 'Extract text from scanned PDFs & photo documents',
        onTap: () => context.push(AppRoutes.converter),
      ),
      _ActionItem(
        icon: Icons.assignment_outlined,
        label: 'Meeting Assistant',
        shortLabel: 'Meeting Notes',
        shortDescription: 'Minutes and action items',
        description: 'Generate minutes & action items',
        onTap: () => _showDocSelector(context, ref, docsAsync, (id) {
          context.push(AppRoutes.meetingAssistantPath(id));
        }),
      ),
    ];

    if (!isDesktopLayout(context)) {
      // General Chat is the Ask AI card.
      return _buildActionRows(context, options.skip(1).toList());
    }

    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: options.map((item) {
        return SizedBox(
          width: 320,
          child: Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: const BorderSide(color: AppColors.divider, width: 0.5),
            ),
            child: InkWell(
              onTap: item.onTap,
              borderRadius: BorderRadius.circular(20),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(item.icon, color: AppColors.accent),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.label,
                            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                          Text(
                            item.description,
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                  color: AppColors.textSecondary,
                                ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildSuggestedDocs(
    BuildContext context,
    WidgetRef ref,
    AsyncValue<List<dynamic>> docsAsync,
  ) {
    return docsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, __) => const SizedBox.shrink(),
      data: (docs) {
        if (docs.isEmpty) {
          return Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: AppColors.card,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.divider, width: 0.5),
            ),
            child: const Center(
              child: Text(
                'No documents imported yet. Please upload files from the Home page.',
                style: TextStyle(color: AppColors.textSecondary),
                textAlign: TextAlign.center,
              ),
            ),
          );
        }

        return ListView.separated(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: docs.take(4).length,
          separatorBuilder: (_, __) => const SizedBox(height: 10),
          itemBuilder: (context, index) {
            final doc = docs[index];
            final typeColor = AppColors.colorForExtension(doc.extension);

            return Card(
              child: ListTile(
                leading: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: typeColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(Icons.description_outlined, color: typeColor, size: 20),
                ),
                title: Text(
                  doc.name,
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  '${doc.extension.toUpperCase()} · ${doc.readingTime}',
                  style: const TextStyle(fontSize: 11),
                ),
                trailing: const Icon(Icons.chevron_right_rounded, size: 20),
                onTap: () {
                  context.push(AppRoutes.chatPath(doc.id));
                },
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _pickAndUploadDocument(
    BuildContext context,
    WidgetRef ref,
    Function(String id) onSelected,
  ) async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf', 'docx', 'txt', 'md'],
    );

    if (result != null && result.files.single.path != null) {
      final path = result.files.single.path!;
      final file = File(path);
      final fileName = result.files.single.name;
      final ext = result.files.single.extension ?? 'pdf';

      final textExtraction = ref.read(textExtractionServiceProvider);
      final docRepo = ref.read(documentRepositoryProvider);

      final extractionResult = await textExtraction.extractText(path, ext);
      final wordCount = extractionResult.fullText.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;
      final now = DateTime.now();

      final doc = DocumentEntity(
        id: const Uuid().v4(),
        name: fileName,
        path: path,
        extension: ext,
        size: await file.length(),
        modifiedDate: now,
        createdAt: now,
        wordCount: wordCount,
        pageCount: (wordCount / 300).ceil(),
        language: 'en',
        readingTime: '${(wordCount / 200).ceil()} min read',
      );

      await docRepo.add(doc);
      ref.invalidate(allDocumentsProvider);

      if (context.mounted) {
        onSelected(doc.id);
      }
    }
  }

  void _showDocSelector(
    BuildContext context,
    WidgetRef ref,
    AsyncValue<List<dynamic>> docsAsync,
    Function(String id) onSelected,
  ) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) {
        return Container(
          height: 480,
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Select or Upload Document', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const Divider(),
              const SizedBox(height: 8),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.accent,
                  foregroundColor: Colors.white,
                  minimumSize: const Size.fromHeight(48),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                icon: const Icon(Icons.upload_file_rounded),
                label: const Text('Upload New Document (PDF / DOCX / TXT)'),
                onPressed: () {
                  Navigator.pop(context);
                  _pickAndUploadDocument(context, ref, onSelected);
                },
              ),
              const SizedBox(height: 14),
              const Align(
                alignment: Alignment.centerLeft,
                child: Text('Or select from library:', style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: docsAsync.when(
                  loading: () => const Center(child: CircularProgressIndicator()),
                  error: (_, __) => const Center(child: Text('Error loading documents')),
                  data: (docs) {
                    if (docs.isEmpty) {
                      return const Center(child: Text('No existing documents. Click upload above!'));
                    }
                    return ListView.builder(
                      itemCount: docs.length,
                      itemBuilder: (context, index) {
                        final doc = docs[index];
                        return ListTile(
                          leading: const Icon(Icons.description_outlined, color: AppColors.accent),
                          title: Text(doc.name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
                          subtitle: Text('${doc.extension.toUpperCase()} · ${doc.readingTime}'),
                          onTap: () {
                            Navigator.pop(context);
                            onSelected(doc.id);
                          },
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ActionItem {
  final IconData icon;
  final String label;
  final String description;

  /// For the narrow phone cards; [label] is used when there is no short one.
  final String? shortLabel;
  final String shortDescription;
  final VoidCallback onTap;

  const _ActionItem({
    required this.icon,
    required this.label,
    this.shortLabel,
    required this.shortDescription,
    required this.description,
    required this.onTap,
  });
}
