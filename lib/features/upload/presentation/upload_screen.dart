/// Upload screen — file picker + drag-and-drop zone.
///
/// After upload, shows extracted metadata in beautiful cards.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:file_picker/file_picker.dart';
import 'package:go_router/go_router.dart';
import 'package:desktop_drop/desktop_drop.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/models/document_entity.dart';
import '../../../core/routing/app_router.dart';
import '../../../core/utils/file_utils.dart';
import '../../../core/utils/responsive_utils.dart';
import '../../../shared/widgets/info_card.dart';
import '../../../shared/widgets/primary_button.dart';
import '../../home/providers/home_providers.dart';

class UploadScreen extends ConsumerStatefulWidget {
  const UploadScreen({super.key});

  @override
  ConsumerState<UploadScreen> createState() => _UploadScreenState();
}

class _UploadScreenState extends ConsumerState<UploadScreen> {
  bool _isDragging = false;
  bool _isProcessing = false;
  final List<DocumentEntity> _imported = [];

  Future<void> _pickFiles() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: AppConstants.supportedExtensions,
      allowMultiple: true,
    );
    if (result == null) return;
    await _processFiles(result.files
        .where((f) => f.path != null)
        .map((f) => File(f.path!))
        .toList());
  }

  Future<void> _processFiles(List<File> files) async {
    setState(() => _isProcessing = true);
    for (final file in files) {
      if (!FileUtils.isSupportedFile(file.path)) continue;
      try {
        final doc = await ref
            .read(documentOperationsProvider.notifier)
            .importDocument(file);
        setState(() => _imported.add(doc));
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Failed to import: ${file.path}')),
          );
        }
      }
    }
    setState(() => _isProcessing = false);
  }

  @override
  Widget build(BuildContext context) {
    final padding = getPagePadding(context);

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.close_rounded),
          onPressed: () => context.pop(),
        ),
        title: const Text('Upload Documents'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.all(padding),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ── Drop Zone ─────────────────────────────────────
              DropTarget(
                onDragEntered: (_) => setState(() => _isDragging = true),
                onDragExited: (_) => setState(() => _isDragging = false),
                onDragDone: (details) {
                  setState(() => _isDragging = false);
                  final files = details.files.map((f) => File(f.path)).toList();
                  _processFiles(files);
                },
                child: AnimatedContainer(
                  duration: AppConstants.animNormal,
                  curve: Curves.easeOutCubic,
                  height: 240,
                  decoration: BoxDecoration(
                    color: _isDragging
                        ? AppColors.accent.withValues(alpha: 0.05)
                        : AppColors.surface.withValues(alpha: 0.5),
                    borderRadius:
                        BorderRadius.circular(AppConstants.radiusLG),
                    border: Border.all(
                      color: _isDragging
                          ? AppColors.accent
                          : AppColors.divider,
                      width: _isDragging ? 2 : 1,
                    ),
                  ),
                  child: InkWell(
                    onTap: _isProcessing ? null : _pickFiles,
                    borderRadius:
                        BorderRadius.circular(AppConstants.radiusLG),
                    child: Center(
                      child: _isProcessing
                          ? Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const SizedBox(
                                  width: 32,
                                  height: 32,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.5,
                                  ),
                                ),
                                const SizedBox(height: 16),
                                Text(
                                  'Processing documents...',
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodyMedium
                                      ?.copyWith(
                                        color: AppColors.textSecondary,
                                      ),
                                ),
                              ],
                            )
                          : Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                AnimatedContainer(
                                  duration: AppConstants.animFast,
                                  width: 64,
                                  height: 64,
                                  decoration: BoxDecoration(
                                    color: _isDragging
                                        ? AppColors.accent
                                            .withValues(alpha: 0.1)
                                        : AppColors.surface,
                                    borderRadius:
                                        BorderRadius.circular(20),
                                  ),
                                  child: Icon(
                                    _isDragging
                                        ? Icons.file_download_outlined
                                        : Icons.cloud_upload_outlined,
                                    size: 32,
                                    color: _isDragging
                                        ? AppColors.accent
                                        : AppColors.iconSecondary,
                                  ),
                                ),
                                const SizedBox(height: 16),
                                Text(
                                  _isDragging
                                      ? 'Drop files here'
                                      : isDesktopLayout(context)
                                          ? 'Drag & drop files here'
                                          : 'Tap to choose files',
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleSmall
                                      ?.copyWith(
                                        fontWeight: FontWeight.w600,
                                        color: _isDragging
                                            ? AppColors.accent
                                            : AppColors.textPrimary,
                                      ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  isDesktopLayout(context)
                                      ? 'or tap to browse • PDF, DOCX, TXT, RTF, ODT'
                                      : 'PDF, DOCX, TXT, RTF, ODT',
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodySmall
                                      ?.copyWith(
                                        color: AppColors.textTertiary,
                                      ),
                                ),
                              ],
                            ),
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 32),

              // ── Imported Documents ─────────────────────────────
              if (_imported.isNotEmpty) ...[
                Text(
                  'Imported Documents',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                ),
                const SizedBox(height: 16),
                ..._imported.map((doc) => _ImportedDocCard(
                      document: doc,
                      onPreview: () {
                        context.push(AppRoutes.previewPath(doc.id));
                      },
                    )),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Card showing extracted metadata for an imported document.
class _ImportedDocCard extends StatelessWidget {
  const _ImportedDocCard({
    required this.document,
    this.onPreview,
  });

  final DocumentEntity document;
  final VoidCallback? onPreview;

  @override
  Widget build(BuildContext context) {
    final typeColor = AppColors.colorForExtension(document.extension);

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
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
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: typeColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.description_outlined,
                  color: typeColor,
                  size: 22,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      document.name,
                      style:
                          Theme.of(context).textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      document.extension
                              .replaceFirst('.', '')
                              .toUpperCase() +
                          ' • Imported just now',
                      style:
                          Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: AppColors.textTertiary,
                              ),
                    ),
                  ],
                ),
              ),
              TextButton.icon(
                onPressed: onPreview,
                icon: const Icon(Icons.visibility_outlined, size: 18),
                label: const Text('Preview'),
              ),
            ],
          ),

          const SizedBox(height: 16),

          // Metadata grid
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              _MetaChip(
                icon: Icons.straighten_outlined,
                label: FileUtils.formatFileSize(document.size),
              ),
              _MetaChip(
                icon: Icons.auto_stories_outlined,
                label: '${document.pageCount} pages',
              ),
              _MetaChip(
                icon: Icons.schedule_outlined,
                label: document.readingTime.isEmpty
                    ? 'N/A'
                    : document.readingTime,
              ),
              _MetaChip(
                icon: Icons.language_outlined,
                label: document.language,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MetaChip extends StatelessWidget {
  const _MetaChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: AppColors.iconSecondary),
          const SizedBox(width: 6),
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: AppColors.textSecondary,
                  fontWeight: FontWeight.w500,
                ),
          ),
        ],
      ),
    );
  }
}
