import 'package:flutter_riverpod/flutter_riverpod.dart';

class PerformanceMetrics {
  final int embeddingTimeMs;
  final int retrievalTimeMs;
  final int llmGenTimeMs;
  final int responseTimeMs;
  final int cacheLookupTimeMs;

  PerformanceMetrics({
    this.embeddingTimeMs = 0,
    this.retrievalTimeMs = 0,
    this.llmGenTimeMs = 0,
    this.responseTimeMs = 0,
    this.cacheLookupTimeMs = 0,
  });

  PerformanceMetrics copyWith({
    int? embeddingTimeMs,
    int? retrievalTimeMs,
    int? llmGenTimeMs,
    int? responseTimeMs,
    int? cacheLookupTimeMs,
  }) {
    return PerformanceMetrics(
      embeddingTimeMs: embeddingTimeMs ?? this.embeddingTimeMs,
      retrievalTimeMs: retrievalTimeMs ?? this.retrievalTimeMs,
      llmGenTimeMs: llmGenTimeMs ?? this.llmGenTimeMs,
      responseTimeMs: responseTimeMs ?? this.responseTimeMs,
      cacheLookupTimeMs: cacheLookupTimeMs ?? this.cacheLookupTimeMs,
    );
  }
}

class PerformanceMonitorNotifier extends StateNotifier<PerformanceMetrics> {
  PerformanceMonitorNotifier() : super(PerformanceMetrics());

  void updateEmbeddingTime(int ms) {
    state = state.copyWith(embeddingTimeMs: ms);
  }

  void updateRetrievalTime(int ms) {
    state = state.copyWith(retrievalTimeMs: ms);
  }

  void updateLlmGenTime(int ms) {
    state = state.copyWith(llmGenTimeMs: ms);
  }

  void updateResponseTime(int ms) {
    state = state.copyWith(responseTimeMs: ms);
  }

  void updateCacheLookupTime(int ms) {
    state = state.copyWith(cacheLookupTimeMs: ms);
  }
}

final performanceMonitorProvider =
    StateNotifierProvider<PerformanceMonitorNotifier, PerformanceMetrics>((ref) {
  return PerformanceMonitorNotifier();
});
