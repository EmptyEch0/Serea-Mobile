// GoRouter configuration for DocFusion AI with local AI screen paths.
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../features/home/presentation/home_screen.dart';
import '../../features/recent/presentation/recent_screen.dart';
import '../../features/favorites/presentation/favorites_screen.dart';
import '../../features/settings/presentation/settings_screen.dart';
import '../../features/upload/presentation/upload_screen.dart';
import '../../features/preview/presentation/preview_screen.dart';
import '../../features/ai/presentation/ai_dashboard_screen.dart';
import '../../features/chat/presentation/chat_screen.dart';
import '../../features/semantic_search/presentation/semantic_search_screen.dart';
import '../../features/ai/presentation/study_mode_screen.dart';
import '../../features/ai/presentation/meeting_assistant_screen.dart';
import '../../features/ai/presentation/model_setup_screen.dart';
import '../../features/cache/presentation/cache_dashboard_screen.dart';
import '../../features/ai/presentation/study_book_generator_screen.dart';
import '../../features/ai/presentation/study_book_preview_screen.dart';
import '../../features/conversion/presentation/conversion_screen.dart';
import '../../features/pdf_editor/presentation/pdf_editor_screen.dart';
import '../../features/pdf_organizer/presentation/pdf_organizer_screen.dart';
import '../../features/tools/presentation/qr_screens.dart';
import '../../features/tools/presentation/tools_screen.dart';
import '../../features/chat/presentation/doc_chat_screen.dart';
import '../../features/ai/presentation/question_paper_generator_screen.dart';
import '../../features/mydocs/my_docs.dart';
import '../../features/mydocs/presentation/my_docs_category_screen.dart';
import '../../features/scanner/data/scan_session.dart';
import '../../features/scanner/presentation/review_scan_screen.dart';
import '../../shared/widgets/adaptive_scaffold.dart';

abstract final class AppRoutes {
  static const String home = '/';
  static const String recent = '/recent';
  static const String favorites = '/favorites';
  static const String settings = '/settings';
  static const String upload = '/upload';
  static const String preview = '/preview/:id';
  static const String aiDashboard = '/ai-dashboard';
  static const String chat = '/chat/:id';
  static const String semanticSearch = '/semantic-search';
  static const String studyMode = '/study-mode/:id';
  static const String meetingAssistant = '/meeting-assistant/:id';
  static const String aiSetup = '/ai-setup';
  static const String cacheDashboard = '/cache-dashboard';
  static const String studyBookGenerator = '/study-book-generator';
  static const String questionPaperGenerator = '/question-paper-generator';
  static const String studyBookPreview = '/study-book-preview/:id';
  static const String converter = '/converter';
  static const String tools = '/tools';
  static const String pdfEditor = '/pdf-editor';
  static const String pdfOrganizer = '/pdf-organizer';
  static const String docChat = '/doc-chat/:id';
  static const String reviewScan = '/review-scan';
  static const String qrScan = '/qr-scan';
  static const String myDocsCategory = '/my-docs/:category';
  static const String createQr = '/create-qr';

  static String previewPath(String id) => '/preview/$id';
  static String chatPath(String id) => '/chat/$id';
  static String studyModePath(String id) => '/study-mode/$id';
  static String meetingAssistantPath(String id) => '/meeting-assistant/$id';
  static String studyBookPreviewPath(String id) => '/study-book-preview/$id';
  static String docChatPath(String id, {String? prompt}) => prompt == null
      ? '/doc-chat/$id'
      : '/doc-chat/$id?q=${Uri.encodeQueryComponent(prompt)}';
  static String myDocsCategoryPath(MyDocsCategory c) => '/my-docs/${c.name}';
  static String questionPaperFor(String docId) =>
      '$questionPaperGenerator?doc=$docId';
}

/// Public so sheets can be shown from a context that outlives the screen
/// that triggered them (e.g. the scan result sheet).
final rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'root');
final _shellNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'shell');

final appRouter = GoRouter(
  navigatorKey: rootNavigatorKey,
  initialLocation: AppRoutes.home,
  routes: [
    ShellRoute(
      navigatorKey: _shellNavigatorKey,
      builder: (context, state, child) {
        return AdaptiveScaffold(child: child);
      },
      routes: [
        GoRoute(
          path: AppRoutes.home,
          pageBuilder: (context, state) => const NoTransitionPage(
            child: HomeScreen(),
          ),
        ),
        GoRoute(
          path: AppRoutes.recent,
          pageBuilder: (context, state) => const NoTransitionPage(
            child: RecentScreen(),
          ),
        ),
        GoRoute(
          path: AppRoutes.favorites,
          pageBuilder: (context, state) => const NoTransitionPage(
            child: FavoritesScreen(),
          ),
        ),
        GoRoute(
          path: AppRoutes.settings,
          pageBuilder: (context, state) => const NoTransitionPage(
            child: SettingsScreen(),
          ),
        ),
        GoRoute(
          path: AppRoutes.aiDashboard,
          pageBuilder: (context, state) => const NoTransitionPage(
            child: AiDashboardScreen(),
          ),
        ),
        GoRoute(
          path: AppRoutes.semanticSearch,
          pageBuilder: (context, state) => const NoTransitionPage(
            child: SemanticSearchScreen(),
          ),
        ),
        GoRoute(
          path: AppRoutes.cacheDashboard,
          pageBuilder: (context, state) => const NoTransitionPage(
            child: CacheDashboardScreen(),
          ),
        ),
        GoRoute(
          path: AppRoutes.studyBookGenerator,
          pageBuilder: (context, state) => const NoTransitionPage(
            child: StudyBookGeneratorScreen(),
          ),
        ),
        GoRoute(
          path: AppRoutes.questionPaperGenerator,
          pageBuilder: (context, state) => NoTransitionPage(
            child: QuestionPaperGeneratorScreen(
              initialDocumentId: state.uri.queryParameters['doc'],
            ),
          ),
        ),
        GoRoute(
          path: AppRoutes.tools,
          pageBuilder: (context, state) => const NoTransitionPage(
            child: ToolsScreen(),
          ),
        ),
        GoRoute(
          path: AppRoutes.converter,
          pageBuilder: (context, state) => const NoTransitionPage(
            child: ConversionScreen(),
          ),
        ),
        GoRoute(
          path: AppRoutes.pdfEditor,
          pageBuilder: (context, state) => const NoTransitionPage(
            child: PdfEditorScreen(),
          ),
        ),
        GoRoute(
          path: AppRoutes.pdfOrganizer,
          pageBuilder: (context, state) => const NoTransitionPage(
            child: PdfOrganizerScreen(),
          ),
        ),
      ],
    ),
    GoRoute(
      path: AppRoutes.studyBookPreview,
      parentNavigatorKey: rootNavigatorKey,
      pageBuilder: (context, state) {
        final bookId = state.pathParameters['id']!;
        return CustomTransitionPage(
          child: StudyBookPreviewScreen(bookId: bookId),
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            return FadeTransition(
              opacity: CurvedAnimation(
                parent: animation,
                curve: Curves.easeInOut,
              ),
              child: child,
            );
          },
        );
      },
    ),
    GoRoute(
      path: AppRoutes.upload,
      parentNavigatorKey: rootNavigatorKey,
      pageBuilder: (context, state) => CustomTransitionPage(
        child: const UploadScreen(),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 1),
              end: Offset.zero,
            ).animate(CurvedAnimation(
              parent: animation,
              curve: Curves.easeOutCubic,
            )),
            child: child,
          );
        },
      ),
    ),
    GoRoute(
      path: AppRoutes.preview,
      parentNavigatorKey: rootNavigatorKey,
      pageBuilder: (context, state) {
        final docId = state.pathParameters['id']!;
        return CustomTransitionPage(
          child: PreviewScreen(documentId: docId),
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            return FadeTransition(
              opacity: CurvedAnimation(
                parent: animation,
                curve: Curves.easeInOut,
              ),
              child: child,
            );
          },
        );
      },
    ),
    GoRoute(
      path: AppRoutes.chat,
      parentNavigatorKey: rootNavigatorKey,
      pageBuilder: (context, state) {
        final docId = state.pathParameters['id']!;
        return CustomTransitionPage(
          child: ChatScreen(documentId: docId),
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            return FadeTransition(
              opacity: CurvedAnimation(
                parent: animation,
                curve: Curves.easeInOut,
              ),
              child: child,
            );
          },
        );
      },
    ),
    GoRoute(
      path: AppRoutes.studyMode,
      parentNavigatorKey: rootNavigatorKey,
      pageBuilder: (context, state) {
        final docId = state.pathParameters['id']!;
        return CustomTransitionPage(
          child: StudyModeScreen(documentId: docId),
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            return FadeTransition(
              opacity: CurvedAnimation(
                parent: animation,
                curve: Curves.easeInOut,
              ),
              child: child,
            );
          },
        );
      },
    ),
    GoRoute(
      path: AppRoutes.meetingAssistant,
      parentNavigatorKey: rootNavigatorKey,
      pageBuilder: (context, state) {
        final docId = state.pathParameters['id']!;
        return CustomTransitionPage(
          child: MeetingAssistantScreen(documentId: docId),
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            return FadeTransition(
              opacity: CurvedAnimation(
                parent: animation,
                curve: Curves.easeInOut,
              ),
              child: child,
            );
          },
        );
      },
    ),
    GoRoute(
      path: AppRoutes.reviewScan,
      parentNavigatorKey: rootNavigatorKey,
      builder: (context, state) {
        // extra is a ScanSession, or (ScanSession, MyDocsCategory?) for My Docs.
        final extra = state.extra;
        final (session, category) = extra is (ScanSession, MyDocsCategory?)
            ? extra
            : (extra! as ScanSession, null);
        return ReviewScanScreen(session: session, myDocsCategory: category);
      },
    ),
    GoRoute(
      path: AppRoutes.myDocsCategory,
      parentNavigatorKey: rootNavigatorKey,
      builder: (context, state) => MyDocsCategoryScreen(
        category: MyDocsCategory.values
            .byName(state.pathParameters['category']!),
      ),
    ),
    GoRoute(
      path: AppRoutes.qrScan,
      parentNavigatorKey: rootNavigatorKey,
      builder: (context, state) => const QrScanScreen(),
    ),
    GoRoute(
      path: AppRoutes.createQr,
      parentNavigatorKey: rootNavigatorKey,
      builder: (context, state) => const CreateQrScreen(),
    ),
    GoRoute(
      path: AppRoutes.aiSetup,
      parentNavigatorKey: rootNavigatorKey,
      pageBuilder: (context, state) => const NoTransitionPage(
        child: ModelSetupScreen(),
      ),
    ),
    GoRoute(
      path: AppRoutes.docChat,
      parentNavigatorKey: rootNavigatorKey,
      pageBuilder: (context, state) {
        final docId = state.pathParameters['id']!;
        return CustomTransitionPage(
          child: DocChatScreen(
            documentId: docId,
            initialPrompt: state.uri.queryParameters['q'],
          ),
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            return FadeTransition(
              opacity: CurvedAnimation(
                parent: animation,
                curve: Curves.easeInOut,
              ),
              child: child,
            );
          },
        );
      },
    ),
  ],
);
