/// PDF to DOCX conversion service with structured layout preservation.
///
/// Extracts per-line layout data (font size, bold, italic, position) from
/// Syncfusion PDF text extraction, reconstructs paragraphs, and generates
/// proper Office Open XML (.docx) with per-run formatting, list detection,
/// and page break insertion.
import 'dart:convert';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

/// Represents a styled run of text extracted from a PDF for DOCX generation.
class _PdfTextRun {
  final String text;
  final double fontSize;
  final bool isBold;
  final bool isItalic;
  final String alignment; // 'left', 'center', 'right'
  final double? leftMargin;

  _PdfTextRun({
    required this.text,
    required this.fontSize,
    this.isBold = false,
    this.isItalic = false,
    this.alignment = 'left',
    this.leftMargin,
  });
}

/// Represents a structured paragraph extracted from PDF.
class _PdfParagraph {
  final List<_PdfTextRun> runs;
  final String alignment;
  final double fontSize;
  final bool isBold;
  final bool isItalic;
  final bool isListItem;
  final String? listPrefix; // '•', '-', '1.', 'a.'
  final int pageNumber;
  final double spaceBeforePt;
  final double spaceAfterPt;

  _PdfParagraph({
    required this.runs,
    this.alignment = 'left',
    this.fontSize = 11.0,
    this.isBold = false,
    this.isItalic = false,
    this.isListItem = false,
    this.listPrefix,
    this.pageNumber = 1,
    this.spaceBeforePt = 0.0,
    this.spaceAfterPt = 120.0, // 6pt default
  });

  String get plainText => runs.map((r) => r.text).join();
}

/// Service for converting PDF files to structured DOCX documents.
class PdfToDocxService {
  /// Regex to match page number footers like "Page 2 of 26"
  static final _pageNumberRegex = RegExp(
    r'^page\s+\d+\s+of\s+\d+$',
    caseSensitive: false,
  );

  /// Regex to match list bullet prefixes
  static final _bulletRegex = RegExp(r'^[\u2022\u2023\u25E6\u25AA\u25CF\-]\s+');
  static final _numberedRegex = RegExp(r'^(\d+[\.\)])\s+');
  static final _alphaRegex = RegExp(r'^([a-zA-Z][\.\)])\s+');
  static final _romanRegex = RegExp(r'^([ivxlcdm]+[\.\)])\s+', caseSensitive: false);

  /// Converts PDF bytes to a proper DOCX file bytes.
  Future<Uint8List> convertPdfToDocx(Uint8List pdfBytes) async {
    // 1. Extract structured paragraphs from PDF
    final paragraphs = _extractStructuredParagraphs(pdfBytes);

    // 2. Generate DOCX XML from structured paragraphs
    return _generateDocxBytes(paragraphs);
  }

  /// Extracts structured paragraphs with formatting from PDF using Syncfusion.
  List<_PdfParagraph> _extractStructuredParagraphs(Uint8List pdfBytes) {
    final document = PdfDocument(inputBytes: pdfBytes);
    final List<_PdfParagraph> allParagraphs = [];

    final pageWidth = document.pages.count > 0
        ? document.pages[0].size.width
        : 595.0;
    final pageCenter = pageWidth / 2.0;

    for (int pageIdx = 0; pageIdx < document.pages.count; pageIdx++) {
      // Insert page break between pages (not before first page)
      if (pageIdx > 0) {
        allParagraphs.add(_PdfParagraph(
          runs: [],
          pageNumber: pageIdx + 1,
        ));
      }

      final textExtractor = PdfTextExtractor(document);
      final textLines = textExtractor.extractTextLines(
        startPageIndex: pageIdx,
        endPageIndex: pageIdx,
      );

      if (textLines.isEmpty) continue;

      // Sort by Y then X
      textLines.sort((a, b) {
        final yDiff = a.bounds.top.compareTo(b.bounds.top);
        if (yDiff.abs() > 3.0) return yDiff;
        return a.bounds.left.compareTo(b.bounds.left);
      });

      // Filter out headers, footers, and page numbers
      final filteredLines = textLines.where((line) {
        final top = line.bounds.top;
        if (top < 30.0 || top > 800.0) return false;
        final trimmedText = line.text.trim();
        if (_pageNumberRegex.hasMatch(trimmedText)) return false;
        if (trimmedText.toLowerCase().contains('converted via docfusion')) return false;
        return true;
      }).toList();

      if (filteredLines.isEmpty) continue;

      // Group lines into paragraphs
      List<TextLine> currentGroup = [];

      for (int j = 0; j < filteredLines.length; j++) {
        final line = filteredLines[j];

        if (currentGroup.isEmpty) {
          currentGroup.add(line);
        } else {
          final prevLine = currentGroup.last;
          final verticalGap = line.bounds.top - prevLine.bounds.bottom;
          final prevLineHeight = prevLine.bounds.height;
          final adaptiveThreshold = (prevLineHeight * 0.8).clamp(6.0, 20.0);
          final fontSizeDiff = (line.fontSize - prevLine.fontSize).abs();
          final significantFontChange = fontSizeDiff > 2.0;
          final styleMatch = _stylesMatch(line.fontStyle, prevLine.fontStyle);
          final prevIsCentered = _isLineCentered(prevLine, pageCenter, pageWidth);
          final currIsCentered = _isLineCentered(line, pageCenter, pageWidth);
          final alignmentChanged = prevIsCentered != currIsCentered;

          final sameParagraph = verticalGap < adaptiveThreshold &&
              !significantFontChange &&
              styleMatch &&
              !alignmentChanged;

          if (sameParagraph) {
            currentGroup.add(line);
          } else {
            // Commit paragraph
            final para = _buildParagraph(currentGroup, pageCenter, pageWidth, pageIdx + 1, verticalGap);
            if (para != null) allParagraphs.add(para);
            currentGroup = [line];
          }
        }
      }

      // Commit remaining lines
      if (currentGroup.isNotEmpty) {
        final para = _buildParagraph(currentGroup, pageCenter, pageWidth, pageIdx + 1, 0);
        if (para != null) allParagraphs.add(para);
      }
    }

    document.dispose();
    return allParagraphs;
  }

  bool _stylesMatch(List<PdfFontStyle> a, List<PdfFontStyle> b) {
    if (a.length != b.length) return false;
    return a.every((style) => b.contains(style));
  }

  bool _isLineCentered(TextLine line, double pageCenter, double pageWidth) {
    final leftMargin = line.bounds.left;
    final rightMargin = pageWidth - (line.bounds.left + line.bounds.width);
    final isFullWidth = line.bounds.width > (pageWidth * 0.85);
    return !isFullWidth && (leftMargin - rightMargin).abs() < 40.0 && leftMargin > 50.0;
  }

  _PdfParagraph? _buildParagraph(
    List<TextLine> lines,
    double pageCenter,
    double pageWidth,
    int pageNumber,
    double gapBefore,
  ) {
    if (lines.isEmpty) return null;

    final firstLine = lines.first;
    final fontSize = firstLine.fontSize > 0 ? firstLine.fontSize : 11.0;
    final isBold = firstLine.fontStyle.contains(PdfFontStyle.bold);
    final isItalic = firstLine.fontStyle.contains(PdfFontStyle.italic);

    // Detect alignment
    String alignment = 'left';
    if (_isLineCentered(firstLine, pageCenter, pageWidth)) {
      alignment = 'center';
    }

    // Join text: centered → preserve newlines, body → join with spaces
    final String text;
    if (alignment == 'center' && lines.length > 1) {
      text = lines.map((l) => l.text.trim()).join('\n');
    } else {
      text = lines.map((l) => l.text.trim()).join(' ');
    }

    if (text.isEmpty) return null;

    // Detect list items
    bool isListItem = false;
    String? listPrefix;
    String cleanText = text;

    final bulletMatch = _bulletRegex.firstMatch(text);
    final numberedMatch = _numberedRegex.firstMatch(text);
    final alphaMatch = _alphaRegex.firstMatch(text);
    final romanMatch = _romanRegex.firstMatch(text);

    if (bulletMatch != null) {
      isListItem = true;
      listPrefix = '\u2022';
      cleanText = text.substring(bulletMatch.end);
    } else if (numberedMatch != null) {
      isListItem = true;
      listPrefix = numberedMatch.group(1)!;
      cleanText = text.substring(numberedMatch.end);
    } else if (alphaMatch != null) {
      isListItem = true;
      listPrefix = alphaMatch.group(1)!;
      cleanText = text.substring(alphaMatch.end);
    } else if (romanMatch != null) {
      isListItem = true;
      listPrefix = romanMatch.group(1)!;
      cleanText = text.substring(romanMatch.end);
    }

    // Build runs — for now, one run per paragraph with detected formatting
    // More sophisticated per-word-span extraction would require Syncfusion TextWord API
    final runs = <_PdfTextRun>[
      _PdfTextRun(
        text: isListItem ? cleanText : text,
        fontSize: fontSize,
        isBold: isBold,
        isItalic: isItalic,
        alignment: alignment,
        leftMargin: firstLine.bounds.left,
      ),
    ];

    // Space before and after based on gap
    final spaceBeforePt = gapBefore > 0 ? (gapBefore * 20).clamp(0.0, 600.0) : 0.0;
    final spaceAfterPt = isListItem ? 60.0 : 120.0;

    return _PdfParagraph(
      runs: runs,
      alignment: alignment,
      fontSize: fontSize,
      isBold: isBold,
      isItalic: isItalic,
      isListItem: isListItem,
      listPrefix: listPrefix,
      pageNumber: pageNumber,
      spaceBeforePt: spaceBeforePt,
      spaceAfterPt: spaceAfterPt,
    );
  }

  /// Generates proper DOCX bytes from extracted paragraphs.
  Uint8List _generateDocxBytes(List<_PdfParagraph> paragraphs) {
    final archive = Archive();

    archive.addFile(_createArchiveFile('[Content_Types].xml', _contentTypesXml()));
    archive.addFile(_createArchiveFile('_rels/.rels', _relsXml()));
    archive.addFile(_createArchiveFile('word/_rels/document.xml.rels', _documentRelsXml()));
    archive.addFile(_createArchiveFile('word/numbering.xml', _numberingXml()));
    archive.addFile(_createArchiveFile('word/styles.xml', _stylesXml()));
    archive.addFile(_createArchiveFile('word/document.xml', _documentXml(paragraphs)));

    final zipBytes = ZipEncoder().encode(archive)!;
    return Uint8List.fromList(zipBytes);
  }

  ArchiveFile _createArchiveFile(String name, String content) {
    final bytes = utf8.encode(content);
    return ArchiveFile(name, bytes.length, bytes);
  }

  String _documentXml(List<_PdfParagraph> paragraphs) {
    final buffer = StringBuffer();
    buffer.writeln('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>');
    buffer.writeln('<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"'
        ' xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">');
    buffer.writeln('  <w:body>');

    int prevPage = 1;

    for (final para in paragraphs) {
      // Insert page break between pages
      if (para.pageNumber > prevPage && para.runs.isEmpty) {
        buffer.writeln('    <w:p>');
        buffer.writeln('      <w:r>');
        buffer.writeln('        <w:br w:type="page"/>');
        buffer.writeln('      </w:r>');
        buffer.writeln('    </w:p>');
        prevPage = para.pageNumber;
        continue;
      }
      if (para.runs.isEmpty) continue;
      prevPage = para.pageNumber;

      buffer.writeln('    <w:p>');

      // Paragraph properties
      buffer.writeln('      <w:pPr>');

      // Alignment
      if (para.alignment != 'left') {
        final jcVal = para.alignment == 'justify' ? 'both' : para.alignment;
        buffer.writeln('        <w:jc w:val="$jcVal"/>');
      }

      // Spacing
      final spaceBefore = para.spaceBeforePt.round();
      final spaceAfter = para.spaceAfterPt.round();
      buffer.writeln('        <w:spacing w:before="$spaceBefore" w:after="$spaceAfter" w:line="276" w:lineRule="auto"/>');

      // List item: use numPr for proper rendering
      if (para.isListItem) {
        final isBullet = para.listPrefix == '\u2022' || para.listPrefix == '-';
        buffer.writeln('        <w:numPr>');
        buffer.writeln('          <w:ilvl w:val="0"/>');
        buffer.writeln('          <w:numId w:val="${isBullet ? 1 : 2}"/>');
        buffer.writeln('        </w:numPr>');
      }

      // Heading style detection
      if (_isHeading(para)) {
        buffer.writeln('        <w:pStyle w:val="Heading1"/>');
      }

      buffer.writeln('      </w:pPr>');

      // Runs
      for (final run in para.runs) {
        // Handle multi-line text (centered paragraphs)
        final lines = run.text.split('\n');
        for (int i = 0; i < lines.length; i++) {
          final line = lines[i];
          if (line.isEmpty && i < lines.length - 1) {
            buffer.writeln('      <w:r><w:br/></w:r>');
            continue;
          }

          buffer.writeln('      <w:r>');
          buffer.writeln('        <w:rPr>');
          buffer.writeln('          <w:rFonts w:ascii="Calibri" w:hAnsi="Calibri"/>');

          if (run.isBold) buffer.writeln('          <w:b/>');
          if (run.isItalic) buffer.writeln('          <w:i/>');

          final docxSize = (run.fontSize * 2).round();
          buffer.writeln('          <w:sz w:val="$docxSize"/>');
          buffer.writeln('          <w:szCs w:val="$docxSize"/>');
          buffer.writeln('        </w:rPr>');
          buffer.writeln('        <w:t xml:space="preserve">${_escapeXml(line)}</w:t>');
          buffer.writeln('      </w:r>');

          if (i < lines.length - 1) {
            buffer.writeln('      <w:r><w:br/></w:r>');
          }
        }
      }

      buffer.writeln('    </w:p>');
    }

    // Section properties (A4 page with 1-inch margins)
    buffer.writeln('    <w:sectPr>');
    buffer.writeln('      <w:pgSz w:w="11906" w:h="16838"/>');
    buffer.writeln('      <w:pgMar w:top="1440" w:right="1440" w:bottom="1440" w:left="1440" w:header="720" w:footer="720" w:gutter="0"/>');
    buffer.writeln('    </w:sectPr>');

    buffer.writeln('  </w:body>');
    buffer.writeln('</w:document>');
    return buffer.toString();
  }

  bool _isHeading(_PdfParagraph para) {
    final text = para.plainText;
    final isShort = text.length < 120;
    final isLarge = para.fontSize > 12.5;
    final noPunctuation = !text.endsWith('.') && !text.endsWith('?') && !text.endsWith('!');
    return isShort && (isLarge || para.isBold) && noPunctuation;
  }

  String _contentTypesXml() {
    return '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
  <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
  <Default Extension="xml" ContentType="application/xml"/>
  <Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>
  <Override PartName="/word/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/>
  <Override PartName="/word/numbering.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.numbering+xml"/>
</Types>''';
  }

  String _relsXml() {
    return '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>
</Relationships>''';
  }

  String _documentRelsXml() {
    return '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>
  <Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/numbering" Target="numbering.xml"/>
</Relationships>''';
  }

  String _numberingXml() {
    return '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<w:numbering xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
  <!-- Bullet list definition -->
  <w:abstractNum w:abstractNumId="0">
    <w:lvl w:ilvl="0">
      <w:start w:val="1"/>
      <w:numFmt w:val="bullet"/>
      <w:lvlText w:val="\u2022"/>
      <w:lvlJc w:val="left"/>
      <w:pPr><w:ind w:left="720" w:hanging="360"/></w:pPr>
      <w:rPr><w:rFonts w:ascii="Symbol" w:hAnsi="Symbol" w:hint="default"/></w:rPr>
    </w:lvl>
  </w:abstractNum>
  <!-- Numbered list definition -->
  <w:abstractNum w:abstractNumId="1">
    <w:lvl w:ilvl="0">
      <w:start w:val="1"/>
      <w:numFmt w:val="decimal"/>
      <w:lvlText w:val="%1."/>
      <w:lvlJc w:val="left"/>
      <w:pPr><w:ind w:left="720" w:hanging="360"/></w:pPr>
    </w:lvl>
  </w:abstractNum>
  <w:num w:numId="1"><w:abstractNumId w:val="0"/></w:num>
  <w:num w:numId="2"><w:abstractNumId w:val="1"/></w:num>
</w:numbering>''';
  }

  String _stylesXml() {
    return '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<w:styles xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
  <w:style w:type="paragraph" w:default="1" w:styleId="Normal">
    <w:name w:val="Normal"/>
    <w:pPr>
      <w:spacing w:after="120" w:line="276" w:lineRule="auto"/>
    </w:pPr>
    <w:rPr>
      <w:rFonts w:ascii="Calibri" w:hAnsi="Calibri"/>
      <w:sz w:val="22"/>
    </w:rPr>
  </w:style>
  <w:style w:type="paragraph" w:styleId="Heading1">
    <w:name w:val="heading 1"/>
    <w:pPr>
      <w:spacing w:before="240" w:after="120"/>
    </w:pPr>
    <w:rPr>
      <w:rFonts w:ascii="Calibri" w:hAnsi="Calibri"/>
      <w:b/>
      <w:sz w:val="28"/>
    </w:rPr>
  </w:style>
  <w:style w:type="paragraph" w:styleId="Heading2">
    <w:name w:val="heading 2"/>
    <w:pPr>
      <w:spacing w:before="200" w:after="100"/>
    </w:pPr>
    <w:rPr>
      <w:rFonts w:ascii="Calibri" w:hAnsi="Calibri"/>
      <w:b/>
      <w:sz w:val="24"/>
    </w:rPr>
  </w:style>
  <w:style w:type="paragraph" w:styleId="Title">
    <w:name w:val="Title"/>
    <w:rPr>
      <w:rFonts w:ascii="Calibri" w:hAnsi="Calibri"/>
      <w:b/>
      <w:sz w:val="36"/>
    </w:rPr>
  </w:style>
</w:styles>''';
  }

  String _escapeXml(String input) {
    return input
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&apos;');
  }
}
