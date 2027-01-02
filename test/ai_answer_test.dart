// Tapping Summarize on a long document: the AI gets a prompt that fits, the
// screen shows that it is working, and then the answer as it is written.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:serea/core/config/providers.dart';
import 'package:serea/core/models/document_entity.dart';
import 'package:serea/core/models/extracted_document_layout.dart';
import 'package:serea/core/repositories/document_repository.dart';
import 'package:serea/core/services/local_llm_service.dart';
import 'package:serea/core/services/text_extraction_service.dart';
import 'package:serea/features/cache/data/services/cache_services.dart';
import 'package:serea/features/chat/presentation/doc_chat_screen.dart';
import 'package:serea/shared/widgets/adaptive_scaffold.dart';
import 'package:serea/shared/widgets/ai_activity.dart';
import 'package:serea/shared/widgets/ai_quick_prompts.dart';

class _Llm extends Fake implements LocalLlmService {
  final prompts = <String>[];
  OnAnswerText? onText;
  final answer = Completer<String>();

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

class _Docs extends Fake implements DocumentRepository {
  @override
  Future<DocumentEntity?> getById(String id) async => DocumentEntity(
      id: id, name: 'Long.pdf', path: '/x', extension: '.pdf', size: 1, //
      modifiedDate: DateTime(2026), createdAt: DateTime(2026));
}

class _Extractor extends Fake implements TextExtractionService {
  @override
  Future<ExtractionResult> extractText(String path, String ext) async =>
      ExtractionResult(
        fullText: 'A line of this very long document.\n' * 3000,
        pages: const [],
        totalPages: 60,
        layout: const ExtractedDocumentLayout(elements: []),
      );
}

void main() {
  Future<_Llm> open(WidgetTester tester, String prompt) async {
    final cache = _Cache();
    final llm = _Llm();
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, __) => const Scaffold(body: Text('Files')), routes: [
        GoRoute(
            path: 'doc',
            builder: (_, __) =>
                DocChatScreen(documentId: 'd', initialPrompt: prompt)),
      ]),
      GoRoute(
          path: '/doc-chat/:id',
          builder: (_, state) => DocChatScreen(
              documentId: state.pathParameters['id']!,
              initialPrompt: state.uri.queryParameters['q'])),
    ]);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        llmServiceProvider.overrideWithValue(llm),
        responseCacheServiceProvider.overrideWithValue(cache),
        documentRepositoryProvider.overrideWithValue(_Docs()),
        textExtractionServiceProvider.overrideWithValue(_Extractor()),
      ],
      child: MaterialApp.router(routerConfig: router),
    ));
    router.push('/doc');
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    return llm;
  }

  testWidgets('Summarize fits the model and shows the answer live',
      (tester) async {
    final llm = await open(tester, summarizePrompt);
    expect(llm.prompts.single.length, lessThan(3500)); // was 105,000
    expect(find.text('Reading your document'), findsOneWidget);

    expect(llm.onText!('It is about'), isTrue);
    await tester.pump();
    expect(find.text('It is about'), findsOneWidget);

    llm.answer.complete('It is about lines.');
    await tester.pumpAndSettle();
    expect(find.byType(AiActivity), findsNothing);
    expect(find.textContaining('It is about lines.'), findsOneWidget);
    expect(find.textContaining('not every page'), findsOneWidget);
  });

  testWidgets('leaving: the answer is finished, announced and can be opened',
      (tester) async {
    final llm = await open(tester, summarizePrompt);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(llm.onText!('more'), isTrue);
    llm.answer.complete('It is about lines.');
    await tester.pumpAndSettle();
    expect(find.text('Files'), findsOneWidget);
    expect(find.textContaining('Serea answered'), findsOneWidget);

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.textContaining('It is about lines.'), findsOneWidget);
    expect(llm.prompts, hasLength(1)); // the saved answer, not a new one
  });

  testWidgets('Stop keeps what was written', (tester) async {
    final llm = await open(tester, summarizePrompt);
    llm.onText!('It is about');
    await tester.pump();
    await tester.tap(find.byTooltip('Stop'));
    await tester.pumpAndSettle();
    expect(find.byType(AiActivity), findsNothing);
    expect(find.textContaining('It is about'), findsOneWidget);
    expect(find.byTooltip('Send'), findsOneWidget);
    expect(llm.onText!('It is about lines'), isFalse); // the AI stops too
  });

  testWidgets('a long document is never cut short by an edit', (tester) async {
    final llm = await open(tester, 'Change the name John to Michael');
    await tester.pumpAndSettle();
    expect(llm.prompts, isEmpty);
    expect(find.textContaining('too long for the AI to edit'), findsOneWidget);
  });

  testWidgets('"address" is a question, not an "add" edit', (tester) async {
    final llm = await open(tester, 'What is the address?');
    expect(llm.prompts.single, contains('QUESTION: What is the address?'));
  });

  testWidgets('the nav highlight flows to the new tab and stops there',
      (tester) async {
    Widget pill(int slot, {bool still = false}) => MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(disableAnimations: still),
            child: SizedBox(
                width: 500, height: 68, child: LiquidPill(slot: slot, slots: 5)),
          ),
        );
    Rect rect() => tester.getRect(find.descendant(
        of: find.byType(LiquidPill), matching: find.byType(DecoratedBox)));

    await tester.pumpWidget(pill(0));
    final start = rect();
    await tester.pumpWidget(pill(3));
    await tester.pump(const Duration(milliseconds: 150));
    expect(rect().width, greaterThan(start.width * 1.5)); // stretched
    expect(rect().height, lessThan(start.height));
    await tester.pumpAndSettle();
    final slot = tester.getSize(find.byType(LiquidPill)).width / 5;
    expect(rect().left, closeTo(slot * 3 + 5, 0.1));
    expect(rect().size, within(distance: 0.1, from: start.size));

    // "Remove animations" jumps straight there.
    await tester.pumpWidget(pill(0, still: true));
    await tester.pump();
    expect(rect().left, closeTo(start.left, 0.1));
  });
}
