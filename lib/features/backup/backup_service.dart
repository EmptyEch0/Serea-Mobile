/// Backup and restore: the whole library in one password-protected file.
///
/// The file is an ordinary AES-256 zip, so 7-Zip can open it too. Documents
/// are stored under numbers, because a zip's file names aren't encrypted.
///
/// Not included, because Serea makes them again when needed: AI models,
/// search indexes and caches. The fingerprint lock setting stays per phone.
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:archive/archive_io.dart';
import 'package:hive_ce/hive.dart';
import 'package:path/path.dart' as p;

import '../../core/models/collection_entity.dart';
import '../../core/models/document_entity.dart';
import '../../core/services/hive_service.dart';
import '../../core/utils/file_utils.dart';
import '../chat/domain/chat_session.dart';

/// A backup problem with a clear, user-facing [message].
class BackupException implements Exception {
  const BackupException(this.message);
  final String message;

  @override
  String toString() => message;
}

const _damaged = BackupException('This backup is damaged. Nothing was changed.');
const _notABackup = BackupException("This isn't a Serea backup.");

const _version = 1;
const _manifest = 'manifest.json';
const _boxes = ['documents', 'collections', 'chats', 'study_books'];
String _boxEntry(String box) => 'data/$box.hive';

class BackupService {
  BackupService(this._hive, this._storage);

  final HiveService _hive;

  /// Where the library keeps its document files.
  final Directory _storage;

  /// Writes a backup to [zipPath] and reads it back to check it. [missing]
  /// counts documents left out because their file no longer exists.
  Future<({int documents, int missing})> create(
      String zipPath, String password) async {
    final docs = <String, DocumentEntity>{};
    final entries = <String, String>{}; // name in the zip → file on disk
    final files = <String, String>{}; // document id → name in the zip
    var missing = 0;
    for (final doc in _hive.documentsBox.values) {
      if (!await File(doc.path).exists()) {
        missing++;
        continue;
      }
      final entry = 'files/${files.length + 1}${doc.extension}';
      files[doc.id] = entry;
      entries[entry] = doc.path;
      docs[doc.id] = doc.copyWith(); // a Hive object can't be in two boxes
    }

    final tmp = await Directory.systemTemp.createTemp('serea_backup');
    try {
      Future<void> export<T>(String name, Map<dynamic, T> values) async {
        final box = await Hive.openBox<T>('backup_$name', path: tmp.path);
        await box.putAll(values);
        entries[_boxEntry(name)] = box.path!;
        await box.close();
      }

      await export('documents', docs);
      await export('collections', {
        for (final c in _hive.collectionsBox.values) c.id: c.copyWith(),
      });
      await export('chats', {
        for (final c in _hive.chatsBox.values) c.id: c.copyWith(),
      });
      await export('study_books', _hive.studyBooksBox.toMap());

      final manifest = jsonEncode({
        'app': 'serea',
        'version': _version,
        'created': DateTime.now().toIso8601String(),
        'files': files,
      });
      await _inBackground(_writeZip, (zipPath, password, manifest, entries));
    } catch (_) {
      final partial = File(zipPath);
      if (await partial.exists()) await partial.delete();
      rethrow;
    } finally {
      await tmp.delete(recursive: true);
    }
    return (documents: docs.length, missing: missing);
  }

  /// Adds what's in the backup and missing here. Never replaces or removes
  /// anything, and changes nothing if the backup can't be read in full.
  Future<({int added, int alreadyHere})> restore(
      String zipPath, String password) async {
    final (files, boxes) =
        await _inBackground(_readIndex, (zipPath, password));

    final opened = <Box<dynamic>>[];
    Future<Box<T>> open<T>(String name) async {
      try {
        final box = await Hive.openBox<T>('restore_$name',
            bytes: boxes[name], crashRecovery: false);
        opened.add(box);
        return box;
      } catch (_) {
        throw _damaged;
      }
    }

    try {
      final docs = await open<DocumentEntity>('documents');
      final collections = await open<CollectionEntity>('collections');
      final chats = await open<ChatSession>('chats');
      final books = await open<String>('study_books');

      final toAdd = <DocumentEntity>[];
      final targets = <String, String>{}; // name in the zip → file on disk
      var alreadyHere = 0;
      for (final doc in docs.values) {
        final current = _hive.documentsBox.get(doc.id);
        if (current != null && await File(current.path).exists()) {
          alreadyHere++;
          continue;
        }
        final entry = files[doc.id];
        if (entry is! String) throw _damaged;
        // Only the file name: the backup may be from another phone or a PC,
        // and must never choose the folder.
        final name = FileUtils.safeFileName(p.windows.basename(doc.path));
        final path = p.join(_storage.path, name);
        targets[entry] = path;
        toAdd.add(doc.copyWith(path: path));
      }

      await _inBackground(_extract, (zipPath, password, targets));

      // Every file is on disk, so nothing below can leave a broken document.
      await _hive.documentsBox.putAll({for (final d in toAdd) d.id: d});
      Future<void> addNew<T>(Box<T> into, Map<dynamic, T> values) =>
          into.putAll({
            for (final e in values.entries)
              if (!into.containsKey(e.key)) e.key: e.value,
          });
      await addNew(_hive.collectionsBox,
          {for (final c in collections.values) c.id: c.copyWith()});
      await addNew(
          _hive.chatsBox, {for (final c in chats.values) c.id: c.copyWith()});
      await addNew(_hive.studyBooksBox, books.toMap());

      return (added: toAdd.length, alreadyHere: alreadyHere);
    } finally {
      for (final box in opened) {
        await box.close();
      }
    }
  }
}

// ── In a background isolate ─────────────────────────────────────────

/// Its own function, so the isolate gets only [args] and not the caller's
/// open Hive boxes, which can't be sent.
Future<R> _inBackground<A, R>(R Function(A) work, A args) =>
    Isolate.run(() => work(args));

void _writeZip((String, String, String, Map<String, String>) args) {
  final (zipPath, password, manifest, entries) = args;
  final encoder = ZipFileEncoder(password: password)
    ..create(zipPath, level: DeflateLevel.bestSpeed)
    ..addArchiveFile(ArchiveFile.string(_manifest, manifest));
  // One file in memory at a time.
  entries.forEach((name, path) => encoder
      .addArchiveFile(ArchiveFile.bytes(name, File(path).readAsBytesSync())));
  encoder.closeSync();

  // A backup that can't be read is worse than none, so check all of it.
  _withZip(zipPath, password, (zip) {
    for (final MapEntry(key: name, value: path) in entries.entries) {
      if (_read(zip, name).length != File(path).lengthSync()) {
        throw const BackupException(
            "The backup didn't save correctly. Please try again.");
      }
    }
  });
}

(Map<String, dynamic> files, Map<String, Uint8List> boxes) _readIndex(
        (String, String) args) =>
    _withZip(args.$1, args.$2, (zip) {
      if (zip.findFile(_manifest) == null) throw _notABackup;
      final Uint8List manifest;
      try {
        manifest = _read(zip, _manifest);
      } catch (_) {
        throw const BackupException('Wrong password.');
      }
      final Map<String, dynamic> files;
      try {
        final json = jsonDecode(utf8.decode(manifest)) as Map<String, dynamic>;
        if (json['app'] != 'serea') throw _notABackup;
        if ((json['version'] as int) > _version) {
          throw const BackupException(
              'This backup is from a newer Serea. Update the app first.');
        }
        files = json['files'] as Map<String, dynamic>;
      } on BackupException {
        rethrow;
      } catch (_) {
        throw _notABackup;
      }
      return (files, {for (final b in _boxes) b: _read(zip, _boxEntry(b))});
    });

void _extract((String, String, Map<String, String>) args) {
  final (zipPath, password, targets) = args;
  final written = <File>[];
  try {
    _withZip(zipPath, password, (zip) {
      targets.forEach((name, path) {
        final bytes = _read(zip, name);
        final file = File(path);
        written.add(file);
        file.writeAsBytesSync(bytes, flush: true);
      });
    });
  } catch (e) {
    for (final f in written) {
      if (f.existsSync()) f.deleteSync();
    }
    if (e is FileSystemException) {
      throw BackupException(
          "Couldn't save the files (${e.osError?.message ?? e.message}). "
          'Nothing was changed.');
    }
    rethrow;
  }
}

T _withZip<T>(String path, String password, T Function(Archive zip) use) {
  final input = InputFileStream(path);
  try {
    final Archive zip;
    try {
      zip = ZipDecoder().decodeStream(input, password: password);
    } catch (_) {
      throw _notABackup;
    }
    return use(zip);
  } finally {
    input.closeSync();
  }
}

/// One file from the zip. Reading checks it against its AES signature, so
/// damaged or altered data throws.
Uint8List _read(Archive zip, String name) {
  final file = zip.findFile(name);
  if (file == null) throw _damaged;
  try {
    final bytes = file.readBytes();
    if (bytes == null) throw _damaged;
    return bytes;
  } catch (_) {
    throw _damaged;
  } finally {
    file.clear();
  }
}
