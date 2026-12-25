import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:serea/features/device_files/device_files.dart';

void main() {
  test('scanForDocuments finds documents and photos, skips hidden/Android, newest first', () async {
    final root = await Directory.systemTemp.createTemp('phone');
    void put(String rel, DateTime modified) {
      final f = File(p.join(root.path, rel))
        ..createSync(recursive: true)
        ..writeAsStringSync('x');
      f.setLastModifiedSync(modified);
    }

    put('Download/a.pdf', DateTime(2026, 1, 1));
    put('WhatsApp/Media/WhatsApp Documents/b.docx', DateTime(2026, 3, 1));
    put('Documents/f.TXT', DateTime(2026, 2, 1));
    put('DCIM/Camera/e.jpg', DateTime(2025, 12, 1));
    put('.hidden/c.pdf', DateTime(2026, 4, 1));
    put('Android/data/d.pdf', DateTime(2026, 4, 1));
    put('Music/song.mp3', DateTime(2026, 4, 1));

    final r = scanForDocuments(root.path);
    expect(r.map((f) => f.name), ['b.docx', 'f.TXT', 'a.pdf', 'e.jpg']);
    expect(r.first.folder, 'WhatsApp Documents');
    expect(r.first.size, 1);
  });

  test('isImageFile', () {
    expect(isImageFile('/x/IMG_1.JPG'), isTrue);
    expect(isImageFile('/x/a.pdf'), isFalse);
  });
}
