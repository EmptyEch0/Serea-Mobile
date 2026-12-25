// Every screen must fit a 360 dp phone without overflow (plan Task 13).
// Uses real Roboto metrics (the test font's square glyphs are far wider
// than real text) at 1.1x text scale to stand in for the app's Poppins.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hive_ce/hive.dart';
import 'package:serea/core/config/providers.dart';
import 'package:serea/core/constants/app_constants.dart';
import 'package:serea/core/models/collection_entity.dart';
import 'package:serea/core/models/document_entity.dart';
import 'package:serea/core/services/hive_service.dart';
import 'package:serea/core/theme/app_colors.dart';
import 'package:serea/features/ai/presentation/ai_dashboard_screen.dart';
import 'package:serea/features/ai/presentation/model_setup_screen.dart';
import 'package:serea/features/ai/presentation/question_paper_generator_screen.dart';
import 'package:serea/features/ai/presentation/study_book_generator_screen.dart';
import 'package:serea/features/cache/domain/models/cache_entry.dart';
import 'package:serea/features/cache/presentation/cache_dashboard_screen.dart';
import 'package:serea/features/chat/domain/chat_session.dart';
import 'package:serea/features/chat/presentation/doc_chat_screen.dart';
import 'package:serea/features/conversion/presentation/conversion_screen.dart';
import 'package:serea/features/favorites/presentation/favorites_screen.dart';
import 'package:serea/features/home/presentation/home_screen.dart';
import 'package:serea/features/mydocs/my_docs.dart';
import 'package:serea/features/mydocs/presentation/my_docs_category_screen.dart';
import 'package:serea/features/pdf_editor/presentation/pdf_editor_screen.dart';
import 'package:serea/features/pdf_organizer/presentation/pdf_organizer_screen.dart';
import 'package:serea/features/rag/domain/chunk_entity.dart';
import 'package:serea/features/recent/presentation/recent_screen.dart';
import 'package:serea/features/semantic_search/presentation/semantic_search_screen.dart';
import 'package:serea/features/settings/presentation/settings_screen.dart';
import 'package:serea/features/tools/presentation/qr_screens.dart';
import 'package:serea/features/tools/presentation/tools_screen.dart';
import 'package:serea/features/upload/presentation/upload_screen.dart';
import 'package:serea/hive_registrar.g.dart';

final screens = <String, Widget>{
  'Home': const HomeScreen(),
  'Tools': const ToolsScreen(),
  'Files': const RecentScreen(),
  'Favorites': const FavoritesScreen(),
  'Settings': const SettingsScreen(),
  'AI dashboard': const AiDashboardScreen(),
  'Semantic search': const SemanticSearchScreen(),
  'Cache dashboard': const CacheDashboardScreen(),
  'Study book generator': const StudyBookGeneratorScreen(),
  'Question paper generator': const QuestionPaperGeneratorScreen(),
  'Converter': const ConversionScreen(),
  'PDF editor': const PdfEditorScreen(),
  'PDF organizer': const PdfOrganizerScreen(),
  'Upload': const UploadScreen(),
  'Model setup': const ModelSetupScreen(),
  'Doc chat': const DocChatScreen(documentId: 'new'),
  'Create QR': const CreateQrScreen(),
  'My Docs category': const MyDocsCategoryScreen(category: MyDocsCategory.education),
};

bool isOverflow(FlutterErrorDetails d) =>
    d.exceptionAsString().contains('overflowed');

void main() {
  late Directory tmp;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final roboto = FontLoader('Roboto')
      ..addFont(rootBundle.load('assets/fonts/Roboto-Regular.ttf'));
    await roboto.load();
    tmp = await Directory.systemTemp.createTemp('serea_hive');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => tmp.path,
        );
    Hive.init(tmp.path);
    Hive.registerAdapters();
    await Future.wait([
      Hive.openBox<DocumentEntity>(AppConstants.documentsBox),
      Hive.openBox<CollectionEntity>(AppConstants.collectionsBox),
      Hive.openBox<dynamic>(AppConstants.settingsBox),
      Hive.openBox<ChatSession>(AppConstants.chatsBox),
      Hive.openBox<ChunkEntity>(AppConstants.vectorChunksBox),
      Hive.openBox<CacheEntry>(AppConstants.cacheBox),
      Hive.openBox<String>(AppConstants.studyBooksBox),
    ]);
  });

  for (final MapEntry(key: name, value: screen) in screens.entries) {
    testWidgets('$name fits 360 dp', (tester) async {
      tester.view.physicalSize = const Size(360 * 3, 780 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);

      final overflows = <String>[];
      final original = FlutterError.onError;
      FlutterError.onError = (d) {
        if (isOverflow(d)) {
          final where = d
              .toString()
              .split("\n")
              .skipWhile((l) => !l.contains("error-causing widget"))
              .take(2)
              .join(" ");
          overflows.add("${d.exceptionAsString()} @ $where");
          if (Platform.environment["SEREA_DEBUG"] != null)
            debugPrint(d.toString());
        }
      };
      try {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [hiveServiceProvider.overrideWithValue(HiveService())],
            child: MediaQuery(
              data: const MediaQueryData(
                size: Size(360, 780),
                textScaler: TextScaler.linear(1.1),
              ),
              child: MaterialApp.router(
                theme: ThemeData(
                  fontFamily: 'Roboto',
                  colorSchemeSeed: AppColors.accent,
                  scaffoldBackgroundColor: AppColors.background,
                ),
                routerConfig: GoRouter(
                  routes: [GoRoute(path: '/', builder: (_, __) => screen)],
                ),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 500));
      } finally {
        FlutterError.onError = original;
      }
      expect(overflows, isEmpty, reason: overflows.join('\n---\n'));
    });
  }
}
