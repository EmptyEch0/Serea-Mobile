/// Smart rename dialog with validation and placeholder for AI suggestions.
import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/file_utils.dart';
import 'animated_dialog.dart';

/// Shows the rename dialog and returns the new name, or null if cancelled.
Future<String?> showRenameDialog({
  required BuildContext context,
  required String currentName,
  String? extension,
}) async {
  return showAnimatedDialog<String>(
    context: context,
    builder: (context) => _RenameDialog(
      currentName: currentName,
      extension: extension,
    ),
  );
}

class _RenameDialog extends StatefulWidget {
  const _RenameDialog({
    required this.currentName,
    this.extension,
  });

  final String currentName;
  final String? extension;

  @override
  State<_RenameDialog> createState() => _RenameDialogState();
}

class _RenameDialogState extends State<_RenameDialog> {
  late TextEditingController _controller;
  String? _errorText;

  // Placeholder for future AI rename suggestions
  final List<String> _suggestions = [];

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.currentName);
    _controller.selection = TextSelection(
      baseOffset: 0,
      extentOffset: widget.currentName.length,
    );

    // Phase 2: AI-generated suggestions will populate this list
    _generateSuggestions();
  }

  void _generateSuggestions() {
    // Placeholder: generate simple suggestions based on current name
    final base = widget.currentName;
    _suggestions.addAll([
      '${base}_v2',
      '${base}_final',
      '${base}_reviewed',
    ]);
  }

  void _validate() {
    setState(() {
      _errorText = FileUtils.validateFileName(_controller.text);
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return StyledDialog(
      title: 'Rename Document',
      icon: Icons.edit_outlined,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Name input
          TextField(
            controller: _controller,
            autofocus: true,
            onChanged: (_) => _validate(),
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              labelText: 'Document Name',
              errorText: _errorText,
              suffixText: widget.extension,
              suffixStyle: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.textTertiary,
                  ),
            ),
          ),

          const SizedBox(height: 16),

          // Suggestions
          if (_suggestions.isNotEmpty) ...[
            Text(
              'Suggestions',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: AppColors.textTertiary,
                    fontWeight: FontWeight.w600,
                  ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _suggestions.map((s) {
                return ActionChip(
                  label: Text(s),
                  onPressed: () {
                    _controller.text = s;
                    _validate();
                  },
                );
              }).toList(),
            ),
          ],

          // Phase 2 AI hook indicator
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.auto_awesome_outlined,
                  size: 16,
                  color: AppColors.secondaryAccent,
                ),
                const SizedBox(width: 8),
                Text(
                  'AI Smart Rename — coming soon',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: AppColors.textTertiary,
                      ),
                ),
              ],
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _errorText == null ? _submit : null,
          child: const Text('Rename'),
        ),
      ],
    );
  }

  void _submit() {
    _validate();
    if (_errorText == null && _controller.text.trim().isNotEmpty) {
      Navigator.of(context).pop(_controller.text.trim());
    }
  }
}
