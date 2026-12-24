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
  });
  Future<String> chat(List<Map<String, String>> messages);
  Future<List<double>> getEmbedding(String text);
}
