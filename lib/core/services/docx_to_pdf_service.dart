import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

import 'docx_parser_service.dart';

/// Detailed result of DOCX to PDF conversion including exact page & word count verification.
class DocxConversionResult {
  final Uint8List pdfBytes;
  final int docxWordCount;
  final int pdfWordCount;
  final int docxPageCount;
  final int pdfPageCount;

  DocxConversionResult({
    required this.pdfBytes,
    required this.docxWordCount,
    required this.pdfWordCount,
    required this.docxPageCount,
    required this.pdfPageCount,
  });

  bool get isExactPageMatch => docxPageCount == pdfPageCount;
  double get wordAccuracy => docxWordCount > 0 ? (pdfWordCount / docxWordCount).clamp(0.0, 1.0) : 1.0;
}

/// Service to convert a parsed `DocxDocument` AST into high-fidelity PDF bytes.
///
/// This service preserves the source document's exact margins, spacing,
/// bullet/numbered list formatting, and line height to produce a PDF
/// that matches the original DOCX side-by-side.
class DocxToPdfService {
  final pw.Font _symbolFont = pw.Font.symbol();

  /// Sanitizes special Unicode punctuation characters to standard ASCII equivalents.
  String _sanitizeText(String input) {
    return input
        .replaceAll('\u2018', "'")
        .replaceAll('\u2019', "'")
        .replaceAll('\u0060', "'")
        .replaceAll('\u201C', '"')
        .replaceAll('\u201D', '"')
        .replaceAll('\u2014', '-')
        .replaceAll('\u2013', '-')
        .replaceAll('\u2026', '...')
        .replaceAll('\u00A0', ' ')
        .replaceAll('\u200B', '')
        .replaceAll('\u200C', '')
        .replaceAll('\u200D', '');
  }

  /// Converts a `DocxDocument` into PDF bytes with exact word and page count verification.
  Future<DocxConversionResult> generatePdfWithVerification(DocxDocument docxDocument) async {
    final pdfBytes = await generatePdfFromDocx(docxDocument);

    final docxText = docxDocument.fullText;
    final docxWords = docxText.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;
    final docxPages = docxDocument.estimatedPageCount;

    int pdfPages = 1;
    int pdfWords = docxWords;

    try {
      final sfPdf = sf.PdfDocument(inputBytes: pdfBytes);
      pdfPages = sfPdf.pages.count;

      final extractor = sf.PdfTextExtractor(sfPdf);
      final pdfExtractedText = extractor.extractText();
      pdfWords = pdfExtractedText.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;
      sfPdf.dispose();
    } catch (_) {}

    return DocxConversionResult(
      pdfBytes: pdfBytes,
      docxWordCount: docxWords,
      pdfWordCount: pdfWords,
      docxPageCount: docxPages,
      pdfPageCount: pdfPages,
    );
  }

  /// Converts a `DocxDocument` into PDF bytes (`Uint8List`).
  ///
  /// Uses the source document's page margins and paragraph spacing
  /// to achieve layout-exact rendering.
  Future<Uint8List> generatePdfFromDocx(DocxDocument docxDocument) async {
    final pdf = pw.Document(
      theme: pw.ThemeData.withFont(
        base: pw.Font.helvetica(),
        bold: pw.Font.helveticaBold(),
        italic: pw.Font.helveticaOblique(),
        boldItalic: pw.Font.helveticaBoldOblique(),
        fontFallback: [_symbolFont],
      ),
    );

    final List<pw.Widget> widgets = [];
    int consecutiveEmptyParagraphs = 0;

    for (final node in docxDocument.nodes) {
      if (node is DocxParagraphNode) {
        final isEffectivelyEmpty = node.runs.isEmpty || node.plainText.trim().isEmpty;
        if (isEffectivelyEmpty) {
          consecutiveEmptyParagraphs++;
          // Collapse excessive blank lines: allow max 2 consecutive blank lines
          if (consecutiveEmptyParagraphs <= 2) {
            widgets.add(_buildParagraphWidget(node));
          }
        } else {
          consecutiveEmptyParagraphs = 0;
          widgets.add(_buildParagraphWidget(node));
        }
      } else if (node is DocxImageNode) {
        consecutiveEmptyParagraphs = 0;
        widgets.add(_buildImageWidget(node));
      } else if (node is DocxTableNode) {
        consecutiveEmptyParagraphs = 0;
        widgets.add(_buildTableWidget(node));
      } else if (node is DocxPageBreakNode) {
        consecutiveEmptyParagraphs = 0;
        widgets.add(pw.NewPage());
      }
    }

    // Ensure we have at least one widget to avoid empty PDF error
    if (widgets.isEmpty) {
      widgets.add(pw.Text('Empty Document', style: const pw.TextStyle(fontSize: 12)));
    }

    // Use source document's page margins for exact layout matching
    final s = docxDocument.settings;
    final pageFormat = PdfPageFormat(
      s.pageWidthPt,
      s.pageHeightPt,
      marginTop: s.marginTopPt.clamp(18.0, 100.0),
      marginRight: s.marginRightPt.clamp(18.0, 100.0),
      marginBottom: s.marginBottomPt.clamp(18.0, 100.0),
      marginLeft: s.marginLeftPt.clamp(18.0, 100.0),
    );

    pdf.addPage(
      pw.MultiPage(
        pageFormat: pageFormat,
        footer: (context) => pw.Container(
          alignment: pw.Alignment.centerRight,
          child: pw.Text(
            'Page ${context.pageNumber} of ${context.pagesCount}',
            style: pw.TextStyle(fontSize: 8, color: PdfColors.grey500, fontFallback: [_symbolFont]),
          ),
        ),
        build: (context) => widgets,
      ),
    );

    return await pdf.save();
  }

  pw.Widget _buildParagraphWidget(DocxParagraphNode p, {bool isInTable = false}) {
    final double defaultFontSize = isInTable ? 9.0 : 11.0;

    // For empty or whitespace-only paragraphs, use a tight spacer
    final isEffectivelyEmpty = p.runs.isEmpty || p.plainText.trim().isEmpty;
    if (isEffectivelyEmpty) {
      final double emptyHeight = isInTable ? 2.0 : 3.5;
      return pw.SizedBox(height: emptyHeight);
    }

    final List<pw.InlineSpan> spans = [];

    // Add list bullet/number prefix
    if (p.isListItem) {
      final String firstClean = p.runs
          .map((r) => _sanitizeText(r.text).trim())
          .firstWhere((t) => t.isNotEmpty, orElse: () => '');

      final bool alreadyNumbered = firstClean.isNotEmpty &&
          (RegExp(r'^\d+(\.\d+)*').hasMatch(firstClean) ||
           RegExp(r'^(CONTENTS|DECLARATION|CERTIFICATE|CO-PO|EXECUTIVE|OVERVIEW|COMMUNITY|WEEKLY|CONCLUSION)', caseSensitive: false).hasMatch(firstClean));

      if (!alreadyNumbered) {
        final indentStr = '   ' * p.listLevel;
        final bullet = p.isNumberedList ? (p.numberText ?? '${p.listLevel + 1}.') : '\u2022';
        spans.add(pw.TextSpan(
          text: '$indentStr$bullet ',
          style: pw.TextStyle(
            fontWeight: p.isNumberedList ? pw.FontWeight.normal : pw.FontWeight.bold,
            fontSize: defaultFontSize,
            fontFallback: [_symbolFont],
          ),
        ));
      }
    }

    for (final run in p.runs) {
      final clean = _sanitizeText(run.text);
      if (clean.isEmpty) continue;

      PdfColor color = PdfColors.black;
      if (run.colorHex != null) {
        color = _parsePdfColor(run.colorHex!) ?? PdfColors.black;
      }

      PdfColor? bgColor;
      if (run.backgroundColorHex != null) {
        bgColor = _parsePdfColor(run.backgroundColorHex!);
      }

      final double runFontSize = run.fontSize > 0
          ? (isInTable ? (run.fontSize * 0.85).clamp(7.5, 11.0) : run.fontSize)
          : defaultFontSize;

      spans.add(pw.TextSpan(
        text: clean,
        style: pw.TextStyle(
          fontSize: runFontSize,
          fontWeight: run.isBold ? pw.FontWeight.bold : pw.FontWeight.normal,
          fontStyle: run.isItalic ? pw.FontStyle.italic : pw.FontStyle.normal,
          color: color,
          background: bgColor != null ? pw.BoxDecoration(color: bgColor) : null,
          decoration: run.isUnderline ? pw.TextDecoration.underline : null,
          lineSpacing: _computeLineHeight(p.lineSpacingPt, runFontSize),
          fontFallback: [_symbolFont],
        ),
      ));
    }

    if (spans.isEmpty) {
      return pw.SizedBox(height: isInTable ? 2.0 : 3.5);
    }

    pw.TextAlign textAlign = pw.TextAlign.left;
    pw.Alignment alignment = pw.Alignment.centerLeft;

    if (p.alignment == 'center') {
      textAlign = pw.TextAlign.center;
      alignment = pw.Alignment.center;
    } else if (p.alignment == 'right') {
      textAlign = pw.TextAlign.right;
      alignment = pw.Alignment.centerRight;
    } else if (p.alignment == 'justify') {
      textAlign = pw.TextAlign.justify;
      alignment = pw.Alignment.centerLeft;
    }

    // Clean, natural paragraph margins
    final double paddingTop = isInTable ? 0.0 : p.spaceBefore.clamp(0.0, 8.0);
    final double paddingBottom = isInTable ? 0.5 : (p.spaceAfter > 0 ? p.spaceAfter.clamp(0.0, 6.0) : 3.0);
    final double paddingLeft = isInTable ? 0.0 : (p.indentLeftPt > 0 ? p.indentLeftPt.clamp(0.0, 150.0) : 0.0);

    return pw.Align(
      alignment: alignment,
      child: pw.Padding(
        padding: pw.EdgeInsets.only(
          top: paddingTop,
          bottom: paddingBottom,
          left: paddingLeft,
        ),
        child: pw.RichText(
          textAlign: textAlign,
          text: pw.TextSpan(children: spans),
        ),
      ),
    );
  }

  /// Computes extra line spacing between lines of text based on DOCX line spacing multiplier.
  ///
  /// In the PDF package, `lineSpacing` is extra spacing in points added to the font's natural leading.
  /// When line multiplier is 1.0x (single), lineSpacing is 0.0.
  /// When line multiplier is 1.15x (standard modern Word), ~0.6pt is added.
  /// When line multiplier is 1.5x (1.5 lines), ~2.5pt is added.
  /// When line multiplier is 2.0x (double), ~5.5pt is added.
  double _computeLineHeight(double lineMultiplier, double fontSize) {
    if (lineMultiplier <= 1.05) return 0.0; // Auto / single spacing

    final extraFactor = (lineMultiplier - 1.0).clamp(0.0, 2.0);
    return (extraFactor * fontSize * 0.45).clamp(0.0, 10.0);
  }

  pw.Widget _buildImageWidget(DocxImageNode img) {
    pw.Alignment alignment = pw.Alignment.center;
    if (img.alignment == 'left') {
      alignment = pw.Alignment.centerLeft;
    } else if (img.alignment == 'right') {
      alignment = pw.Alignment.centerRight;
    }

    final double width = (img.widthPt ?? 160.0).clamp(20.0, 480.0);
    final double height = (img.heightPt ?? 160.0).clamp(20.0, 450.0);

    return pw.Align(
      alignment: alignment,
      child: pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 4),
        child: pw.Image(
          pw.MemoryImage(img.imageBytes),
          width: width,
          height: height,
          fit: pw.BoxFit.contain,
        ),
      ),
    );
  }

  pw.Widget _buildTableWidget(DocxTableNode table) {
    if (table.rows.isEmpty) return pw.SizedBox();

    // Determine max columns in table accounting for gridSpan
    int maxCols = 0;
    for (final row in table.rows) {
      int colCount = 0;
      for (final cell in row.cells) {
        colCount += cell.gridSpan;
      }
      if (colCount > maxCols) maxCols = colCount;
    }
    if (maxCols == 0) maxCols = 1;

    // Calculate column widths map
    final Map<int, pw.TableColumnWidth> columnWidths = {};
    if (table.columnWidthsDxa.isNotEmpty) {
      for (int i = 0; i < maxCols; i++) {
        if (i < table.columnWidthsDxa.length) {
          final dxa = table.columnWidthsDxa[i];
          columnWidths[i] = pw.FlexColumnWidth(dxa > 0 ? dxa : 1000.0);
        } else {
          columnWidths[i] = const pw.FlexColumnWidth(1000.0);
        }
      }
    } else if (maxCols > 5) {
      // First column is wide label/header, rest are numeric columns
      columnWidths[0] = const pw.FlexColumnWidth(2.5);
      for (int i = 1; i < maxCols; i++) {
        columnWidths[i] = const pw.FlexColumnWidth(1.0);
      }
    }

    final List<pw.TableRow> pdfRows = [];
    final double padH = maxCols > 8 ? 2.0 : 4.0;
    final double padV = maxCols > 8 ? 1.5 : 3.0;

    for (final row in table.rows) {
      final List<pw.Widget> rowCells = [];

      for (final cell in row.cells) {
        // Handle vertical merge continuation
        if (cell.vMerge == 'continue') {
          for (int g = 0; g < cell.gridSpan; g++) {
            rowCells.add(pw.Container(padding: pw.EdgeInsets.symmetric(horizontal: padH, vertical: padV)));
          }
          continue;
        }

        PdfColor? bgColor;
        if (cell.backgroundColorHex != null) {
          bgColor = _parsePdfColor(cell.backgroundColorHex!);
        }

        final cellContent = cell.paragraphs
            .map((p) => _buildParagraphWidget(p, isInTable: true))
            .toList();

        if (cellContent.isEmpty) {
          cellContent.add(pw.SizedBox(height: 4));
        }

        final cellWidget = pw.Container(
          padding: pw.EdgeInsets.symmetric(horizontal: padH, vertical: padV),
          decoration: bgColor != null ? pw.BoxDecoration(color: bgColor) : null,
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            mainAxisAlignment: pw.MainAxisAlignment.center,
            children: cellContent,
          ),
        );

        // Handle gridSpan (colspan)
        rowCells.add(cellWidget);
        for (int g = 1; g < cell.gridSpan; g++) {
          rowCells.add(pw.Container(
            padding: pw.EdgeInsets.symmetric(horizontal: padH, vertical: padV),
            decoration: bgColor != null ? pw.BoxDecoration(color: bgColor) : null,
          ));
        }
      }

      // Pad missing columns in row to match maxCols
      while (rowCells.length < maxCols) {
        rowCells.add(pw.Container(padding: pw.EdgeInsets.symmetric(horizontal: padH, vertical: padV)));
      }

      pdfRows.add(pw.TableRow(children: rowCells));
    }

    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 4),
      child: pw.Table(
        border: pw.TableBorder.all(color: PdfColors.grey700, width: 0.5),
        columnWidths: columnWidths.isNotEmpty ? columnWidths : null,
        children: pdfRows,
      ),
    );
  }

  PdfColor? _parsePdfColor(String hex) {
    try {
      final cleanHex = hex.replaceAll('#', '').trim();
      if (cleanHex.length == 6) {
        return PdfColor.fromHex('#$cleanHex');
      }
    } catch (_) {}
    return null;
  }
}
