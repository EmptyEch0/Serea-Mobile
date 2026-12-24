/// PDF Organizer Service for DocFusion AI.
///
/// Provides capabilities to:
/// 1. Merge multiple PDF files into one master PDF.
/// 2. Split PDF page ranges into separate files.
/// 3. Reorder PDF pages dynamically.
import 'dart:io';
import 'dart:ui';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

final pdfOrganizerServiceProvider = Provider<PdfOrganizerService>((ref) {
  return PdfOrganizerService();
});

class PdfOrganizerService {
  /// Merges multiple PDF files specified by [pdfPaths] into a single output PDF at [outputPath].
  Future<String> mergePdfs(List<String> pdfPaths, String outputPath) async {
    if (pdfPaths.isEmpty) throw Exception('No input PDF files provided for merging.');

    final outputDoc = PdfDocument();

    for (final path in pdfPaths) {
      final file = File(path);
      if (!await file.exists()) continue;

      final bytes = await file.readAsBytes();
      final inputDoc = PdfDocument(inputBytes: bytes);

      for (int i = 0; i < inputDoc.pages.count; i++) {
        _copyPage(inputDoc, i, outputDoc);
      }

      inputDoc.dispose();
    }

    final bytes = await outputDoc.save();
    outputDoc.dispose();

    await File(outputPath).writeAsBytes(bytes);
    return outputPath;
  }

  /// Splits a PDF into multiple documents based on specified [pageRanges] (1-indexed e.g. [[1, 3], [4, 6]]).
  Future<List<String>> splitPdf(
    String inputPath,
    List<List<int>> pageRanges,
    String outputDir,
  ) async {
    final file = File(inputPath);
    if (!await file.exists()) throw Exception('Source PDF file does not exist.');

    final bytes = await file.readAsBytes();
    final inputDoc = PdfDocument(inputBytes: bytes);
    final totalPages = inputDoc.pages.count;
    final List<String> createdFiles = [];

    int rangeIndex = 1;
    for (final range in pageRanges) {
      if (range.length < 2) continue;
      final startPage = range[0].clamp(1, totalPages);
      final endPage = range[1].clamp(startPage, totalPages);

      final splitDoc = PdfDocument();
      for (int p = startPage - 1; p < endPage; p++) {
        _copyPage(inputDoc, p, splitDoc);
      }

      final splitBytes = await splitDoc.save();
      splitDoc.dispose();

      final baseName = inputPath.split(Platform.pathSeparator).last.replaceAll('.pdf', '');
      final outPath = '$outputDir${Platform.pathSeparator}${baseName}_split_part$rangeIndex.pdf';
      await File(outPath).writeAsBytes(splitBytes);
      createdFiles.add(outPath);
      rangeIndex++;
    }

    inputDoc.dispose();
    return createdFiles;
  }

  /// Reorders pages in a PDF document based on [newPageOrder] (1-indexed page indices).
  Future<String> reorderPdfPages(
    String inputPath,
    List<int> newPageOrder,
    String outputPath,
  ) async {
    final file = File(inputPath);
    if (!await file.exists()) throw Exception('Source PDF file does not exist.');

    final bytes = await file.readAsBytes();
    final inputDoc = PdfDocument(inputBytes: bytes);
    final outputDoc = PdfDocument();

    for (final pageNum in newPageOrder) {
      final idx = pageNum - 1;
      if (idx >= 0 && idx < inputDoc.pages.count) {
        _copyPage(inputDoc, idx, outputDoc);
      }
    }

    final outBytes = await outputDoc.save();
    outputDoc.dispose();
    inputDoc.dispose();

    await File(outputPath).writeAsBytes(outBytes);
    return outputPath;
  }

  /// Copies page [index] of [src] into [dst] at its original size, with no
  /// margins. Default page settings (A4 + 40 pt margins) would shift and crop
  /// any non-A4 page, which is what scans usually are.
  void _copyPage(PdfDocument src, int index, PdfDocument dst) {
    final srcPage = src.pages[index];
    final size = srcPage.size;
    final section = dst.sections!.add();
    section.pageSettings.margins.all = 0;
    // Syncfusion swaps width/height to match orientation, so set it first.
    section.pageSettings.orientation = size.width > size.height
        ? PdfPageOrientation.landscape
        : PdfPageOrientation.portrait;
    section.pageSettings.size = size;
    section.pages
        .add()
        .graphics
        .drawPdfTemplate(srcPage.createTemplate(), Offset.zero, size);
  }
}
