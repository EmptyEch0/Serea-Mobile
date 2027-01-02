// The AI tools only ever show what the AI wrote, chats are kept as long as
// asked, and an answer finished behind your back is announced.
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hive_ce/hive.dart';
import 'package:serea/core/config/providers.dart';
import 'package:serea/core/models/document_entity.dart';
import 'package:serea/core/models/extracted_document_layout.dart';
import 'package:serea/core/repositories/document_repository.dart';
import 'package:serea/core/services/local_llm_service.dart';
import 'package:serea/core/services/text_extraction_service.dart';
import 'package:serea/features/ai/data/ai_settings.dart';
import 'package:serea/features/ai/data/ollama_service.dart';
import 'package:serea/features/ai/data/question_paper_parser.dart';
import 'package:serea/features/ai/domain/models/study_items.dart';
import 'package:serea/features/ai/presentation/study_mode_screen.dart';
import 'package:serea/features/cache/data/services/cache_services.dart';
import 'package:serea/features/chat/data/chat_repository_impl.dart';
import 'package:serea/features/chat/domain/chat_message.dart';
import 'package:serea/features/chat/domain/chat_session.dart';
import 'package:serea/features/chat/domain/repositories/chat_repository.dart';
import 'package:serea/features/chat/presentation/chat_screen.dart';
import 'package:serea/features/rag/domain/chunk_entity.dart';
import 'package:serea/features/rag/domain/repositories/vector_db_repository.dart';
import 'package:serea/shared/widgets/ai_activity.dart';
import 'package:serea/shared/widgets/markdown_text.dart';

const _cards = '[{"front":"Capital of India?","back":"New Delhi"}]';

class _Llm extends Fake implements LocalLlmService {
  final prompts = <String>[];
  OnAnswerText? onText;
  var answer = Completer<String>();

  @override
  int get contextLength => 2048;
  @override
  int get maxTokens => 1024;
  @override
  Future<bool> checkConnection() async => true;
  @override
  Future<String> generate(
      {required String prompt, String? systemInstruction, OnAnswerText? onText}) {
    prompts.add(prompt);
    return answer.future;
  }

  @override
  Future<String> chat(List<Map<String, String>> messages, {OnAnswerText? onText}) {
    this.onText = onText;
    return answer.future;
  }
}

class _Cache extends Fake implements ResponseCacheService {
  final saved = <String, dynamic>{};
  @override
  Future<dynamic> getResponse(String doc, String key) async => saved['$doc $key'];
  @override
  Future<void> putResponse(String doc, String key, dynamic data) async =>
      saved['$doc $key'] = data;
}

class _Embeddings extends Fake implements EmbeddingCacheService {}

class _Queries extends Fake implements QueryCacheService {}

class _Vectors extends Fake implements VectorDbRepository {
  @override
  Future<Set<String>> indexedDocumentIds() async => {};
  @override
  Future<List<ChunkEntity>> similaritySearch(List<double> queryVector,
          {required int limit, String? documentId}) async =>
      [];
}

class _Docs extends Fake implements DocumentRepository {
  @override
  Future<DocumentEntity?> getById(String id) async => DocumentEntity(
      id: id, name: 'Notes.pdf', path: '/x', extension: '.pdf', size: 1, //
      modifiedDate: DateTime(2026), createdAt: DateTime(2026));
}

class _Extractor extends Fake implements TextExtractionService {
  _Extractor(this.text);
  final String text;
  @override
  Future<ExtractionResult> extractText(String path, String ext) async =>
      ExtractionResult(
        fullText: text,
        pages: [if (text.isNotEmpty) PageText(pageNumber: 1, text: text)],
        totalPages: 1,
        layout: const ExtractedDocumentLayout(elements: []),
      );
}

class _Chats extends Fake implements ChatRepository {
  final sessions = <String, ChatSession>{};
  @override
  int get keepDays => 30;
  @override
  Future<ChatSession?> getSessionById(String id) async => sessions[id];
  @override
  Future<List<ChatSession>> getSessions() async => sessions.values.toList();
  @override
  Future<void> createSession(ChatSession s) async => sessions[s.id] = s;
  @override
  Future<void> deleteSession(String id) async => sessions.remove(id);
  @override
  Future<void> addMessage(String id, ChatMessage m) async =>
      sessions[id]?.messages.add(m);
}

void main() {
  late _Llm llm;
  late _Cache cache;
  late _Chats chats;

  Future<void> pumpApp(WidgetTester tester, {String text = 'Delhi is big.'}) async {
    llm = _Llm();
    cache = _Cache();
    chats = _Chats();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        llmServiceProvider.overrideWithValue(llm),
        responseCacheServiceProvider.overrideWithValue(cache),
        embeddingCacheServiceProvider.overrideWithValue(_Embeddings()),
        queryCacheServiceProvider.overrideWithValue(_Queries()),
        vectorDbRepositoryProvider.overrideWithValue(_Vectors()),
        chatRepositoryProvider.overrideWithValue(chats),
        documentRepositoryProvider.overrideWithValue(_Docs()),
        textExtractionServiceProvider.overrideWithValue(_Extractor(text)),
      ],
      child: MaterialApp.router(
        routerConfig: GoRouter(routes: [
          GoRoute(
            path: '/',
            builder: (context, _) => Scaffold(
              body: Column(children: [
                TextButton(
                    onPressed: () => context.push('/study-mode/d'),
                    child: const Text('Study')),
                TextButton(
                    onPressed: () => context.push('/chat/general'),
                    child: const Text('Chat')),
              ]),
            ),
          ),
          GoRoute(
              path: '/study-mode/:id',
              builder: (_, s) =>
                  StudyModeScreen(documentId: s.pathParameters['id']!)),
          GoRoute(
              path: '/chat/:id',
              builder: (_, s) => ChatScreen(documentId: s.pathParameters['id']!)),
        ]),
      ),
    ));
    await tester.pumpAndSettle();
  }

  // The thinking animation never settles.
  Future<void> wait(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> ask(WidgetTester tester, String question) async {
    await tester.tap(find.text('Chat'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), question);
    await tester.tap(find.byTooltip('Send'));
    await wait(tester);
  }

  testWidgets('flashcards come from the document', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('Study'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Generate Flashcards'));
    await wait(tester);
    expect(llm.prompts.single, contains('Delhi is big.'));
    llm.answer.complete(_cards);
    await tester.pumpAndSettle();
    expect(find.text('Capital of India?'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing); // already looking at them
  });

  testWidgets('a useless answer is not shown or saved; Try again asks again',
      (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('Study'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Generate Flashcards'));
    await wait(tester);
    llm.answer.complete('Sorry, I can not do that.');
    await tester.pumpAndSettle();
    expect(find.byType(AiFailed), findsOneWidget);
    expect(cache.saved, isEmpty);

    llm.answer = Completer()..complete(_cards);
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('Capital of India?'), findsOneWidget);
    expect(llm.prompts, hasLength(2));
  });

  testWidgets('a document with no text never reaches the AI', (tester) async {
    await pumpApp(tester, text: '');
    await tester.tap(find.text('Study'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Generate Flashcards'));
    await tester.pumpAndSettle();
    expect(find.textContaining('found no text to read'), findsOneWidget);
    expect(llm.prompts, isEmpty);
  });

  testWidgets('flashcards finished elsewhere are announced and open at once',
      (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('Study'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Generate Flashcards'));
    await wait(tester);
    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await wait(tester);
    llm.answer.complete(_cards);
    await tester.pumpAndSettle();
    expect(find.text('Flashcards ready'), findsOneWidget);
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Generate Flashcards'));
    await tester.pumpAndSettle();
    expect(find.text('Capital of India?'), findsOneWidget);
    expect(llm.prompts, hasLength(1));
  });

  testWidgets('chat: leave, get told, open the answer', (tester) async {
    await pumpApp(tester);
    await ask(tester, 'Capital of India?');
    await tester.tap(find.byType(BackButton));
    await wait(tester);
    llm.answer.complete('## Answer\n**New Delhi**');
    await tester.pumpAndSettle();
    expect(find.text('Serea answered "Capital of India?"'), findsOneWidget);
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text('New Delhi'), findsOneWidget); // no ** around it
    expect(chats.sessions['general_chat']!.messages, hasLength(2));
  });

  testWidgets('chat: coming back early still shows the answer being written',
      (tester) async {
    await pumpApp(tester);
    await ask(tester, 'Capital of India?');
    await tester.tap(find.byType(BackButton));
    await wait(tester);
    await tester.tap(find.text('Chat'));
    await wait(tester);
    expect(llm.onText!('New'), isTrue);
    await wait(tester);
    expect(find.text('New'), findsOneWidget);
    llm.answer.complete('New Delhi');
    await tester.pumpAndSettle();
    expect(find.text('New Delhi'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('chat: Stop keeps the text, clearing keeps the chat usable',
      (tester) async {
    await pumpApp(tester);
    await ask(tester, 'Capital of India?');
    llm.onText!('New');
    await tester.pump();
    await tester.tap(find.byTooltip('Stop'));
    await tester.pumpAndSettle();
    expect(find.text('New'), findsOneWidget);
    expect(llm.onText!('New Delhi'), isFalse);

    await tester.tap(find.byTooltip('Clear Chat History'));
    await tester.pumpAndSettle();
    expect(find.text('New'), findsNothing);
    llm.answer = Completer()..complete('Hello');
    await tester.enterText(find.byType(TextField), 'Hi');
    await tester.tap(find.byTooltip('Send'));
    await tester.pumpAndSettle();
    expect(chats.sessions['general_chat']!.messages, hasLength(2));
  });

  testWidgets('markdown: formatting is shown, times signs stay', (tester) async {
    await tester.pumpWidget(const MaterialApp(
        home: Material(
            child: MarkdownText('## Big *idea*\n- **one**\n2 * 3 * 4 = 24',
                dense: true))));
    expect(find.text('one'), findsOneWidget);
    expect(find.text('2 * 3 * 4 = 24'), findsOneWidget);
    expect(find.textContaining('##'), findsNothing);
  });

  test('study items: only complete ones count', () {
    expect(parseFlashcards('Here:\n```json\n$_cards\n```').single.back, 'New Delhi');
    expect(parseFlashcards('[{"front":"x"}]'), isEmpty);
    expect(parseQuiz('[{"question":"q","options":["a","b"],"correctIndex":5}]'),
        isEmpty);
    expect(
        parseQuiz('[{"question":"q","options":["a","b"],"correctIndex":1}]')
            .single
            .correctIndex,
        1);
  });

  group('question paper', () {
    test('answers at the end go to their questions', () {
      final paper = parseQuestionPaper('''
TITLE: Physics
SECTION A: Short
Q1. What is force? [2 Marks]
Q2. What is work? [5 Marks]
ANSWER KEY:
Q1. A push or pull.
Q2. Force times distance:
1. Find the force.
2. Multiply.''', request: 'paper')!;
      final items = paper.sections.single.items;
      expect(items.map((q) => q.text), ['What is force?', 'What is work?']);
      expect(paper.totalMarks, 7);
      expect(items[0].answerKey, 'A push or pull.');
      expect(items[1].answerKey, contains('2. Multiply.'));
    });

    test('the key may drop the Q', () {
      final items = parseQuestionPaper(
              'Q1. What is force?\nQ2. What is work?\nANSWER KEY:\n1. Push.\n2. Effort.',
              request: '2 mark questions')!
          .sections.single.items;
      expect(items.map((q) => q.answerKey), ['Push.', 'Effort.']);
      expect(items.first.marks, 2);
    });

    test('answers under each question, and none made up', () {
      final items = parseQuestionPaper(
              'Q1. What is force?\nANSWER KEY: Push.\n1. Step\nQ2. What is work?',
              request: 'x')!
          .sections.single.items;
      expect(items, hasLength(2));
      expect(items[0].answerKey, 'Push.\n1. Step');
      expect(items[1].answerKey, isNull);
      expect(parseQuestionPaper('Sorry, no.', request: 'x'), isNull);
    });
  });

  group('saved', () {
    late Directory dir;
    late Box<dynamic> settings;
    setUp(() async {
      dir = await Directory.systemTemp.createTemp('serea_test');
      Hive.init(dir.path);
      if (!Hive.isAdapterRegistered(2)) Hive.registerAdapter(ChatSessionAdapter());
      if (!Hive.isAdapterRegistered(3)) Hive.registerAdapter(ChatMessageAdapter());
      settings = await Hive.openBox('settings');
    });
    tearDown(() async {
      await Hive.close();
      await dir.delete(recursive: true);
    });

    test('AI settings survive a restart', () async {
      await saveAiSettings(settings, OllamaService()
        ..temperature = 0.25
        ..contextLength = 4096);
      await settings.close();
      settings = await Hive.openBox('settings');
      final llm = OllamaService();
      loadAiSettings(settings, llm);
      expect((llm.temperature, llm.contextLength), (0.25, 4096));
    });

    test('old chats go, pinned ones stay', () async {
      var box = await Hive.openBox<ChatSession>('chats');
      final repo = ChatRepositoryImpl(box, settings);
      ChatSession chat(String id, int daysOld, {bool pinned = false}) =>
          ChatSession(
              id: id,
              title: id,
              pinned: pinned,
              createdAt: DateTime.now(),
              lastMessageAt: DateTime.now().subtract(Duration(days: daysOld)));
      await repo.createSession(chat('new', 2));
      await repo.createSession(chat('old', 40));
      await repo.createSession(chat('pinned', 400, pinned: true));
      Future<List<String>> ids() async =>
          [for (final s in await repo.getSessions()) s.id];
      expect(await ids(), ['pinned', 'new']);
      await repo.setKeepDays(1);
      expect(await ids(), ['pinned']);
      await repo.setKeepDays(0);
      await repo.createSession(chat('ancient', 4000));
      expect(await ids(), ['pinned', 'ancient']);

      await box.close();
      box = await Hive.openBox<ChatSession>('chats');
      expect(box.get('pinned')!.pinned, isTrue);
    });
  });
}
