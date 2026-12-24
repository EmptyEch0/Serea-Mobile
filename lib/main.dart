// Serea — Offline AI Document Assistant
//
// Entry point. Initializes Hive, sets up the ProviderScope,
// and launches the app with the custom Material 3 theme.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/theme/app_theme.dart';
import 'core/config/providers.dart';
import 'core/routing/app_router.dart';
import 'core/constants/app_constants.dart';
import 'core/services/hive_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

// Initialize Hive before the app starts
  final hiveService = HiveService();
  await hiveService.init();

  runApp(
    ProviderScope(
      overrides: [
        // Supply the already-initialized HiveService to the provider tree
        hiveServiceProvider.overrideWithValue(hiveService),
      ],
      child: const SereaApp(),
    ),
  );
}

class SereaApp extends StatelessWidget {
  const SereaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: AppConstants.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      routerConfig: appRouter,
    );
  }
}
