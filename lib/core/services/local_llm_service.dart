import 'dart:async';

/// The answer so far, while it is being written. Return false to stop.
/// Called once with '' when the request's turn comes, before any work is done.
typedef OnAnswerText = bool Function(String soFar);

/// Services report a failure as the answer's text, so check before storing it.
bool isLlmError(String answer) =>
    answer.startsWith('Error connecting to local Ollama server') ||
    answer.startsWith('Error: Local LLM') ||
    answer.startsWith('Local LLM inference error') ||
    answer.startsWith('Local LLM chat error');

/// A problem to show the user as it is.
class AiException implements Exception {
  const AiException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Like [LocalLlmService.generate], but a failure is thrown. For screens that
/// turn the answer into something, where a failure must not look like one.
Future<String> generateOrThrow(LocalLlmService llm, String prompt,
    {OnAnswerText? onText}) async {
  final answer = await llm.generate(prompt: prompt, onText: onText);
  if (answer.contains('Download the AI models first')) {
    throw const AiException('Download the AI models first, from the AI tab.');
  }
  if (answer.startsWith('Error connecting to local Ollama server')) {
    throw const AiException("Ollama isn't answering. Start it and try again.");
  }
  if (isLlmError(answer)) {
    throw const AiException("The AI couldn't finish. Please try again.");
  }
  return answer;
}

/// The Stop button of one answer.
class AnswerStop {
  final _pressed = Completer<void>();
  bool get pressed => _pressed.isCompleted;
  void press() {
    if (!pressed) _pressed.complete();
  }

  /// The answer from [ask], or as much as was written when Stop was pressed.
  Future<String> orStop(
    Future<String> Function(OnAnswerText onText) ask, {
    required OnAnswerText onText,
  }) {
    var soFar = '';
    return Future.any([
      ask((text) {
        if (pressed) return false;
        soFar = text;
        return onText(text);
      }),
      _pressed.future.then((_) => soFar),
    ]);
  }
}

abstract class LocalLlmService {
  String get baseUrl;
  set baseUrl(String value);

  String get llmModel;
  set llmModel(String value);

  String get embeddingModel;
  set embeddingModel(String value);

  double get temperature;
  set temperature(double value);

  double get topP;
  set topP(double value);

  int get maxTokens;
  set maxTokens(int value);

  int get contextLength;
  set contextLength(int value);

  bool get enableThinking;
  set enableThinking(bool value);

  Future<bool> checkConnection();
  Future<List<String>> getInstalledModels();
  Future<String> generate({
    required String prompt,
    String? systemInstruction,
    OnAnswerText? onText,
  });
  Future<String> chat(List<Map<String, String>> messages, {OnAnswerText? onText});
  /// Empty when the search model isn't available.
  Future<List<double>> getEmbedding(String text);
}
