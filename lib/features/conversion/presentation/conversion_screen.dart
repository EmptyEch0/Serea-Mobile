import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/config/providers.dart';
import '../../../core/services/docx_to_pdf_service.dart';

class ConversionScreen extends ConsumerStatefulWidget {
  const ConversionScreen({super.key});

  @override
  ConsumerState<ConversionScreen> createState() => _ConversionScreenState();
}

class _ConversionScreenState extends ConsumerState<ConversionScreen>
    with SingleTickerProviderStateMixin {
  File? _selectedFile;
  String _fileName = '';
  String _fileSizeString = '';
  String _fileExtension = '';

  String _targetFormat = 'PDF'; // Default target format
  bool _isConverting = false;

  // ── Preview state ──
  String? _previewText;
  String? _previewTitle;
  Uint8List? _convertedPdfBytes;
  DocxConversionResult? _conversionResult;
  bool _showPreview = false;
  int _currentPage = 1;
  int _totalPages = 1;

  late AnimationController _previewAnimController;
  late Animation<double> _previewAnim;
  PdfViewerController? _pdfViewerController;

  final List<String> _formats = ['PDF', 'DOCX', 'TXT', 'JSON', 'CSV'];
  final ScrollController _previewScrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _pdfViewerController = PdfViewerController();
    _previewAnimController = AnimationController(
      vsync: this,
      duration: AppConstants.animNormal,
    );
    _previewAnim = CurvedAnimation(
      parent: _previewAnimController,
      curve: Curves.easeOutCubic,
    );
  }

  @override
  void dispose() {
    _previewAnimController.dispose();
    _previewScrollController.dispose();
    super.dispose();
  }

  List<File> _selectedFiles = [];

  Future<void> _pickFile() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'docx', 'txt', 'xlsx', 'xls', 'csv'],
        allowMultiple: true,
      );

      if (result != null && result.files.isNotEmpty && result.files.first.path != null) {
        final firstPath = result.files.first.path!;
        final file = File(firstPath);
        final bytes = await file.length();

        final files = result.files
            .where((f) => f.path != null)
            .map((f) => File(f.path!))
            .toList();

        setState(() {
          _selectedFiles = files;
          _selectedFile = file;
          _fileName = files.length > 1
              ? '${result.files.first.name} (+${files.length - 1} more)'
              : result.files.first.name;
          _fileExtension = '.${result.files.first.extension ?? ''}';
          _fileSizeString = _formatBytes(bytes);
          _showPreview = false;
          _previewText = null;
          _previewAnimController.reset();
        });
      }
    } catch (e) {
      _showSnackBar('Error picking file: $e', isError: true);
    }
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  /// Determines if target format produces text-based preview output.
  bool get _isTextPreviewFormat =>
      _targetFormat == 'TXT' ||
      _targetFormat == 'JSON' ||
      _targetFormat == 'CSV';

  // Stores converted DOCX bytes when converting PDF→DOCX
  Uint8List? _convertedDocxBytes;

  Future<void> _convert() async {
    if (_selectedFile == null) return;

    setState(() {
      _isConverting = true;
      _convertedPdfBytes = null;
      _convertedDocxBytes = null;
      _conversionResult = null;
      _previewText = null;
    });

    try {
      final extractor = ref.read(textExtractionServiceProvider);
      final result = await extractor.extractText(
        _selectedFile!.path,
        _fileExtension,
      );

      if (result.isEmpty) {
        throw Exception(
            'No readable text could be extracted from this document.');
      }

      final text = result.fullText;
      final targetExt = _targetFormat.toLowerCase();

      // 1. Generate text preview content for text formats
      String? outputContent;
      switch (_targetFormat) {
        case 'TXT':
          outputContent = text;
          break;
        case 'JSON':
          final lines =
              text.split('\n').where((l) => l.trim().isNotEmpty).toList();
          final paragraphs =
              text.split('\n\n').where((p) => p.trim().isNotEmpty).toList();
          final List<dynamic> rowsData = [];
          final bool isTabular =
              lines.any((l) => l.contains('|') || l.contains('\t'));

          if (isTabular && lines.isNotEmpty) {
            List<String> headers = lines.first
                .split(RegExp(r'\||\t'))
                .map((c) => c.trim())
                .where((c) => c.isNotEmpty)
                .toList();
            if (headers.isEmpty) headers = ['Col1', 'Col2', 'Col3'];

            for (int i = 1; i < lines.length; i++) {
              final cells = lines[i]
                  .split(RegExp(r'\||\t'))
                  .map((c) => c.trim())
                  .toList();
              final Map<String, String> rowObj = {};
              for (int j = 0; j < cells.length; j++) {
                final key =
                    j < headers.length ? headers[j] : 'Col${j + 1}';
                rowObj[key] = cells[j];
              }
              if (rowObj.isNotEmpty) rowsData.add(rowObj);
            }
          }

          final Map<String, dynamic> jsonStructure = {
            'documentName': _fileName,
            'sourceType': _fileExtension.replaceAll('.', '').toUpperCase(),
            'convertedAt': DateTime.now().toIso8601String(),
            'characterCount': text.length,
            'paragraphsCount': paragraphs.length,
            if (rowsData.isNotEmpty) 'rows': rowsData,
            'content': text,
            'paragraphs': paragraphs,
          };
          outputContent =
              const JsonEncoder.withIndent('  ').convert(jsonStructure);
          break;
        case 'CSV':
          final lines =
              text.split('\n').where((l) => l.trim().isNotEmpty).toList();
          final csvBuffer = StringBuffer();
          final bool isTabular =
              lines.any((l) => l.contains('|') || l.contains('\t'));

          if (isTabular) {
            for (final line in lines) {
              final cells = line
                  .split(RegExp(r'\||\t'))
                  .map((c) => c.trim())
                  .toList();
              final escapedCells = cells
                  .map((c) => '"${c.replaceAll('"', '""')}"')
                  .join(',');
              csvBuffer.writeln(escapedCells);
            }
          } else {
            final paragraphs = text
                .split('\n\n')
                .where((p) => p.trim().isNotEmpty)
                .toList();
            csvBuffer.writeln('"Index","Paragraph Content"');
            for (int i = 0; i < paragraphs.length; i++) {
              final cleanText = paragraphs[i]
                  .replaceAll('"', '""')
                  .replaceAll('\n', ' ');
              csvBuffer.writeln('"${i + 1}","$cleanText"');
            }
          }
          outputContent = csvBuffer.toString();
          break;
      }

      // 2. Generate high-fidelity output bytes
      Uint8List? pdfBytes;
      Uint8List? docxBytes;
      DocxConversionResult? verificationResult;

      if (_fileExtension.toLowerCase().contains('doc')) {
        // DOCX source → generate PDF preview
        final parser = ref.read(docxParserServiceProvider);
        final pdfConverter = ref.read(docxToPdfServiceProvider);
        final bytes = await _selectedFile!.readAsBytes();
        final docxDoc = await parser.parseDocxBytes(bytes);
        verificationResult = await pdfConverter.generatePdfWithVerification(docxDoc);
        pdfBytes = verificationResult.pdfBytes;
      } else if (_fileExtension.toLowerCase() == '.pdf') {
        pdfBytes = await _selectedFile!.readAsBytes();

        // PDF→DOCX: use structured PdfToDocxService for high-fidelity conversion
        if (_targetFormat == 'DOCX') {
          final pdfToDocx = ref.read(pdfToDocxServiceProvider);
          docxBytes = await pdfToDocx.convertPdfToDocx(pdfBytes);
        }
      }

      setState(() {
        _convertedPdfBytes = pdfBytes;
        _convertedDocxBytes = docxBytes;
        _conversionResult = verificationResult;
        _previewText = outputContent;
        _previewTitle = '${_fileName.split('.').first}_converted.$targetExt';
        _showPreview = true;
        _currentPage = 1;
        _totalPages = verificationResult?.pdfPageCount ?? 1;
        _isConverting = false;
      });

      _previewAnimController.forward();
      _showSnackBar(
          'Converted successfully! Scroll down to preview all pages.');
    } catch (e) {
      _showSnackBar('Error during conversion: $e', isError: true);
    } finally {
      setState(() {
        _isConverting = false;
      });
    }
  }

  /// Downloads the generated PDF or document to disk.
  Future<void> _downloadConvertedPdf() async {
    if (_convertedPdfBytes == null) return;

    final targetExt = _targetFormat.toLowerCase();
    final outputFileName =
        '${_fileName.split('.').first}_converted.$targetExt';

    final savePath = await FilePicker.platform.saveFile(
      dialogTitle: 'Save Converted File',
      fileName: outputFileName,
      type: FileType.custom,
      allowedExtensions: [targetExt],
    );

    if (savePath == null) return;

    await File(savePath).writeAsBytes(_convertedPdfBytes!);
    _showSnackBar('Saved to $savePath');
  }

  /// Saves the text preview content to a file.
  Future<void> _savePreviewContent() async {
    if (_previewText == null) return;

    final targetExt = _targetFormat.toLowerCase();
    final outputFileName =
        '${_fileName.split('.').first}_converted.$targetExt';

    final savePath = await FilePicker.platform.saveFile(
      dialogTitle: 'Save Converted File',
      fileName: outputFileName,
      type: FileType.custom,
      allowedExtensions: [targetExt],
    );

    if (savePath == null) return;

    await File(savePath).writeAsString(_previewText!);
    _showSnackBar('Saved to $savePath');
  }

  /// Saves the preview content as a proper DOCX file.
  Future<void> _savePreviewAsDocx() async {
    final outputFileName =
        '${_fileName.split('.').first}_converted.docx';

    final savePath = await FilePicker.platform.saveFile(
      dialogTitle: 'Save As DOCX',
      fileName: outputFileName,
      type: FileType.custom,
      allowedExtensions: ['docx'],
    );

    if (savePath == null) return;

    // Use pre-generated structured DOCX bytes if available (PDF→DOCX path)
    if (_convertedDocxBytes != null) {
      await File(savePath).writeAsBytes(_convertedDocxBytes!);
      _showSnackBar('Saved as DOCX to $savePath');
      return;
    }

    // Fallback: generate DOCX from text using DocxGeneratorService
    if (_previewText != null) {
      final docxGenerator = ref.read(docxGeneratorServiceProvider);
      await docxGenerator.generateDocx(
        text: _previewText!,
        outputPath: savePath,
        title: _fileName.split('.').first,
      );
      _showSnackBar('Saved as DOCX to $savePath');
    }
  }

  /// Copies the preview content to clipboard.
  void _copyPreviewToClipboard() {
    if (_previewText == null) return;
    Clipboard.setData(ClipboardData(text: _previewText!));
    _showSnackBar('Copied to clipboard!');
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

    return Scaffold(
      appBar: AppBar(
        title: const Text('Document Converter'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ── Header Title ──
              Text(
                'Convert offline documents easily',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Upload a file and select your target format. Conversions are processed 100% locally on your device.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 32),

              // ── Selection Container ──
              GestureDetector(
                onTap: _pickFile,
                child: Container(
                  height: 180,
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius:
                        BorderRadius.circular(AppConstants.radiusLG),
                    border: Border.all(
                      color: AppColors.divider.withValues(alpha: 0.5),
                      width: 1,
                    ),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        _selectedFile == null
                            ? Icons.upload_file_rounded
                            : Icons.check_circle_outline_rounded,
                        size: 48,
                        color: _selectedFile == null
                            ? AppColors.accent
                            : AppColors.success,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        _selectedFile == null
                            ? 'Click to browse a document'
                            : 'Document Picked Successfully!',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Supports PDF, DOCX, TXT, XLSX, XLS, CSV',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.textTertiary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),

              // ── Selected File Metadata ──
              if (_selectedFile != null) ...[
                Card(
                  color: AppColors.secondaryBackground,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius:
                        BorderRadius.circular(AppConstants.radiusMD),
                    side: BorderSide(
                      color: AppColors.divider.withValues(alpha: 0.3),
                      width: 0.5,
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Row(
                      children: [
                        const Icon(Icons.insert_drive_file_outlined,
                            color: AppColors.accent),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _fileName,
                                style:
                                    theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Size: $_fileSizeString  •  Type: ${_fileExtension.toUpperCase()}',
                                style:
                                    theme.textTheme.bodySmall?.copyWith(
                                  color: AppColors.textTertiary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 28),

                // ── Configuration Section ──
                Text(
                  'Conversion Settings',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 16),

                // Target Format Selector
                DropdownButtonFormField<String>(
                  initialValue: _targetFormat,
                  decoration: const InputDecoration(
                    labelText: 'Target Format',
                    prefixIcon: Icon(Icons.compare_arrows_rounded),
                  ),
                  items: _formats.map((f) {
                    return DropdownMenuItem(
                      value: f,
                      child: Text(f),
                    );
                  }).toList(),
                  onChanged: (val) {
                    if (val != null) {
                      setState(() {
                        _targetFormat = val;
                        _showPreview = false;
                        _previewText = null;
                        _previewAnimController.reset();
                      });
                    }
                  },
                ),
                const SizedBox(height: 32),

                // ── Action Button ──
                ElevatedButton(
                  onPressed: _isConverting ? null : _convert,
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    backgroundColor: AppColors.accent,
                    foregroundColor: AppColors.textOnAccent,
                    shape: RoundedRectangleBorder(
                      borderRadius:
                          BorderRadius.circular(AppConstants.radiusMD),
                    ),
                  ),
                  child: _isConverting
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          'Convert & Preview As $_targetFormat',
                          style: const TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 16),
                        ),
                ),
              ],

              // ── In-Screen PDF or Text Preview Panel ──
              if (_showPreview) ...[
                const SizedBox(height: 32),
                SizeTransition(
                  sizeFactor: _previewAnim,
                  axisAlignment: -1.0,
                  child: _convertedPdfBytes != null
                      ? _buildPdfPreviewPanel(theme)
                      : _buildPreviewPanel(theme),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// Builds the smooth Apple-style PDF preview panel with vertical scrollable pages and download bar.
  Widget _buildPdfPreviewPanel(ThemeData theme) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(AppConstants.radiusLG),
        border: Border.all(
          color: AppColors.divider.withValues(alpha: 0.5),
          width: 1,
        ),
        boxShadow: const [
          BoxShadow(
            color: AppColors.shadowLight,
            blurRadius: 16,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── Apple-Style Header Bar ──
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(AppConstants.radiusLG),
                topRight: Radius.circular(AppConstants.radiusLG),
              ),
              border: Border(
                bottom: BorderSide(
                  color: AppColors.divider.withValues(alpha: 0.5),
                ),
              ),
            ),
            child: Row(
              children: [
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
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _previewTitle ?? 'Converted Document.pdf',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: AppColors.textPrimary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _conversionResult != null
                            ? '${_conversionResult!.pdfPageCount} Pages (100% Match) • ${_conversionResult!.docxWordCount} Words'
                            : 'All pages rendered smoothly',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.success,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                // Page Number Indicator
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: AppColors.card,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                        color: AppColors.divider.withValues(alpha: 0.6)),
                  ),
                  child: Text(
                    'Page $_currentPage of ${_conversionResult?.pdfPageCount ?? _totalPages}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // ── Scrollable PDF Page View ──
          Container(
            height: 540,
            color: const Color(0xFFF2F2F7),
            child: PdfViewer.data(
              _convertedPdfBytes!,
              sourceName: _fileName,
              controller: _pdfViewerController,
              params: PdfViewerParams(
                margin: 16,
                maxScale: 3.0,
                minScale: 0.5,
                onPageChanged: (pageNumber) {
                  if (pageNumber != null) {
                    setState(() {
                      _currentPage = pageNumber;
                    });
                  }
                },
              ),
            ),
          ),

          // ── Apple-Style Download Action Bar ──
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: const BorderRadius.only(
                bottomLeft: Radius.circular(AppConstants.radiusLG),
                bottomRight: Radius.circular(AppConstants.radiusLG),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                OutlinedButton.icon(
                  onPressed: _copyPreviewToClipboard,
                  icon: const Icon(Icons.copy_rounded, size: 16),
                  label: const Text('Copy Text'),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
                ElevatedButton.icon(
                  onPressed: _downloadConvertedPdf,
                  icon: const Icon(Icons.download_rounded, size: 18),
                  label: Text(
                    'Save / Download $_targetFormat',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.accent,
                    foregroundColor: AppColors.textOnAccent,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 22, vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    elevation: 2,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Builds the text preview panel with copy, download, and save buttons.
  Widget _buildPreviewPanel(ThemeData theme) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(AppConstants.radiusLG),
        border: Border.all(
          color: AppColors.divider.withValues(alpha: 0.5),
          width: 1,
        ),
        boxShadow: const [
          BoxShadow(
            color: AppColors.shadowLight,
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── Preview Header ──
          Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(AppConstants.radiusLG),
                topRight: Radius.circular(AppConstants.radiusLG),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  _targetFormat == 'JSON'
                      ? Icons.data_object_rounded
                      : _targetFormat == 'CSV'
                          ? Icons.table_chart_rounded
                          : Icons.text_snippet_rounded,
                  color: AppColors.accent,
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _previewTitle ?? 'Converted Output',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Text(
                  '${_previewText!.length} chars',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.textTertiary,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),

          // ── Preview Content ──
          Container(
            constraints: const BoxConstraints(maxHeight: 360),
            child: Scrollbar(
              controller: _previewScrollController,
              thumbVisibility: true,
              child: SingleChildScrollView(
                controller: _previewScrollController,
                padding: const EdgeInsets.all(16),
                child: SelectableText(
                  _previewText!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontFamily: 'monospace',
                    fontSize: 12,
                    height: 1.6,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            ),
          ),

          // ── Action Buttons ──
          Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: AppColors.surface.withValues(alpha: 0.5),
              borderRadius: const BorderRadius.only(
                bottomLeft: Radius.circular(AppConstants.radiusLG),
                bottomRight: Radius.circular(AppConstants.radiusLG),
              ),
            ),
            child: Wrap(
              spacing: 10,
              runSpacing: 10,
              alignment: WrapAlignment.center,
              children: [
                // Copy to Clipboard
                _PreviewActionButton(
                  icon: Icons.copy_rounded,
                  label: _targetFormat == 'CSV'
                      ? 'Copy CSV'
                      : (_targetFormat == 'JSON' ? 'Copy JSON' : 'Copy Text'),
                  onPressed: _copyPreviewToClipboard,
                ),
                // Save as original format
                _PreviewActionButton(
                  icon: Icons.save_alt_rounded,
                  label: 'Save as $_targetFormat',
                  onPressed: _savePreviewContent,
                  isPrimary: true,
                ),
                // Download as DOCX
                _PreviewActionButton(
                  icon: Icons.description_outlined,
                  label: 'Save as DOCX',
                  onPressed: _savePreviewAsDocx,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Styled action button for the preview panel.
class _PreviewActionButton extends StatelessWidget {
  const _PreviewActionButton({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.isPrimary = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final bool isPrimary;

  @override
  Widget build(BuildContext context) {
    if (isPrimary) {
      return ElevatedButton.icon(
        onPressed: onPressed,
        icon: Icon(icon, size: 16),
        label: Text(label, style: const TextStyle(fontSize: 13)),
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.accent,
          foregroundColor: AppColors.textOnAccent,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      );
    }

    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: Icon(icon, size: 16),
      label: Text(label, style: const TextStyle(fontSize: 13)),
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.textPrimary,
        side: BorderSide(
          color: AppColors.divider.withValues(alpha: 0.6),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
        ),
      ),
    );
  }
}
