/// App-wide constants for DocFusion AI.
///
/// Centralizes supported file types, spacing values, animation durations,
/// and other magic numbers to avoid scattering them throughout the codebase.
abstract final class AppConstants {
  // ── App Identity ─────────────────────────────────────────────────
  static const String appName = 'Serea';
  static const String appVersion = '1.0.0';
  static const String appDescription = 'Offline AI Document Assistant';

  // ── Supported File Extensions ────────────────────────────────────
  static const List<String> supportedExtensions = [
    'pdf',
    'docx',
    'doc',
    'txt',
    'rtf',
    'odt',
  ];

  /// MIME types corresponding to supported extensions.
  static const Map<String, String> extensionMimeMap = {
    'pdf': 'application/pdf',
    'docx':
        'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'doc': 'application/msword',
    'txt': 'text/plain',
    'rtf': 'application/rtf',
    'odt': 'application/vnd.oasis.opendocument.text',
  };

  // ── Spacing ──────────────────────────────────────────────────────
  static const double spacingXS = 4.0;
  static const double spacingSM = 8.0;
  static const double spacingMD = 16.0;
  static const double spacingLG = 24.0;
  static const double spacingXL = 32.0;
  static const double spacingXXL = 48.0;

  // ── Border Radius ────────────────────────────────────────────────
  static const double radiusSM = 8.0;
  static const double radiusMD = 16.0;
  static const double radiusLG = 24.0;
  static const double radiusXL = 32.0;

  // ── Animation Durations ──────────────────────────────────────────
  static const Duration animFast = Duration(milliseconds: 200);
  static const Duration animNormal = Duration(milliseconds: 350);
  static const Duration animSlow = Duration(milliseconds: 500);
  static const Duration animVerySlow = Duration(milliseconds: 800);

  // ── Page Margins ─────────────────────────────────────────────────
  static const double pagePaddingMobile = 20.0;
  static const double pagePaddingTablet = 32.0;
  static const double pagePaddingDesktop = 48.0;

  // ── Breakpoints ──────────────────────────────────────────────────
  static const double breakpointMobile = 600;
  static const double breakpointTablet = 900;
  static const double breakpointDesktop = 1200;

  // ── Document Grid ────────────────────────────────────────────────
  static const int gridColumnsMobile = 2;
  static const int gridColumnsTablet = 3;
  static const int gridColumnsDesktop = 4;
  static const int gridColumnsWide = 5;

  // ── Reading Speed ────────────────────────────────────────────────
  /// Average words per minute for reading time estimation.
  static const int averageWordsPerMinute = 250;

  /// Average words per page for page-based reading time estimation.
  static const int averageWordsPerPage = 300;

  // ── Hive Box Names ───────────────────────────────────────────────
  static const String documentsBox = 'documents';
  static const String collectionsBox = 'collections';
  static const String settingsBox = 'settings';
  static const String recentBox = 'recent';
  static const String chatsBox = 'chats';
  static const String vectorChunksBox = 'vector_chunks';
  static const String cacheBox = 'cache';
  static const String studyBooksBox = 'study_books';

  // ── Recent Documents ─────────────────────────────────────────────
  static const int maxRecentDocuments = 20;
}
