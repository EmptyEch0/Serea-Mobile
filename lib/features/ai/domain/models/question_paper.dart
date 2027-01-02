/// Represents an individual question item within a question paper.
class QuestionItem {
  final int number;
  final String text;
  final int marks;
  final List<String>? options; // For MCQs
  final String? answerKey;
  final String? topic;

  QuestionItem({
    required this.number,
    required this.text,
    required this.marks,
    this.options,
    this.answerKey,
    this.topic,
  });

  Map<String, dynamic> toJson() => {
        'number': number,
        'text': text,
        'marks': marks,
        'options': options,
        'answerKey': answerKey,
        'topic': topic,
      };

  factory QuestionItem.fromJson(Map<String, dynamic> json) => QuestionItem(
        number: json['number'] as int? ?? 1,
        text: json['text'] as String? ?? '',
        marks: json['marks'] as int? ?? 1,
        options: (json['options'] as List?)?.map((e) => e.toString()).toList(),
        answerKey: json['answerKey'] as String?,
        topic: json['topic'] as String?,
      );
}

/// Represents a section in an examination paper (e.g., Section A, Section B).
class QuestionSection {
  final String title;
  final String? instruction;
  final int defaultMarksPerQuestion;
  final List<QuestionItem> items;

  QuestionSection({
    required this.title,
    this.instruction,
    required this.defaultMarksPerQuestion,
    required this.items,
  });

  int get totalMarks => items.fold(0, (sum, item) => sum + item.marks);

  Map<String, dynamic> toJson() => {
        'title': title,
        'instruction': instruction,
        'defaultMarksPerQuestion': defaultMarksPerQuestion,
        'items': items.map((e) => e.toJson()).toList(),
      };

  factory QuestionSection.fromJson(Map<String, dynamic> json) =>
      QuestionSection(
        title: json['title'] as String? ?? 'Section',
        instruction: json['instruction'] as String?,
        defaultMarksPerQuestion: json['defaultMarksPerQuestion'] as int? ?? 1,
        items: (json['items'] as List? ?? [])
            .map((e) => QuestionItem.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

/// Complete generated Question Paper.
class QuestionPaper {
  final String id;
  final String title;
  final String institutionName;
  final String subjectName;
  final String duration;
  final int totalMarks;
  final List<String> generalInstructions;
  final List<QuestionSection> sections;
  final String? fullRawMarkdown;
  final String? syllabusName;
  final DateTime createdAt;

  QuestionPaper({
    required this.id,
    required this.title,
    this.institutionName = 'DEPARTMENT OF EXAMINATIONS',
    required this.subjectName,
    this.duration = '3 Hours',
    required this.totalMarks,
    this.generalInstructions = const [
      'Answer all questions carefully.',
      'Figures to the right indicate full marks.',
      'Use of non-programmable calculators is permitted where required.',
    ],
    required this.sections,
    this.fullRawMarkdown,
    this.syllabusName,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'institutionName': institutionName,
        'subjectName': subjectName,
        'duration': duration,
        'totalMarks': totalMarks,
        'generalInstructions': generalInstructions,
        'sections': sections.map((e) => e.toJson()).toList(),
        'fullRawMarkdown': fullRawMarkdown,
        'syllabusName': syllabusName,
        'createdAt': createdAt.toIso8601String(),
      };

  factory QuestionPaper.fromJson(Map<String, dynamic> json) => QuestionPaper(
        id: json['id'] as String,
        title: json['title'] as String? ?? 'Question Paper',
        institutionName:
            json['institutionName'] as String? ?? 'DEPARTMENT OF EXAMINATIONS',
        subjectName: json['subjectName'] as String? ?? 'General Subject',
        duration: json['duration'] as String? ?? '3 Hours',
        totalMarks: json['totalMarks'] as int? ?? 100,
        generalInstructions: (json['generalInstructions'] as List?)
                ?.map((e) => e.toString())
                .toList() ??
            const ['Answer all questions carefully.'],
        sections: (json['sections'] as List? ?? [])
            .map((e) => QuestionSection.fromJson(e as Map<String, dynamic>))
            .toList(),
        fullRawMarkdown: json['fullRawMarkdown'] as String?,
        syllabusName: json['syllabusName'] as String?,
        createdAt: json['createdAt'] != null
            ? DateTime.parse(json['createdAt'] as String)
            : DateTime.now(),
      );
}

/// Represents a chat message in the Question Paper Generator interface.
class QpChatMessage {
  final String id;
  final String text;
  final bool isUser;
  final DateTime timestamp;
  final QuestionPaper? paper;
  final bool isGenerating;

  /// Set when this request failed: does it again.
  final void Function()? retry;

  QpChatMessage({
    required this.id,
    required this.text,
    required this.isUser,
    DateTime? timestamp,
    this.paper,
    this.isGenerating = false,
    this.retry,
  }) : timestamp = timestamp ?? DateTime.now();
}
