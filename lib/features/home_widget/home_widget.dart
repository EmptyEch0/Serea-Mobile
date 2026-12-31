/// Android home-screen widget: sends it the latest documents and handles
/// taps on it. The widget itself is SereaWidget.kt.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/providers.dart';
import '../../core/models/document_entity.dart';
import '../../core/routing/app_router.dart';
import '../home/providers/home_providers.dart';
import '../lock/app_lock.dart';
import '../mydocs/my_docs.dart';
import '../scanner/presentation/start_scan.dart';

const _channel = MethodChannel('serea/android');

/// What the widget shows. With the fingerprint lock on, it gets no names:
/// anyone holding the phone can see the home screen.
String widgetData(List<DocumentEntity> recent, {required bool lockOn}) =>
    jsonEncode({
      'locked': lockOn,
      'docs': [
        if (!lockOn)
          for (final d in recent.take(8)) {'id': d.id, 'name': d.name},
      ],
    });

AppLifecycleListener? _resumes;

/// Android only. Call once, after the first frame.
void startHomeWidget(WidgetRef ref) {
  if (!Platform.isAndroid || _resumes != null) return;
  final settings = ref.read(hiveServiceProvider).settingsBox;

  void update() {
    final recent = ref.read(recentDocumentsProvider).valueOrNull;
    if (recent == null) return; // still loading; the listener calls again
    _channel.invokeMethod<void>('widgetUpdate',
        widgetData(recent, lockOn: settings.get(appLockKey) == true));
  }

  ref.listenManual(recentDocumentsProvider, (_, __) => update(),
      fireImmediately: true);
  settings.watch(key: appLockKey).listen((_) => update());

  Future<void> handleTap() async {
    final action = await _channel.invokeMethod<String>('widgetTakeAction');
    if (action == null) return;
    await whenUnlocked();
    final context = rootNavigatorKey.currentContext;
    if (context == null || !context.mounted) return;
    if (action == 'scan') {
      await startScan(context, ref);
    } else if (action == 'add') {
      await showAddToMyDocs(context, ref);
    } else if (action.startsWith('doc:')) {
      appRouter.push(AppRoutes.previewPath(action.substring(4)));
    }
  }

  _resumes = AppLifecycleListener(onResume: handleTap);
  handleTap();
}
