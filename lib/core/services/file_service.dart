/// File service for DocFusion AI.
///
/// Handles copying files to app storage, deletion, and metadata extraction.
/// All file I/O happens through this service to keep the rest of the app clean.
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../constants/app_constants.dart';
import '../models/document_entity.dart';
import '../utils/file_utils.dart';

class FileService {
  static const _uuid = Uuid();
  Directory? _storageDir;

  /// Returns the app's document storage directory.
  Future<Directory> get storageDirectory async {
    if (_storageDir != null) return _storageDir!;
    final appDir = await getApplicationDocumentsDirectory();
    _storageDir = Directory(p.join(appDir.path, 'DocFusionAI', 'documents'));
    if (!await _storageDir!.exists()) {
      await _storageDir!.create(recursive: true);
    }
    return _storageDir!;
  }

  /// Copies a file into app storage and returns a [DocumentEntity] with
  /// extracted metadata. This is the primary "import" operation.
  Future<DocumentEntity> importFile(File sourceFile, {String? customId}) async {
    final dir = await storageDirectory;
    final id = customId ?? _uuid.v4();
    final fileName = p.basename(sourceFile.path);
    final ext = p.extension(sourceFile.path).toLowerCase();
    final destPath = p.join(dir.path, '${id}_$fileName');

    // Copy file to app storage
    final copiedFile = await sourceFile.copy(destPath);
    final stat = await copiedFile.stat();

    // Extract metadata
    final pageCount = await _estimatePageCount(copiedFile, ext);
    final wordCount = await _estimateWordCount(copiedFile, ext);
    final readingTime = wordCount > 0
        ? FileUtils.readingTimeFromWords(wordCount)
        : FileUtils.estimateReadingTime(pageCount);

    return DocumentEntity(
      id: id,
      name: p.basenameWithoutExtension(fileName),
      path: destPath,
      extension: ext,
      size: stat.size,
      pageCount: pageCount,
      language: 'English', // Placeholder for Phase 2 language detection
      readingTime: readingTime,
      modifiedDate: stat.modified,
      createdAt: DateTime.now(),
      wordCount: wordCount,
    );
  }

  /// Deletes a file from app storage.
  Future<void> deleteFile(String path) async {
    final file = File(path);
    if (await file.exists()) {
      await file.delete();
    }
  }

  /// Reads a text file and returns its content.
  Future<String> readTextFile(String path) async {
    final file = File(path);
    if (!await file.exists()) return '';
    return file.readAsString();
  }

  /// Checks if a file exists at the given path.
  Future<bool> fileExists(String path) async {
    return File(path).exists();
  }

  /// Returns the storage directory path.
  Future<String> getStoragePath() async {
    final dir = await storageDirectory;
    return dir.path;
  }

  /// Calculates total disk usage of stored documents.
  Future<int> calculateStorageUsage() async {
    final dir = await storageDirectory;
    if (!await dir.exists()) return 0;

    int totalSize = 0;
    await for (final entity in dir.list()) {
      if (entity is File) {
        totalSize += await entity.length();
      }
    }
    return totalSize;
  }

  /// Estimates page count based on file type and size.
  Future<int> _estimatePageCount(File file, String ext) async {
    switch (ext) {
      case '.pdf':
        // A rough heuristic: ~60KB per page for average PDFs.
        // Phase 2 will use actual PDF parsing.
        final size = await file.length();
        return (size / 60000).ceil().clamp(1, 10000);
      case '.txt':
      case '.rtf':
        final content = await file.readAsString();
        final words = content.split(RegExp(r'\s+')).length;
        return (words / AppConstants.averageWordsPerPage).ceil().clamp(1, 10000);
      case '.docx':
      case '.doc':
      case '.odt':
        // Rough estimate by file size. ~20KB per page for DOCX.
        final size = await file.length();
        return (size / 20000).ceil().clamp(1, 10000);
      default:
        return 1;
    }
  }

  /// Estimates word count for text-based files.
  Future<int> _estimateWordCount(File file, String ext) async {
    try {
      switch (ext) {
        case '.txt':
        case '.rtf':
          final content = await file.readAsString();
          return content.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;
        case '.docx':
        case '.doc':
        case '.odt':
          // Approximate from file size. Phase 2 will parse actual content.
          final size = await file.length();
          return (size / 6).round(); // ~6 bytes per word on average
        case '.pdf':
          final size = await file.length();
          return (size / 6).round();
        default:
          return 0;
      }
    } catch (_) {
      return 0;
    }
  }
}
