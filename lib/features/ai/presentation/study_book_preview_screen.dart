import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import 'package:file_picker/file_picker.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/config/providers.dart';
import '../../../core/utils/responsive_utils.dart';
import '../domain/models/study_book.dart';
import '../data/services/study_book_pdf_exporter.dart';
import '../data/services/study_book_docx_exporter.dart';

class StudyBookPreviewScreen extends ConsumerStatefulWidget {
  const StudyBookPreviewScreen({super.key, required this.bookId});

  final String bookId;

  @override
  ConsumerState<StudyBookPreviewScreen> createState() => _StudyBookPreviewScreenState();
}

class _StudyBookPreviewScreenState extends ConsumerState<StudyBookPreviewScreen> {
  StudyBook? _book;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadBook();
  }

  void _loadBook() {
    final repo = ref.read(studyBookRepositoryProvider);
    final b = repo.getBook(widget.bookId);
    setState(() {
      _book = b;
      _loading = false;
    });
  }

  Future<void> _downloadPdf() async {
    if (_book == null) return;
    try {
      final file = await StudyBookPdfExporter.generatePdf(_book!);
      final savePath = await FilePicker.platform.saveFile(
        dialogTitle: 'Save Study Book PDF',
        fileName: '${_book!.title.replaceAll(' ', '_')}_v${_book!.version}.pdf',
        type: FileType.custom,
        allowedExtensions: ['pdf'],
      );
      if (savePath != null) {
        await file.copy(savePath);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Saved PDF successfully to $savePath')),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to save PDF: $e')),
        );
      }
    }
  }

  Future<void> _downloadMarkdown() async {
    if (_book == null) return;
    try {
      final savePath = await FilePicker.platform.saveFile(
        dialogTitle: 'Save Study Book Markdown',
        fileName: '${_book!.title.replaceAll(' ', '_')}_v${_book!.version}.md',
        type: FileType.custom,
        allowedExtensions: ['md'],
      );
      if (savePath != null) {
        final file = File(savePath);
        await file.writeAsString(_book!.content);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Saved Markdown successfully to $savePath')),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to save Markdown: $e')),
        );
      }
    }
  }

  Future<void> _downloadDocx() async {
    if (_book == null) return;
    try {
      final docxGenerator = ref.read(docxGeneratorServiceProvider);
      final exporter = StudyBookDocxExporter(docxGenerator);
      final file = await exporter.generateDocx(_book!);

      final savePath = await FilePicker.platform.saveFile(
        dialogTitle: 'Save Study Book DOCX',
        fileName: '${_book!.title.replaceAll(' ', '_')}_v${_book!.version}.docx',
        type: FileType.custom,
        allowedExtensions: ['docx'],
      );
      if (savePath != null) {
        await file.copy(savePath);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Saved DOCX successfully to $savePath')),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to save DOCX: $e')),
        );
      }
    }
  }

  Future<void> _printBook() async {
    if (_book == null) return;
    try {
      final file = await StudyBookPdfExporter.generatePdf(_book!);
      await Printing.layoutPdf(
        onLayout: (_) => file.readAsBytes(),
        name: _book!.title,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to print: $e')),
        );
      }
    }
  }

  Future<void> _shareBook() async {
    if (_book == null) return;
    try {
      final file = await StudyBookPdfExporter.generatePdf(_book!);
      await Share.shareXFiles(
        [XFile(file.path)],
        text: 'Check out my custom study book: ${_book!.title}',
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to share: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (_book == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('Study book not found.')),
      );
    }

    final isDesktop = isDesktopLayout(context);
    final padding = getPagePadding(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(_book!.title),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => context.pop(),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.share_outlined),
            tooltip: 'Share',
            onPressed: _shareBook,
          ),
          IconButton(
            icon: const Icon(Icons.print_outlined),
            tooltip: 'Print',
            onPressed: _printBook,
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Export actions toolbar
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              color: AppColors.secondaryBackground,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.accent,
                      foregroundColor: Colors.white,
                    ),
                    icon: const Icon(Icons.picture_as_pdf_outlined, size: 16),
                    label: const Text('PDF'),
                    onPressed: _downloadPdf,
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.description_outlined, size: 16),
                    label: const Text('DOCX'),
                    onPressed: _downloadDocx,
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.code_rounded, size: 16),
                    label: const Text('Markdown'),
                    onPressed: _downloadMarkdown,
                  ),
                ],
              ),
            ),
            const Divider(height: 1),

            // Scrollable simulated paper reading page
            Expanded(
              child: SingleChildScrollView(
                padding: EdgeInsets.symmetric(
                  horizontal: isDesktop ? padding * 2 : 16,
                  vertical: 32,
                ),
                child: Center(
                  child: Container(
                    constraints: const BoxConstraints(maxWidth: 800),
                    padding: const EdgeInsets.all(48),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(8),
                      boxShadow: const [
                        BoxShadow(
                          color: Colors.black12,
                          blurRadius: 15,
                          offset: Offset(0, 5),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Cover page look
                        Text(
                          _book!.title.toUpperCase(),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                            color: Colors.black,
                            letterSpacing: 1.2,
                          ),
                        ),
                        const SizedBox(height: 14),
                        const Center(
                          child: SizedBox(
                            width: 100,
                            child: Divider(color: Colors.black, thickness: 1.5),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          'Author: ${_book!.author}\nDifficulty: ${_book!.difficulty} • Style: ${_book!.outputStyle}\nCompiled: ${_book!.createdAt.toString().split(' ')[0]}',
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 11, color: Colors.grey, height: 1.6),
                        ),
                        const SizedBox(height: 32),
                        const Divider(color: Colors.black38),
                        const SizedBox(height: 24),

                        // ── Rendered Markdown Content ──
                        ..._buildMarkdownWidgets(_book!.content),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Parses markdown content into styled Flutter widgets for preview.
  List<Widget> _buildMarkdownWidgets(String content) {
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
        widgets.add(const SizedBox(height: 10));
        continue;
      }

      // ── H1 ──
      if (trimmed.startsWith('# ') && !trimmed.startsWith('##')) {
        final title = trimmed.substring(2).trim();
        widgets.add(Padding(
          padding: const EdgeInsets.only(top: 28, bottom: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(width: 4, height: 22, color: AppColors.accent),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      title.toUpperCase(),
                      style: const TextStyle(
                        fontSize: 18,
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
        final title = trimmed.substring(3).trim();
        widgets.add(Padding(
          padding: const EdgeInsets.only(top: 20, bottom: 8),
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
      if (trimmed.startsWith('### ')) {
        final title = trimmed.substring(4).trim();
        widgets.add(Padding(
          padding: const EdgeInsets.only(top: 14, bottom: 6),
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
      if (trimmed.startsWith('- ') || trimmed.startsWith('* ')) {
        final itemText = trimmed.substring(2).trim();
        widgets.add(Padding(
          padding: const EdgeInsets.only(left: 16, bottom: 4),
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
          padding: const EdgeInsets.only(left: 16, bottom: 4),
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
    final defaultStyle = baseStyle ?? const TextStyle(
      fontSize: 13,
      color: Colors.black87,
      height: 1.7,
      letterSpacing: 0.1,
    );

    final spans = <TextSpan>[];
    final pattern = RegExp(r'\*\*(.+?)\*\*|\*(.+?)\*|`(.+?)`|([^*`]+)');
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
