/// Pages of a scan in progress, copied into app storage the moment the
/// scanner returns them, so a crash or kill before saving loses nothing.
import 'dart:io';

import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class ScanSession {
  ScanSession._(this.dir);

  final Directory dir;

  static Future<ScanSession> create(Directory root, {DateTime? now}) async {
    final name = DateFormat('yyyyMMdd-HHmmss').format(now ?? DateTime.now());
    return ScanSession._(
        await Directory(p.join(root.path, name)).create(recursive: true));
  }

  /// The newest session folder that has at least one page, or null.
  static Future<ScanSession?> findPending(Directory root) async {
    if (!await root.exists()) return null;
    final dirs = root.listSync().whereType<Directory>().toList()
      ..sort((a, b) => b.path.compareTo(a.path)); // names sort by time
    for (final d in dirs) {
      final s = ScanSession._(d);
      if (s.pagePaths.isNotEmpty) return s;
    }
    return null;
  }

  List<String> get pagePaths {
    if (!dir.existsSync()) return [];
    return dir
        .listSync()
        .whereType<File>()
        .map((f) => f.path)
        .where((f) => p.basename(f).startsWith('page_'))
        .toList()
      ..sort();
  }

  /// Copies each source into `page_###.jpg`, continuing the numbering.
  Future<List<String>> addPages(List<String> sourcePaths) async {
    final existing = pagePaths;
    var next = existing.isEmpty
        ? 1
        : int.parse(p.basenameWithoutExtension(existing.last).substring(5)) + 1;
    for (final src in sourcePaths) {
      final name = 'page_${(next++).toString().padLeft(3, '0')}.jpg';
      await File(src).copy(p.join(dir.path, name));
    }
    return pagePaths;
  }

  Future<void> removePage(String path) async {
    final f = File(path);
    if (await f.exists()) await f.delete();
  }

  Future<void> delete() async {
    if (await dir.exists()) await dir.delete(recursive: true);
  }
}

Future<Directory> pendingScansRoot() async {
  final docs = await getApplicationDocumentsDirectory();
  return Directory(p.join(docs.path, 'DocFusionAI', 'scans', 'pending'))
      .create(recursive: true);
}

String defaultScanName(DateTime t) =>
    'Scan ${DateFormat('yyyy-MM-dd HH-mm').format(t)}';
