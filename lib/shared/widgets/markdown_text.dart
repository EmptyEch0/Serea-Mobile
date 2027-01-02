/// Shows the formatting the AI writes: headings, lists, **bold** and code.
library;

import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

class MarkdownText extends StatelessWidget {
  const MarkdownText(this.content, {super.key, this.dense = false});

  final String content;

  /// Tighter spacing, for a chat bubble instead of a page.
  final bool dense;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: _blocks(),
      );

  static String _plain(String heading) => heading.replaceAll('**', '').trim();

  /// Parses markdown content into styled Flutter widgets for preview.
  List<Widget> _blocks() {
    final List<Widget> widgets = [];
    final lines = content.split('\n');
    bool inCodeBlock = false;
    final codeBuffer = StringBuffer();

    for (final line in lines) {
      final trimmed = line.trim();

      // ── Code block toggle ──
      if (trimmed.startsWith('```')) {
        if (inCodeBlock) {
          // Close code block
          widgets.add(_buildPreviewCodeBlock(codeBuffer.toString()));
          codeBuffer.clear();
          inCodeBlock = false;
        } else {
          inCodeBlock = true;
        }
        continue;
      }

      if (inCodeBlock) {
        codeBuffer.writeln(line);
        continue;
      }

      // ── Empty line ──
      if (trimmed.isEmpty) {
        widgets.add(SizedBox(height: dense ? 6 : 10));
        continue;
      }

      // ── H1 ──
      if (trimmed.startsWith('# ') && !trimmed.startsWith('##')) {
        final title = _plain(trimmed.substring(2));
        widgets.add(Padding(
          padding: EdgeInsets.only(top: dense ? 8 : 28, bottom: dense ? 6 : 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(width: 4, height: 22, color: AppColors.accent),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      dense ? title : title.toUpperCase(),
                      style: TextStyle(
                        fontSize: dense ? 16 : 18,
                        fontWeight: FontWeight.bold,
                        color: Colors.black,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Container(height: 1, color: Colors.grey.shade300),
            ],
          ),
        ));
        continue;
      }

      // ── H2 ──
      if (trimmed.startsWith('## ') && !trimmed.startsWith('###')) {
        final title = _plain(trimmed.substring(3));
        widgets.add(Padding(
          padding: EdgeInsets.only(top: dense ? 8 : 20, bottom: dense ? 4 : 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: Colors.black87,
                ),
              ),
              const SizedBox(height: 3),
              Container(height: 0.5, width: 140, color: Colors.grey.shade400),
            ],
          ),
        ));
        continue;
      }

      // ── H3 ──
      if (trimmed.startsWith('###')) {
        final title = _plain(trimmed.replaceFirst(RegExp(r'^#+'), ''));
        widgets.add(Padding(
          padding: EdgeInsets.only(top: dense ? 6 : 14, bottom: dense ? 2 : 6),
          child: Text(
            title,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: Colors.grey.shade800,
            ),
          ),
        ));
        continue;
      }

      // ── Blockquote ──
      if (trimmed.startsWith('> ')) {
        final quoteText = trimmed.substring(2).trim();
        widgets.add(Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Container(
            padding: const EdgeInsets.only(left: 14, top: 10, bottom: 10, right: 14),
            decoration: BoxDecoration(
              border: Border(left: BorderSide(color: AppColors.accent, width: 3)),
              color: AppColors.accent.withValues(alpha: 0.05),
            ),
            child: _buildInlineFormattedText(
              quoteText,
              baseStyle: TextStyle(
                fontSize: 13,
                fontStyle: FontStyle.italic,
                color: Colors.grey.shade700,
                height: 1.6,
              ),
            ),
          ),
        ));
        continue;
      }

      // ── Bullet list ──
      if (trimmed.startsWith('- ') || trimmed.startsWith('* ') || trimmed.startsWith('• ')) {
        final itemText = trimmed.substring(2).trim();
        widgets.add(Padding(
          padding: EdgeInsets.only(left: dense ? 2 : 16, bottom: 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 6,
                height: 6,
                margin: const EdgeInsets.only(top: 6, right: 10),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.accent,
                ),
              ),
              Expanded(
                child: _buildInlineFormattedText(itemText),
              ),
            ],
          ),
        ));
        continue;
      }

      // ── Numbered list ──
      final numberedMatch = RegExp(r'^(\d+)\.\s+(.*)').firstMatch(trimmed);
      if (numberedMatch != null) {
        final number = numberedMatch.group(1)!;
        final itemText = numberedMatch.group(2)!;
        widgets.add(Padding(
          padding: EdgeInsets.only(left: dense ? 2 : 16, bottom: 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 22,
                child: Text(
                  '$number.',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: AppColors.accent,
                  ),
                ),
              ),
              Expanded(
                child: _buildInlineFormattedText(itemText),
              ),
            ],
          ),
        ));
        continue;
      }

      // ── Horizontal rule ──
      if (trimmed == '---' || trimmed == '***' || trimmed == '___') {
        widgets.add(Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Divider(color: Colors.grey.shade300),
        ));
        continue;
      }

      // ── Regular body text with inline formatting ──
      widgets.add(Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: _buildInlineFormattedText(trimmed),
      ));
    }

    // Handle unclosed code block
    if (inCodeBlock && codeBuffer.isNotEmpty) {
      widgets.add(_buildPreviewCodeBlock(codeBuffer.toString()));
    }

    return widgets;
  }

  /// Renders a code block in a grey container with monospace font.
  Widget _buildPreviewCodeBlock(String code) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.grey.shade100,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: Colors.grey.shade300, width: 0.5),
        ),
        child: SelectableText(
          code.trimRight(),
          style: TextStyle(
            fontSize: 11.5,
            fontFamily: 'monospace',
            color: Colors.grey.shade800,
            height: 1.5,
          ),
        ),
      ),
    );
  }

  /// Parses inline markdown (**bold**, *italic*, `code`) into a RichText widget.
  Widget _buildInlineFormattedText(String text, {TextStyle? baseStyle}) {
    final defaultStyle = baseStyle ??
        (dense
            ? const TextStyle(
                fontSize: 14, color: AppColors.textPrimary, height: 1.5)
            : const TextStyle(
                fontSize: 13,
                color: Colors.black87,
                height: 1.7,
                letterSpacing: 0.1,
              ));

    final spans = <TextSpan>[];
    // A lone * is a times sign, not formatting.
    final pattern = RegExp(r'\*\*(.+?)\*\*|\*(?![\s*])([^*]+?)(?<!\s)\*|`(.+?)`|([^*`]+|[*`])');
    final matches = pattern.allMatches(text);

    if (matches.isEmpty) {
      return SelectableText(text, style: defaultStyle);
    }

    for (final match in matches) {
      if (match.group(1) != null) {
        // **bold**
        spans.add(TextSpan(
          text: match.group(1)!,
          style: defaultStyle.copyWith(fontWeight: FontWeight.bold),
        ));
      } else if (match.group(2) != null) {
        // *italic*
        spans.add(TextSpan(
          text: match.group(2)!,
          style: defaultStyle.copyWith(fontStyle: FontStyle.italic),
        ));
      } else if (match.group(3) != null) {
        // `code`
        spans.add(TextSpan(
          text: ' ${match.group(3)!} ',
          style: defaultStyle.copyWith(
            fontFamily: 'monospace',
            fontSize: (defaultStyle.fontSize ?? 13) - 1,
            backgroundColor: Colors.grey.shade200,
            color: Colors.grey.shade800,
          ),
        ));
      } else if (match.group(4) != null) {
        // plain text
        spans.add(TextSpan(
          text: match.group(4)!,
          style: defaultStyle,
        ));
      }
    }

    return SelectableText.rich(
      TextSpan(children: spans),
    );
  }
}
