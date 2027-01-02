/// Centralized text extraction service for DocFusion AI.
///
/// Uses Syncfusion Flutter PDF for accurate PDF text extraction,
/// docx_to_text for DOCX files, and direct read for plain text.
/// Replaces the broken regex-based extraction used previously.
import 'dart:io';
import 'dart:isolate';
import 'package:syncfusion_flutter_pdf/pdf.dart';
import 'package:serea/core/utils/docx_to_text_util.dart';
import 'package:excel_plus/excel_plus.dart' hide Border;
import 'package:csv/csv.dart';

import 'docx_parser_service.dart';
import 'ocr_service.dart';
import '../models/extracted_document_layout.dart';
import '../../features/cache/data/services/cache_services.dart';
import '../../features/cache/data/cache_manager.dart';

/// Structured result from text extraction containing full text,
/// per-page breakdown, and structured layout details.
class ExtractionResult {
  final String fullText;
  final List<PageText> pages;
  final int totalPages;
  final ExtractedDocumentLayout layout;

  const ExtractionResult({
    required this.fullText,
    required this.pages,
    required this.totalPages,
    required this.layout,
  });

  /// Returns true if no meaningful text was extracted.
  bool get isEmpty => fullText.trim().isEmpty;
}

/// Text content for a single page.
class PageText {
  final int pageNumber;
  final String text;

  const PageText({required this.pageNumber, required this.text});
}

class TextExtractionService {
  final DocxParserService _docxParser;
  final OcrService? _ocrService;

  TextExtractionService({DocxParserService? docxParser, OcrService? ocrService})
      : _docxParser = docxParser ?? DocxParserService(),
        _ocrService = ocrService;

  /// Extracts text from the file at [filePath] based on its [fileExtension].
  ///
  /// For PDFs, uses Syncfusion to extract text page-by-page for accurate results.
  /// For DOCX, uses the docx_to_text package.
  /// For TXT/RTF, reads directly as a string.
  /// For XLSX/XLS/CSV, uses excel & csv parsers.
  Future<ExtractionResult> extractText(String filePath, String fileExtension) async {
    final file = File(filePath);
    if (!await file.exists()) {
      return const ExtractionResult(
        fullText: '',
        pages: [],
        totalPages: 0,
        layout: ExtractedDocumentLayout(elements: []),
      );
    }

    try {
      // Callers pass both 'pdf' and '.pdf'; normalize once for every branch.
      final lower = fileExtension.toLowerCase();
      final extLower = lower.startsWith('.') ? lower : '.$lower';

      if (extLower == '.pdf') {
        final pdfResult = await _pdfInBackground(filePath);
        if (pdfResult.isEmpty) {
          final ocrService = _ocrService ?? OcrService(OCRCacheService(CacheManager(null)));
          final ocrText = await ocrService.performPdfScannedOcr(file);
          final layout = buildBasicLayout(ocrText);
          return ExtractionResult(
            fullText: ocrText,
            pages: [PageText(pageNumber: 1, text: ocrText)],
            totalPages: pdfResult.totalPages > 0 ? pdfResult.totalPages : 1,
            layout: layout,
          );
        }
        return pdfResult;
      } else if (['.png', '.jpg', '.jpeg', '.webp', '.bmp'].contains(extLower)) {
        final ocrService = _ocrService ?? OcrService(OCRCacheService(CacheManager(null)));
        final ocrText = await ocrService.extractTextFromImage(file);
        final layout = buildBasicLayout(ocrText);
        return ExtractionResult(
          fullText: ocrText,
          pages: [PageText(pageNumber: 1, text: ocrText)],
          totalPages: 1,
          layout: layout,
        );
      } else if (extLower == '.docx' || extLower == '.doc') {
        return await _docxInBackground(filePath);
      } else if (extLower == '.xlsx' || extLower == '.xls') {
        return await _extractFromExcel(file);
      } else if (extLower == '.csv') {
        return await _extractFromCsv(file);
      } else if (extLower == '.txt') {
        return await _extractFromTxt(file);
      } else if (extLower == '.rtf') {
        return await _extractFromRtf(file);
      } else if (extLower == '.odt') {
        return await _extractFromOdt(file);
      } else {
        // Fallback: try reading as text
        final content = await file.readAsString();
        final layout = buildBasicLayout(content);
        return ExtractionResult(
          fullText: content,
          pages: [PageText(pageNumber: 1, text: content)],
          totalPages: 1,
          layout: layout,
        );
      }
    } catch (e) {
      return ExtractionResult(
        fullText: 'Error extracting text: $e',
        pages: [],
        totalPages: 0,
        layout: const ExtractedDocumentLayout(elements: []),
      );
    }
  }

  // Reading a long document takes seconds on a phone. On the UI isolate that
  // froze the app until Android offered to close it. Static, so the isolate
  // gets only the path and not this service's caches.
  static Future<ExtractionResult> _pdfInBackground(String path) =>
      Isolate.run(() => TextExtractionService()._extractFromPdf(File(path)));
  static Future<ExtractionResult> _docxInBackground(String path) =>
      Isolate.run(() => TextExtractionService()._extractFromDocx(File(path)));

  /// Regex to match actual page number footers like "Page 2 of 26" or "page 1 of 10".
  static final _pageNumberRegex = RegExp(
    r'^page\s+\d+\s+of\s+\d+$',
    caseSensitive: false,
  );

  /// Extracts text and visual layout elements from a PDF using Syncfusion.
  Future<ExtractionResult> _extractFromPdf(File file) async {
    final bytes = await file.readAsBytes();
    final document = PdfDocument(inputBytes: bytes);

    final List<PageText> pages = [];
    final List<ExtractedElement> elements = [];
    final fullTextBuffer = StringBuffer();

    // Get page dimensions for accurate center detection
    final pageWidth = document.pages.count > 0
        ? document.pages[0].size.width
        : 595.0; // A4 default
    final pageCenter = pageWidth / 2.0;

    for (int i = 0; i < document.pages.count; i++) {
      final textExtractor = PdfTextExtractor(document);
      final textLines = textExtractor.extractTextLines(startPageIndex: i, endPageIndex: i);

      if (textLines.isEmpty) continue;

      // 1. Sort lines by Y coordinate first, then by X coordinate (reconstructs horizontal flow)
      textLines.sort((a, b) {
        final yDiff = a.bounds.top.compareTo(b.bounds.top);
        if (yDiff.abs() > 3.0) return yDiff; // Significant line difference
        return a.bounds.left.compareTo(b.bounds.left); // Left to right
      });

      // 2. Filter out headers and footers based on coordinate bounds
      // Typical A4 page is ~842 points tall. Relaxed top margin (30pt) to keep title content.
      final filteredLines = textLines.where((line) {
        final top = line.bounds.top;
        if (top < 30.0 || top > 800.0) return false;

        // Only skip actual page number footers (e.g. "Page 2 of 26"), NOT content
        final trimmedText = line.text.trim();
        if (_pageNumberRegex.hasMatch(trimmedText)) return false;

        // Skip app watermark
        if (trimmedText.toLowerCase().contains('converted via docfusion')) return false;

        return true;
      }).toList();

      if (filteredLines.isEmpty) continue;

      final pageTextBuffer = StringBuffer();
      List<TextLine> currentParagraphLines = [];

      // 3. Reconstruct paragraphs using adaptive spacing thresholds
      for (int j = 0; j < filteredLines.length; j++) {
        final line = filteredLines[j];

        if (currentParagraphLines.isEmpty) {
          currentParagraphLines.add(line);
        } else {
          final prevLine = currentParagraphLines.last;
          final verticalGap = line.bounds.top - prevLine.bounds.bottom;

          // Adaptive line height threshold: 80% of previous line's height
          final prevLineHeight = prevLine.bounds.height;
          final adaptiveThreshold = (prevLineHeight * 0.8).clamp(6.0, 20.0);

          // Font size change > 2pt signals a new block (e.g. heading → body)
          final fontSizeDiff = (line.fontSize - prevLine.fontSize).abs();
          final significantFontChange = fontSizeDiff > 2.0;

          // Style match check
          final styleMatch = _stylesMatch(line.fontStyle, prevLine.fontStyle);

          // Alignment change check (centered vs left-aligned line)
          final prevIsCentered = _isLineCentered(prevLine, pageCenter, pageWidth);
          final currIsCentered = _isLineCentered(line, pageCenter, pageWidth);
          final alignmentChanged = prevIsCentered != currIsCentered;

          // Same paragraph if: small gap, same font size, same style, same alignment
          final sameParagraph = verticalGap < adaptiveThreshold &&
              !significantFontChange &&
              styleMatch &&
              !alignmentChanged;

          if (sameParagraph) {
            currentParagraphLines.add(line);
          } else {
            // Commit paragraph
            _addParagraphFromLines(
              currentParagraphLines,
              elements,
              pageTextBuffer,
              fullTextBuffer,
              pageCenter,
              pageWidth,
              pageNumber: i + 1,
            );
            currentParagraphLines = [line];
          }
        }
      }

      if (currentParagraphLines.isNotEmpty) {
        _addParagraphFromLines(
          currentParagraphLines,
          elements,
          pageTextBuffer,
          fullTextBuffer,
          pageCenter,
          pageWidth,
          pageNumber: i + 1,
        );
      }

      if (pageTextBuffer.isNotEmpty) {
        pages.add(PageText(pageNumber: i + 1, text: pageTextBuffer.toString().trim()));
      }
    }

    final totalPages = document.pages.count;
    document.dispose();

    return ExtractionResult(
      fullText: fullTextBuffer.toString().trim(),
      pages: pages,
      totalPages: totalPages,
      layout: ExtractedDocumentLayout(elements: elements),
    );
  }

  /// Determines if a text line is centered on the page by comparing left/right margins.
  bool _isLineCentered(TextLine line, double pageCenter, double pageWidth) {
    final leftMargin = line.bounds.left;
    final rightMargin = pageWidth - (line.bounds.left + line.bounds.width);
    // Centered if left and right margins are roughly equal (within 40pt)
    // and the line doesn't span the full page width (body text).
    final isFullWidth = line.bounds.width > (pageWidth * 0.85);
    return !isFullWidth && (leftMargin - rightMargin).abs() < 40.0 && leftMargin > 50.0;
  }

  bool _stylesMatch(List<PdfFontStyle> a, List<PdfFontStyle> b) {
    if (a.length != b.length) return false;
    return a.every((style) => b.contains(style));
  }

  void _addParagraphFromLines(
    List<TextLine> lines,
    List<ExtractedElement> elements,
    StringBuffer pageBuffer,
    StringBuffer fullBuffer,
    double pageCenter,
    double pageWidth, {
    int pageNumber = 1,
  }) {
    if (lines.isEmpty) return;

    final firstLine = lines.first;
    final fontSize = firstLine.fontSize > 0 ? firstLine.fontSize : 11.0;
    final isBold = firstLine.fontStyle.contains(PdfFontStyle.bold);
    final isItalic = firstLine.fontStyle.contains(PdfFontStyle.italic);

    // Detect alignment using margin comparison (more accurate than fixed range)
    String alignment = 'left';
    final isCentered = _isLineCentered(firstLine, pageCenter, pageWidth);
    if (isCentered) {
      alignment = 'center';
    }

    // For centered text (like title pages), preserve each line separately
    // to maintain the visual structure. For body text, join with spaces.
    final String text;
    if (isCentered && lines.length > 1) {
      text = lines.map((l) => l.text.trim()).join('\n');
    } else {
      text = lines.map((l) => l.text.trim()).join(' ');
    }
    if (text.isEmpty) return;

    // Detect if this element behaves like a Heading
    DocumentElementType type = DocumentElementType.paragraph;
    final plainTextLength = text.replaceAll('\n', ' ').length;
    final isShort = plainTextLength < 120;
    final isLarge = fontSize > 12.5;
    final noPunctuation = !text.endsWith('.') && !text.endsWith('?') && !text.endsWith('!');

    if (isShort && (isLarge || isBold) && noPunctuation) {
      type = DocumentElementType.heading;
    }

    elements.add(ExtractedElement(
      text: text,
      type: type,
      fontSize: fontSize,
      isBold: isBold,
      isItalic: isItalic,
      alignment: alignment,
      pageNumber: pageNumber,
    ));

    pageBuffer.writeln(text);
    pageBuffer.writeln();

    fullBuffer.writeln(text);
    fullBuffer.writeln();
  }

  /// Extracts text from a DOCX file using DocxParserService with fallback to docx_to_text.
  Future<ExtractionResult> _extractFromDocx(File file) async {
    final bytes = await file.readAsBytes();

    try {
      final docxDoc = await _docxParser.parseDocxBytes(bytes);
      final text = docxDoc.fullText;

      final List<ExtractedElement> elements = [];

      for (final node in docxDoc.nodes) {
        if (node is DocxParagraphNode) {
          final pText = node.plainText;
          if (pText.trim().isNotEmpty) {
            final firstRun = node.runs.isNotEmpty ? node.runs.first : null;
            elements.add(ExtractedElement(
              text: pText,
              type: pText.length < 100 && !pText.endsWith('.')
                  ? DocumentElementType.heading
                  : DocumentElementType.paragraph,
              fontSize: firstRun?.fontSize ?? 11.0,
              isBold: node.runs.any((r) => r.isBold),
              isItalic: node.runs.any((r) => r.isItalic),
              isUnderline: node.runs.any((r) => r.isUnderline),
              alignment: node.alignment,
              colorHex: firstRun?.colorHex,
              lineSpacingPt: node.lineSpacingPt,
              spaceBeforePt: node.spaceBefore,
              spaceAfterPt: node.spaceAfter,
              isListItem: node.isListItem,
              listLevel: node.listLevel,
              listPrefix: node.isNumberedList ? node.numberText : '\u2022',
            ));
          }
        }
      }

      final layout = ExtractedDocumentLayout(elements: elements);
      final totalPages = docxDoc.estimatedPageCount;

      final List<PageText> pages = [];
      if (text.trim().isNotEmpty) {
        final charsPerPage = (text.length / totalPages).ceil();
        for (int i = 0; i < totalPages; i++) {
          final start = i * charsPerPage;
          final end = (start + charsPerPage).clamp(0, text.length);
          final pageContent = text.substring(start, end).trim();
          if (pageContent.isNotEmpty) {
            pages.add(PageText(pageNumber: i + 1, text: pageContent));
          }
        }
      }

      return ExtractionResult(
        fullText: text,
        pages: pages,
        totalPages: totalPages,
        layout: layout,
      );
    } catch (e) {
      // Fallback path if custom XML parser encounters unexpected/malformed DOCX schema
      final text = docxToText(bytes);
      final layout = buildBasicLayout(text);

      final words = text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;
      final estimatedPages = (words / 300).ceil().clamp(1, 10000);

      final List<PageText> pages = [];
      if (text.trim().isNotEmpty) {
        final charsPerPage = (text.length / estimatedPages).ceil();
        for (int i = 0; i < estimatedPages; i++) {
          final start = i * charsPerPage;
          final end = (start + charsPerPage).clamp(0, text.length);
          final pageContent = text.substring(start, end).trim();
          if (pageContent.isNotEmpty) {
            pages.add(PageText(pageNumber: i + 1, text: pageContent));
          }
        }
      }

      return ExtractionResult(
        fullText: text,
        pages: pages,
        totalPages: estimatedPages,
        layout: layout,
      );
    }
  }

  /// Extracts text from a plain text file.
  Future<ExtractionResult> _extractFromTxt(File file) async {
    final content = await file.readAsString();
    final layout = buildBasicLayout(content);
    return ExtractionResult(
      fullText: content,
      pages: [PageText(pageNumber: 1, text: content)],
      totalPages: 1,
      layout: layout,
    );
  }

  /// Extracts text from an RTF file (strips RTF tags).
  Future<ExtractionResult> _extractFromRtf(File file) async {
    final content = await file.readAsString();
    final cleanText = content
        .replaceAll(RegExp(r'\\[a-z]+\d*\s?'), '')
        .replaceAll(RegExp(r'[{}]'), '')
        .replaceAll(RegExp(r"\\\x27[0-9a-f]{2}"), '')
        .trim();
    final layout = buildBasicLayout(cleanText);

    return ExtractionResult(
      fullText: cleanText,
      pages: [PageText(pageNumber: 1, text: cleanText)],
      totalPages: 1,
      layout: layout,
    );
  }

  /// Extracts text from an ODT file (strips XML tags).
  Future<ExtractionResult> _extractFromOdt(File file) async {
    final content = await file.readAsString();
    final cleanText = content.replaceAll(RegExp(r'<[^>]*>'), '').trim();
    final layout = buildBasicLayout(cleanText);

    return ExtractionResult(
      fullText: cleanText,
      pages: [PageText(pageNumber: 1, text: cleanText)],
      totalPages: 1,
      layout: layout,
    );
  }

  /// Extracts text and structured layout from Excel spreadsheets (.xlsx, .xls).
  Future<ExtractionResult> _extractFromExcel(File file) async {
    final bytes = await file.readAsBytes();
    final excel = Excel.decodeBytes(bytes);
    final fullTextBuffer = StringBuffer();
    final List<ExtractedElement> elements = [];

    for (final table in excel.tables.keys) {
      final sheet = excel.tables[table];
      if (sheet == null) continue;

      elements.add(ExtractedElement(
        text: 'Sheet: $table',
        type: DocumentElementType.heading,
        fontSize: 16.0,
        isBold: true,
      ));
      fullTextBuffer.writeln('Sheet: $table');

      for (int r = 0; r < sheet.rows.length; r++) {
        final row = sheet.rows[r];
        final rowValues = row.map((cell) {
          final val = cell?.value;
          if (val == null) return '';
          return val.toString().trim();
        }).toList();

        if (rowValues.every((v) => v.isEmpty)) continue;

        final rowText = rowValues.where((v) => v.isNotEmpty).join(' | ');
        fullTextBuffer.writeln(rowText);

        elements.add(ExtractedElement(
          text: rowText,
          type: r == 0 ? DocumentElementType.heading : DocumentElementType.paragraph,
          fontSize: r == 0 ? 12.5 : 11.0,
          isBold: r == 0,
        ));
      }
      fullTextBuffer.writeln();
    }

    final fullText = fullTextBuffer.toString().trim();
    return ExtractionResult(
      fullText: fullText,
      pages: [PageText(pageNumber: 1, text: fullText)],
      totalPages: 1,
      layout: ExtractedDocumentLayout(elements: elements),
    );
  }

  /// Extracts text and structured layout from CSV files.
  Future<ExtractionResult> _extractFromCsv(File file) async {
    final content = await file.readAsString();
    final rows = const CsvToListConverter().convert(content);
    final fullTextBuffer = StringBuffer();
    final List<ExtractedElement> elements = [];

    for (int i = 0; i < rows.length; i++) {
      final row = rows[i];
      final rowText = row.map((e) => e.toString().trim()).join(' | ');
      if (rowText.trim().isEmpty) continue;

      fullTextBuffer.writeln(rowText);

      elements.add(ExtractedElement(
        text: rowText,
        type: i == 0 ? DocumentElementType.heading : DocumentElementType.paragraph,
        fontSize: i == 0 ? 13.0 : 11.0,
        isBold: i == 0,
      ));
    }

    final fullText = fullTextBuffer.toString().trim();
    return ExtractionResult(
      fullText: fullText,
      pages: [PageText(pageNumber: 1, text: fullText)],
      totalPages: 1,
      layout: ExtractedDocumentLayout(elements: elements),
    );
  }

  /// Reconstructs a basic styled element layout from raw unstructured text.
  ExtractedDocumentLayout buildBasicLayout(String text) {
    final List<ExtractedElement> elements = [];
    final paragraphs = text.split(RegExp(r'\n\s*\n')).where((p) => p.trim().isNotEmpty);

    for (final p in paragraphs) {
      final trimmed = p.trim();
      final isShort = trimmed.length < 120;
      final noPunctuation = !trimmed.endsWith('.') && !trimmed.endsWith('?') && !trimmed.endsWith('!');

      DocumentElementType type = DocumentElementType.paragraph;
      double fontSize = 11.0;
      bool isBold = false;

      // Guess heading if paragraph is short and ends without a period
      if (isShort && noPunctuation) {
        type = DocumentElementType.heading;
        fontSize = 14.0;
        isBold = true;
      }

      elements.add(ExtractedElement(
        text: trimmed,
        type: type,
        fontSize: fontSize,
        isBold: isBold,
      ));
    }

    return ExtractedDocumentLayout(elements: elements);
  }
}

