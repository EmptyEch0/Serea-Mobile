import 'dart:convert';
import '../../domain/models/study_book.dart';
import '../../../../core/services/hive_service.dart';

class StudyBookRepository {
  final HiveService _hiveService;

  StudyBookRepository(this._hiveService);

  Future<void> saveBook(StudyBook book) async {
    final box = _hiveService.studyBooksBox;
    await box.put(book.id, jsonEncode(book.toJson()));
  }

  StudyBook? getBook(String id) {
    final box = _hiveService.studyBooksBox;
    final data = box.get(id);
    if (data == null) return null;
    return StudyBook.fromJson(jsonDecode(data) as Map<String, dynamic>);
  }

  List<StudyBook> getAllBooks() {
    final box = _hiveService.studyBooksBox;
    return box.values
        .map((data) => StudyBook.fromJson(jsonDecode(data) as Map<String, dynamic>))
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  Future<void> deleteBook(String id) async {
    final box = _hiveService.studyBooksBox;
    await box.delete(id);
  }

  Future<void> renameBook(String id, String newTitle) async {
    final book = getBook(id);
    if (book != null) {
      final updatedBook = StudyBook(
        id: book.id,
        title: newTitle,
        author: book.author,
        createdAt: book.createdAt,
        version: book.version,
        selectedOptions: book.selectedOptions,
        content: book.content,
        documentIds: book.documentIds,
        difficulty: book.difficulty,
        language: book.language,
        outputStyle: book.outputStyle,
        questionCountMcq: book.questionCountMcq,
        questionCountFlashcard: book.questionCountFlashcard,
        syllabusText: book.syllabusText,
      );
      await saveBook(updatedBook);
    }
  }
}
