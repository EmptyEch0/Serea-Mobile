import 'dart:io';
import 'package:path_provider/path_provider.dart';
import '../../../../core/services/docx_generator_service.dart';
import '../../domain/models/study_book.dart';

/// Generates a properly formatted .docx file from a [StudyBook].
///
/// Uses [DocxGeneratorService] to produce a valid Office Open XML document
/// with styled headings, body text, bullet lists, and metadata.
class StudyBookDocxExporter {
  final DocxGeneratorService _docxGenerator;

  StudyBookDocxExporter(this._docxGenerator);

  /// Generates a DOCX file and returns the [File] reference.
  Future<File> generateDocx(StudyBook book) async {
    final buffer = StringBuffer();

    // ── Cover Page ──
    buffer.writeln(book.title.toUpperCase());
    buffer.writeln();
    buffer.writeln('OFFLINE INTELLECTUAL COMPANION');
    buffer.writeln();
    buffer.writeln('Author: ${book.author}');
    buffer.writeln('Difficulty Level: ${book.difficulty}');
    buffer.writeln('Output Style: ${book.outputStyle} | Language: ${book.language}');
    buffer.writeln('Compiled Date: ${book.createdAt.toString().split(' ')[0]}');
    buffer.writeln('Revision Version: ${book.version}.0');
    buffer.writeln();
    buffer.writeln('=' * 60);
    buffer.writeln();

    // ── Table of Contents ──
    buffer.writeln('TABLE OF CONTENTS');
    buffer.writeln('-' * 60);
    buffer.writeln();
    for (final opt in book.selectedOptions) {
      buffer.writeln('  • ${_getOptionTitle(opt)}');
    }
    buffer.writeln();
    buffer.writeln('=' * 60);
    buffer.writeln();

    // ── Body Content ──
    // Parse the markdown content into clean text for DOCX
    final lines = book.content.split('\n');
    for (final line in lines) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) {
        buffer.writeln();
        continue;
      }

      // Convert markdown headings to plain uppercase headings
      if (trimmed.startsWith('### ')) {
        buffer.writeln();
        buffer.writeln(trimmed.substring(4).trim());
        buffer.writeln();
      } else if (trimmed.startsWith('## ')) {
        buffer.writeln();
        buffer.writeln(trimmed.substring(3).trim().toUpperCase());
        buffer.writeln();
      } else if (trimmed.startsWith('# ')) {
        buffer.writeln();
        buffer.writeln('=' * 60);
        buffer.writeln(trimmed.substring(2).trim().toUpperCase());
        buffer.writeln('=' * 60);
        buffer.writeln();
      } else if (trimmed.startsWith('- ') || trimmed.startsWith('* ')) {
        buffer.writeln('  • ${trimmed.substring(2).trim()}');
      } else if (RegExp(r'^\d+\.\s').hasMatch(trimmed)) {
        buffer.writeln('  $trimmed');
      } else if (trimmed.startsWith('> ')) {
        buffer.writeln('    "${trimmed.substring(2).trim()}"');
      } else if (trimmed.startsWith('```')) {
        // Skip code fence markers
        continue;
      } else {
        // Strip inline markdown formatting for plain text
        String cleaned = trimmed;
        cleaned = cleaned.replaceAll(RegExp(r'\*\*(.+?)\*\*'), r'\1');
        cleaned = cleaned.replaceAll(RegExp(r'\*(.+?)\*'), r'\1');
        cleaned = cleaned.replaceAll(RegExp(r'`(.+?)`'), r'\1');
        buffer.writeln(cleaned);
      }
    }

    // ── Syllabus Section ──
    if (book.syllabusText.isNotEmpty) {
      buffer.writeln();
      buffer.writeln('=' * 60);
      buffer.writeln('SYLLABUS REFERENCE');
      buffer.writeln('=' * 60);
      buffer.writeln();
      buffer.writeln(book.syllabusText);
    }

    final outputDir = await getTemporaryDirectory();
    final outputPath =
        '${outputDir.path}/${book.title.replaceAll(' ', '_')}_v${book.version}.docx';

    await _docxGenerator.generateDocx(
      text: buffer.toString(),
      outputPath: outputPath,
      title: book.title,
    );

    return File(outputPath);
  }

  static String _getOptionTitle(String opt) {
    switch (opt) {
      case 'summary': return 'Executive Summary';
      case 'chapters': return 'Chapter Summaries';
      case 'topics': return 'Important Topics';
      case 'definitions': return 'Key Definitions';
      case 'formulas': return 'Formula Sheet';
      case 'notes': return 'Revision Notes';
      case 'cheat': return 'Cheat Sheet';
      case 'flashcards': return 'Flashcards';
      case 'mcqs': return 'Multiple Choice Questions';
      case 'short': return 'Short Questions';
      case 'long': return 'Long Questions';
      case 'interview': return 'Interview Questions';
      case 'concepts': return 'Previous Important Concepts';
      case 'predictions': return 'AI Exam Predictions';
      case 'mindmap': return 'Mind Map';
      case 'flowchart': return 'Flow Diagrams';
      default: return opt;
    }
  }
}
