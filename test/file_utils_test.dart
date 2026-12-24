import 'package:flutter_test/flutter_test.dart';
import 'package:serea/core/utils/file_utils.dart';

void main() {
  test('safeFileName replaces characters Windows/Android reject', () {
    expect(FileUtils.safeFileName('Fee: 2026/27 "Q1"?'), 'Fee_ 2026_27 _Q1__');
    expect(FileUtils.safeFileName('   '), 'Untitled');
  });
}
