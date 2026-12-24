import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:serea/features/scanner/data/scan_session.dart';

void main() {
  late Directory root;
  late File src1, src2, src3;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('scans');
    final srcDir = await Directory.systemTemp.createTemp('src');
    src1 = await File(p.join(srcDir.path, 'a.jpg')).writeAsBytes([1]);
    src2 = await File(p.join(srcDir.path, 'b.jpg')).writeAsBytes([2]);
    src3 = await File(p.join(srcDir.path, 'c.jpg')).writeAsBytes([3]);
  });

  test('addPages copies and keeps numbering across calls', () async {
    final s = await ScanSession.create(root);
    await s.addPages([src1.path, src2.path]);
    final all = await s.addPages([src3.path]);
    expect(all.map(p.basename), ['page_001.jpg', 'page_002.jpg', 'page_003.jpg']);
    expect(all.every((x) => x.startsWith(s.dir.path)), isTrue);
    expect(File(all[2]).readAsBytesSync(), [3]);
    expect(src1.existsSync(), isTrue);
  });

  test('findPending returns newest session with pages, ignores empty', () async {
    final old = await ScanSession.create(root, now: DateTime(2026, 1, 1));
    await old.addPages([src1.path]);
    final newer = await ScanSession.create(root, now: DateTime(2026, 2, 1));
    await newer.addPages([src2.path]);
    await ScanSession.create(root, now: DateTime(2026, 3, 1));
    expect((await ScanSession.findPending(root))!.dir.path, newer.dir.path);
  });

  test('delete removes the folder', () async {
    final s = await ScanSession.create(root);
    await s.addPages([src1.path]);
    await s.delete();
    expect(s.dir.existsSync(), isFalse);
    expect(await ScanSession.findPending(root), isNull);
  });

  test('removePage deletes that file only', () async {
    final s = await ScanSession.create(root);
    final pages = await s.addPages([src1.path, src2.path]);
    await s.removePage(pages[0]);
    expect(s.pagePaths, [pages[1]]);
    expect(File(pages[0]).existsSync(), isFalse);
  });

  test('defaultScanName format', () {
    expect(defaultScanName(DateTime(2026, 12, 24, 18, 30)), 'Scan 2026-12-24 18-30');
  });
}
