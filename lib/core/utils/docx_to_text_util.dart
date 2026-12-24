/// Lightweight DOCX text extraction utility.
///
/// Replaces the `docx_to_text` package to avoid its `archive` v3.x
/// dependency conflict. Extracts plain text from .docx files by reading
/// the `word/document.xml` entry from the ZIP archive and parsing
/// `<w:t>` text nodes.
import 'dart:convert';
import 'dart:typed_data';
import 'package:archive/archive.dart';

/// Extracts plain text from DOCX [bytes].
///
/// DOCX files are ZIP archives containing XML. The main body text lives
/// in `word/document.xml` inside `<w:t>` elements. This function unzips
/// the archive, reads that file, and concatenates all text runs, inserting
/// newlines at paragraph boundaries (`</w:p>`).
String docxToText(Uint8List bytes) {
  final archive = ZipDecoder().decodeBytes(bytes);
  final documentFile = archive.findFile('word/document.xml');
  if (documentFile == null) return '';

  final xmlContent = utf8.decode(documentFile.content as List<int>);

  // Split by paragraph end tags to get paragraph boundaries
  final paragraphs = xmlContent.split('</w:p>');
  final buffer = StringBuffer();

  for (final paragraph in paragraphs) {
    // Extract all <w:t ...>text</w:t> content from this paragraph
    final textRegex = RegExp(r'<w:t[^>]*>([^<]*)</w:t>');
    final matches = textRegex.allMatches(paragraph);
    final paragraphText = matches.map((m) => m.group(1) ?? '').join();

    if (paragraphText.trim().isNotEmpty) {
      buffer.writeln(paragraphText);
    }
  }

  return buffer.toString().trim();
}
