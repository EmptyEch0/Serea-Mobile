/// One-tap AI on a document: Summarize · Explain · Make questions.
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/routing/app_router.dart';
import '../../core/theme/app_colors.dart';

const summarizePrompt = 'Summarize this document in simple points.';
const explainPrompt = 'Explain this document in simple words, like a teacher.';

class AiQuickPrompts extends StatelessWidget {
  const AiQuickPrompts({super.key, required this.documentId, this.onTap});

  final String documentId;

  /// Called before navigating (e.g. to close the sheet the chips sit in).
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final router = GoRouter.of(context);
    Widget chip(IconData icon, String label, String route) => ActionChip(
          avatar: Icon(icon, size: 18, color: AppColors.accent),
          label: Text(label),
          onPressed: () {
            onTap?.call();
            router.push(route);
          },
        );
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Row(children: [
        chip(Icons.short_text_rounded, 'Summarize',
            AppRoutes.docChatPath(documentId, prompt: summarizePrompt)),
        const SizedBox(width: 8),
        chip(Icons.school_rounded, 'Explain',
            AppRoutes.docChatPath(documentId, prompt: explainPrompt)),
        const SizedBox(width: 8),
        chip(Icons.quiz_rounded, 'Make questions',
            AppRoutes.questionPaperFor(documentId)),
      ]),
    );
  }
}
