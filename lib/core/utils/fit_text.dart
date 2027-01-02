/// Keeps AI prompts inside the model's context. A phone model reads about
/// 2,000 tokens in total, and every extra one makes the answer slower.
library;

import '../services/local_llm_service.dart';
import '../../features/rag/data/chunking_helper.dart';

const _excerptSize = 500;

/// Words that say what to do with a document, not what to look for in it.
const _instructionWords = {
  'this', 'that', 'what', 'which', 'where', 'when', 'with', 'from', 'about', //
  'document', 'summarize', 'summary', 'explain', 'simple', 'points', 'words',
  'like', 'teacher', 'list', 'tell', 'give', 'mentioned', 'does', 'have',
};

/// How much document text fits in one prompt, leaving room for the answer.
/// English averages four characters a token; three leaves a margin.
int documentBudget(LocalLlmService llm) {
  final answer = llm.maxTokens.clamp(0, llm.contextLength ~/ 2);
  return (llm.contextLength - answer) * 3;
}

/// The parts of [document] that best match [question], in reading order and
/// at most [maxChars] long. A short document comes back whole. When nothing
/// matches ("summarize this"), the parts are spread evenly over the document.
// ponytail: plain word matching; use the embedding search if answers miss.
String excerptsFor(String document, String question, int maxChars) {
  if (document.length <= maxChars) return document;
  final chunks = ChunkingHelper.chunkText(document,
      chunkSize: _excerptSize, chunkOverlap: 0);
  const separator = '\n...\n';
  final count =
      (maxChars ~/ (_excerptSize + separator.length)).clamp(1, chunks.length);

  final words = question
      .toLowerCase()
      .split(RegExp(r'[^\p{L}\p{N}]+', unicode: true))
      .where((w) => w.length > 2 && !_instructionWords.contains(w))
      .toSet();
  int score(int i) {
    final chunk = chunks[i].toLowerCase();
    return words.where(chunk.contains).length;
  }

  final scores = [for (var i = 0; i < chunks.length; i++) score(i)];
  final matches = [
    for (var i = 0; i < chunks.length; i++)
      if (scores[i] > 0) i,
  ]..sort((a, b) =>
      scores[b] != scores[a] ? scores[b] - scores[a] : a - b);

  // The start says what the document is, so it always goes in.
  final picked = {0, ...matches}.take(count).toSet();
  for (var i = 0; picked.length < count && i < count; i++) {
    picked.add(i * chunks.length ~/ count);
  }
  return (picked.toList()..sort()).map((i) => chunks[i]).join(separator);
}

/// Which chat messages to send when they don't all fit in [budget] tokens:
/// every system message and the newest others. The last one is always kept.
List<int> messagesThatFit(List<String> roles, List<int> tokens, int budget) {
  final keep = <int>{};
  var left = budget;
  for (var i = 0; i < roles.length; i++) {
    if (roles[i] == 'system') {
      keep.add(i);
      left -= tokens[i];
    }
  }
  for (var i = roles.length - 1; i >= 0; i--) {
    if (keep.contains(i)) continue;
    if (i != roles.length - 1 && tokens[i] > left) break;
    keep.add(i);
    left -= tokens[i];
  }
  return keep.toList()..sort();
}

/// [tokens] cut to [max] by removing the middle: prompts put instructions at
/// the start, the document in between and the question at the end.
(List<int> head, List<int> tail) cutMiddle(List<int> tokens, int max) {
  if (tokens.length <= max) return (tokens, const []);
  final tail = max ~/ 4;
  return (
    tokens.sublist(0, max - tail),
    tokens.sublist(tokens.length - tail),
  );
}
