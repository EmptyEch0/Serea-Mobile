import 'package:flutter_test/flutter_test.dart';
import 'package:serea/features/ai/data/ollama_service.dart';

void main() {
  group('OllamaService Thinking Mode & Model Configuration Tests', () {
    test('Default model and thinking mode settings are correct', () {
      final service = OllamaService();
      expect(service.llmModel, equals('llama3.2:1b'));
      expect(service.enableThinking, isFalse);
      expect(service.baseUrl, equals('http://127.0.0.1:11434'));
    });

    test('Custom model qwen3.5:4b and thinking mode setup', () {
      final service = OllamaService(
        llmModel: 'qwen3.5:4b',
        enableThinking: false,
      );
      expect(service.llmModel, equals('qwen3.5:4b'));
      expect(service.enableThinking, isFalse);

      service.enableThinking = true;
      expect(service.enableThinking, isTrue);

      service.llmModel = 'qwen2.5:3b';
      expect(service.llmModel, equals('qwen2.5:3b'));
    });
  });
}
