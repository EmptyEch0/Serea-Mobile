// AI Settings Sheet.
// Allows users to modify Ollama configurations, chunk parameters, and clear index caches.
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/config/providers.dart';
import '../data/ai_settings.dart';
import 'ai_dashboard_screen.dart';

class AiSettingsSheet extends ConsumerStatefulWidget {
  const AiSettingsSheet({super.key});

  @override
  ConsumerState<AiSettingsSheet> createState() => _AiSettingsSheetState();
}

class _AiSettingsSheetState extends ConsumerState<AiSettingsSheet> {
  late TextEditingController _urlController;
  late TextEditingController _modelController;
  late TextEditingController _embedController;
  late double _temperature;
  late int _contextLength;
  late bool _enableThinking;

  @override
  void initState() {
    super.initState();
    final llm = ref.read(llmServiceProvider);
    _urlController = TextEditingController(text: llm.baseUrl);
    _modelController = TextEditingController(text: llm.llmModel.isEmpty ? 'qwen3.5:4b' : llm.llmModel);
    _embedController = TextEditingController(text: llm.embeddingModel);
    _temperature = llm.temperature;
    _contextLength = llm.contextLength;
    _enableThinking = llm.enableThinking;
  }

  @override
  void dispose() {
    _urlController.dispose();
    _modelController.dispose();
    _embedController.dispose();
    super.dispose();
  }

  void _save() {
    final llm = ref.read(llmServiceProvider);
    llm.baseUrl = _urlController.text.trim();
    llm.llmModel = _modelController.text.trim().isEmpty ? 'qwen3.5:4b' : _modelController.text.trim();
    llm.embeddingModel = _embedController.text.trim();
    llm.temperature = _temperature;
    llm.contextLength = _contextLength;
    llm.enableThinking = _enableThinking;
    saveAiSettings(ref.read(hiveServiceProvider).settingsBox, llm);

    ref.invalidate(llmStatusProvider);
    ref.invalidate(llmModelsProvider);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('AI settings updated: Model set to ${llm.llmModel} (Thinking: ${_enableThinking ? "Enabled" : "Disabled"})')),
    );
    Navigator.pop(context);
  }

  Future<void> _clearCache() async {
    final vectorDb = ref.read(vectorDbRepositoryProvider);
    await vectorDb.clearAll();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Offline embedding index cleared')),
      );
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final phone = Platform.isAndroid || Platform.isIOS;
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
        top: 20,
        left: 20,
        right: 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'AI & Model Settings',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const Divider(),
            const SizedBox(height: 16),

            if (phone) ...[
              Card(
                color: AppColors.secondaryBackground,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: AppColors.accent.withValues(alpha: 0.2)),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.phone_android, color: AppColors.accent),
                          const SizedBox(width: 8),
                          Text(
                            'Mobile Local LLM Mode',
                            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.accent,
                                ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Running Qwen-2.5 1.5B (Quantized Q4_K_M) fully on-device via native llama.cpp library.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Embedding Model: all-MiniLM-L6-v2 (384d)',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              fontStyle: FontStyle.italic,
                            ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
            ] else ...[
              // Ollama Server Address
              TextField(
                controller: _urlController,
                decoration: const InputDecoration(
                  labelText: 'Ollama Base URL',
                  hintText: 'http://127.0.0.1:11434',
                  prefixIcon: Icon(Icons.dns_outlined),
                ),
              ),
              const SizedBox(height: 16),

              // LLM Model Name
              TextField(
                controller: _modelController,
                decoration: const InputDecoration(
                  labelText: 'Local LLM Model (e.g., qwen3.5:4b, llama3.2:1b)',
                  hintText: 'qwen3.5:4b',
                  prefixIcon: Icon(Icons.smart_toy_outlined),
                ),
              ),
              const SizedBox(height: 16),

              // Embedding Model Name
              TextField(
                controller: _embedController,
                decoration: const InputDecoration(
                  labelText: 'Embedding Model',
                  hintText: 'nomic-embed-text',
                  prefixIcon: Icon(Icons.tag_outlined),
                ),
              ),
              const SizedBox(height: 20),
            ],

            // Enable Thinking Mode Toggle (--think=false)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Reasoning / Thinking Mode', style: TextStyle(fontWeight: FontWeight.w500)),
              subtitle: const Text('Show internal <think> reasoning tokens (e.g. for Qwen/DeepSeek)'),
              value: _enableThinking,
              onChanged: (val) => setState(() => _enableThinking = val),
            ),
            const SizedBox(height: 12),

            // Temperature Slider
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('LLM Temperature', style: TextStyle(fontWeight: FontWeight.w500)),
                Text(_temperature.toStringAsFixed(1)),
              ],
            ),
            Slider(
              value: _temperature,
              min: 0.0,
              max: 1.0,
              divisions: 10,
              onChanged: (val) => setState(() => _temperature = val),
            ),
            const SizedBox(height: 10),

            // Context Window
            DropdownButtonFormField<int>(
              initialValue: _contextLength,
              decoration: const InputDecoration(
                labelText: 'Context Length (Tokens)',
                prefixIcon: Icon(Icons.analytics_outlined),
              ),
              items: [
                // More is slower and uses more memory, which a phone is short of.
                DropdownMenuItem(value: 2048, child: Text(phone ? '2048 Tokens (Recommended)' : '2048 Tokens')),
                DropdownMenuItem(value: 4096, child: Text(phone ? '4096 Tokens (Slower)' : '4096 Tokens (Recommended)')),
                const DropdownMenuItem(value: 8192, child: Text('8192 Tokens')),
              ],
              onChanged: (val) {
                if (val != null) setState(() => _contextLength = val);
              },
            ),
            const SizedBox(height: 24),

            // Index management
            OutlinedButton.icon(
              onPressed: _clearCache,
              icon: const Icon(Icons.delete_sweep_outlined, color: AppColors.error),
              label: const Text('Clear Vector Index Cache', style: TextStyle(color: AppColors.error)),
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: AppColors.error),
              ),
            ),
            const SizedBox(height: 20),

            // Save Buttons
            ElevatedButton(
              onPressed: _save,
              child: const Text('Save Settings'),
            ),
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }
}
