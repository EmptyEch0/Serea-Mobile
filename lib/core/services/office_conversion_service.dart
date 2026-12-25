/// Excel and PowerPoint conversions to and from PDF, done offline.
/// Layout fidelity is approximate by design (spec §7.4).
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:excel_plus/excel_plus.dart' as xl;
import 'package:path/path.dart' as p;
import 'package:pdf/pdf.dart' show PdfPageFormat;
import 'package:pdf/widgets.dart' as pw;
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

class OfficeConversionService {
  pw.Document _doc(pw.Font font) => pw.Document(
    theme: pw.ThemeData.withFont(
      base: font,
      bold: font,
      italic: font,
      boldItalic: font,
    ),
  );

  /// Each sheet: its name, then a table of cell values. No charts or styling.
  Future<Uint8List> excelToPdf(Uint8List xlsx, {required pw.Font font}) {
    final book = xl.Excel.decodeBytes(xlsx);
    final doc = _doc(font);
    for (final entry in book.tables.entries) {
      final rows = [
        for (final row in entry.value.rows)
          [for (final cell in row) cell?.value?.toString() ?? ''],
      ].where((r) => r.any((c) => c.trim().isNotEmpty)).toList();
      if (rows.isEmpty) continue;
      final width = rows.map((r) => r.length).reduce(math.max);
      final data = [
        for (final r in rows) [...r, ...List.filled(width - r.length, '')],
      ];
      doc.addPage(
        pw.MultiPage(
          pageFormat: width > 6 ? PdfPageFormat.a4.landscape : PdfPageFormat.a4,
          build: (_) => [
            pw.Text(entry.key, style: const pw.TextStyle(fontSize: 16)),
            pw.SizedBox(height: 8),
            pw.TableHelper.fromTextArray(
              data: data,
              cellStyle: const pw.TextStyle(fontSize: 9),
              headerStyle: const pw.TextStyle(fontSize: 9),
            ),
          ],
        ),
      );
    }
    if (book.tables.values.every((s) => s.rows.isEmpty)) {
      doc.addPage(pw.Page(build: (_) => pw.Text('This workbook is empty.')));
    }
    return doc.save();
  }

  /// One landscape page per slide: first paragraph as title, the rest as
  /// bullets, then the slide's pictures.
  // ponytail: text that doesn't fit one page is clipped; positions and
  // shapes are ignored.
  Future<Uint8List> pptxToPdf(Uint8List pptx, {required pw.Font font}) {
    final archive = ZipDecoder().decodeBytes(pptx);
    final slideRe = RegExp(r'^ppt/slides/slide(\d+)\.xml$');
    int number(ArchiveFile f) =>
        int.parse(slideRe.firstMatch(f.name)!.group(1)!);
    final slides = archive.files.where((f) => slideRe.hasMatch(f.name)).toList()
      ..sort((a, b) => number(a).compareTo(number(b)));

    final doc = _doc(font);
    for (final slide in slides) {
      final xml = utf8.decode(slide.content as List<int>);
      final paragraphs = [
        for (final para in RegExp(
          r'<a:p[\s>].*?</a:p>',
          dotAll: true,
        ).allMatches(xml))
          RegExp(r'<a:t(?:\s[^>]*)?>([^<]*)</a:t>')
              .allMatches(para.group(0)!)
              .map((t) => _unescape(t.group(1)!))
              .join(),
      ].where((t) => t.trim().isNotEmpty).toList();
      final images = <pw.MemoryImage>[];
      for (final bytes in _slideImages(archive, number(slide))) {
        try {
          images.add(pw.MemoryImage(bytes));
        } catch (_) {
          /* unsupported format (e.g. EMF): skip */
        }
      }
      doc.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4.landscape,
          margin: const pw.EdgeInsets.all(32),
          build: (_) => pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              if (paragraphs.isNotEmpty)
                pw.Text(
                  paragraphs.first,
                  style: const pw.TextStyle(fontSize: 24),
                ),
              pw.SizedBox(height: 12),
              for (final t in paragraphs.skip(1))
                pw.Padding(
                  padding: const pw.EdgeInsets.only(bottom: 6),
                  child: pw.Text(
                    '•  $t',
                    style: const pw.TextStyle(fontSize: 14),
                  ),
                ),
              if (images.isNotEmpty)
                pw.Expanded(
                  child: pw.Row(
                    children: [
                      for (final im in images)
                        pw.Expanded(
                          child: pw.Padding(
                            padding: const pw.EdgeInsets.all(4),
                            child: pw.Image(im, fit: pw.BoxFit.contain),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      );
    }
    return doc.save();
  }

  List<Uint8List> _slideImages(Archive archive, int n) {
    final rels = archive.findFile('ppt/slides/_rels/slide$n.xml.rels');
    if (rels == null) return [];
    final xml = utf8.decode(rels.content as List<int>);
    return [
      for (final rel in RegExp(r'<Relationship\s[^>]*>').allMatches(xml))
        if (rel.group(0)!.contains('/image"'))
          if (RegExp(r'Target="([^"]+)"').firstMatch(rel.group(0)!)
              case final t?)
            if (archive.findFile(
                  p.posix.normalize(p.posix.join('ppt/slides', t.group(1)!)),
                )
                case final f?)
              Uint8List.fromList(f.content as List<int>),
    ];
  }

  String _unescape(String s) => s
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&apos;', "'")
      .replaceAll('&amp;', '&');

  /// One sheet per page ("Page N"). Rows come from text lines at the same
  /// height; a new cell starts at a horizontal gap wider than 0.8 × the row
  /// height. Works for simple tables.
  Future<Uint8List> pdfToExcel(Uint8List pdf) async {
    final doc = sf.PdfDocument(inputBytes: pdf);
    final book = xl.Excel.createExcel();
    final defaultSheet = book.getDefaultSheet()!;
    for (var i = 0; i < doc.pages.count; i++) {
      final sheet = book['Page ${i + 1}'];
      final lines = sf.PdfTextExtractor(doc).extractTextLines(
        startPageIndex: i,
        endPageIndex: i,
      )..sort((a, b) => a.bounds.top.compareTo(b.bounds.top));
      final rows = <List<sf.TextLine>>[];
      for (final line in lines) {
        final last = rows.isEmpty ? null : rows.last.last;
        if (last != null &&
            (last.bounds.center.dy - line.bounds.center.dy).abs() <
                0.5 * math.min(last.bounds.height, line.bounds.height)) {
          rows.last.add(line);
        } else {
          rows.add([line]);
        }
      }
      for (final row in rows) {
        final words =
            [
                for (final l in row) ...l.wordCollection,
              ].where((w) => w.text.trim().isNotEmpty).toList()
              ..sort((a, b) => a.bounds.left.compareTo(b.bounds.left));
        final height = row.map((l) => l.bounds.height).reduce(math.max);
        final cells = <String>[];
        sf.TextWord? prev;
        for (final w in words) {
          if (prev == null ||
              w.bounds.left - prev.bounds.right > 0.8 * height) {
            cells.add(w.text.trim());
          } else {
            cells.last = '${cells.last} ${w.text.trim()}';
          }
          prev = w;
        }
        sheet.appendRow([for (final c in cells) xl.TextCellValue(c)]);
      }
    }
    final pageCount = doc.pages.count;
    doc.dispose();
    if (pageCount > 0) {
      book.setDefaultSheet('Page 1');
      book.delete(defaultSheet);
    }
    return Uint8List.fromList(book.encode()!);
  }

  /// A minimal valid .pptx with one full-slide picture per image.
  Uint8List buildPptxFromImages(
    List<Uint8List> jpegs, {
    required int widthPx,
    required int heightPx,
  }) {
    const cx = 9144000;
    final cy = (cx * heightPx ~/ widthPx).clamp(914400, 51206400);
    const ns =
        'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
        'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" '
        'xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main"';
    const rel =
        'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
    const tree =
        '<p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr><p:grpSpPr/>';
    String rels(List<String> items) =>
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">${items.join()}</Relationships>';
    String r(String id, String type, String target) =>
        '<Relationship Id="$id" Type="$rel/$type" Target="$target"/>';
    const solid = '<a:solidFill><a:schemeClr val="phClr"/></a:solidFill>';
    final n = jpegs.length;

    final files = <String, List<int>>{
      '[Content_Types].xml': utf8.encode(
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Default Extension="jpg" ContentType="image/jpeg"/>'
        '<Override PartName="/ppt/presentation.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.presentation.main+xml"/>'
        '<Override PartName="/ppt/slideMasters/slideMaster1.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slideMaster+xml"/>'
        '<Override PartName="/ppt/slideLayouts/slideLayout1.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slideLayout+xml"/>'
        '<Override PartName="/ppt/theme/theme1.xml" ContentType="application/vnd.openxmlformats-officedocument.theme+xml"/>'
        '${[for (var i = 1; i <= n; i++) '<Override PartName="/ppt/slides/slide$i.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slide+xml"/>'].join()}'
        '</Types>',
      ),
      '_rels/.rels': utf8.encode(
        rels([r('rId1', 'officeDocument', 'ppt/presentation.xml')]),
      ),
      'ppt/presentation.xml': utf8.encode(
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><p:presentation $ns>'
        '<p:sldMasterIdLst><p:sldMasterId id="2147483648" r:id="rId1"/></p:sldMasterIdLst>'
        '<p:sldIdLst>${[for (var i = 1; i <= n; i++) '<p:sldId id="${255 + i}" r:id="rId${i + 2}"/>'].join()}</p:sldIdLst>'
        '<p:sldSz cx="$cx" cy="$cy"/><p:notesSz cx="6858000" cy="9144000"/></p:presentation>',
      ),
      'ppt/_rels/presentation.xml.rels': utf8.encode(
        rels([
          r('rId1', 'slideMaster', 'slideMasters/slideMaster1.xml'),
          r('rId2', 'theme', 'theme/theme1.xml'),
          for (var i = 1; i <= n; i++)
            r('rId${i + 2}', 'slide', 'slides/slide$i.xml'),
        ]),
      ),
      'ppt/slideMasters/slideMaster1.xml': utf8.encode(
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><p:sldMaster $ns>'
        '<p:cSld><p:spTree>$tree</p:spTree></p:cSld>'
        '<p:clrMap bg1="lt1" tx1="dk1" bg2="lt2" tx2="dk2" accent1="accent1" accent2="accent2" accent3="accent3" accent4="accent4" accent5="accent5" accent6="accent6" hlink="hlink" folHlink="folHlink"/>'
        '<p:sldLayoutIdLst><p:sldLayoutId id="2147483649" r:id="rId1"/></p:sldLayoutIdLst></p:sldMaster>',
      ),
      'ppt/slideMasters/_rels/slideMaster1.xml.rels': utf8.encode(
        rels([
          r('rId1', 'slideLayout', '../slideLayouts/slideLayout1.xml'),
          r('rId2', 'theme', '../theme/theme1.xml'),
        ]),
      ),
      'ppt/slideLayouts/slideLayout1.xml': utf8.encode(
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><p:sldLayout $ns type="blank">'
        '<p:cSld name="Blank"><p:spTree>$tree</p:spTree></p:cSld>'
        '<p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr></p:sldLayout>',
      ),
      'ppt/slideLayouts/_rels/slideLayout1.xml.rels': utf8.encode(
        rels([r('rId1', 'slideMaster', '../slideMasters/slideMaster1.xml')]),
      ),
      'ppt/theme/theme1.xml': utf8.encode(
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<a:theme xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" name="Serea"><a:themeElements>'
        '<a:clrScheme name="Serea"><a:dk1><a:sysClr val="windowText" lastClr="000000"/></a:dk1>'
        '<a:lt1><a:sysClr val="window" lastClr="FFFFFF"/></a:lt1>'
        '<a:dk2><a:srgbClr val="0F172A"/></a:dk2><a:lt2><a:srgbClr val="F1F5F9"/></a:lt2>'
        '${['6366F1', '4F46E5', '818CF8', '10B981', 'F59E0B', 'EF4444'].indexed.map((e) => '<a:accent${e.$1 + 1}><a:srgbClr val="${e.$2}"/></a:accent${e.$1 + 1}>').join()}'
        '<a:hlink><a:srgbClr val="3B82F6"/></a:hlink><a:folHlink><a:srgbClr val="8B5CF6"/></a:folHlink></a:clrScheme>'
        '<a:fontScheme name="Serea">'
        '<a:majorFont><a:latin typeface="Calibri"/><a:ea typeface=""/><a:cs typeface=""/></a:majorFont>'
        '<a:minorFont><a:latin typeface="Calibri"/><a:ea typeface=""/><a:cs typeface=""/></a:minorFont></a:fontScheme>'
        '<a:fmtScheme name="Serea"><a:fillStyleLst>$solid$solid$solid</a:fillStyleLst>'
        '<a:lnStyleLst>${'<a:ln w="9525">$solid</a:ln>' * 3}</a:lnStyleLst>'
        '<a:effectStyleLst>${'<a:effectStyle><a:effectLst/></a:effectStyle>' * 3}</a:effectStyleLst>'
        '<a:bgFillStyleLst>$solid$solid$solid</a:bgFillStyleLst></a:fmtScheme>'
        '</a:themeElements></a:theme>',
      ),
      for (var i = 1; i <= n; i++) ...{
        'ppt/slides/slide$i.xml': utf8.encode(
          '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><p:sld $ns><p:cSld><p:spTree>$tree'
          '<p:pic><p:nvPicPr><p:cNvPr id="2" name="Page $i"/><p:cNvPicPr><a:picLocks noChangeAspect="1"/></p:cNvPicPr><p:nvPr/></p:nvPicPr>'
          '<p:blipFill><a:blip r:embed="rId2"/><a:stretch><a:fillRect/></a:stretch></p:blipFill>'
          '<p:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="$cx" cy="$cy"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom></p:spPr></p:pic>'
          '</p:spTree></p:cSld><p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr></p:sld>',
        ),
        'ppt/slides/_rels/slide$i.xml.rels': utf8.encode(
          rels([
            r('rId1', 'slideLayout', '../slideLayouts/slideLayout1.xml'),
            r('rId2', 'image', '../media/image$i.jpg'),
          ]),
        ),
        'ppt/media/image$i.jpg': jpegs[i - 1],
      },
    };
    final archive = Archive();
    files.forEach(
      (name, bytes) => archive.addFile(ArchiveFile(name, bytes.length, bytes)),
    );
    return Uint8List.fromList(ZipEncoder().encode(archive));
  }
}
