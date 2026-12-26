import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:path/path.dart' as p;
import 'package:serea/core/constants/app_constants.dart';
import 'package:serea/core/models/collection_entity.dart';
import 'package:serea/core/models/document_entity.dart';
import 'package:serea/core/services/hive_service.dart';
import 'package:serea/features/backup/backup_service.dart';
import 'package:serea/features/chat/domain/chat_message.dart';
import 'package:serea/features/chat/domain/chat_session.dart';
import 'package:serea/hive_registrar.g.dart';

const password = 'correct horse';

void main() {
  final hive = HiveService();
  late Directory root, storage;
  late BackupService svc;
  late String zip;

  setUpAll(() => Hive.registerAdapters());

  setUp(() async {
    root = await Directory.systemTemp.createTemp('serea_backup');
    storage = await Directory(p.join(root.path, 'documents')).create();
    Hive.init(p.join(root.path, 'hive'));
    await Hive.openBox<DocumentEntity>(AppConstants.documentsBox);
    await Hive.openBox<CollectionEntity>(AppConstants.collectionsBox);
    await Hive.openBox<ChatSession>(AppConstants.chatsBox);
    await Hive.openBox<String>(AppConstants.studyBooksBox);
    svc = BackupService(hive, storage);
    zip = p.join(root.path, 'b.zip');
  });

  tearDown(() async {
    await Hive.close();
    await root.delete(recursive: true);
  });

  Future<DocumentEntity> addDoc(String id, String name, List<int> bytes,
      {List<String>? tags, bool favorite = false}) async {
    final f = File(p.join(storage.path, '${id}_$name'));
    await f.writeAsBytes(bytes);
    final doc = DocumentEntity(
      id: id,
      name: p.basenameWithoutExtension(name),
      path: f.path,
      extension: p.extension(name),
      size: bytes.length,
      modifiedDate: DateTime(2026),
      createdAt: DateTime(2026),
      tags: tags,
      isFavorite: favorite,
    );
    await hive.documentsBox.put(id, doc);
    return doc;
  }

  /// What losing the phone does.
  Future<void> wipe() async {
    await hive.documentsBox.clear();
    await hive.collectionsBox.clear();
    await hive.chatsBox.clear();
    await hive.studyBooksBox.clear();
    for (final f in storage.listSync()) {
      f.deleteSync();
    }
  }

  Matcher fails(String message) => throwsA(
      isA<BackupException>().having((e) => e.message, 'message', message));

  test('everything comes back after a wipe', () async {
    final bytes = List.generate(300000, (i) => Random(i).nextInt(256));
    await addDoc('aaa', 'Aadhaar card.pdf', bytes,
        tags: ['mydocs', 'mydocs:id'], favorite: true);
    await addDoc('bbb', 'नोट्स ₹.txt', utf8.encode('hello'));
    await hive.collectionsBox.put(
        'c1', CollectionEntity(id: 'c1', name: 'College', createdAt: DateTime(2026)));
    await hive.chatsBox.put(
        's1',
        ChatSession(id: 's1', title: 'Fees', createdAt: DateTime(2026), messages: [
          ChatMessage(
              id: 'm1', role: 'user', content: 'How much?', timestamp: DateTime(2026)),
        ]));
    await hive.studyBooksBox.put('k1', '{"title":"Physics"}');

    final made = await svc.create(zip, password);
    expect((made.documents, made.missing), (2, 0));
    // Backing up must not disturb the library.
    expect(hive.documentsBox.length, 2);

    await wipe();
    final r = await svc.restore(zip, password);
    expect((r.added, r.alreadyHere), (2, 0));

    final doc = hive.documentsBox.get('aaa')!;
    expect(doc.name, 'Aadhaar card');
    expect(doc.tags, ['mydocs', 'mydocs:id']);
    expect(doc.isFavorite, isTrue);
    expect(File(doc.path).readAsBytesSync(), bytes);
    expect(File(hive.documentsBox.get('bbb')!.path).readAsStringSync(), 'hello');
    expect(hive.collectionsBox.get('c1')!.name, 'College');
    expect(hive.chatsBox.get('s1')!.messages.single.content, 'How much?');
    expect(hive.studyBooksBox.get('k1'), contains('Physics'));
  });

  test('restore never replaces or removes what is already there', () async {
    await addDoc('aaa', 'a.txt', [1], tags: ['old']);
    await svc.create(zip, password);
    final now = hive.documentsBox.get('aaa')!..tags = ['new'];
    await now.save();
    await addDoc('zzz', 'later.txt', [9]);

    final r = await svc.restore(zip, password);
    expect((r.added, r.alreadyHere), (0, 1));
    expect(hive.documentsBox.get('aaa')!.tags, ['new']);
    expect(hive.documentsBox.containsKey('zzz'), isTrue);
  });

  test('a document whose file is gone is restored', () async {
    final doc = await addDoc('aaa', 'a.txt', [1, 2, 3]);
    await svc.create(zip, password);
    File(doc.path).deleteSync();
    expect((await svc.restore(zip, password)).added, 1);
    expect(File(hive.documentsBox.get('aaa')!.path).readAsBytesSync(), [1, 2, 3]);
  });

  test('documents with a missing file are counted, not hidden', () async {
    final doc = await addDoc('aaa', 'a.txt', [1]);
    await addDoc('bbb', 'b.txt', [2]);
    File(doc.path).deleteSync();
    final made = await svc.create(zip, password);
    expect((made.documents, made.missing), (1, 1));
  });

  test('wrong password', () async {
    await addDoc('aaa', 'a.txt', [1]);
    await svc.create(zip, password);
    await wipe();
    await expectLater(svc.restore(zip, 'wrong one'), fails('Wrong password.'));
    expect(hive.documentsBox.isEmpty, isTrue);
  });

  test('names and contents are unreadable without the password', () async {
    await addDoc('aaa', 'Aadhaar card.txt', utf8.encode('SECRETSECRET'));
    await svc.create(zip, password);
    final raw = latin1.decode(File(zip).readAsBytesSync());
    expect(raw, isNot(contains('Aadhaar')));
    expect(raw, isNot(contains('SECRETSECRET')));
  });

  test('other files are rejected clearly', () async {
    const message = "This isn't a Serea backup.";
    File(zip).writeAsBytesSync(List.filled(900, 7));
    await expectLater(svc.restore(zip, password), fails(message));
    final other = Archive()..addFile(ArchiveFile.string('x.txt', 'hi'));
    File(zip).writeAsBytesSync(ZipEncoder().encodeBytes(other));
    await expectLater(svc.restore(zip, password), fails(message));
  });

  test('a damaged backup changes nothing', () async {
    await addDoc('aaa', 'a.txt', [1, 2, 3]);
    await addDoc('bbb', 'b.bin', List.generate(50000, (i) => Random(i).nextInt(256)));
    await svc.create(zip, password);
    await wipe();
    // Flip bytes inside the big document.
    final bytes = File(zip).readAsBytesSync();
    final entry = latin1.decode(bytes).indexOf('files/2.bin');
    bytes[entry + 20000] ^= 0xff;
    File(zip).writeAsBytesSync(bytes);

    await expectLater(svc.restore(zip, password),
        fails('This backup is damaged. Nothing was changed.'));
    expect(hive.documentsBox.isEmpty, isTrue);
    expect(storage.listSync(), isEmpty);
  });
}
