class StudyBook {
  final String id;
  final String title;
  final String author;
  final DateTime createdAt;
  final int version;
  final List<String> selectedOptions;
  final String content;
  final List<String> documentIds;
  final String difficulty;
  final String language;
  final String outputStyle;
  final int questionCountMcq;
  final int questionCountFlashcard;
  final String syllabusText;
  final String customText;

  StudyBook({
    required this.id,
    required this.title,
    required this.author,
    required this.createdAt,
    required this.version,
    required this.selectedOptions,
    required this.content,
    required this.documentIds,
    required this.difficulty,
    required this.language,
    required this.outputStyle,
    required this.questionCountMcq,
    required this.questionCountFlashcard,
    this.syllabusText = '',
    this.customText = '',
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'author': author,
    'createdAt': createdAt.toIso8601String(),
    'version': version,
    'selectedOptions': selectedOptions,
    'content': content,
    'documentIds': documentIds,
    'difficulty': difficulty,
    'language': language,
    'outputStyle': outputStyle,
    'questionCountMcq': questionCountMcq,
    'questionCountFlashcard': questionCountFlashcard,
    'syllabusText': syllabusText,
    'customText': customText,
  };

  factory StudyBook.fromJson(Map<String, dynamic> json) => StudyBook(
    id: json['id'] as String,
    title: json['title'] as String,
    author: json['author'] as String,
    createdAt: DateTime.parse(json['createdAt'] as String),
    version: json['version'] as int,
    selectedOptions: List<String>.from(json['selectedOptions'] as List),
    content: json['content'] as String,
    documentIds: List<String>.from(json['documentIds'] as List),
    difficulty: json['difficulty'] as String,
    language: json['language'] as String,
    outputStyle: json['outputStyle'] as String,
    questionCountMcq: json['questionCountMcq'] as int,
    questionCountFlashcard: json['questionCountFlashcard'] as int,
    syllabusText: json['syllabusText'] as String? ?? '',
    customText: json['customText'] as String? ?? '',
  );
}
