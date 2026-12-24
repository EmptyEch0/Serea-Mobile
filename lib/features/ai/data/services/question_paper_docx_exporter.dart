import 'dart:io';
import 'package:path_provider/path_provider.dart';
import '../../../../core/services/docx_generator_service.dart';
import '../../domain/models/question_paper.dart';

class QuestionPaperDocxExporter {
  final DocxGeneratorService _docxGenerator;

  QuestionPaperDocxExporter(this._docxGenerator);

  /// Generates a Microsoft Word (.docx) file from a [QuestionPaper].
  Future<File> generateDocx(QuestionPaper paper) async {
    final buffer = StringBuffer();

    // ── Document Title & Metadata ──
    buffer.writeln(paper.institutionName.toUpperCase());
    buffer.writeln(paper.title.toUpperCase());
    buffer.writeln('Subject: ${paper.subjectName}');
    buffer.writeln('Time Allowed: ${paper.duration} | Maximum Marks: ${paper.totalMarks}');
    buffer.writeln('=' * 60);
    buffer.writeln();

    // ── General Instructions ──
    if (paper.generalInstructions.isNotEmpty) {
      buffer.writeln('GENERAL INSTRUCTIONS:');
      for (final inst in paper.generalInstructions) {
        buffer.writeln('  • $inst');
      }
      buffer.writeln('-' * 60);
      buffer.writeln();
    }

    // ── Sections & Questions ──
    int globalQNum = 1;

    for (final section in paper.sections) {
      buffer.writeln();
      buffer.writeln(section.title.toUpperCase());
      if (section.instruction != null && section.instruction!.isNotEmpty) {
        buffer.writeln('(${section.instruction})');
      }
      buffer.writeln();

      for (final q in section.items) {
        final qNum = q.number > 0 ? q.number : globalQNum;
        globalQNum++;

        buffer.writeln('Q$qNum. ${q.text}  [${q.marks} Mark${q.marks > 1 ? "s" : ""}]');

        if (q.options != null && q.options!.isNotEmpty) {
          for (int i = 0; i < q.options!.length; i++) {
            final optionLetter = String.fromCharCode(65 + i);
            buffer.writeln('   ($optionLetter) ${q.options![i]}');
          }
        }
        buffer.writeln();
      }
    }

    // ── Answer Key ──
    final hasAnswers = paper.sections.any(
      (s) => s.items.any((q) => q.answerKey != null && q.answerKey!.isNotEmpty),
    );

    if (hasAnswers) {
      buffer.writeln();
      buffer.writeln('=' * 60);
      buffer.writeln('ANSWER KEY & SOLUTIONS');
      buffer.writeln('=' * 60);
      buffer.writeln();

      int ansNum = 1;
      for (final section in paper.sections) {
        for (final q in section.items) {
          if (q.answerKey != null && q.answerKey!.isNotEmpty) {
            final qNum = q.number > 0 ? q.number : ansNum;
            buffer.writeln('Q$qNum Answer: ${q.answerKey}');
            buffer.writeln();
          }
          ansNum++;
        }
      }
    }

    final outputDir = await getTemporaryDirectory();
    final outputPath = '${outputDir.path}/Question_Paper_${DateTime.now().millisecondsSinceEpoch}.docx';

    await _docxGenerator.generateDocx(
      text: buffer.toString(),
      outputPath: outputPath,
      title: paper.title,
    );

    return File(outputPath);
  }
}
