import 'package:flutter_test/flutter_test.dart';
import 'package:serea/features/home_widget/home_widget.dart';
import 'package:serea/features/lock/app_lock.dart';

import 'phone_shell_test.dart' show doc;

void main() {
  test('the widget gets names, but none while the lock is on', () {
    final docs = [doc('passport'), doc('marks')];
    expect(widgetData(docs, lockOn: false),
        '{"locked":false,"docs":[{"id":"passport","name":"passport"},'
        '{"id":"marks","name":"marks"}]}');
    expect(widgetData(docs, lockOn: true), '{"locked":true,"docs":[]}');
  });

  test('widget taps wait for the unlock', () async {
    await whenUnlocked(); // not locked: at once
    appLocked.value = true;
    var ran = false;
    final waiting = whenUnlocked().then((_) => ran = true);
    await Future<void>.delayed(Duration.zero);
    expect(ran, isFalse);
    appLocked.value = false;
    await waiting;
    expect(ran, isTrue);
  });
}
