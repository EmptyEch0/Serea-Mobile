/// File utility functions for DocFusion AI.
///
/// Handles file type detection, size formatting, reading time estimation,
/// and file extension validation.
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:syncfusion_flutter_pdf/pdf.dart';

import '../constants/app_constants.dart';

abstract final class FileUtils {
  /// A file name safe on Android and Windows: reserved characters become
  /// `_`, and a blank name becomes `Untitled`.
  static String safeFileName(String name) {
    final cleaned = name.trim().replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
    return cleaned.isEmpty ? 'Untitled' : cleaned;
  }

  /// Real page count of a PDF, or 1 when it can't be parsed (e.g. encrypted).
  static int pdfPageCount(Uint8List bytes) {
    try {
      final doc = PdfDocument(inputBytes: bytes);
      final count = doc.pages.count;
      doc.dispose();
      return count;
    } catch (_) {
      return 1;
    }
  }

  /// Returns `true` if the file extension is supported by DocFusion.
  static bool isSupportedFile(String path) {
    final ext = p.extension(path).toLowerCase().replaceFirst('.', '');
    return AppConstants.supportedExtensions.contains(ext);
  }

  /// Extracts the extension from a file path, including the dot.
  static String getExtension(String path) {
    return p.extension(path).toLowerCase();
  }

  /// Returns a human-readable file size string.
  static String formatFileSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
  }

  /// Estimates reading time based on page count.
  /// Returns a human-readable string like "5 min read".
  static String estimateReadingTime(int pageCount) {
    final totalWords = pageCount * AppConstants.averageWordsPerPage;
    final minutes = (totalWords / AppConstants.averageWordsPerMinute).ceil();
    if (minutes < 1) return '< 1 min read';
    if (minutes == 1) return '1 min read';
    return '$minutes min read';
  }

  /// Estimates reading time from word count.
  static String readingTimeFromWords(int wordCount) {
    final minutes = (wordCount / AppConstants.averageWordsPerMinute).ceil();
    if (minutes < 1) return '< 1 min read';
    if (minutes == 1) return '1 min read';
    return '$minutes min read';
  }

  /// Returns the file name without extension.
  static String getBaseName(String path) {
    return p.basenameWithoutExtension(path);
  }

  /// Returns the file name with extension.
  static String getFileName(String path) {
    return p.basename(path);
  }

  /// Validates a proposed file name (no illegal characters, not empty).
  static String? validateFileName(String name) {
    if (name.trim().isEmpty) return 'File name cannot be empty';
    final illegal = RegExp(r'[<>:"/\\|?*]');
    if (illegal.hasMatch(name)) {
      return 'File name contains invalid characters';
    }
    if (name.length > 255) return 'File name is too long';
    return null; // Valid
  }

  /// Returns the icon name for a given file extension.
  static String iconForExtension(String ext) {
    switch (ext.toLowerCase()) {
      case '.pdf':
        return 'picture_as_pdf';
      case '.docx':
      case '.doc':
        return 'description';
      case '.txt':
        return 'text_snippet';
      case '.rtf':
        return 'article';
      case '.odt':
        return 'file_present';
      default:
        return 'insert_drive_file';
    }
  }

  /// Gets basic file metadata from a [File] object.
  static Future<Map<String, dynamic>> getFileMetadata(File file) async {
    final stat = await file.stat();
    return {
      'name': p.basename(file.path),
      'path': file.path,
      'extension': p.extension(file.path).toLowerCase(),
      'size': stat.size,
      'modified': stat.modified,
    };
  }
}
