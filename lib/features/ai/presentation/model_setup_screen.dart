import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:path_provider/path_provider.dart';
import 'package:llamadart/llamadart.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/config/providers.dart';

class ModelSetupScreen extends ConsumerStatefulWidget {
  const ModelSetupScreen({super.key});

  @override
  ConsumerState<ModelSetupScreen> createState() => _ModelSetupScreenState();
}

class _ModelSetupScreenState extends ConsumerState<ModelSetupScreen> {
  bool _isDownloading = false;
  String _currentStep = 'Ready to download';
  double _progress = 0.0;
  String _error = '';
  bool _completed = false;

  @override
  void initState() {
    super.initState();
    _checkExistingModels();
  }

  Future<void> _checkExistingModels() async {
    try {
      final appCacheDir = await getApplicationCacheDirectory();
      final llmFile = File('${appCacheDir.path}/models/hf/Qwen/Qwen2.5-1.5B-Instruct-GGUF/qwen2.5-1.5b-instruct-q4_k_m.gguf');
      final embedFile = File('${appCacheDir.path}/models/hf/second-state/All-MiniLM-L6-v2-GGUF/all-MiniLM-L6-v2-Q4_K_M.gguf');

      if (await llmFile.exists() && await embedFile.exists()) {
        setState(() {
          _completed = true;
          _currentStep = 'Models already downloaded!';
          _progress = 1.0;
        });
        // Auto-navigate to dashboard if already done
        WidgetsBinding.instance.addPostFrameCallback((_) {
          context.go('/ai');
        });
      }
    } catch (_) {
      // Ignored, proceed to manual download
    }
  }

  Future<void> _startDownload() async {
    setState(() {
      _isDownloading = true;
      _error = '';
      _progress = 0.0;
    });

    try {
      final appCacheDir = await getApplicationCacheDirectory();
      final downloadManager = DefaultModelDownloadManager.auto(
        appPrivateCacheDirectory: appCacheDir.path,
      );

      final engine = LlamaEngine(
        LlamaBackend(),
        modelDownloadManager: downloadManager,
      );

      // Step 1: Download Embedding Model (~90MB)
      setState(() {
        _currentStep = 'Downloading Embedding Model (all-MiniLM-L6-v2) - ~90MB...';
        _progress = 0.0;
      });

      await engine.loadModelSource(
        ModelSource.parse(
          'hf://second-state/All-MiniLM-L6-v2-GGUF/all-MiniLM-L6-v2-Q4_K_M.gguf',
        ),
        onProgress: (p) {
          final frac = p.fraction;
          if (frac != null) {
            setState(() {
              _progress = frac * 0.1; // 10% of total progress
            });
          }
        },
      );

      // Step 2: Download Main LLM Model (~980MB)
      setState(() {
        _currentStep = 'Downloading Qwen 2.5 1.5B Chat Model - ~980MB...';
        _progress = 0.1;
      });

      await engine.loadModelSource(
        ModelSource.parse(
          'hf://Qwen/Qwen2.5-1.5B-Instruct-GGUF/qwen2.5-1.5b-instruct-q4_k_m.gguf',
        ),
        onProgress: (p) {
          final frac = p.fraction;
          if (frac != null) {
            setState(() {
              _progress = 0.1 + (frac * 0.9); // Remaining 90% of total progress
            });
          }
        },
      );

      await engine.dispose();

      setState(() {
        _isDownloading = false;
        _completed = true;
        _currentStep = 'All models downloaded successfully!';
        _progress = 1.0;
      });

      // Force refresh of the LLM connection status providers
      ref.invalidate(llmServiceProvider);

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Offline AI models ready!')),
      );

      context.go('/ai');
    } catch (e) {
      setState(() {
        _isDownloading = false;
        _error = 'Download failed: $e\n\nPlease ensure you have a stable network connection and at least 1.5 GB of free space.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 500),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 32.0),
              child: Card(
                color: AppColors.secondaryBackground,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                  side: BorderSide(color: AppColors.accent.withValues(alpha: 0.1)),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(32.0),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Icon(
                        Icons.download_for_offline_outlined,
                        size: 64,
                        color: AppColors.accent,
                      ),
                      const SizedBox(height: 24),
                      Text(
                        'On-Device AI Setup',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                              fontWeight: FontWeight.bold,
                              color: AppColors.textPrimary,
                            ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'To enable 100% offline document search, chat, and summarization, we need to download local AI models onto your device.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: AppColors.textPrimary.withValues(alpha: 0.7),
                            ),
                      ),
                      const SizedBox(height: 24),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: AppColors.background,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.accent.withValues(alpha: 0.05)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '📦 Model Details:',
                              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                            ),
                            const SizedBox(height: 8),
                            const Text('• LLM: Qwen-2.5-1.5B-Instruct-Q4_K_M (980MB)'),
                            const Text('• Embeddings: all-MiniLM-L6-v2-Q4_K_M (90MB)'),
                            const SizedBox(height: 8),
                            const Text('Required storage: ~1.1 GB'),
                          ],
                        ),
                      ),
                      const SizedBox(height: 32),
                      if (_isDownloading) ...[
                        LinearProgressIndicator(
                          value: _progress,
                          color: AppColors.accent,
                          backgroundColor: AppColors.background,
                        ),
                        const SizedBox(height: 12),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                _currentStep,
                                style: const TextStyle(fontSize: 12),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            Text(
                              '${(_progress * 100).toStringAsFixed(0)}%',
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                            ),
                          ],
                        ),
                      ] else ...[
                        if (_error.isNotEmpty) ...[
                          Text(
                            _error,
                            style: const TextStyle(color: AppColors.error, fontSize: 12),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 16),
                        ],
                        ElevatedButton(
                          onPressed: _completed ? () => context.go('/ai') : _startDownload,
                          child: Text(_completed ? 'Get Started' : 'Download Models'),
                        ),
                        const SizedBox(height: 12),
                        TextButton(
                          onPressed: () => context.go('/'),
                          child: const Text('Configure Later'),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
