/// Core Riverpod providers for dependency injection.
///
/// These providers wire up the service layer (Hive, File, Repositories)
/// making them available to all feature providers via `ref.watch`.
import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/hive_service.dart';
import '../services/file_service.dart';
import '../services/text_extraction_service.dart';
import '../services/ocr_service.dart';
import '../services/docx_generator_service.dart';
import '../services/docx_parser_service.dart';
import '../services/docx_to_pdf_service.dart';
import '../services/pdf_to_docx_service.dart';
import '../services/document_repository_impl.dart';
import '../services/collection_repository_impl.dart';
import '../repositories/document_repository.dart';
import '../repositories/collection_repository.dart';
import '../services/local_llm_service.dart';
import '../../features/ai/data/ai_settings.dart';
import '../../features/ai/data/ollama_service.dart';
import '../../features/ai/data/llama_cpp_service.dart';
import '../../features/ai/data/voice_service.dart';
import '../../features/rag/domain/repositories/vector_db_repository.dart';
import '../../features/rag/data/vector_db.dart';
import '../../features/rag/data/rag_service.dart';
import '../../features/chat/domain/repositories/chat_repository.dart';
import '../../features/chat/data/chat_repository_impl.dart';
import '../../features/cache/data/services/cache_services.dart';
import '../../features/ai/data/repositories/study_book_repository.dart';

/// Hive service — singleton for the lifetime of the app.
final hiveServiceProvider = Provider<HiveService>((ref) {
  return HiveService();
});

/// File service — singleton for file I/O operations.
final fileServiceProvider = Provider<FileService>((ref) {
  return FileService();
});

/// DOCX parser service — parses DOCX into structured AST.
final docxParserServiceProvider = Provider<DocxParserService>((ref) {
  return DocxParserService();
});

/// DOCX to PDF service — converts DOCX AST into pixel-accurate PDF.
final docxToPdfServiceProvider = Provider<DocxToPdfService>((ref) {
  return DocxToPdfService();
});

/// Text extraction service — accurate PDF/DOCX/TXT text extraction.
final textExtractionServiceProvider = Provider<TextExtractionService>((ref) {
  final docxParser = ref.watch(docxParserServiceProvider);
  final ocrService = ref.watch(ocrServiceProvider);
  return TextExtractionService(docxParser: docxParser, ocrService: ocrService);
});

/// DOCX generator service — creates proper .docx files.
final docxGeneratorServiceProvider = Provider<DocxGeneratorService>((ref) {
  return DocxGeneratorService();
});

/// PDF to DOCX service — structured PDF→DOCX conversion.
final pdfToDocxServiceProvider = Provider<PdfToDocxService>((ref) {
  return PdfToDocxService();
});

/// Document repository — backed by Hive.
final documentRepositoryProvider = Provider<DocumentRepository>((ref) {
  final hiveService = ref.watch(hiveServiceProvider);
  return DocumentRepositoryImpl(hiveService);
});

/// Collection repository — backed by Hive.
final collectionRepositoryProvider = Provider<CollectionRepository>((ref) {
  final hiveService = ref.watch(hiveServiceProvider);
  return CollectionRepositoryImpl(hiveService);
});

// ── AI & RAG Providers ──────────────────────────────────────────────

/// Local LLM service — uses Ollama on Desktop and llama.cpp on Mobile.
final llmServiceProvider = Provider<LocalLlmService>((ref) {
  final LocalLlmService llm = Platform.isAndroid || Platform.isIOS
      ? LlamaCppService()
      : OllamaService();
  loadAiSettings(ref.watch(hiveServiceProvider).settingsBox, llm);
  return llm;
});

/// Vector Database repository.
final vectorDbRepositoryProvider = Provider<VectorDbRepository>((ref) {
  final hiveService = ref.watch(hiveServiceProvider);
  return HiveVectorDbRepository(hiveService.vectorChunksBox);
});

/// Chat sessions repository.
final chatRepositoryProvider = Provider<ChatRepository>((ref) {
  final hiveService = ref.watch(hiveServiceProvider);
  return ChatRepositoryImpl(hiveService.chatsBox, hiveService.settingsBox);
});

/// RAG pipeline orchestrator.
final ragServiceProvider = Provider<RagService>((ref) {
  final llm = ref.watch(llmServiceProvider);
  final vectorDb = ref.watch(vectorDbRepositoryProvider);
  final embeddingCache = ref.watch(embeddingCacheServiceProvider);
  final queryCache = ref.watch(queryCacheServiceProvider);
  return RagService(
    llm,
    vectorDb,
    embeddingCache,
    queryCache,
    ref,
    ref.watch(documentRepositoryProvider),
    ref.watch(textExtractionServiceProvider),
  );
});

/// Offline text to speech service.
final voiceServiceProvider = Provider<VoiceService>((ref) {
  return VoiceService();
});

/// Study Book Repository provider.
final studyBookRepositoryProvider = Provider<StudyBookRepository>((ref) {
  final hiveService = ref.watch(hiveServiceProvider);
  return StudyBookRepository(hiveService);
});
