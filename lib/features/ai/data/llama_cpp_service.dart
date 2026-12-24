import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:llamadart/llamadart.dart';
import '../../../core/services/local_llm_service.dart';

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
      _llmEngine?.dispose();
      _llmEngine = null;
    }
  }

  String _getModelUri(String modelName) {
    if (modelName.contains('3B') || modelName.contains('3b')) {
      return 'hf://Qwen/Qwen2.5-3B-Instruct-GGUF/qwen2.5-3b-instruct-q4_k_m.gguf';
    } else if (modelName.contains('Llama-3.2-1B') || modelName.contains('llama3.2:1b')) {
      return 'hf://bartowski/Llama-3.2-1B-Instruct-GGUF/Llama-3.2-1B-Instruct-Q4_K_M.gguf';
    }
    return 'hf://Qwen/Qwen2.5-1.5B-Instruct-GGUF/qwen2.5-1.5b-instruct-q4_k_m.gguf';
  }

  @override
  String embeddingModel = 'all-MiniLM-L6-v2 (Local)';
  
  @override
  double temperature = 0.7;
  
  @override
  double topP = 0.9;
  
  @override
  int maxTokens = 1024;
  
  @override
  int contextLength = 2048; // Safe default for Realme 11x 6GB RAM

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

  LlamaEngine? _llmEngine;
  LlamaEngine? _embedEngine;
  bool _isInitializing = false;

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
      
      // Initialize LLM Engine
      final llmEngine = LlamaEngine(
        LlamaBackend(),
        modelDownloadManager: DefaultModelDownloadManager.auto(
          appPrivateCacheDirectory: appCacheDir.path,
        ),
      );
      
      await llmEngine.loadModelSource(
        ModelSource.parse(_getModelUri(_llmModel)),
        modelParams: ModelParams(
          contextSize: contextLength,
          gpuLayers: 0, // Fallback to CPU for safe CPU/Vulkan compatibility
        ),
      );
      
      // Initialize Embedding Engine
      final embedEngine = LlamaEngine(
        LlamaBackend(),
        modelDownloadManager: DefaultModelDownloadManager.auto(
          appPrivateCacheDirectory: appCacheDir.path,
        ),
      );
      
      await embedEngine.loadModelSource(
        ModelSource.parse(
          'hf://second-state/All-MiniLM-L6-v2-GGUF/all-MiniLM-L6-v2-Q4_K_M.gguf',
        ),
        modelParams: const ModelParams(
          contextSize: 512,
          gpuLayers: 0,
        ),
      );

      _llmEngine = llmEngine;
      _embedEngine = embedEngine;
    } finally {
      _isInitializing = false;
    }
  }

  @override
  Future<bool> checkConnection() async {
    try {
      if (_llmEngine != null && _embedEngine != null) return true;
      
      final appCacheDir = await getApplicationCacheDirectory();
      
      final llmFile = File('${appCacheDir.path}/models/hf/Qwen/Qwen2.5-1.5B-Instruct-GGUF/qwen2.5-1.5b-instruct-q4_k_m.gguf');
      final embedFile = File('${appCacheDir.path}/models/hf/second-state/All-MiniLM-L6-v2-GGUF/all-MiniLM-L6-v2-Q4_K_M.gguf');
      
      if (await llmFile.exists() && await embedFile.exists()) {
        await _ensureInitialized();
        return true;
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
  }) async {
    try {
      await _ensureInitialized();
      if (_llmEngine == null) {
        return 'Error: Local LLM Engine not initialized.';
      }

      final messages = <LlamaChatMessage>[];
      if (systemInstruction != null && systemInstruction.isNotEmpty) {
        messages.add(LlamaChatMessage.fromText(
          role: LlamaChatRole.system,
          text: systemInstruction,
        ));
      }
      messages.add(LlamaChatMessage.fromText(
        role: LlamaChatRole.user,
        text: prompt,
      ));

      final result = await _llmEngine!.create(
        messages,
        params: GenerationParams(
          maxTokens: maxTokens,
          temp: temperature,
          topP: topP,
        ),
      ).map((chunk) => chunk.choices.first.delta.content ?? '').join();

      return _cleanResponse(result);
    } catch (e) {
      return 'Local LLM inference error: $e';
    }
  }

  @override
  Future<String> chat(List<Map<String, String>> messages) async {
    try {
      await _ensureInitialized();
      if (_llmEngine == null) {
        return 'Error: Local LLM Engine not initialized.';
      }

      final llamaMessages = messages.map((m) {
        final roleStr = m['role'] ?? 'user';
        final content = m['content'] ?? '';
        
        LlamaChatRole role;
        if (roleStr == 'system') {
          role = LlamaChatRole.system;
        } else if (roleStr == 'assistant') {
          role = LlamaChatRole.assistant;
        } else {
          role = LlamaChatRole.user;
        }
        
        return LlamaChatMessage.fromText(role: role, text: content);
      }).toList();

      final result = await _llmEngine!.create(
        llamaMessages,
        params: GenerationParams(
          maxTokens: maxTokens,
          temp: temperature,
          topP: topP,
        ),
      ).map((chunk) => chunk.choices.first.delta.content ?? '').join();

      return _cleanResponse(result);
    } catch (e) {
      return 'Local LLM chat error: $e';
    }
  }

  @override
  Future<List<double>> getEmbedding(String text) async {
    try {
      await _ensureInitialized();
      if (_embedEngine == null) {
        return List.filled(384, 0.0);
      }

      final vector = await _embedEngine!.embed(text);
      return vector.map((e) => e.toDouble()).toList();
    } catch (_) {
      // Fallback pseudo-random embedding vector matching the mock dimension (384)
      return List.generate(384, (i) => (text.codeUnitAt(i % text.length) / 255.0));
    }
  }

  Future<void> dispose() async {
    await _llmEngine?.dispose();
    await _embedEngine?.dispose();
    _llmEngine = null;
    _embedEngine = null;
  }
}
