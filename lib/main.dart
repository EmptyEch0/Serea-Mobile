// Serea — Offline AI Document Assistant
//
// Entry point. Initializes Hive, sets up the ProviderScope,
// and launches the app with the custom Material 3 theme.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import 'core/theme/app_theme.dart';
import 'core/config/providers.dart';
import 'core/routing/app_router.dart';
import 'core/constants/app_constants.dart';
import 'core/services/hive_service.dart';
import 'features/home_widget/home_widget.dart';
import 'features/lock/app_lock.dart';
import 'features/share/share_intake.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Poppins ships in assets/fonts, so never go online for fonts.
  GoogleFonts.config.allowRuntimeFetching = false;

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

class SereaApp extends ConsumerStatefulWidget {
  const SereaApp({super.key});

  @override
  ConsumerState<SereaApp> createState() => _SereaAppState();
}

class _SereaAppState extends ConsumerState<SereaApp> {
  final _messenger = GlobalKey<ScaffoldMessengerState>();

  @override
  void initState() {
    super.initState();
    // After the first frame, so the router can take the pushed route.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      startShareIntake(ref, _messenger);
      startHomeWidget(ref);
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      scaffoldMessengerKey: _messenger,
      title: AppConstants.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      routerConfig: appRouter,
      builder: (context, child) => AppLockGate(child: child!),
    );
  }
}
