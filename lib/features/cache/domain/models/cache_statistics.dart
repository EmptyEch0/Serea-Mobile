class CacheStatistics {
  final int memoryCount;
  final int diskCount;
  final int diskSizeInBytes;
  final int hits;
  final int misses;
  
  final int embeddingCount;
  final int responseCount;
  final int searchCount;
  final int ocrCount;
  final int thumbnailCount;
  final int conversationCount;
  final int previewCount;
  final int metadataCount;
  final int queryCount;
  final int vectorCount;

  CacheStatistics({
    required this.memoryCount,
    required this.diskCount,
    required this.diskSizeInBytes,
    required this.hits,
    required this.misses,
    required this.embeddingCount,
    required this.responseCount,
    required this.searchCount,
    required this.ocrCount,
    required this.thumbnailCount,
    required this.conversationCount,
    required this.previewCount,
    required this.metadataCount,
    required this.queryCount,
    required this.vectorCount,
  });

  double get hitRatio {
    final total = hits + misses;
    if (total == 0) return 0.0;
    return hits / total;
  }

  double get missRatio {
    final total = hits + misses;
    if (total == 0) return 0.0;
    return misses / total;
  }

  factory CacheStatistics.empty() {
    return CacheStatistics(
      memoryCount: 0,
      diskCount: 0,
      diskSizeInBytes: 0,
      hits: 0,
      misses: 0,
      embeddingCount: 0,
      responseCount: 0,
      searchCount: 0,
      ocrCount: 0,
      thumbnailCount: 0,
      conversationCount: 0,
      previewCount: 0,
      metadataCount: 0,
      queryCount: 0,
      vectorCount: 0,
    );
  }
}
