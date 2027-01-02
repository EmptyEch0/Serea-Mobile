import 'package:path_provider/path_provider.dart';
import 'package:llamadart/llamadart.dart';
import '../../../core/services/local_llm_service.dart';
import '../../../core/utils/fit_text.dart';
import 'model_downloads.dart';

class LlamaCppService implements LocalLlmService {
  @override
  String baseUrl = ''; // Local FFI, no URL required
  
  String _llmModel = 'Qwen-2.5-1.5B (Local)';

  @override
  String get llmModel => _llmModel;

  @override
  set llmModel(String value) {
    if (value.trim().isNotEmpty && value.trim() != _llmModel) {
      _llmModel = value.trim();
      _unloadChat();
    }
  }

  /// The next question loads the model again, with the new settings.
  void _unloadChat() {
    final old = _llmEngine;
    _llmEngine = null;
    if (old != null) _lastAnswer.then((_) => old.dispose());
  }

  /// Null for the default chat model, which [ModelDownloads] stores.
  String? _getModelUri(String modelName) {
    if (modelName.contains('3B') || modelName.contains('3b')) {
      return 'hf://Qwen/Qwen2.5-3B-Instruct-GGUF/qwen2.5-3b-instruct-q4_k_m.gguf';
    } else if (modelName.contains('Llama-3.2-1B') || modelName.contains('llama3.2:1b')) {
      return 'hf://bartowski/Llama-3.2-1B-Instruct-GGUF/Llama-3.2-1B-Instruct-Q4_K_M.gguf';
    }
    return null;
  }

  @override
  String embeddingModel = 'all-MiniLM-L6-v2 (Local)';
  
  @override
  double temperature = 0.7;
  
  @override
  double topP = 0.9;
  
  @override
  int maxTokens = 1024;
  
  int _contextLength = 2048; // Safe default for Realme 11x 6GB RAM

  @override
  int get contextLength => _contextLength;

  @override
  set contextLength(int value) {
    if (value == _contextLength) return;
    _contextLength = value;
    _unloadChat();
  }

  @override
  bool enableThinking = false;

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

  /// The batch defaults to the whole context, which costs about 1.7 GB more
  /// memory: Android closed the app when a document was sent to the AI.
  static ModelParams chatModelParams(int contextLength) => ModelParams(
        contextSize: contextLength,
        gpuLayers: 0, // Fallback to CPU for safe CPU/Vulkan compatibility
        batchSize: 128,
        microBatchSize: 128,
        flashAttention: FlashAttention.enabled,
      );

  LlamaEngine? _llmEngine;
  LlamaEngine? _embedEngine;
  bool _isInitializing = false;

  static Future<ModelSource> _downloaded(AiModel model) async {
    final path = await ModelDownloads.path(model);
    if (path == null) {
      throw StateError('Download the AI models first, from the AI tab.');
    }
    return ModelSource.path(path);
  }

  Future<void> _ensureInitialized() async {
    if (_llmEngine != null && _embedEngine != null) return;
    if (_isInitializing) {
      while (_isInitializing) {
        await Future.delayed(const Duration(milliseconds: 100));
      }
      return;
    }
    _isInitializing = true;

    try {
      final appCacheDir = await getApplicationCacheDirectory();
      final embedSource = await _downloaded(AiModel.embedding);
      final uri = _getModelUri(_llmModel);
      final llmSource =
          uri == null ? await _downloaded(AiModel.chat) : ModelSource.parse(uri);

      // Only what's missing: changing a setting unloads just the chat model.
      if (_llmEngine == null) {
        final llmEngine = LlamaEngine(
          LlamaBackend(),
          modelDownloadManager: DefaultModelDownloadManager.auto(
            appPrivateCacheDirectory: appCacheDir.path,
          ),
        );
        await llmEngine.loadModelSource(
          llmSource,
          modelParams: chatModelParams(contextLength),
        );
        _llmEngine = llmEngine;
      }

      if (_embedEngine == null) {
        final embedEngine = LlamaEngine(LlamaBackend());
        await embedEngine.loadModelSource(
          embedSource,
          modelParams: const ModelParams(
            contextSize: 512,
            gpuLayers: 0,
          ),
        );
        _embedEngine = embedEngine;
      }
    } finally {
      _isInitializing = false;
    }
  }

  @override
  Future<bool> checkConnection() async {
    try {
      if (_llmEngine != null && _embedEngine != null) return true;
      
      if ((await ModelDownloads.status()).state == ModelState.done) {
        await _ensureInitialized();
        return _llmEngine != null && _embedEngine != null;
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<List<String>> getInstalledModels() async {
    return [
      'Qwen-2.5-1.5B (Local)',
      'Qwen-2.5-3B (Local)',
      'Llama-3.2-1B (Local)',
    ];
  }

  @override
  Future<String> generate({
    required String prompt,
    String? systemInstruction,
    OnAnswerText? onText,
  }) =>
      chat([
        if (systemInstruction != null && systemInstruction.isNotEmpty)
          {'role': 'system', 'content': systemInstruction},
        {'role': 'user', 'content': prompt},
      ], onText: onText);

  /// The engine has one context, and a request that arrives while another is
  /// running comes back empty, so they take turns.
  Future<void> _lastAnswer = Future.value();

  @override
  Future<String> chat(List<Map<String, String>> messages, {OnAnswerText? onText}) {
    final answer = _lastAnswer.then((_) => _answer(messages, onText));
    _lastAnswer = answer;
    return answer;
  }

  /// Never throws: failures come back as text (see [isLlmError]).
  Future<String> _answer(
      List<Map<String, String>> messages, OnAnswerText? onText) async {
    try {
      // The screen that asked may have closed while this waited.
      if (onText != null && !onText('')) return '';
      await _ensureInitialized();
      final engine = _llmEngine;
      if (engine == null) return 'Error: Local LLM Engine not initialized.';

      final result = StringBuffer();
      await for (final chunk in engine.create(
        await _fitToContext(engine, messages),
        params: GenerationParams(
          maxTokens: maxTokens,
          temp: temperature,
          topP: topP,
        ),
      )) {
        final text = chunk.choices.first.delta.content ?? '';
        if (text.isEmpty) continue;
        result.write(text);
        if (onText != null && !onText(_cleanResponse(result.toString()))) {
          // Not `break`: the next turn must wait until the engine has stopped.
          engine.cancelGeneration();
        }
      }
      return _cleanResponse(result.toString());
    } catch (e) {
      return 'Local LLM inference error: $e';
    }
  }

  /// The engine refuses a prompt longer than its context, so old messages are
  /// left out and a message that is still too long loses its middle.
  Future<List<LlamaChatMessage>> _fitToContext(
      LlamaEngine engine, List<Map<String, String>> messages) async {
    const perMessage = 8; // role markers
    final context = await engine.getContextSize();
    final budget = context - maxTokens.clamp(0, context ~/ 2) - 64;
    final roles = [for (final m in messages) m['role'] ?? 'user'];
    final tokens = [
      for (final m in messages)
        await engine.tokenize(m['content'] ?? '', addSpecial: false),
    ];
    final kept = messagesThatFit(
        roles, [for (final t in tokens) t.length + perMessage], budget);
    final others = kept
        .take(kept.length - 1)
        .fold(0, (sum, i) => sum + tokens[i].length + perMessage);

    return [
      for (final i in kept)
        LlamaChatMessage.fromText(
          role: switch (roles[i]) {
            'system' => LlamaChatRole.system,
            'assistant' => LlamaChatRole.assistant,
            _ => LlamaChatRole.user,
          },
          text: i == kept.last
              ? await _shorten(engine, messages[i]['content'] ?? '', tokens[i],
                  budget - others - perMessage)
              : messages[i]['content'] ?? '',
        ),
    ];
  }

  static Future<String> _shorten(
      LlamaEngine engine, String text, List<int> tokens, int max) async {
    if (tokens.length <= max) return text;
    final (head, tail) = cutMiddle(tokens, max < 64 ? 64 : max);
    return '${await engine.detokenize(head)}\n...\n${await engine.detokenize(tail)}';
  }

  @override
  Future<List<double>> getEmbedding(String text) async {
    try {
      await _ensureInitialized();
      if (_embedEngine == null) {
        return const [];
      }

      final vector = await _embedEngine!.embed(text);
      return vector.map((e) => e.toDouble()).toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> dispose() async {
    await _llmEngine?.dispose();
    await _embedEngine?.dispose();
    _llmEngine = null;
    _embedEngine = null;
  }
}
