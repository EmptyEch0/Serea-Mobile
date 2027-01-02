// Long documents must fit the phone model's small context (they used to be
// sent whole, which failed or got the app closed by Android).
import 'package:flutter_test/flutter_test.dart';
import 'package:serea/core/services/local_llm_service.dart';
import 'package:serea/core/utils/fit_text.dart';
import 'package:serea/features/ai/data/llama_cpp_service.dart';

void main() {
  final document = [
    'TITLE PAGE ${'intro ' * 80}',
    for (var i = 0; i < 40; i++) 'part$i ${'filler ' * 70}',
    'The warranty ends in March. ${'filler ' * 65}',
    for (var i = 41; i < 80; i++) 'part$i ${'filler ' * 70}',
  ].join('\n');

  test('a short document is used whole', () {
    expect(excerptsFor('short', 'anything', 3000), 'short');
  });

  test('a question brings in the start and the part that answers it', () {
    final text = excerptsFor(document, 'When does the warranty end?', 3000);
    expect(text.length, lessThanOrEqualTo(3000));
    expect(text, startsWith('TITLE PAGE'));
    expect(text, contains('The warranty ends in March'));
  });

  test('a summary covers the whole document, not just the start', () {
    final text =
        excerptsFor(document, 'Summarize this document in simple points.', 3000);
    expect(text.length, lessThanOrEqualTo(3000));
    final parts = RegExp(r'part(\d+)')
        .allMatches(text)
        .map((m) => int.parse(m.group(1)!))
        .toList();
    expect(parts.any((p) => p > 55), isTrue, reason: '$parts');
  });

  test('old chat messages go first; system and the newest stay', () {
    const roles = ['system', 'user', 'assistant', 'user'];
    expect(messagesThatFit(roles, [10, 50, 50, 20], 1000), [0, 1, 2, 3]);
    expect(messagesThatFit(roles, [10, 50, 50, 20], 90), [0, 2, 3]);
    expect(messagesThatFit(roles, [10, 50, 50, 500], 90), [0, 3]);
  });

  test('a prompt that is too long keeps its start and its question', () {
    final (head, tail) = cutMiddle(List.generate(1000, (i) => i), 100);
    expect(head.length + tail.length, 100);
    expect(head.first, 0);
    expect(tail.last, 999);
  });

  test('the engine batch stays small (memory: 1.6 GB, was 3.4 GB)', () {
    final params = LlamaCppService.chatModelParams(8192);
    expect(params.contextSize, 8192);
    expect(params.microBatchSize, inInclusiveRange(1, 256));
    expect(params.batchSize, inInclusiveRange(1, 256));
  });

  test('failures are recognised, so they are never stored as answers', () {
    expect(isLlmError('Local LLM inference error: boom'), isTrue);
    expect(isLlmError('Error connecting to local Ollama server: x'), isTrue);
    expect(isLlmError('The error rate in chapter 2 is 4%.'), isFalse);
  });
}
