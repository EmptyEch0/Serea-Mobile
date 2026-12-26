/// Entry points into the scan flow: camera scanner and photo picker.
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_mlkit_document_scanner/google_mlkit_document_scanner.dart';

import '../../../core/config/providers.dart';
import '../../../core/routing/app_router.dart';
import '../../ai/data/llama_cpp_service.dart';
import '../../mydocs/my_docs.dart';
import '../data/scan_session.dart';

const kScanPageLimit = 50;

void _snack(BuildContext context, String text) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(text), behavior: SnackBarBehavior.floating));
}

/// Opens Google's document scanner, then the Review screen. With
/// [appendTo], adds the new pages to that session and returns instead.
/// With [myDocsCategory], the saved scan goes into that My Docs category.
Future<void> startScan(BuildContext context, WidgetRef ref,
    {ScanSession? appendTo, MyDocsCategory? myDocsCategory}) async {
  if (!Platform.isAndroid) {
    _snack(context, 'Scanning works in the phone app.');
    return;
  }
  final root = await pendingScansRoot();

  if (appendTo == null) {
    final pending = await ScanSession.findPending(root);
    if (pending != null) {
      if (!context.mounted) return;
      final resume = await showDialog<bool>(
        context: context,
        builder: (d) => AlertDialog(
          title: const Text('Resume last scan?'),
          content: Text(
              "You have ${pending.pagePaths.length} scanned page(s) that weren't saved."),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(d, false),
                child: const Text('Discard')),
            FilledButton(
                onPressed: () => Navigator.pop(d, true),
                child: const Text('Resume')),
          ],
        ),
      );
      if (resume == null) return;
      if (resume) {
        if (context.mounted) context.push(AppRoutes.reviewScan, extra: pending);
        return;
      }
      await pending.delete();
    }
  }

  final remaining = kScanPageLimit - (appendTo?.pagePaths.length ?? 0);
  if (remaining <= 0) {
    _snack(context, 'A scan can have up to $kScanPageLimit pages.');
    return;
  }

  // Google's scanner runs as a separate screen; with the LLM loaded a 6 GB
  // phone may kill Serea behind it. The engine reloads lazily on next use.
  final llm = ref.read(llmServiceProvider);
  if (llm is LlamaCppService) await llm.dispose();

  final scanner = DocumentScanner(
    options: DocumentScannerOptions(
      documentFormats: const {DocumentFormat.jpeg},
      mode: ScannerMode.full,
      isGalleryImport: true,
      pageLimit: remaining,
    ),
  );
  List<String> images;
  try {
    images = (await scanner.scanDocument()).images ?? const [];
  } on PlatformException catch (e) {
    if (e.message != 'Operation cancelled') {
      _snack(context, "Couldn't open the scanner: ${e.message}");
    }
    return;
  } finally {
    await scanner.close();
  }
  if (images.isEmpty) return;

  final session = appendTo ?? await ScanSession.create(root);
  await session.addPages(images);
  if (appendTo == null && context.mounted) {
    context.push(AppRoutes.reviewScan,
        extra: myDocsCategory == null ? session : (session, myDocsCategory));
  }
}

/// ID card: scan front then back; saved on one page in My Docs > ID cards.
Future<void> scanIdCard(BuildContext context, WidgetRef ref) =>
    startScan(context, ref, myDocsCategory: MyDocsCategory.id);

/// Image to PDF: pick photos, then the same Review screen as a scan.
Future<void> startImageToPdf(BuildContext context, WidgetRef ref) async {
  final picked = await FilePicker.platform
      .pickFiles(type: FileType.image, allowMultiple: true);
  final paths = picked?.files.map((f) => f.path).whereType<String>().toList();
  if (paths == null || paths.isEmpty) return;
  final session = await ScanSession.create(await pendingScansRoot());
  await session.addPages(paths);
  if (context.mounted) context.push(AppRoutes.reviewScan, extra: session);
}
