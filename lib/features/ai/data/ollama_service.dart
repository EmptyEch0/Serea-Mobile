// Ollama offline REST API service wrapper.
import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../../core/services/local_llm_service.dart';

class OllamaService implements LocalLlmService {
  @override
  String baseUrl;
  
  String _llmModel = 'llama3.2:1b';

  @override
  String get llmModel => _llmModel;

  @override
  set llmModel(String value) {
    if (value.trim().isNotEmpty) {
      _llmModel = value.trim();
    }
  }

  @override
  String embeddingModel;
  
  @override
  double temperature;
  
  @override
  double topP;
  
  @override
  int maxTokens;
  
  @override
  int contextLength;

  @override
  bool enableThinking;

  OllamaService({
    this.baseUrl = 'http://127.0.0.1:11434',
    String llmModel = 'llama3.2:1b',
    this.embeddingModel = 'nomic-embed-text',
    this.temperature = 0.7,
    this.topP = 0.9,
    this.maxTokens = 2048,
    this.contextLength = 4096,
    this.enableThinking = false,
  }) : _llmModel = llmModel;

  String _cleanResponse(String text) {
    if (!enableThinking) {
      final cleaned = text
          .replaceAll(RegExp(r'<think>[\s\S]*?</think>', caseSensitive: false), '')
          .replaceAll(RegExp(r'<think>[\s\S]*$', caseSensitive: false), '')
          .trim();
      return cleaned.isEmpty ? text : cleaned;
    }
    return text;
  }

  /// Checks if the local Ollama daemon is reachable (trying localhost and 127.0.0.1).
  @override
  Future<bool> checkConnection() async {
    try {
      final response = await http.get(Uri.parse(baseUrl)).timeout(const Duration(seconds: 3));
      if (response.statusCode == 200) return true;
    } catch (_) {}

    if (baseUrl.contains('localhost')) {
      try {
        final fallbackUrl = baseUrl.replaceAll('localhost', '127.0.0.1');
        final response = await http.get(Uri.parse(fallbackUrl)).timeout(const Duration(seconds: 3));
        if (response.statusCode == 200) {
          baseUrl = fallbackUrl;
          return true;
        }
      } catch (_) {}
    }

    return false;
  }

  /// Lists all models currently pulled/installed in local Ollama.
  @override
  Future<List<String>> getInstalledModels() async {
    try {
      final response = await http.get(Uri.parse('$baseUrl/api/tags')).timeout(const Duration(seconds: 4));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final modelsList = data['models'] as List;
        final names = modelsList.map((m) => m['name'] as String).toList();
        if (names.isNotEmpty && !names.contains(_llmModel)) {
          final matched = names.firstWhere(
            (n) => n.contains('qwen') || n.contains('llama3.2') || n.contains('llama'),
            orElse: () => names.first,
          );
          _llmModel = matched;
        }
        return names;
      }
    } catch (_) {}

    if (baseUrl.contains('localhost')) {
      try {
        final fallbackUrl = baseUrl.replaceAll('localhost', '127.0.0.1');
        final response = await http.get(Uri.parse('$baseUrl/api/tags')).timeout(const Duration(seconds: 4));
        if (response.statusCode == 200) {
          baseUrl = fallbackUrl;
          final data = jsonDecode(response.body);
          final modelsList = data['models'] as List;
          final names = modelsList.map((m) => m['name'] as String).toList();
          return names;
        }
      } catch (_) {}
    }

    return [];
  }

  // For the whole answer, and a slow PC writes about 5 words a second. When
  // Ollama isn't running the connection is refused at once.
  static const _answerLimit = Duration(minutes: 10);

  Future<http.Response> _postRequest(String path, Object body) async {
    final primaryUri = Uri.parse('$baseUrl$path');
    try {
      return await http.post(
        primaryUri,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(body),
      ).timeout(_answerLimit);
    } on TimeoutException {
      rethrow; // trying again would only wait as long again
    } catch (e) {
      if (baseUrl.contains('localhost')) {
        baseUrl = baseUrl.replaceAll('localhost', '127.0.0.1');
        return await http.post(
          Uri.parse('$baseUrl$path'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode(body),
        ).timeout(_answerLimit);
      }
      rethrow;
    }
  }

  // ponytail: answers arrive whole here, so onText is unused; use
  // 'stream': true if the desktop app needs live text too.

  /// Generates text from a system prompt + user query.
  @override
  Future<String> generate({
    required String prompt,
    String? systemInstruction,
    OnAnswerText? onText,
  }) async {
    try {
      String? sys = systemInstruction;
      if (!enableThinking) {
        sys = sys != null && sys.isNotEmpty
            ? '$sys\nRespond directly with the final answer. Do NOT output internal reasoning or thinking tags.'
            : 'Respond directly with the final answer. Do NOT output internal reasoning or thinking tags.';
      }

      final body = {
        'model': llmModel,
        'prompt': prompt,
        'system': sys,
        'stream': false,
        'options': {
          'temperature': temperature,
          'top_p': topP,
          'num_predict': maxTokens,
          'num_ctx': contextLength,
          'think': false,
        }
      };

      final response = await _postRequest('/api/generate', body);

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final rawResponse = data['response'] as String;
        return _cleanResponse(rawResponse);
      }
      throw Exception('Ollama error: ${response.statusCode} - ${response.body}');
    } catch (e) {
      return 'Error connecting to local Ollama server: $e\n\nPlease verify that Ollama is running offline on your machine and you have pulled the "$llmModel" model.';
    }
  }

  /// Sends a chat message history and streams or returns the response.
  @override
  Future<String> chat(List<Map<String, String>> messages, {OnAnswerText? onText}) async {
    try {
      final List<Map<String, String>> adjustedMessages = List.from(messages);
      if (!enableThinking) {
        final hasSystem = adjustedMessages.any((m) => m['role'] == 'system');
        if (!hasSystem) {
          adjustedMessages.insert(0, {
            'role': 'system',
            'content': 'Respond directly with the final answer. Do NOT output internal reasoning or thinking tags.',
          });
        }
      }

      final body = {
        'model': llmModel,
        'messages': adjustedMessages,
        'stream': false,
        'options': {
          'temperature': temperature,
          'top_p': topP,
          'num_predict': maxTokens,
          'num_ctx': contextLength,
          'think': false,
        }
      };

      final response = await _postRequest('/api/chat', body);

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final rawContent = data['message']['content'] as String;
        return _cleanResponse(rawContent);
      }
      throw Exception('Ollama error: ${response.statusCode} - ${response.body}');
    } catch (e) {
      return 'Error connecting to local Ollama server: $e\n\nPlease verify that Ollama is running offline and has the "$llmModel" model.';
    }
  }

  /// Generates a vector embedding (List of doubles) for a given text snippet.
  @override
  Future<List<double>> getEmbedding(String text) async {
    try {
      final body = {
        'model': embeddingModel,
        'prompt': text,
      };

      final response = await http.post(
        Uri.parse('$baseUrl/api/embeddings'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(body),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final embeddingList = data['embedding'] as List;
        return embeddingList.map((e) => (e as num).toDouble()).toList();
      }
      return const [];
    } catch (_) {
      return const [];
    }
  }
}
