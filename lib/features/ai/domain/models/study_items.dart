/// Flashcards and quiz questions, read from the AI's answer. Only complete
/// items count: a gap is never filled in with something the AI didn't say.
library;

import 'dart:convert';

class Flashcard {
  const Flashcard(this.front, this.back);
  final String front;
  final String back;
}

class QuizQuestion {
  const QuizQuestion(this.question, this.options, this.correctIndex);
  final String question;
  final List<String> options;
  final int correctIndex;
}

List<Flashcard> parseFlashcards(String answer) => [
      for (final item in _objects(answer))
        if ((_text(item['front']), _text(item['back']))
            case (final front?, final back?))
          Flashcard(front, back),
    ];

List<QuizQuestion> parseQuiz(String answer) {
  final quiz = <QuizQuestion>[];
  for (final item in _objects(answer)) {
    final question = _text(item['question']);
    final options = item['options'];
    final correct = int.tryParse('${item['correctIndex']}');
    if (question == null || options is! List || correct == null) continue;
    final texts = [for (final o in options) ?_text(o)];
    if (texts.length < 2 || texts.length != options.length) continue;
    if (correct < 0 || correct >= texts.length) continue;
    quiz.add(QuizQuestion(question, texts, correct));
  }
  return quiz;
}

String? _text(Object? value) {
  final text = value == null ? '' : '$value'.trim();
  return text.isEmpty ? null : text;
}

/// Each {...} on its own, because a small model often adds words around the
/// list or runs out of room before closing it.
// ponytail: an item with a brace in its text is skipped.
Iterable<Map<String, dynamic>> _objects(String answer) sync* {
  for (final match in RegExp(r'\{[^{}]*\}').allMatches(answer)) {
    try {
      final item = jsonDecode(match.group(0)!);
      if (item is Map<String, dynamic>) yield item;
    } on FormatException {
      // Not JSON: leave it out.
    }
  }
}
