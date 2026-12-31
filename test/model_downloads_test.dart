import 'package:flutter_test/flutter_test.dart';
import 'package:serea/features/ai/data/model_downloads.dart';

ModelProgress m(ModelState s, [int downloaded = 0, int reason = 0]) =>
    (state: s, downloaded: downloaded, reason: reason);

void main() {
  test('done only when every model is done', () {
    expect(ModelDownload.of([m(ModelState.done), m(ModelState.done)]).state,
        ModelState.done);
    expect(ModelDownload.of([m(ModelState.done), m(ModelState.none)]).state,
        ModelState.none);
    expect(ModelDownload.of([m(ModelState.done), m(ModelState.running)]).state,
        ModelState.running);
  });

  test('a failure shows even while the other model downloads', () {
    final d = ModelDownload.of([m(ModelState.failed, 0, 401), m(ModelState.running, 5)]);
    expect(d.state, ModelState.failed);
    expect(d.message, contains('401'));
    expect(d.message, isNot(contains('free space')));
  });

  test('progress counts the bytes of all models', () {
    final d = ModelDownload.of([
      m(ModelState.done, AiModel.embedding.bytes),
      m(ModelState.running, AiModel.chat.bytes ~/ 2),
    ]);
    expect(d.downloaded, AiModel.embedding.bytes + AiModel.chat.bytes ~/ 2);
    expect(d.fraction, closeTo(0.51, 0.01));
  });

  test('models are pinned to an exact version', () {
    for (final model in AiModel.values) {
      expect(model.url, matches(RegExp(r'/resolve/[0-9a-f]{40}/')));
      expect(model.url, endsWith('/${model.fileName}'));
    }
  });
}
