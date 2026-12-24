/// DOCX Generator Service for DocFusion AI.
///
/// Creates proper .docx files (Office Open XML format) with full formatting
/// support: bold, italic, underline, color, spacing, list numbering,
/// and page structure. Uses the Archive package to build the ZIP structure.
import 'dart:io';
import 'dart:convert';
import 'package:archive/archive.dart';

import '../models/extracted_document_layout.dart';

class DocxGeneratorService {
  /// Generates a proper .docx file from text content and layout elements.
  ///
  /// Creates a valid Office Open XML document with proper structure:
  /// - [Content_Types].xml
  /// - _rels/.rels
  /// - word/document.xml (the actual content with styles)
  /// - word/_rels/document.xml.rels
  /// - word/styles.xml
  /// - word/numbering.xml (list definitions)
  Future<void> generateDocx({
    required String text,
    required String outputPath,
    String? title,
    ExtractedDocumentLayout? layout,
  }) async {
    final archive = Archive();

    // 1. [Content_Types].xml
    archive.addFile(_createArchiveFile(
      '[Content_Types].xml',
      _contentTypesXml(),
    ));

    // 2. _rels/.rels
    archive.addFile(_createArchiveFile(
      '_rels/.rels',
      _relsXml(),
    ));

    // 3. word/_rels/document.xml.rels
    archive.addFile(_createArchiveFile(
      'word/_rels/document.xml.rels',
      _documentRelsXml(),
    ));

    // 4. word/numbering.xml — list definitions
    archive.addFile(_createArchiveFile(
      'word/numbering.xml',
      _numberingXml(),
    ));

    // 5. word/document.xml — the actual content
    archive.addFile(_createArchiveFile(
      'word/document.xml',
      _documentXml(text, title: title, layout: layout),
    ));

    // 6. word/styles.xml — styles with proper spacing
    archive.addFile(_createArchiveFile(
      'word/styles.xml',
      _stylesXml(),
    ));

    // Encode as ZIP and write to file
    final zipBytes = ZipEncoder().encode(archive)!;
    await File(outputPath).writeAsBytes(zipBytes);
  }

  ArchiveFile _createArchiveFile(String name, String content) {
    final bytes = utf8.encode(content);
    return ArchiveFile(name, bytes.length, bytes);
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
    <w:lvl w:ilvl="1">
      <w:start w:val="1"/>
      <w:numFmt w:val="bullet"/>
      <w:lvlText w:val="o"/>
      <w:lvlJc w:val="left"/>
      <w:pPr><w:ind w:left="1440" w:hanging="360"/></w:pPr>
      <w:rPr><w:rFonts w:ascii="Courier New" w:hAnsi="Courier New" w:hint="default"/></w:rPr>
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
    <w:lvl w:ilvl="1">
      <w:start w:val="1"/>
      <w:numFmt w:val="lowerLetter"/>
      <w:lvlText w:val="%2."/>
      <w:lvlJc w:val="left"/>
      <w:pPr><w:ind w:left="1440" w:hanging="360"/></w:pPr>
    </w:lvl>
  </w:abstractNum>
  <w:num w:numId="1"><w:abstractNumId w:val="0"/></w:num>
  <w:num w:numId="2"><w:abstractNumId w:val="1"/></w:num>
</w:numbering>''';
  }

  String _documentXml(String text, {String? title, ExtractedDocumentLayout? layout}) {
    final buffer = StringBuffer();
    buffer.writeln('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>');
    buffer.writeln('<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">');
    buffer.writeln('  <w:body>');

    // Add title if provided
    if (title != null && title.isNotEmpty) {
      buffer.writeln('    <w:p>');
      buffer.writeln('      <w:pPr>');
      buffer.writeln('        <w:pStyle w:val="Title"/>');
      buffer.writeln('        <w:jc w:val="center"/>');
      buffer.writeln('      </w:pPr>');
      buffer.writeln('      <w:r>');
      buffer.writeln('        <w:rPr>');
      buffer.writeln('          <w:rFonts w:ascii="Calibri" w:hAnsi="Calibri"/>');
      buffer.writeln('          <w:b/>');
      buffer.writeln('          <w:sz w:val="36"/>');
      buffer.writeln('        </w:rPr>');
      buffer.writeln('        <w:t>${_escapeXml(title)}</w:t>');
      buffer.writeln('      </w:r>');
      buffer.writeln('    </w:p>');
    }

    if (layout != null && !layout.isEmpty) {
      // ── Generate styled paragraphs from ExtractedDocumentLayout ──
      int prevPage = 0;
      for (final element in layout.elements) {
        if (element.text.trim().isEmpty) continue;

        // Page break between pages
        if (element.pageNumber > 0 && element.pageNumber > prevPage && prevPage > 0) {
          buffer.writeln('    <w:p>');
          buffer.writeln('      <w:r>');
          buffer.writeln('        <w:br w:type="page"/>');
          buffer.writeln('      </w:r>');
          buffer.writeln('    </w:p>');
        }
        if (element.pageNumber > 0) prevPage = element.pageNumber;

        buffer.writeln('    <w:p>');
        buffer.writeln('      <w:pPr>');

        // Style
        if (element.isHeading) {
          buffer.writeln('        <w:pStyle w:val="Heading1"/>');
        }

        // Alignment
        if (element.alignment != 'left') {
          final jcVal = element.alignment == 'justify' ? 'both' : element.alignment;
          buffer.writeln('        <w:jc w:val="$jcVal"/>');
        }

        // Spacing: before, after, line
        final spaceBefore = (element.spaceBeforePt * 20).round();
        final spaceAfter = (element.spaceAfterPt * 20).round();
        final lineSpacing = element.lineSpacingPt > 0
            ? (element.lineSpacingPt * 20).round()
            : 276; // Default 1.15 line spacing
        buffer.writeln('        <w:spacing w:before="$spaceBefore" w:after="$spaceAfter" w:line="$lineSpacing" w:lineRule="auto"/>');

        // List numbering
        if (element.isListItem) {
          final isBullet = element.listPrefix == null ||
              element.listPrefix == '\u2022' ||
              element.listPrefix == '-';
          buffer.writeln('        <w:numPr>');
          buffer.writeln('          <w:ilvl w:val="${element.listLevel}"/>');
          buffer.writeln('          <w:numId w:val="${isBullet ? 1 : 2}"/>');
          buffer.writeln('        </w:numPr>');
        }

        buffer.writeln('      </w:pPr>');

        final textLines = element.text.split('\n');
        for (int i = 0; i < textLines.length; i++) {
          final line = textLines[i].trim();
          if (line.isEmpty) continue;

          buffer.writeln('      <w:r>');
          buffer.writeln('        <w:rPr>');
          buffer.writeln('          <w:rFonts w:ascii="Calibri" w:hAnsi="Calibri"/>');
          if (element.isBold) buffer.writeln('          <w:b/>');
          if (element.isItalic) buffer.writeln('          <w:i/>');
          if (element.isUnderline) buffer.writeln('          <w:u w:val="single"/>');

          // Font size in half-points
          final docxSize = (element.fontSize * 2).round();
          buffer.writeln('          <w:sz w:val="$docxSize"/>');
          buffer.writeln('          <w:szCs w:val="$docxSize"/>');

          // Color
          if (element.colorHex != null) {
            buffer.writeln('          <w:color w:val="${element.colorHex}"/>');
          }

          buffer.writeln('        </w:rPr>');
          buffer.writeln('        <w:t xml:space="preserve">${_escapeXml(line)}</w:t>');
          buffer.writeln('      </w:r>');

          if (i < textLines.length - 1) {
            buffer.writeln('      <w:r><w:br/></w:r>');
          }
        }
        buffer.writeln('    </w:p>');
      }
    } else {
      // ── Fallback double newline splitting ──
      final paragraphs = text.split(RegExp(r'\n\s*\n'));
      for (final paragraph in paragraphs) {
        final trimmed = paragraph.trim();
        if (trimmed.isEmpty) continue;

        final lines = trimmed.split('\n');
        buffer.writeln('    <w:p>');
        buffer.writeln('      <w:pPr>');
        buffer.writeln('        <w:spacing w:after="120" w:line="276" w:lineRule="auto"/>');
        buffer.writeln('      </w:pPr>');
        for (int i = 0; i < lines.length; i++) {
          final line = lines[i].trim();
          if (line.isEmpty) continue;
          buffer.writeln('      <w:r>');
          buffer.writeln('        <w:rPr>');
          buffer.writeln('          <w:rFonts w:ascii="Calibri" w:hAnsi="Calibri"/>');
          buffer.writeln('          <w:sz w:val="22"/>');
          buffer.writeln('        </w:rPr>');
          buffer.writeln('        <w:t xml:space="preserve">${_escapeXml(line)}</w:t>');
          buffer.writeln('      </w:r>');
          if (i < lines.length - 1) {
            buffer.writeln('      <w:r><w:br/></w:r>');
          }
        }
        buffer.writeln('    </w:p>');
      }
    }

    // Section properties
    buffer.writeln('    <w:sectPr>');
    buffer.writeln('      <w:pgSz w:w="11906" w:h="16838"/>');
    buffer.writeln('      <w:pgMar w:top="1440" w:right="1440" w:bottom="1440" w:left="1440" w:header="720" w:footer="720" w:gutter="0"/>');
    buffer.writeln('    </w:sectPr>');

    buffer.writeln('  </w:body>');
    buffer.writeln('</w:document>');
    return buffer.toString();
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

  /// Escapes special XML characters in text content.
  String _escapeXml(String input) {
    return input
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&apos;');
  }
}
