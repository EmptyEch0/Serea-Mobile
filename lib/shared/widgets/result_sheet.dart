/// The sheet shown after anything is saved: Preview · Share · Save to phone.
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/models/document_entity.dart';
import '../../core/routing/app_router.dart';
import '../../core/theme/app_colors.dart';
import 'ai_quick_prompts.dart';

const _openable = {
  '.pdf', '.txt', '.rtf', '.csv', '.docx', '.doc', '.odt', '.xlsx', '.xls',
  '.pptx', '.jpg', '.jpeg', '.png', '.webp',
};

/// [context] must stay mounted after the sheet closes (e.g. the root
/// navigator's context), since Preview pushes a route from it.
Future<void> showResultSheet(
  BuildContext context, {
  required List<DocumentEntity> docs,
  String? note,
  String? warning,
  bool allowOpen = true,
}) {
  final first = docs.first;
  final canOpen =
      allowOpen && _openable.contains(first.extension.toLowerCase());
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    backgroundColor: AppColors.card,
    builder: (sheet) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              const Icon(Icons.check_circle_rounded, color: AppColors.success),
              const SizedBox(width: 8),
              Text(
                docs.length == 1 ? 'Saved' : 'Saved ${docs.length} files',
                style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary),
              ),
            ]),
            const SizedBox(height: 6),
            Text(
              docs.map((d) => '${d.name}${d.extension}').join('\n'),
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: AppColors.textSecondary),
            ),
            if (note != null) ...[
              const SizedBox(height: 8),
              Text(note, style: const TextStyle(color: AppColors.textPrimary)),
            ],
            if (warning != null) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.warning.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(warning,
                    style: const TextStyle(color: AppColors.textPrimary)),
              ),
            ],
            if (canOpen) ...[
              const SizedBox(height: 12),
              AiQuickPrompts(
                  documentId: first.id, onTap: () => Navigator.pop(sheet)),
            ],
            const SizedBox(height: 16),
            Wrap(spacing: 8, runSpacing: 8, children: [
              if (canOpen)
                FilledButton.icon(
                  onPressed: () {
                    Navigator.pop(sheet);
                    context.push(AppRoutes.previewPath(first.id));
                  },
                  icon: const Icon(Icons.visibility_rounded),
                  label: const Text('Preview'),
                ),
              OutlinedButton.icon(
                onPressed: () =>
                    Share.shareXFiles([for (final d in docs) XFile(d.path)]),
                icon: const Icon(Icons.share_rounded),
                label: const Text('Share'),
              ),
              if (docs.length == 1)
                OutlinedButton.icon(
                  onPressed: () => saveToPhone(first),
                  icon: const Icon(Icons.download_rounded),
                  label: const Text('Save to phone'),
                ),
            ]),
          ],
        ),
      ),
    ),
  );
}

/// Lets the user pick where on the phone to save a copy.
Future<void> saveToPhone(DocumentEntity doc) async {
  await FilePicker.platform.saveFile(
    fileName: '${doc.name}${doc.extension}',
    bytes: await File(doc.path).readAsBytes(),
  );
}
