/// Keeps the choices from the AI settings sheet when the app restarts.
library;

import 'package:hive_ce/hive.dart';

import '../../../core/services/local_llm_service.dart';

const aiSettingsKey = 'aiSettings';

Future<void> saveAiSettings(Box<dynamic> box, LocalLlmService llm) =>
    box.put(aiSettingsKey, {
      'baseUrl': llm.baseUrl,
      'llmModel': llm.llmModel,
      'embeddingModel': llm.embeddingModel,
      'temperature': llm.temperature,
      'contextLength': llm.contextLength,
      'enableThinking': llm.enableThinking,
    });

void loadAiSettings(Box<dynamic> box, LocalLlmService llm) {
  final saved = box.get(aiSettingsKey);
  if (saved is! Map) return;
  if (saved['baseUrl'] case final String v) llm.baseUrl = v;
  if (saved['llmModel'] case final String v) llm.llmModel = v;
  if (saved['embeddingModel'] case final String v) llm.embeddingModel = v;
  if (saved['temperature'] case final double v) llm.temperature = v;
  if (saved['contextLength'] case final int v) llm.contextLength = v;
  if (saved['enableThinking'] case final bool v) llm.enableThinking = v;
}
