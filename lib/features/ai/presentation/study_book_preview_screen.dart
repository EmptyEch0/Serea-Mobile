import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import 'package:file_picker/file_picker.dart';

import '../../../shared/widgets/markdown_text.dart';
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
                        MarkdownText(_book!.content),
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
}
