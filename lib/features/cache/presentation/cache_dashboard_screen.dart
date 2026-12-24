import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/utils/responsive_utils.dart';
import '../../../shared/widgets/section_header.dart';
import '../data/cache_manager.dart';
import '../data/services/cache_mgmt_services.dart';
import '../data/services/performance_monitor.dart';
import '../domain/models/cache_statistics.dart';

class CacheDashboardScreen extends ConsumerStatefulWidget {
  const CacheDashboardScreen({super.key});

  @override
  ConsumerState<CacheDashboardScreen> createState() => _CacheDashboardScreenState();
}

class _CacheDashboardScreenState extends ConsumerState<CacheDashboardScreen> {
  bool _isCleaning = false;
  CacheStatistics? _stats;

  @override
  void initState() {
    super.initState();
    _loadStats();
  }

  Future<void> _loadStats() async {
    final manager = ref.read(cacheManagerProvider);
    final stats = await manager.getStatistics();
    if (mounted) {
      setState(() => _stats = stats);
    }
  }

  Future<void> _runCleanupAction(Future<void> Function() action, String message) async {
    setState(() => _isCleaning = true);
    try {
      await action();
      await _loadStats();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(message),
            backgroundColor: AppColors.accent,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed: $e'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isCleaning = false);
      }
    }
  }

  String _formatBytes(int bytes) {
    if (bytes <= 0) return '0 B';
    const suffixes = ['B', 'KB', 'MB', 'GB'];
    var i = 0;
    double d = bytes.toDouble();
    while (d >= 1024 && i < suffixes.length - 1) {
      d /= 1024;
      i++;
    }
    return '${d.toStringAsFixed(2)} ${suffixes[i]}';
  }

  @override
  Widget build(BuildContext context) {
    final padding = getPagePadding(context);
    final isDesktop = isDesktopLayout(context);
    final stats = _stats ?? CacheStatistics.empty();
    final metrics = ref.watch(performanceMonitorProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Cache & Performance Control'),
      ),
      body: SafeArea(
        child: _isCleaning
            ? const Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    CircularProgressIndicator(),
                    SizedBox(height: 16),
                    Text('Cleaning and optimizing cache layers...'),
                  ],
                ),
              )
            : SingleChildScrollView(
                padding: EdgeInsets.all(padding),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SectionHeader(
                      title: 'Cache Health & Size',
                      subtitle: 'Multi-layer caching state and disk usage',
                    ),
                    const SizedBox(height: 16),

                    // Grid of general metrics
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final cardWidth = isDesktop
                            ? (constraints.maxWidth - 32) / 3
                            : constraints.maxWidth;
                        final flexWidgets = [
                          _MetricCard(
                            title: 'Persistent Disk Storage',
                            value: _formatBytes(stats.diskSizeInBytes),
                            subtitle: '${stats.diskCount} cached entries on disk',
                            icon: Icons.storage_outlined,
                            width: cardWidth,
                          ),
                          _MetricCard(
                            title: 'Cache Hits / Misses',
                            value: '${stats.hits} / ${stats.misses}',
                            subtitle: 'Hit Ratio: ${(stats.hitRatio * 100).toStringAsFixed(1)}%',
                            icon: Icons.analytics_outlined,
                            width: cardWidth,
                          ),
                          _MetricCard(
                            title: 'In-Memory Cache (L1)',
                            value: '${stats.memoryCount} Items',
                            subtitle: 'Fastest LRU cache layer active',
                            icon: Icons.memory_outlined,
                            width: cardWidth,
                          ),
                        ];

                        if (isDesktop) {
                          return Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: flexWidgets,
                          );
                        } else {
                          return Column(
                            children: flexWidgets
                                .map((w) => Padding(
                                      padding: const EdgeInsets.only(bottom: 12.0),
                                      child: w,
                                    ))
                                .toList(),
                          );
                        }
                      },
                    ),

                    const SizedBox(height: 32),
                    const SectionHeader(
                      title: 'Functional Cache Layers',
                      subtitle: 'Status of the 10 caching layers',
                    ),
                    const SizedBox(height: 16),

                    // Cache Layers summary
                    Container(
                      decoration: BoxDecoration(
                        color: AppColors.card,
                        borderRadius: BorderRadius.circular(AppConstants.radiusLG),
                        border: Border.all(color: AppColors.divider.withValues(alpha: 0.3)),
                      ),
                      child: Column(
                        children: [
                          _LayerRow(name: 'Layer 3: Embeddings Cache', count: stats.embeddingCount, desc: 'Avoids recalculating vector embeddings'),
                          _LayerRow(name: 'Layer 4: Similarity Search Cache', count: stats.searchCount, desc: 'Caches recent semantic search results'),
                          _LayerRow(name: 'Layer 5: RAG Prompt Cache', count: stats.queryCount, desc: 'Caches query-extracted context prompts'),
                          _LayerRow(name: 'Layer 6: LLM Responses Cache', count: stats.responseCount, desc: 'Caches summaries, notes, flashcards, MCQs'),
                          _LayerRow(name: 'Layer 7: Conversation Cache', count: stats.conversationCount, desc: 'Caches chatbot session memory & messages'),
                          _LayerRow(name: 'Layer 8: Previews & Thumbnails', count: stats.previewCount + stats.thumbnailCount, desc: 'Caches document previews & page assets'),
                          _LayerRow(name: 'Layer 9: OCR Extraction Cache', count: stats.ocrCount, desc: 'Caches image scanned text results'),
                          _LayerRow(name: 'Layer 10: Metadata Cache', count: stats.metadataCount, desc: 'Caches estimated page count, read times, language', isLast: true),
                        ],
                      ),
                    ),

                    const SizedBox(height: 32),
                    const SectionHeader(
                      title: 'AI Processing Timings',
                      subtitle: 'Real-time performance latency tracker',
                    ),
                    const SizedBox(height: 16),

                    // Timings row
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: AppColors.card,
                        borderRadius: BorderRadius.circular(AppConstants.radiusLG),
                        border: Border.all(color: AppColors.divider.withValues(alpha: 0.3)),
                      ),
                      child: Column(
                        children: [
                          _TimingItem(label: 'Cache Lookup Time', ms: metrics.cacheLookupTimeMs, icon: Icons.flash_on_outlined),
                          _TimingItem(label: 'Embedding Generation Time', ms: metrics.embeddingTimeMs, icon: Icons.fingerprint_outlined),
                          _TimingItem(label: 'Vector DB Retrieval Time', ms: metrics.retrievalTimeMs, icon: Icons.map_outlined),
                          _TimingItem(label: 'LLM Response Time', ms: metrics.llmGenTimeMs, icon: Icons.chat_bubble_outline),
                        ],
                      ),
                    ),

                    const SizedBox(height: 32),
                    const SectionHeader(
                      title: 'Cache Actions',
                      subtitle: 'Surgically clear or optimize specific caches',
                    ),
                    const SizedBox(height: 16),

                    // Clear buttons grid
                    GridView.count(
                      crossAxisCount: isDesktop ? 3 : 1,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      mainAxisSpacing: 12,
                      crossAxisSpacing: 12,
                      childAspectRatio: isDesktop ? 3.0 : 4.5,
                      children: [
                        _ActionButton(
                          label: 'Clear All Cache',
                          icon: Icons.delete_forever_outlined,
                          color: Colors.redAccent,
                          onPressed: () => _runCleanupAction(
                            () => ref.read(cacheManagerProvider).clearAll(),
                            'All cache folders cleared successfully.',
                          ),
                        ),
                        _ActionButton(
                          label: 'Clear AI Response Cache',
                          icon: Icons.chat_outlined,
                          color: AppColors.accent,
                          onPressed: () => _runCleanupAction(
                            () => ref.read(cacheCleanupServiceProvider).clearAiCache(),
                            'AI generated response caches cleared.',
                          ),
                        ),
                        _ActionButton(
                          label: 'Clear Embeddings',
                          icon: Icons.grain_outlined,
                          color: AppColors.accent,
                          onPressed: () => _runCleanupAction(
                            () => ref.read(cacheCleanupServiceProvider).clearEmbeddings(),
                            'Vector embeddings cache cleared.',
                          ),
                        ),
                        _ActionButton(
                          label: 'Clear Thumbnails',
                          icon: Icons.image_outlined,
                          color: AppColors.accent,
                          onPressed: () => _runCleanupAction(
                            () => ref.read(cacheCleanupServiceProvider).clearThumbnails(),
                            'Page thumbnails cache cleared.',
                          ),
                        ),
                        _ActionButton(
                          label: 'Clear Document Previews',
                          icon: Icons.preview_outlined,
                          color: AppColors.accent,
                          onPressed: () => _runCleanupAction(
                            () => ref.read(cacheCleanupServiceProvider).clearPreviews(),
                            'Document text previews cleared.',
                          ),
                        ),
                        _ActionButton(
                          label: 'Optimize & Compress Database',
                          icon: Icons.compress_outlined,
                          color: Colors.teal,
                          onPressed: () => _runCleanupAction(
                            () => ref.read(cacheCleanupServiceProvider).runCleanup(),
                            'Expired items evicted and database compacted.',
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}

class _MetricCard extends StatelessWidget {
  final String title;
  final String value;
  final String subtitle;
  final IconData icon;
  final double width;

  const _MetricCard({
    required this.title,
    required this.value,
    required this.subtitle,
    required this.icon,
    required this.width,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(AppConstants.radiusLG),
        border: Border.all(color: AppColors.divider.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.accent.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: AppColors.accent, size: 24),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.textTertiary,
                      ),
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary,
                      ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.textSecondary,
                      ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          )
        ],
      ),
    );
  }
}

class _LayerRow extends StatelessWidget {
  final String name;
  final int count;
  final String desc;
  final bool isLast;

  const _LayerRow({
    required this.name,
    required this.count,
    required this.desc,
    this.isLast = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        border: isLast ? null : Border(bottom: BorderSide(color: AppColors.divider.withValues(alpha: 0.3))),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                ),
                const SizedBox(height: 2),
                Text(
                  desc,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.textTertiary,
                      ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              '$count entries',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: AppColors.textSecondary,
                  ),
            ),
          )
        ],
      ),
    );
  }
}

class _TimingItem extends StatelessWidget {
  final String label;
  final int ms;
  final IconData icon;

  const _TimingItem({
    required this.label,
    required this.ms,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      child: Row(
        children: [
          Icon(icon, size: 20, color: AppColors.accent),
          const SizedBox(width: 12),
          Text(
            label,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: AppColors.textSecondary,
                ),
          ),
          const Spacer(),
          Text(
            '$ms ms',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: ms == 0 ? Colors.green : AppColors.textPrimary,
                ),
          ),
        ],
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onPressed;

  const _ActionButton({
    required this.label,
    required this.icon,
    required this.color,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        foregroundColor: color,
        side: BorderSide(color: color.withValues(alpha: 0.5)),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      ),
      onPressed: () {
        showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(label),
            content: Text('Are you sure you want to perform this operation? This action is irreversible.'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: color,
                  foregroundColor: Colors.white,
                ),
                onPressed: () {
                  Navigator.pop(ctx);
                  onPressed();
                },
                child: const Text('Confirm'),
              ),
            ],
          ),
        );
      },
      icon: Icon(icon, size: 18),
      label: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
    );
  }
}
