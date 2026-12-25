/// Share → Serea: files shared from other apps (WhatsApp, Gmail, Files…)
/// land in the library; shared photos open the Review screen as one PDF.
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:receive_sharing_intent/receive_sharing_intent.dart';

import '../../core/models/document_entity.dart';
import '../../core/routing/app_router.dart';
import '../home/providers/home_providers.dart';
import '../scanner/data/scan_session.dart';

const _imageExts = {'.jpg', '.jpeg', '.png', '.webp'};
const _fileExts = {'.pdf', '.docx', '.doc', '.xlsx', '.xls', '.pptx', '.txt', '.csv'};

/// Splits shared paths by what Serea does with them; keeps input order.
({List<String> images, List<String> files, List<String> unsupported})
    sortSharedPaths(List<String> paths) {
  final images = <String>[], files = <String>[], unsupported = <String>[];
  for (final path in paths) {
    final ext = p.extension(path).toLowerCase();
    (_imageExts.contains(ext)
            ? images
            : _fileExts.contains(ext)
                ? files
                : unsupported)
        .add(path);
  }
  return (images: images, files: files, unsupported: unsupported);
}

StreamSubscription<List<SharedMediaFile>>? _subscription;

/// Android only. Handles a share that launched the app and shares that
/// arrive while it is open.
void startShareIntake(
    WidgetRef ref, GlobalKey<ScaffoldMessengerState> messenger) {
  if (!Platform.isAndroid || _subscription != null) return;
  final intake = ReceiveSharingIntent.instance;

  Future<void> handle(List<SharedMediaFile> shared) async {
    if (shared.isEmpty) return;
    void say(String text) => messenger.currentState
        ?.showSnackBar(SnackBar(content: Text(text)));
    bool isText(SharedMediaFile s) =>
        s.type == SharedMediaType.text || s.type == SharedMediaType.url;

    if (shared.any(isText)) say("Serea can't open: shared text");
    final sorted =
        sortSharedPaths([for (final s in shared) if (!isText(s)) s.path]);
    for (final path in sorted.unsupported) {
      say("Serea can't open: ${p.basename(path)}");
    }
    if (sorted.files.isNotEmpty) {
      final ops = ref.read(documentOperationsProvider.notifier);
      final docs = <DocumentEntity>[
        for (final path in sorted.files) await ops.importDocument(File(path)),
      ];
      ref.invalidate(allDocumentsProvider);
      appRouter.push(docs.length == 1
          ? AppRoutes.previewPath(docs.first.id)
          : AppRoutes.recent);
    }
    if (sorted.images.isNotEmpty) {
      final session = await ScanSession.create(await pendingScansRoot());
      await session.addPages(sorted.images);
      appRouter.push(AppRoutes.reviewScan, extra: session);
    }
    await intake.reset();
  }

  intake.getInitialMedia().then(handle);
  _subscription = intake.getMediaStream().listen(handle);
}
