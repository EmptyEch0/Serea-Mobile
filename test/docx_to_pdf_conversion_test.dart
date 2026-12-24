import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:archive/archive.dart';
import 'package:serea/core/services/docx_parser_service.dart';
import 'package:serea/core/services/docx_to_pdf_service.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

/// Helper to create an in-memory DOCX file bytes for testing.
Uint8List createTestDocxBytes({
  required String documentXmlContent,
}) {
  final archive = Archive();

  // [Content_Types].xml
  final contentTypesXml = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
  <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
  <Default Extension="xml" ContentType="application/xml"/>
  <Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>
</Types>''';
  final ctBytes = utf8.encode(contentTypesXml);
  archive.addFile(ArchiveFile('[Content_Types].xml', ctBytes.length, ctBytes));

  // _rels/.rels
  final relsXml = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>
</Relationships>''';
  final relsBytes = utf8.encode(relsXml);
  archive.addFile(ArchiveFile('_rels/.rels', relsBytes.length, relsBytes));

  // word/document.xml
  final docBytes = utf8.encode(documentXmlContent);
  archive.addFile(ArchiveFile('word/document.xml', docBytes.length, docBytes));

  final zipBytes = ZipEncoder().encode(archive)!;
  return Uint8List.fromList(zipBytes);
}

void main() {
  group('DOCX Parser & PDF Conversion Tests', () {
    late DocxParserService parserService;
    late DocxToPdfService pdfService;

    setUp(() {
      parserService = DocxParserService();
      pdfService = DocxToPdfService();
    });

    test('Does NOT create false page breaks for soft pagination tags (<w:lastRenderedPageBreak/>)', () async {
      final docXml = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
  <w:body>
    <w:p>
      <w:r><w:t>Paragraph 1 on Page 1.</w:t></w:r>
    </w:p>
    <w:p>
      <w:r>
        <w:lastRenderedPageBreak/>
        <w:t>Paragraph 2 after soft page break.</w:t>
      </w:r>
    </w:p>
    <w:p>
      <w:pPr><w:sectPr/></w:pPr>
      <w:r><w:t>Paragraph 3 with section properties.</w:t></w:r>
    </w:p>
  </w:body>
</w:document>''';

      final docxBytes = createTestDocxBytes(documentXmlContent: docXml);
      final parsedDoc = await parserService.parseDocxBytes(docxBytes);

      // Should NOT have any hard DocxPageBreakNode for soft breaks or sectPr
      final pageBreaks = parsedDoc.nodes.whereType<DocxPageBreakNode>().toList();
      expect(pageBreaks.length, 0, reason: 'Soft breaks and sectPr must not create hard page break nodes');

      // Convert to PDF
      final pdfBytes = await pdfService.generatePdfFromDocx(parsedDoc);
      expect(pdfBytes, isNotEmpty);

      // Verify the generated PDF page count using Syncfusion
      final sfDoc = sf.PdfDocument(inputBytes: pdfBytes);
      expect(sfDoc.pages.count, 1, reason: 'Small 3-paragraph document should fit on a single PDF page');
      sfDoc.dispose();
    });

    test('Correctly recognizes explicit manual user page breaks (<w:br w:type="page"/> and <w:pageBreakBefore/>)', () async {
      final docXml = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
  <w:body>
    <w:p>
      <w:r><w:t>Content on Page 1.</w:t></w:r>
    </w:p>
    <w:p>
      <w:r>
        <w:br w:type="page"/>
        <w:t>Content on Page 2 after explicit break.</w:t>
      </w:r>
    </w:p>
    <w:p>
      <w:pPr>
        <w:pageBreakBefore w:val="true"/>
      </w:pPr>
      <w:r><w:t>Content on Page 3 after pageBreakBefore property.</w:t></w:r>
    </w:p>
  </w:body>
</w:document>''';

      final docxBytes = createTestDocxBytes(documentXmlContent: docXml);
      final parsedDoc = await parserService.parseDocxBytes(docxBytes);

      final pageBreaks = parsedDoc.nodes.whereType<DocxPageBreakNode>().toList();
      expect(pageBreaks.length, 2, reason: 'Must detect exactly 2 explicit manual page breaks');

      final pdfBytes = await pdfService.generatePdfFromDocx(parsedDoc);
      final sfDoc = sf.PdfDocument(inputBytes: pdfBytes);
      expect(sfDoc.pages.count, 3, reason: 'PDF must have exactly 3 pages matching the explicit page breaks');
      sfDoc.dispose();
    });

    test('Correctly parses line spacing and paragraph margins without inflating vertical gaps', () async {
      final docXml = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
  <w:body>
    <w:p>
      <w:pPr>
        <w:spacing w:before="120" w:after="160" w:line="240" w:lineRule="auto"/>
      </w:pPr>
      <w:r><w:t>Paragraph with standard single line spacing and 8pt after.</w:t></w:r>
    </w:p>
    <w:p>
      <w:pPr>
        <w:spacing w:line="360" w:lineRule="auto"/>
      </w:pPr>
      <w:r><w:t>Paragraph with 1.5 line spacing.</w:t></w:r>
    </w:p>
  </w:body>
</w:document>''';

      final docxBytes = createTestDocxBytes(documentXmlContent: docXml);
      final parsedDoc = await parserService.parseDocxBytes(docxBytes);

      final p1 = parsedDoc.nodes[0] as DocxParagraphNode;
      expect(p1.spaceBefore, 6.0); // 120 twips = 6pt
      expect(p1.spaceAfter, 8.0);  // 160 twips = 8pt
      expect(p1.lineSpacingPt, 1.0); // 240 / 240 = 1.0x line multiplier

      final p2 = parsedDoc.nodes[1] as DocxParagraphNode;
      expect(p2.lineSpacingPt, 1.5); // 360 / 240 = 1.5x line multiplier
    });

    test('Collapses excessive blank paragraphs so empty lines do not inflate page count', () async {
      final docXml = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
  <w:body>
    <w:p><w:r><w:t>Heading</w:t></w:r></w:p>
    <w:p/>
    <w:p/>
    <w:p/>
    <w:p/>
    <w:p/>
    <w:p><w:r><w:t>Content following several blank lines</w:t></w:r></w:p>
  </w:body>
</w:document>''';

      final docxBytes = createTestDocxBytes(documentXmlContent: docXml);
      final parsedDoc = await parserService.parseDocxBytes(docxBytes);

      final pdfBytes = await pdfService.generatePdfFromDocx(parsedDoc);
      final sfDoc = sf.PdfDocument(inputBytes: pdfBytes);
      expect(sfDoc.pages.count, 1, reason: 'Consecutive blank paragraphs must be collapsed into tight spacers');
      sfDoc.dispose();
    });

    test('Multi-page document simulation with realistic paragraphs converts accurately', () async {
      final sb = StringBuffer();
      sb.writeln('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>');
      sb.writeln('<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">');
      sb.writeln('<w:body>');

      // Generate 3 logical sections of text (~3 pages worth in Word)
      for (int page = 1; page <= 3; page++) {
        sb.writeln('<w:p><w:pPr><w:jc w:val="center"/></w:pPr><w:r><w:rPr><w:b/><w:sz w:val="32"/></w:rPr><w:t>Chapter $page Header</w:t></w:r></w:p>');
        for (int p = 1; p <= 6; p++) {
          sb.writeln('<w:p><w:pPr><w:spacing w:after="120" w:line="240" w:lineRule="auto"/></w:pPr><w:r><w:t>This is paragraph $p in section $page. It contains standard descriptive text with normal line height and moderate paragraph margins to ensure clean, natural flow across the document pages without artificial gap expansion.</w:t></w:r></w:p>');
        }
        if (page < 3) {
          sb.writeln('<w:p><w:r><w:br w:type="page"/></w:r></w:p>');
        }
      }

      sb.writeln('</w:body>');
      sb.writeln('</w:document>');

      final docxBytes = createTestDocxBytes(documentXmlContent: sb.toString());
      final parsedDoc = await parserService.parseDocxBytes(docxBytes);
      final result = await pdfService.generatePdfWithVerification(parsedDoc);

      expect(result.pdfPageCount, 3, reason: 'Document designed for 3 pages with explicit breaks should convert to exactly 3 PDF pages');
    });
  });
}
