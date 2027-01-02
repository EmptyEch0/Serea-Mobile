/// Reads a question paper from the AI's answer.
library;

import 'package:uuid/uuid.dart';

import '../domain/models/question_paper.dart';

class _Question {
  _Question(this.number, this.text, this.marks);

  /// As the AI numbered it, which is how its answer key refers to it.
  final int number;
  final String text;
  final int marks;
  final options = <String>[];
  final answer = StringBuffer();
}

/// Null when the answer has no questions in it. A question the AI gave no
/// answer for has no answer key.
QuestionPaper? parseQuestionPaper(String raw,
    {required String request, String syllabusName = ''}) {
  var title = 'Examination Question Paper';
  final sections = <(String, List<_Question>)>[('Questions', [])];
  final all = <_Question>[];
  final marksPattern = RegExp(r'[\[(](\d+)\s*Marks?[\])]', caseSensitive: false);

  _Question? answering; // whose answer the next lines belong to
  var inKey = false; // in the answer key at the end
  var keyHeading = false; // just saw a heading for the key at the end
  bool? keyUsesQ; // whether the key's own numbers have a Q
  var usesQ = false; // "Q1." rather than "1."

  void addAnswer(_Question question, String text) {
    if (text.isEmpty) return;
    if (question.answer.isNotEmpty) question.answer.write('\n');
    question.answer.write(text);
  }

  for (final line in raw.split('\n')) {
    final text = line.replaceAll('**', '').replaceFirst(RegExp(r'^\s*#+'), '').trim();
    if (text.isEmpty) continue;
    final upper = text.toUpperCase();

    if (upper.startsWith('TITLE:')) {
      title = text.substring(6).trim();
      continue;
    }
    if (upper.startsWith('TIME:') || upper.startsWith('TOTAL MARKS:')) continue;
    if (RegExp(r'^SECTION\b').hasMatch(upper)) {
      // The key may repeat the section names.
      if (!inKey) sections.add((text, []));
      answering = null;
      continue;
    }

    final key = RegExp(r'^ANSWER(?:\s*KEY|S)?\s*:?\s*$|^ANSWER(?:\s*KEY)?\s*:\s*(.+)$',
            caseSensitive: false)
        .firstMatch(text);
    if (key != null && all.isNotEmpty) {
      answering = inKey ? answering : all.last;
      final inline = key.group(1);
      if (inline == null) {
        // Under its own question, earlier questions have answers by now.
        keyHeading = all.first.answer.isEmpty && (all.length > 1 || !usesQ);
      } else if (answering != null) {
        addAnswer(answering, inline);
      }
      continue;
    }

    final numbered = RegExp(r'^(Q\s*)?(\d+)\s*[.):]\s*(.*)$', caseSensitive: false)
        .firstMatch(text);
    final hasQ = numbered?.group(1) != null;
    // "1." inside an answer is a step of it, unless questions look that way.
    final isItem = hasQ ||
        (inKey || keyHeading
            ? !(keyUsesQ ?? false)
            : !usesQ && answering == null);
    if (numbered != null && isItem) {
      final number = int.parse(numbered.group(2)!);
      final rest = numbered.group(3)!;
      if (keyHeading) {
        inKey = true;
        keyUsesQ = hasQ;
        keyHeading = false;
      }
      if (inKey) {
        answering = all
            .where((q) => q.number == number && q.answer.isEmpty)
            .firstOrNull;
        if (answering != null) addAnswer(answering, rest);
        continue;
      }
      usesQ = usesQ || hasQ;
      answering = null;
      final body = rest.replaceAll(marksPattern, '').trim();
      if (body.isEmpty) continue;
      final question = _Question(
        number,
        body,
        int.tryParse(marksPattern.firstMatch(rest)?.group(1) ?? '') ??
            _marksAskedFor(request),
      );
      all.add(question);
      sections.last.$2.add(question);
      continue;
    }

    keyHeading = false;
    if (answering != null) {
      addAnswer(answering, text);
      continue;
    }
    final option =
        RegExp(r'^[(\[]?[A-Da-d][).\]]\s*(.+)$').firstMatch(text)?.group(1);
    if (option != null && all.isNotEmpty && !inKey) all.last.options.add(option);
  }

  if (all.isEmpty) return null;
  final total = all.fold(0, (sum, q) => sum + q.marks);
  var number = 0;
  return QuestionPaper(
    id: const Uuid().v4(),
    title: title,
    subjectName: syllabusName.isEmpty
        ? 'Question Paper'
        : syllabusName.split('.').first,
    duration: total > 50 ? '3 Hours' : '1.5 Hours',
    totalMarks: total,
    sections: [
      for (final (name, questions) in sections)
        if (questions.isNotEmpty)
          QuestionSection(
            title: name,
            defaultMarksPerQuestion: questions.first.marks,
            items: [
              for (final q in questions)
                QuestionItem(
                  number: ++number,
                  text: q.text,
                  marks: q.marks,
                  options: q.options.isEmpty ? null : q.options,
                  answerKey: q.answer.isEmpty ? null : q.answer.toString(),
                ),
            ],
          ),
    ],
    fullRawMarkdown: raw,
    syllabusName: syllabusName,
  );
}

int _marksAskedFor(String request) {
  final asked =
      RegExp(r'(\d+)[\s-]*m(?:arks?)?\b', caseSensitive: false).firstMatch(request);
  return int.tryParse(asked?.group(1) ?? '') ??
      (request.toLowerCase().contains('mcq') ? 1 : 5);
}
