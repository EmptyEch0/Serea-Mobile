/// Documents and photos already on the phone (Downloads, WhatsApp, …).
/// Needs Android's "All files access" (personal, sideloaded app).
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:permission_handler/permission_handler.dart';

const deviceDocExtensions = {
  '.pdf', '.docx', '.doc', '.xlsx', '.xls', '.pptx', '.txt', '.csv',
};
const deviceImageExtensions = {'.jpg', '.jpeg', '.png', '.webp'};

class DeviceFile {
  const DeviceFile({
    required this.path,
    required this.name,
    required this.folder,
    required this.size,
    required this.modified,
  });

  final String path;
  final String name;

  /// Name of the parent directory (e.g. "WhatsApp Documents").
  final String folder;
  final int size;
  final DateTime modified;
}

bool isImageFile(String path) =>
    deviceImageExtensions.contains(p.extension(path).toLowerCase());

/// Synchronous so it can run through `compute`. Skips hidden folders and the
/// top-level `Android` folder; unreadable folders are skipped. Newest first.
List<DeviceFile> scanForDocuments(String rootPath) {
  final found = <DeviceFile>[];
  void walk(Directory dir, {required bool top}) {
    final List<FileSystemEntity> entries;
    try {
      entries = dir.listSync(followLinks: false);
    } on FileSystemException {
      return;
    }
    for (final e in entries) {
      final name = p.basename(e.path);
      if (e is Directory) {
        if (name.startsWith('.') || (top && name == 'Android')) continue;
        walk(e, top: false);
      } else if (e is File) {
        final ext = p.extension(name).toLowerCase();
        if (!deviceDocExtensions.contains(ext) &&
            !deviceImageExtensions.contains(ext)) {
          continue;
        }
        try {
          final stat = e.statSync();
          found.add(DeviceFile(
            path: e.path,
            name: name,
            folder: p.basename(dir.path),
            size: stat.size,
            modified: stat.modified,
          ));
        } on FileSystemException {
          // vanished or unreadable: skip
        }
      }
    }
  }

  walk(Directory(rootPath), top: true);
  return found..sort((a, b) => b.modified.compareTo(a.modified));
}

Future<bool> hasAllFilesAccess() => Permission.manageExternalStorage.isGranted;

Future<void> requestAllFilesAccess() => Permission.manageExternalStorage.request();
