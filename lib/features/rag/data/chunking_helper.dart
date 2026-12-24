// Overlapping text chunker utility for RAG.
class ChunkingHelper {
  /// Splits large document text into semantic chunks with sliding overlap.
  static List<String> chunkText(
    String text, {
    required int chunkSize, // in characters
    required int chunkOverlap, // in characters
  }) {
    if (text.trim().isEmpty) return [];
    if (chunkSize <= 0) chunkSize = 1000;
    if (chunkOverlap < 0) chunkOverlap = 0;
    if (chunkOverlap >= chunkSize) chunkOverlap = chunkSize ~/ 2;

    final List<String> chunks = [];
    int start = 0;
    final textLength = text.length;

    while (start < textLength) {
      int end = start + chunkSize;
      if (end > textLength) {
        end = textLength;
      }
      
      final chunk = text.substring(start, end).trim();
      if (chunk.isNotEmpty) {
        chunks.add(chunk);
      }

      if (end == textLength) break;
      start += (chunkSize - chunkOverlap);
    }

    return chunks;
  }
}
