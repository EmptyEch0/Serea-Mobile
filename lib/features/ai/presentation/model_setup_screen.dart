import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/routing/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../data/model_downloads.dart';
import 'ai_dashboard_screen.dart' show llmStatusProvider;

class ModelSetupScreen extends ConsumerStatefulWidget {
  const ModelSetupScreen({super.key});

  @override
  ConsumerState<ModelSetupScreen> createState() => _ModelSetupScreenState();
}

class _ModelSetupScreenState extends ConsumerState<ModelSetupScreen> {
  String? _startError;

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _startError = null);
    try {
      await action();
    } on PlatformException catch (e) {
      if (mounted) {
        setState(() => _startError = "Couldn't start the download: ${e.message}");
      }
    }
    if (mounted) ref.invalidate(modelDownloadProvider);
  }

  static String _gb(int bytes) => '${(bytes / 1e9).toStringAsFixed(2)} GB';

  @override
  Widget build(BuildContext context) {
    ref.listen(modelDownloadProvider, (_, next) {
      if (next.valueOrNull?.state != ModelState.done) return;
      ref.invalidate(llmStatusProvider);
      context.go(AppRoutes.aiDashboard);
    });
    final download = ref.watch(modelDownloadProvider).valueOrNull ??
        const ModelDownload(ModelState.none);
    final active = download.active;
    final error = _startError ??
        (download.state == ModelState.failed ? download.message : null);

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
                            const Text('• LLM: Qwen-2.5-1.5B-Instruct-Q4_K_M (1.12 GB)'),
                            const Text('• Embeddings: all-MiniLM-L6-v2-Q4_K_M (21 MB)'),
                            const SizedBox(height: 8),
                            const Text('Required storage: about 1.2 GB'),
                          ],
                        ),
                      ),
                      const SizedBox(height: 32),
                      if (active) ...[
                        LinearProgressIndicator(
                          value: download.fraction,
                          color: AppColors.accent,
                          backgroundColor: AppColors.background,
                        ),
                        const SizedBox(height: 12),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              '${_gb(download.downloaded)} of ${_gb(ModelDownload.total)}',
                              style: const TextStyle(fontSize: 12),
                            ),
                            Text(
                              '${(download.fraction * 100).toStringAsFixed(0)}%',
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text(
                          download.state == ModelState.waiting
                              ? download.message
                              : 'You can close Serea. The download continues, and '
                                  'your notifications show its progress.',
                          style: const TextStyle(fontSize: 12),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 16),
                        ElevatedButton(
                          onPressed: () => context.go(AppRoutes.home),
                          child: const Text('Continue in background'),
                        ),
                        const SizedBox(height: 12),
                        TextButton(
                          onPressed: () => _run(ModelDownloads.cancel),
                          child: const Text('Cancel download'),
                        ),
                      ] else ...[
                        if (error != null) ...[
                          Text(
                            error,
                            style: const TextStyle(color: AppColors.error, fontSize: 12),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 16),
                        ],
                        ElevatedButton(
                          onPressed: () => _run(ModelDownloads.start),
                          child: Text(error == null ? 'Download Models' : 'Try again'),
                        ),
                        const SizedBox(height: 12),
                        TextButton(
                          onPressed: () => context.go(AppRoutes.home),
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
