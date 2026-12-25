import 'package:flutter_test/flutter_test.dart';
import 'package:serea/features/share/share_intake.dart';

void main() {
  test('sortSharedPaths', () {
    final r = sortSharedPaths(['/a/x.JPG', '/a/y.pdf', '/a/z.zip', '/a/w.pptx', '/a/v.webp']);
    expect(r.images, ['/a/x.JPG', '/a/v.webp']);
    expect(r.files, ['/a/y.pdf', '/a/w.pptx']);
    expect(r.unsupported, ['/a/z.zip']);
  });
}
