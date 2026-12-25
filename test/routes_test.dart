import 'package:flutter_test/flutter_test.dart';
import 'package:serea/core/routing/app_router.dart';

void main() {
  test('route helpers', () {
    expect(AppRoutes.docChatPath('abc'), '/doc-chat/abc');
    expect(AppRoutes.docChatPath('abc', prompt: 'Summarize this document in simple points.'),
        '/doc-chat/abc?q=Summarize+this+document+in+simple+points.');
    expect(AppRoutes.questionPaperFor('abc'), '/question-paper-generator?doc=abc');
  });

  test('query parameters decode back to the prompt', () {
    final uri = Uri.parse(AppRoutes.docChatPath('abc', prompt: 'Explain this, like a teacher.'));
    expect(uri.queryParameters['q'], 'Explain this, like a teacher.');
  });
}
