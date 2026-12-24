import 'dart:convert';
import 'dart:typed_data';
import 'package:archive/archive.dart';

/// Base class for all parsed DOCX document AST nodes.
abstract class DocxNode {}

/// Represents a formatted run of text inside a paragraph.
class DocxRun {
  final String text;
  final bool isBold;
  final bool isItalic;
  final bool isUnderline;
  final double fontSize; // in pt
  final String? colorHex; // e.g. "FF0000" for red
  final String? backgroundColorHex; // e.g. "FFFF00" for yellow highlight

  const DocxRun({
    required this.text,
    this.isBold = false,
    this.isItalic = false,
    this.isUnderline = false,
    this.fontSize = 11.0,
    this.colorHex,
    this.backgroundColorHex,
  });
}

/// Represents an embedded image in the document (e.g. university logo).
class DocxImageNode extends DocxNode {
  final Uint8List imageBytes;
  final double? widthPt;
  final double? heightPt;
  final String alignment; // 'left', 'center', 'right'

  DocxImageNode({
    required this.imageBytes,
    this.widthPt,
    this.heightPt,
    this.alignment = 'center',
  });
}

/// Represents a paragraph of text with formatting, alignment, and runs.
class DocxParagraphNode extends DocxNode {
  final List<DocxRun> runs;
  final String alignment; // 'left', 'center', 'right', 'justify'
  final double spaceBefore;
  final double spaceAfter;
  final double lineSpacingPt; // 0 = auto (single), from <w:spacing w:line="..."/>
  final double indentLeftPt; // left indent in pt, from <w:ind w:left="..."/>
  final bool isListItem;
  final int listLevel;
  final bool isNumberedList; // true = 1. 2. 3., false = bullet
  final String? numberText; // e.g. "1.", "a)", "i."
  final bool hasPageBreakBefore;
  final List<DocxImageNode> images;

  DocxParagraphNode({
    required this.runs,
    this.alignment = 'left',
    this.spaceBefore = 0.0,
    this.spaceAfter = 4.0,
    this.lineSpacingPt = 0.0,
    this.indentLeftPt = 0.0,
    this.isListItem = false,
    this.listLevel = 0,
    this.isNumberedList = false,
    this.numberText,
    this.hasPageBreakBefore = false,
    this.images = const [],
  });

  /// Helper to get concatenated plain text of the paragraph.
  String get plainText => runs.map((r) => r.text).join();
}

/// Represents a single cell inside a table row.
class DocxTableCellNode {
  final List<DocxParagraphNode> paragraphs;
  final String? backgroundColorHex; // e.g. "FFD700"
  final int gridSpan; // Colspan (default 1)
  final String? vMerge; // Rowspan state: 'restart', 'continue', or null
  final double? widthDxa; // Cell width in twips/dxa
  final String? borderColorHex;

  DocxTableCellNode({
    required this.paragraphs,
    this.backgroundColorHex,
    this.gridSpan = 1,
    this.vMerge,
    this.widthDxa,
    this.borderColorHex,
  });

  String get plainText => paragraphs.map((p) => p.plainText).join('\n');
}

/// Represents a row inside a table.
class DocxTableRowNode {
  final List<DocxTableCellNode> cells;
  final bool isHeader;

  DocxTableRowNode({
    required this.cells,
    this.isHeader = false,
  });
}

/// Represents a multi-column table in the document.
class DocxTableNode extends DocxNode {
  final List<DocxTableRowNode> rows;
  final List<double> columnWidthsDxa; // Width of grid columns in dxa
  final String alignment; // 'left', 'center', 'right'

  DocxTableNode({
    required this.rows,
    this.columnWidthsDxa = const [],
    this.alignment = 'center',
  });
}

/// Represents an explicit manual page break (`<w:br w:type="page"/>`).
class DocxPageBreakNode extends DocxNode {}

/// Page layout settings extracted from <w:sectPr>.
class DocxDocumentSettings {
  final double marginTopPt;
  final double marginRightPt;
  final double marginBottomPt;
  final double marginLeftPt;
  final double pageWidthPt;
  final double pageHeightPt;

  const DocxDocumentSettings({
    this.marginTopPt = 72.0,  // 1 inch default
    this.marginRightPt = 72.0,
    this.marginBottomPt = 72.0,
    this.marginLeftPt = 72.0,
    this.pageWidthPt = 595.28, // A4
    this.pageHeightPt = 841.89,
  });
}

/// Parsed DOCX document model containing ordered AST nodes.
class DocxDocument {
  final List<DocxNode> nodes;
  final int estimatedPageCount;
  final DocxDocumentSettings settings;

  DocxDocument({
    required this.nodes,
    this.estimatedPageCount = 1,
    this.settings = const DocxDocumentSettings(),
  });

  /// Extracts clean full plain text of the document.
  String get fullText {
    final buffer = StringBuffer();
    for (final node in nodes) {
      if (node is DocxParagraphNode) {
        final text = node.plainText;
        if (text.trim().isNotEmpty) {
          if (node.isListItem) {
            buffer.writeln('${"  " * node.listLevel}• $text');
          } else {
            buffer.writeln(text);
          }
        }
      } else if (node is DocxTableNode) {
        buffer.writeln();
        for (final row in node.rows) {
          final cellTexts = row.cells.map((c) => c.plainText.replaceAll('\n', ' ')).join(' | ');
          buffer.writeln('| $cellTexts |');
        }
        buffer.writeln();
      }
    }
    return buffer.toString().trim();
  }
}

/// Robust XML DOM element parser for DOCX XML structure.
class _XmlElement {
  final String name; // e.g. "w:p", "w:r", "w:tbl"
  final Map<String, String> attributes;
  final List<_XmlElement> children;
  String text;

  _XmlElement({
    required this.name,
    required this.attributes,
    required this.children,
    this.text = '',
  });

  _XmlElement? findChild(String tagName) {
    for (final child in children) {
      final childLocal = child.name.split(':').last;
      final tagLocal = tagName.split(':').last;
      if (childLocal == tagLocal) return child;
    }
    return null;
  }

  List<_XmlElement> findChildren(String tagName) {
    final tagLocal = tagName.split(':').last;
    return children.where((child) => child.name.split(':').last == tagLocal).toList();
  }

  String? attr(String attrName) {
    for (final entry in attributes.entries) {
      final attrLocal = entry.key.split(':').last;
      final targetLocal = attrName.split(':').last;
      if (attrLocal == targetLocal) return entry.value;
    }
    return null;
  }
}

/// Service to parse `.docx` files into structured `DocxDocument` ASTs.
class DocxParserService {
  /// Parses bytes of a `.docx` file into a rich `DocxDocument`.
  Future<DocxDocument> parseDocxBytes(Uint8List docxBytes) async {
    final archive = ZipDecoder().decodeBytes(docxBytes);

    // 1. Extract image relationships mapping (rId -> media path)
    final Map<String, String> relsMap = {};
    final relsFile = _findArchiveFile(archive, 'word/_rels/document.xml.rels');
    if (relsFile != null) {
      final relsXml = utf8.decode(relsFile.content as List<int>);
      _parseRels(relsXml, relsMap);
    }

    // 2. Extract media image bytes from archive
    final Map<String, Uint8List> mediaFiles = {};
    for (final file in archive) {
      if (file.isFile && file.name.startsWith('word/media/')) {
        final filename = file.name.replaceFirst('word/', '');
        mediaFiles[filename] = Uint8List.fromList(file.content as List<int>);
        // Also map basename for convenience
        final basename = file.name.split('/').last;
        mediaFiles['media/$basename'] = mediaFiles[filename]!;
      }
    }

    // 3. Parse main document.xml
    final docFile = _findArchiveFile(archive, 'word/document.xml');
    if (docFile == null) {
      throw Exception('Invalid DOCX: word/document.xml not found.');
    }

    final docXml = utf8.decode(docFile.content as List<int>);
    final rootElement = _parseXmlString(docXml);

    final bodyElement = rootElement.findChild('body') ?? rootElement;
    final List<DocxNode> nodes = [];

    // Parse page settings from <w:sectPr> in body
    DocxDocumentSettings settings = const DocxDocumentSettings();

    for (final child in bodyElement.children) {
      final localName = child.name.split(':').last;

      if (localName == 'p') {
        final paragraph = _parseParagraph(child, relsMap, mediaFiles);
        if (paragraph.hasPageBreakBefore) {
          nodes.add(DocxPageBreakNode());
        }
        if (paragraph.images.isNotEmpty) {
          final seenLengths = <int>{};
          for (final img in paragraph.images) {
            if (seenLengths.add(img.imageBytes.length)) {
              nodes.add(img);
            }
          }
        }
        nodes.add(paragraph);
      } else if (localName == 'tbl') {
        final table = _parseTable(child, relsMap, mediaFiles);
        if (table.rows.isNotEmpty) {
          nodes.add(table);
        }
      } else if (localName == 'sectPr') {
        // Extract page margins and size from section properties
        settings = _parseSectionProperties(child);
      }
    }

    // Estimate total manual page breaks + paragraph count ratio
    int pageBreaks = nodes.whereType<DocxPageBreakNode>().length;
    int estimatedPages = (pageBreaks + (nodes.length / 25).ceil()).clamp(1, 1000);

    return DocxDocument(
      nodes: nodes,
      estimatedPageCount: estimatedPages,
      settings: settings,
    );
  }

  /// Parses <w:sectPr> to extract page margins and size.
  DocxDocumentSettings _parseSectionProperties(_XmlElement sectPr) {
    double marginTop = 72.0;
    double marginRight = 72.0;
    double marginBottom = 72.0;
    double marginLeft = 72.0;
    double pageWidth = 595.28;
    double pageHeight = 841.89;

    final pgMar = sectPr.findChild('pgMar');
    if (pgMar != null) {
      final topStr = pgMar.attr('top');
      final rightStr = pgMar.attr('right');
      final bottomStr = pgMar.attr('bottom');
      final leftStr = pgMar.attr('left');
      // Twips to points: divide by 20
      if (topStr != null) marginTop = (double.tryParse(topStr) ?? 1440) / 20.0;
      if (rightStr != null) marginRight = (double.tryParse(rightStr) ?? 1440) / 20.0;
      if (bottomStr != null) marginBottom = (double.tryParse(bottomStr) ?? 1440) / 20.0;
      if (leftStr != null) marginLeft = (double.tryParse(leftStr) ?? 1440) / 20.0;
    }

    final pgSz = sectPr.findChild('pgSz');
    if (pgSz != null) {
      final wStr = pgSz.attr('w');
      final hStr = pgSz.attr('h');
      if (wStr != null) pageWidth = (double.tryParse(wStr) ?? 11906) / 20.0;
      if (hStr != null) pageHeight = (double.tryParse(hStr) ?? 16838) / 20.0;
    }

    return DocxDocumentSettings(
      marginTopPt: marginTop,
      marginRightPt: marginRight,
      marginBottomPt: marginBottom,
      marginLeftPt: marginLeft,
      pageWidthPt: pageWidth,
      pageHeightPt: pageHeight,
    );
  }

  ArchiveFile? _findArchiveFile(Archive archive, String path) {
    for (final file in archive) {
      if (file.name.toLowerCase() == path.toLowerCase()) {
        return file;
      }
    }
    return null;
  }

  void _parseRels(String xmlString, Map<String, String> relsMap) {
    final root = _parseXmlString(xmlString);
    final relationships = root.findChildren('Relationship');
    for (final rel in relationships) {
      final id = rel.attr('Id');
      final target = rel.attr('Target');
      if (id != null && target != null) {
        relsMap[id] = target;
      }
    }
  }

  bool _hasTagRecursive(_XmlElement el, String targetLocalName, [String? attrType]) {
    final local = el.name.split(':').last;
    if (local == targetLocalName) {
      if (attrType == null) return true;
      if (el.attr('type') == attrType || el.attr('val') == attrType) return true;
    }
    for (final child in el.children) {
      if (_hasTagRecursive(child, targetLocalName, attrType)) return true;
    }
    return false;
  }

  DocxParagraphNode _parseParagraph(
    _XmlElement pEl,
    Map<String, String> relsMap,
    Map<String, Uint8List> mediaFiles,
  ) {
    String alignment = 'left';
    double spaceBefore = 0.0;
    double spaceAfter = 3.0;
    double lineSpacingPt = 1.0; // 1.0 = single line spacing
    double indentLeftPt = 0.0;
    bool isListItem = false;
    int listLevel = 0;
    bool isNumberedList = false;
    String? numberText;
    bool hasPageBreakBefore = false;

    final pPr = pEl.findChild('pPr');
    if (pPr != null) {
      // Explicit paragraph pageBreakBefore (<w:pPr><w:pageBreakBefore/>)
      final pbb = pPr.findChild('pageBreakBefore');
      if (pbb != null) {
        final val = pbb.attr('val')?.toLowerCase();
        if (val == null || val == 'true' || val == '1' || val == 'on') {
          hasPageBreakBefore = true;
        }
      }

      // Alignment
      final jc = pPr.findChild('jc');
      if (jc != null) {
        final val = jc.attr('val') ?? 'left';
        alignment = val == 'both' ? 'justify' : val;
      }

      // Spacing: before, after, and line
      final spacing = pPr.findChild('spacing');
      if (spacing != null) {
        final beforeStr = spacing.attr('before');
        final afterStr = spacing.attr('after');
        final lineStr = spacing.attr('line');
        final lineRule = spacing.attr('lineRule')?.toLowerCase() ?? 'auto';

        if (beforeStr != null) {
          spaceBefore = ((double.tryParse(beforeStr) ?? 0) / 20.0).clamp(0.0, 14.0);
        }
        if (afterStr != null) {
          spaceAfter = ((double.tryParse(afterStr) ?? 60) / 20.0).clamp(0.0, 12.0);
        }

        if (lineStr != null) {
          final val = double.tryParse(lineStr) ?? 240.0;
          if (lineRule == 'auto') {
            // In Word auto mode, 240 = 1.0 line, 276 = 1.15 line, 360 = 1.5 line, 480 = 2.0 line
            lineSpacingPt = (val / 240.0).clamp(0.7, 3.0);
          } else {
            // In exact/atLeast mode, value is in twips (240 twips = 12pt = 1.0 line)
            lineSpacingPt = ((val / 20.0) / 12.0).clamp(0.7, 3.0);
          }
        }
      }

      // Indentation: <w:ind w:left="..." />
      final ind = pPr.findChild('ind');
      if (ind != null) {
        final leftStr = ind.attr('left');
        if (leftStr != null) indentLeftPt = (double.tryParse(leftStr) ?? 0) / 20.0;
      }

      // List detection <w:numPr>
      final numPr = pPr.findChild('numPr');
      if (numPr != null) {
        isListItem = true;
        final ilvl = numPr.findChild('ilvl');
        if (ilvl != null) {
          listLevel = int.tryParse(ilvl.attr('val') ?? '0') ?? 0;
        }
      }
    }

    final List<DocxRun> runs = [];
    final List<DocxImageNode> images = [];

    for (final child in pEl.children) {
      final localName = child.name.split(':').last;

      if (localName == 'br') {
        final type = child.attr('type')?.toLowerCase();
        if (type == 'page') {
          hasPageBreakBefore = true;
        }
      } else if (localName == 'r') {
        // Explicit manual page break in run: <w:r><w:br w:type="page"/></w:r>
        final br = child.findChild('br');
        if (br != null) {
          final type = br.attr('type')?.toLowerCase();
          if (type == 'page') {
            hasPageBreakBefore = true;
          }
        }
        // Check for images in run <w:drawing> or <w:pict>
        final drawing = child.findChild('drawing') ?? child.findChild('pict');
        if (drawing != null) {
          final imgNode = _parseImageFromDrawing(drawing, relsMap, mediaFiles, alignment);
          if (imgNode != null) images.add(imgNode);
        }

        // Parse text run <w:t>
        final tEl = child.findChild('t');
        if (tEl != null && tEl.text.isNotEmpty) {
          final runPr = child.findChild('rPr');
          bool isBold = false;
          bool isItalic = false;
          bool isUnderline = false;
          double fontSize = 11.0;
          String? colorHex;
          String? backgroundColorHex;

          if (runPr != null) {
            final b = runPr.findChild('b');
            if (b != null) {
              final val = b.attr('val');
              isBold = val == null || val == 'true' || val == '1';
            }

            final i = runPr.findChild('i');
            if (i != null) {
              final val = i.attr('val');
              isItalic = val == null || val == 'true' || val == '1';
            }

            final u = runPr.findChild('u');
            if (u != null) isUnderline = true;

            final sz = runPr.findChild('sz');
            if (sz != null) {
              final val = double.tryParse(sz.attr('val') ?? '22');
              if (val != null) fontSize = val / 2.0; // half-points to pt
            }

            final color = runPr.findChild('color');
            if (color != null) {
              final val = color.attr('val');
              if (val != null && val != 'auto' && val.length == 6) {
                colorHex = val;
              }
            }

            final shd = runPr.findChild('shd');
            if (shd != null) {
              final val = shd.attr('fill');
              if (val != null && val != 'auto' && val.length == 6) {
                backgroundColorHex = val;
              }
            }
          }

          runs.add(DocxRun(
            text: tEl.text,
            isBold: isBold,
            isItalic: isItalic,
            isUnderline: isUnderline,
            fontSize: fontSize,
            colorHex: colorHex,
            backgroundColorHex: backgroundColorHex,
          ));
        }
      } else if (localName == 'hyperlink') {
        // Hyperlink contains runs
        for (final rChild in child.findChildren('r')) {
          final tEl = rChild.findChild('t');
          if (tEl != null && tEl.text.isNotEmpty) {
            runs.add(DocxRun(text: tEl.text, colorHex: '0000FF', isUnderline: true));
          }
        }
      }
    }

    // Heuristic: detect numbered list from first run text
    if (isListItem && runs.isNotEmpty) {
      final firstText = runs.first.text.trim();
      if (RegExp(r'^\d+[\.\)]').hasMatch(firstText)) {
        isNumberedList = true;
        final match = RegExp(r'^(\d+[\.\)])').firstMatch(firstText);
        if (match != null) numberText = match.group(1);
      } else if (RegExp(r'^[a-zA-Z][\.\)]').hasMatch(firstText)) {
        isNumberedList = true;
        final match = RegExp(r'^([a-zA-Z][\.\)])').firstMatch(firstText);
        if (match != null) numberText = match.group(1);
      }
    }

    return DocxParagraphNode(
      runs: runs,
      alignment: alignment,
      spaceBefore: spaceBefore,
      spaceAfter: spaceAfter,
      lineSpacingPt: lineSpacingPt,
      indentLeftPt: indentLeftPt,
      isListItem: isListItem,
      listLevel: listLevel,
      isNumberedList: isNumberedList,
      numberText: numberText,
      hasPageBreakBefore: hasPageBreakBefore,
      images: images,
    );
  }

  DocxImageNode? _parseImageFromDrawing(
    _XmlElement drawingEl,
    Map<String, String> relsMap,
    Map<String, Uint8List> mediaFiles,
    String alignment,
  ) {
    // Recursively find blip element with r:embed or r:id
    _XmlElement? findBlip(_XmlElement el) {
      final name = el.name.split(':').last;
      if (name == 'blip' || name == 'imagedata') return el;
      for (final c in el.children) {
        final res = findBlip(c);
        if (res != null) return res;
      }
      return null;
    }

    final blip = findBlip(drawingEl);
    if (blip == null) return null;

    final embedId = blip.attr('embed') ?? blip.attr('id');
    if (embedId == null) return null;

    final targetPath = relsMap[embedId];
    if (targetPath == null) return null;

    // Resolve target path to media file
    final cleanPath = targetPath.replaceAll('\\', '/');
    final mediaKey = cleanPath.startsWith('media/') ? cleanPath : 'media/${cleanPath.split('/').last}';

    final bytes = mediaFiles[mediaKey] ?? mediaFiles['media/${cleanPath.split('/').last}'];
    if (bytes == null || bytes.isEmpty) return null;

    double? widthPt;
    double? heightPt;

    _XmlElement? findExtent(_XmlElement el) {
      final name = el.name.split(':').last;
      if (name == 'extent' || name == 'ext') return el;
      for (final c in el.children) {
        final res = findExtent(c);
        if (res != null) return res;
      }
      return null;
    }

    final extentEl = findExtent(drawingEl);
    if (extentEl != null) {
      final cxStr = extentEl.attr('cx');
      final cyStr = extentEl.attr('cy');
      if (cxStr != null && cyStr != null) {
        final cx = double.tryParse(cxStr);
        final cy = double.tryParse(cyStr);
        if (cx != null && cy != null && cx > 0 && cy > 0) {
          widthPt = (cx / 12700.0).clamp(20.0, 500.0);
          heightPt = (cy / 12700.0).clamp(20.0, 650.0);
        }
      }
    }

    return DocxImageNode(
      imageBytes: bytes,
      alignment: alignment,
      widthPt: widthPt ?? 160.0,
      heightPt: heightPt ?? 160.0,
    );
  }

  DocxTableNode _parseTable(
    _XmlElement tblEl,
    Map<String, String> relsMap,
    Map<String, Uint8List> mediaFiles,
  ) {
    String alignment = 'center';

    final tblPr = tblEl.findChild('tblPr');
    if (tblPr != null) {
      final jc = tblPr.findChild('jc');
      if (jc != null) alignment = jc.attr('val') ?? 'center';
    }

    // Parse column widths from <w:tblGrid><w:gridCol w:w="..."/>
    final List<double> columnWidthsDxa = [];
    final tblGrid = tblEl.findChild('tblGrid');
    if (tblGrid != null) {
      for (final gridCol in tblGrid.findChildren('gridCol')) {
        final wStr = gridCol.attr('w');
        if (wStr != null) {
          columnWidthsDxa.add(double.tryParse(wStr) ?? 1000.0);
        }
      }
    }

    final List<DocxTableRowNode> rows = [];
    bool isFirstRow = true;

    for (final child in tblEl.children) {
      if (child.name.split(':').last == 'tr') {
        final List<DocxTableCellNode> cells = [];
        final trPr = child.findChild('trPr');
        final isHeaderRow = isFirstRow || (trPr != null && trPr.findChild('tblHeader') != null);
        isFirstRow = false;

        for (final tc in child.findChildren('tc')) {
          final List<DocxParagraphNode> paragraphs = [];
          String? backgroundColorHex;
          int gridSpan = 1;
          String? vMerge;
          double? widthDxa;

          final tcPr = tc.findChild('tcPr');
          if (tcPr != null) {
            // Background shading fill
            final shd = tcPr.findChild('shd');
            if (shd != null) {
              final fill = shd.attr('fill');
              if (fill != null && fill != 'auto' && fill.length == 6) {
                backgroundColorHex = fill;
              }
            }

            // Colspan <w:gridSpan w:val="N"/>
            final gridSpanEl = tcPr.findChild('gridSpan');
            if (gridSpanEl != null) {
              gridSpan = int.tryParse(gridSpanEl.attr('val') ?? '1') ?? 1;
            }

            // Rowspan <w:vMerge w:val="restart|continue"/>
            final vMergeEl = tcPr.findChild('vMerge');
            if (vMergeEl != null) {
              vMerge = vMergeEl.attr('val') ?? 'continue';
            }

            // Cell width <w:tcW w:w="..."/>
            final tcW = tcPr.findChild('tcW');
            if (tcW != null) {
              widthDxa = double.tryParse(tcW.attr('w') ?? '0');
            }
          }

          // Parse paragraphs inside cell
          for (final p in tc.findChildren('p')) {
            paragraphs.add(_parseParagraph(p, relsMap, mediaFiles));
          }

          cells.add(DocxTableCellNode(
            paragraphs: paragraphs,
            backgroundColorHex: backgroundColorHex,
            gridSpan: gridSpan,
            vMerge: vMerge,
            widthDxa: widthDxa,
          ));
        }

        rows.add(DocxTableRowNode(cells: cells, isHeader: isHeaderRow));
      }
    }

    return DocxTableNode(
      rows: rows,
      columnWidthsDxa: columnWidthsDxa,
      alignment: alignment,
    );
  }

  /// Parses XML string into lightweight `_XmlElement` tree structure.
  _XmlElement _parseXmlString(String xmlString) {
    final cleanXml = xmlString.replaceAll(RegExp(r'<!--[\s\S]*?-->'), '');
    final tagRegex = RegExp(r'<([^>]+)>');
    final matches = tagRegex.allMatches(cleanXml).toList();

    _XmlElement root = _XmlElement(name: 'root', attributes: {}, children: [], text: '');
    List<_XmlElement> stack = [root];

    int lastEnd = 0;

    for (final match in matches) {
      final tagContent = match.group(1)!.trim();
      final tagStart = match.start;

      // Extract text content before this tag
      if (tagStart > lastEnd && stack.isNotEmpty) {
        final textBetween = _decodeXmlEntities(cleanXml.substring(lastEnd, tagStart));
        if (textBetween.isNotEmpty) {
          stack.last.text += textBetween;
        }
      }
      lastEnd = match.end;

      if (tagContent.startsWith('?') || tagContent.startsWith('!')) {
        continue; // Skip xml declarations and DOCTYPE
      }

      if (tagContent.startsWith('/')) {
        // Closing tag
        if (stack.length > 1) {
          stack.removeLast();
        }
      } else {
        // Opening or self-closing tag
        final isSelfClosing = tagContent.endsWith('/');
        final contentClean = isSelfClosing ? tagContent.substring(0, tagContent.length - 1).trim() : tagContent;

        final spaceIdx = contentClean.indexOf(RegExp(r'\s'));
        final tagName = spaceIdx == -1 ? contentClean : contentClean.substring(0, spaceIdx);

        final attributes = <String, String>{};
        if (spaceIdx != -1) {
          final attrStr = contentClean.substring(spaceIdx + 1);
          _extractXmlAttributes(attrStr, attributes);
        }

        final element = _XmlElement(
          name: tagName,
          attributes: attributes,
          children: [],
          text: '',
        );

        if (stack.isNotEmpty) {
          stack.last.children.add(element);
        }

        if (!isSelfClosing) {
          stack.add(element);
        }
      }
    }

    return root.children.isNotEmpty ? root.children.first : root;
  }

  String _decodeXmlEntities(String str) {
    return str
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&amp;', '&')
        .replaceAll('&quot;', '"')
        .replaceAll('&apos;', "'");
  }

  void _extractXmlAttributes(String attrStr, Map<String, String> attributes) {
    int i = 0;
    final len = attrStr.length;

    while (i < len) {
      while (i < len && attrStr[i].codeUnitAt(0) <= 32) {
        i++;
      }
      if (i >= len) break;

      int keyStart = i;
      while (i < len && attrStr[i] != '=' && attrStr[i].codeUnitAt(0) > 32) {
        i++;
      }
      if (keyStart == i) break;

      final key = attrStr.substring(keyStart, i).trim();

      while (i < len && (attrStr[i] == '=' || attrStr[i].codeUnitAt(0) <= 32)) {
        i++;
      }
      if (i >= len) break;

      final quote = attrStr[i];
      if (quote == '"' || quote == "'") {
        i++;
        int valStart = i;
        while (i < len && attrStr[i] != quote) {
          i++;
        }
        final val = attrStr.substring(valStart, i);
        if (i < len) i++;
        if (key.isNotEmpty) attributes[key] = val;
      } else {
        int valStart = i;
        while (i < len && attrStr[i].codeUnitAt(0) > 32) {
          i++;
        }
        final val = attrStr.substring(valStart, i);
        if (key.isNotEmpty) attributes[key] = val;
      }
    }
  }
}
