import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../../domain/models/question_paper.dart';

class QuestionPaperPdfExporter {
  /// Generates a PDF file from a [QuestionPaper].
  static Future<File> generatePdf(QuestionPaper paper) async {
    final pdf = pw.Document();

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(40),
        header: (context) {
          if (context.pageNumber == 1) return pw.SizedBox();
          return pw.Container(
            alignment: pw.Alignment.centerRight,
            margin: const pw.EdgeInsets.only(bottom: 12),
            padding: const pw.EdgeInsets.only(bottom: 4),
            decoration: const pw.BoxDecoration(
              border: pw.Border(
                bottom: pw.BorderSide(color: PdfColors.grey400, width: 0.5),
              ),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(
                  paper.subjectName.toUpperCase(),
                  style: pw.TextStyle(
                    fontSize: 8,
                    color: PdfColors.grey700,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.Text(
                  paper.title,
                  style: pw.TextStyle(
                    fontSize: 8,
                    color: PdfColors.grey700,
                    fontStyle: pw.FontStyle.italic,
                  ),
                ),
              ],
            ),
          );
        },
        footer: (context) {
          return pw.Container(
            alignment: pw.Alignment.centerRight,
            margin: const pw.EdgeInsets.only(top: 16),
            padding: const pw.EdgeInsets.only(top: 4),
            decoration: const pw.BoxDecoration(
              border: pw.Border(
                top: pw.BorderSide(color: PdfColors.grey400, width: 0.5),
              ),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(
                  'DocFusion AI • Exam Paper Generator',
                  style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600),
                ),
                pw.Text(
                  'Page ${context.pageNumber} of ${context.pagesCount}',
                  style: pw.TextStyle(
                    fontSize: 8,
                    color: PdfColors.grey800,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ],
            ),
          );
        },
        build: (context) {
          final widgets = <pw.Widget>[];

          // ── Header Block ──
          widgets.add(
            pw.Center(
              child: pw.Column(
                children: [
                  pw.Text(
                    paper.institutionName.toUpperCase(),
                    style: pw.TextStyle(
                      fontSize: 14,
                      fontWeight: pw.FontWeight.bold,
                      letterSpacing: 1.2,
                    ),
                  ),
                  pw.SizedBox(height: 4),
                  pw.Text(
                    paper.title.toUpperCase(),
                    style: pw.TextStyle(
                      fontSize: 16,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.blue900,
                    ),
                  ),
                  pw.SizedBox(height: 4),
                  pw.Text(
                    'Subject: ${paper.subjectName}',
                    style: pw.TextStyle(
                      fontSize: 11,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.SizedBox(height: 12),
                  pw.Container(
                    padding: const pw.EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: pw.BoxDecoration(
                      border: pw.Border.all(color: PdfColors.black, width: 0.8),
                      borderRadius: const pw.BorderRadius.all(pw.Radius.circular(2)),
                    ),
                    child: pw.Row(
                      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                      children: [
                        pw.Text(
                          'Time Allowed: ${paper.duration}',
                          style: pw.TextStyle(
                            fontSize: 10,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                        pw.Text(
                          'Maximum Marks: ${paper.totalMarks}',
                          style: pw.TextStyle(
                            fontSize: 10,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                  pw.SizedBox(height: 12),
                ],
              ),
            ),
          );

          // ── General Instructions ──
          if (paper.generalInstructions.isNotEmpty) {
            widgets.add(
              pw.Container(
                width: double.infinity,
                padding: const pw.EdgeInsets.all(8),
                margin: const pw.EdgeInsets.only(bottom: 16),
                decoration: pw.BoxDecoration(
                  color: PdfColors.grey100,
                  border: pw.Border.all(color: PdfColors.grey300, width: 0.5),
                ),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      'General Instructions:',
                      style: pw.TextStyle(
                        fontSize: 9,
                        fontWeight: pw.FontWeight.bold,
                        decoration: pw.TextDecoration.underline,
                      ),
                    ),
                    pw.SizedBox(height: 4),
                    ...paper.generalInstructions.map(
                      (inst) => pw.Padding(
                        padding: const pw.EdgeInsets.only(left: 8, top: 2),
                        child: pw.Text(
                          '• $inst',
                          style: const pw.TextStyle(fontSize: 9),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }

          widgets.add(pw.Divider(thickness: 1, color: PdfColors.black));
          widgets.add(pw.SizedBox(height: 12));

          // ── Sections & Questions ──
          int globalQuestionNumber = 1;

          for (final section in paper.sections) {
            widgets.add(
              pw.Container(
                margin: const pw.EdgeInsets.only(top: 10, bottom: 8),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Center(
                      child: pw.Text(
                        section.title.toUpperCase(),
                        style: pw.TextStyle(
                          fontSize: 12,
                          fontWeight: pw.FontWeight.bold,
                          decoration: pw.TextDecoration.underline,
                        ),
                      ),
                    ),
                    if (section.instruction != null &&
                        section.instruction!.isNotEmpty) ...[
                      pw.SizedBox(height: 4),
                      pw.Center(
                        child: pw.Text(
                          '(${section.instruction})',
                          style: pw.TextStyle(
                            fontSize: 9,
                            fontStyle: pw.FontStyle.italic,
                            color: PdfColors.grey800,
                          ),
                        ),
                      ),
                    ],
                    pw.SizedBox(height: 10),
                  ],
                ),
              ),
            );

            for (final q in section.items) {
              final qNum = q.number > 0 ? q.number : globalQuestionNumber;
              globalQuestionNumber++;

              widgets.add(
                pw.Padding(
                  padding: const pw.EdgeInsets.only(bottom: 12),
                  child: pw.Row(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      // Question number
                      pw.SizedBox(
                        width: 24,
                        child: pw.Text(
                          'Q$qNum.',
                          style: pw.TextStyle(
                            fontSize: 10,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                      ),
                      // Question Content
                      pw.Expanded(
                        child: pw.Column(
                          crossAxisAlignment: pw.CrossAxisAlignment.start,
                          children: [
                            pw.Text(
                              q.text,
                              style: const pw.TextStyle(fontSize: 10),
                            ),
                            if (q.options != null && q.options!.isNotEmpty) ...[
                              pw.SizedBox(height: 6),
                              ...q.options!.asMap().entries.map((opt) {
                                final letter = String.fromCharCode(65 + opt.key);
                                return pw.Padding(
                                  padding: const pw.EdgeInsets.only(
                                    left: 12,
                                    bottom: 2,
                                  ),
                                  child: pw.Text(
                                    '($letter) ${opt.value}',
                                    style: const pw.TextStyle(fontSize: 9.5),
                                  ),
                                );
                              }),
                            ],
                          ],
                        ),
                      ),
                      pw.SizedBox(width: 12),
                      // Marks tag
                      pw.Text(
                        '[${q.marks} Mark${q.marks > 1 ? 's' : ''}]',
                        style: pw.TextStyle(
                          fontSize: 9.5,
                          fontWeight: pw.FontWeight.bold,
                          color: PdfColors.grey900,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }

            widgets.add(pw.SizedBox(height: 8));
          }

          // Check if there are answer keys
          final hasAnswers = paper.sections.any(
            (s) => s.items.any((q) => q.answerKey != null && q.answerKey!.isNotEmpty),
          );

          if (hasAnswers) {
            widgets.add(pw.NewPage());
            widgets.add(
              pw.Center(
                child: pw.Text(
                  'ANSWER KEY & SOLUTIONS',
                  style: pw.TextStyle(
                    fontSize: 14,
                    fontWeight: pw.FontWeight.bold,
                    decoration: pw.TextDecoration.underline,
                    color: PdfColors.blue900,
                  ),
                ),
              ),
            );
            widgets.add(pw.SizedBox(height: 16));

            int ansQNum = 1;
            for (final section in paper.sections) {
              for (final q in section.items) {
                if (q.answerKey != null && q.answerKey!.isNotEmpty) {
                  final qNum = q.number > 0 ? q.number : ansQNum;
                  widgets.add(
                    pw.Container(
                      margin: const pw.EdgeInsets.only(bottom: 8),
                      padding: const pw.EdgeInsets.all(6),
                      decoration: pw.BoxDecoration(
                        color: PdfColors.grey50,
                        border: pw.Border.all(color: PdfColors.grey300, width: 0.5),
                      ),
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text(
                            'Q$qNum Answer: ${q.text.length > 50 ? "${q.text.substring(0, 50)}..." : q.text}',
                            style: pw.TextStyle(
                              fontSize: 9,
                              fontWeight: pw.FontWeight.bold,
                            ),
                          ),
                          pw.SizedBox(height: 2),
                          pw.Text(
                            q.answerKey!,
                            style: const pw.TextStyle(
                              fontSize: 9,
                              color: PdfColors.grey900,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }
                ansQNum++;
              }
            }
          }

          return widgets;
        },
      ),
    );

    final outputDir = await getTemporaryDirectory();
    final file = File(
      '${outputDir.path}/Question_Paper_${DateTime.now().millisecondsSinceEpoch}.pdf',
    );
    await file.writeAsBytes(await pdf.save());
    return file;
  }

  /// Print or open system preview for the generated PDF.
  static Future<void> printOrSharePdf(QuestionPaper paper) async {
    final pdfFile = await generatePdf(paper);
    await Printing.layoutPdf(
      onLayout: (_) async => pdfFile.readAsBytes(),
      name: '${paper.title}_${paper.subjectName}.pdf',
    );
  }
}
