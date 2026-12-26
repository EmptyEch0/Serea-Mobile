import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serea/features/tools/presentation/tool_actions.dart';

void main() {
  testWidgets('backup password: too short, mismatch, then accepted',
      (tester) async {
    tester.view.physicalSize = const Size(360 * 3, 780 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    String? result;
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async => result = await askPassword(context,
              confirm: true, minLength: 8, note: 'Do not forget it.'),
          child: const Text('go'),
        ),
      ),
    ));
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    expect(find.text('Do not forget it.'), findsOneWidget);

    Future<void> submit(String a, String b) async {
      await tester.enterText(find.byType(TextField).first, a);
      await tester.enterText(find.byType(TextField).last, b);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
    }

    await submit('short', 'short');
    expect(find.text('Use at least 8 characters.'), findsOneWidget);
    await submit('long enough', 'different one');
    expect(find.text("Passwords don't match."), findsOneWidget);
    await submit('long enough', 'long enough');
    expect(result, 'long enough');
  });
}
