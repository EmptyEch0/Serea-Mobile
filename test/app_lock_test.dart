import 'package:flutter_test/flutter_test.dart';
import 'package:serea/features/lock/app_lock.dart';

void main() {
  test('shouldLock', () {
    final t = DateTime(2026, 12, 24, 10);
    expect(shouldLock(enabled: false, backgroundedAt: null, now: t), isFalse);
    expect(shouldLock(enabled: true, backgroundedAt: null, now: t), isTrue); // cold start
    expect(shouldLock(enabled: true, backgroundedAt: t, now: t.add(const Duration(seconds: 30))), isFalse);
    expect(shouldLock(enabled: true, backgroundedAt: t, now: t.add(const Duration(seconds: 60))), isFalse);
    expect(shouldLock(enabled: true, backgroundedAt: t, now: t.add(const Duration(seconds: 61))), isTrue);
  });
}
