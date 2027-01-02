// On a phone the chat gets the whole width and the history slides in over
// it; on a wide window the history stays beside the chat.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:serea/core/config/providers.dart';
import 'package:serea/core/services/local_llm_service.dart';
import 'package:serea/features/chat/domain/chat_message.dart';
import 'package:serea/features/chat/domain/chat_session.dart';
import 'package:serea/features/chat/domain/repositories/chat_repository.dart';
import 'package:serea/features/chat/presentation/chat_screen.dart';

class _FakeChats extends Fake implements ChatRepository {
  final session = ChatSession(
    id: 'general_chat',
    title: 'General AI Chat',
    createdAt: DateTime.now(),
    messages: [
      for (final (role, text) in [
        ('user', 'What is the capital of India'),
        ('assistant', 'New Delhi.'),
      ])
        ChatMessage(id: role, role: role, content: text, timestamp: DateTime.now()),
    ],
  );

  @override
  int get keepDays => 30;
  @override
  Future<ChatSession?> getSessionById(String id) async => session;
  @override
  Future<List<ChatSession>> getSessions() async => [session];
}

class _FakeLlm extends Fake implements LocalLlmService {
  @override
  Future<bool> checkConnection() async => true;
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final roboto = FontLoader('Roboto')
      ..addFont(rootBundle.load('assets/fonts/Roboto-Regular.ttf'));
    await roboto.load();
  });

  Future<void> pumpChat(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        chatRepositoryProvider.overrideWithValue(_FakeChats()),
        llmServiceProvider.overrideWithValue(_FakeLlm()),
      ],
      child: MaterialApp.router(
        theme: ThemeData(fontFamily: 'Roboto'),
        routerConfig: GoRouter(initialLocation: '/chat', routes: [
          GoRoute(path: '/', builder: (_, __) => const Text('AI tab'), routes: [
            GoRoute(
                path: 'chat',
                builder: (_, __) => const ChatScreen(documentId: 'general')),
          ]),
        ]),
      ),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('phone: the chat has the full width, history slides in',
      (tester) async {
    await pumpChat(tester, const Size(360, 780));
    expect(find.text('Chat History'), findsNothing);
    expect(tester.getSize(find.byType(TextField)).width, greaterThan(260));
    // The buttons under a reply stay on the screen.
    expect(tester.getRect(find.byIcon(Icons.volume_up_rounded)).right, lessThan(360));

    await tester.tap(find.byIcon(Icons.history_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Chat History'), findsOneWidget);

    // Choosing the open chat just closes the history.
    await tester.tap(find.widgetWithText(ListTile, 'General AI Chat'));
    await tester.pumpAndSettle();
    expect(find.text('Chat History'), findsNothing);
    expect(find.text('New Delhi.'), findsOneWidget);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('AI tab'), findsOneWidget);
  });

  testWidgets('wide window: history stays beside the chat', (tester) async {
    await pumpChat(tester, const Size(1200, 800));
    expect(find.text('Chat History'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.vertical_split_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Chat History'), findsNothing);
  });
}
