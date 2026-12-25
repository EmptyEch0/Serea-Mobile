/// What each Tools card does, plus the shared run/save helpers.
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:path/path.dart' as p;
import 'package:printing/printing.dart';

import '../../../core/config/providers.dart';
import '../../../core/models/document_entity.dart';
import '../../../core/services/office_conversion_service.dart';
import '../../../core/services/pdf_tools_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/pdf_font.dart';
import '../../../core/routing/app_router.dart';
import '../../../core/utils/file_utils.dart';
import '../../../shared/widgets/result_sheet.dart';
import '../../home/providers/home_providers.dart';

const passwordProtectedMessage =
    'This PDF is password-protected. Unlock it first.';

/// Runs [work] behind a progress dialog. Errors become a SnackBar and the
/// result is null.
Future<T?> runTool<T>(
  BuildContext context,
  String label,
  Future<T> Function() work,
) async {
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => AlertDialog(
      content: Row(
        children: [
          const CircularProgressIndicator(),
          const SizedBox(width: 20),
          Expanded(child: Text(label)),
        ],
      ),
    ),
  );
  try {
    final result = await work();
    if (context.mounted) Navigator.of(context, rootNavigator: true).pop();
    return result;
  } catch (e) {
    if (context.mounted) {
      Navigator.of(context, rootNavigator: true).pop();
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(toolErrorMessage(e))));
    }
    return null;
  }
}

/// Error text shown to the user. Encrypted-PDF failures from any library
/// get one clear message.
String toolErrorMessage(Object e) {
  if (e is PdfPasswordException) return e.message;
  final text = e.toString().toLowerCase();
  if (text.contains('password') || text.contains('encrypt')) {
    return passwordProtectedMessage;
  }
  return 'Something went wrong: $e';
}

Future<File?> pickOne(List<String> exts) async {
  final r = await FilePicker.platform.pickFiles(
    type: FileType.custom,
    allowedExtensions: exts,
  );
  final path = r?.files.single.path;
  return path == null ? null : File(path);
}

/// Imports outputs (file name → bytes) into the library.
Future<List<DocumentEntity>> importOutputs(
  WidgetRef ref,
  Map<String, Uint8List> files,
) async {
  final tmp = await Directory.systemTemp.createTemp('serea_tool');
  final ops = ref.read(documentOperationsProvider.notifier);
  final docs = <DocumentEntity>[];
  for (final e in files.entries) {
    final f = File(p.join(tmp.path, FileUtils.safeFileName(e.key)));
    docs.add(await ops.importDocument(await f.writeAsBytes(e.value)));
  }
  ref.invalidate(allDocumentsProvider);
  return docs;
}

/// Writes [bytes] to a file, imports it and shows the result sheet.
Future<void> saveOutput(
  BuildContext context,
  WidgetRef ref,
  Uint8List bytes,
  String fileName, {
  String? warning,
  bool allowOpen = true,
}) async {
  final docs = await importOutputs(ref, {fileName: bytes});
  if (context.mounted) {
    await showResultSheet(
      context,
      docs: docs,
      warning: warning,
      allowOpen: allowOpen,
    );
  }
}

String baseName(File f) => p.basenameWithoutExtension(f.path);

Future<void> wordToPdf(BuildContext context, WidgetRef ref) async {
  final file = await pickOne(['docx']);
  if (file == null || !context.mounted) return;
  final bytes = await runTool(context, 'Converting to PDF…', () async {
    final docx = await ref
        .read(docxParserServiceProvider)
        .parseDocxBytes(await file.readAsBytes());
    return ref.read(docxToPdfServiceProvider).generatePdfFromDocx(docx);
  });
  if (bytes != null && context.mounted) {
    await saveOutput(context, ref, bytes, '${baseName(file)}.pdf');
  }
}

Future<void> pdfToWord(BuildContext context, WidgetRef ref) async {
  final file = await pickOne(['pdf']);
  if (file == null || !context.mounted) return;
  final bytes = await runTool(
    context,
    'Converting to Word…',
    () async => ref
        .read(pdfToDocxServiceProvider)
        .convertPdfToDocx(await file.readAsBytes()),
  );
  if (bytes != null && context.mounted) {
    await saveOutput(context, ref, bytes, '${baseName(file)}.docx');
  }
}

Future<void> editPdf(BuildContext context, WidgetRef ref) async =>
    context.push(AppRoutes.pdfEditor);

Future<void> organizePdf(BuildContext context, WidgetRef ref) async =>
    context.push(AppRoutes.pdfOrganizer);

Future<void> qrScan(BuildContext context, WidgetRef ref) async =>
    context.push(AppRoutes.qrScan);

Future<void> createQr(BuildContext context, WidgetRef ref) async =>
    context.push(AppRoutes.createQr);

Future<void> printPdf(BuildContext context, WidgetRef ref) async {
  final file = await pickOne(['pdf']);
  if (file == null) return;
  final bytes = await file.readAsBytes();
  await Printing.layoutPdf(onLayout: (_) => bytes, name: baseName(file));
}

/// Asks for a password; with [confirm], asks twice and requires a match.
Future<String?> askPassword(BuildContext context, {required bool confirm}) {
  final first = TextEditingController();
  final second = TextEditingController();
  String? error;
  return showDialog<String>(
    context: context,
    builder: (d) => StatefulBuilder(
      builder: (d, setState) => AlertDialog(
        title: Text(confirm ? 'Set a password' : 'Enter the password'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: first,
              obscureText: true,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Password'),
            ),
            if (confirm)
              TextField(
                controller: second,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Repeat password'),
              ),
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  error!,
                  style: const TextStyle(color: AppColors.error),
                ),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (first.text.isEmpty) {
                setState(() => error = 'Enter a password.');
              } else if (confirm && first.text != second.text) {
                setState(() => error = "Passwords don't match.");
              } else {
                Navigator.pop(d, first.text);
              }
            },
            child: const Text('OK'),
          ),
        ],
      ),
    ),
  );
}

Future<void> txtToPdf(BuildContext context, WidgetRef ref) async {
  final file = await pickOne(['txt']);
  if (file == null || !context.mounted) return;
  final bytes = await runTool(
    context,
    'Converting to PDF…',
    () async => PdfToolsService().txtToPdf(
      await file.readAsString(),
      font: await loadUnicodeFont(),
    ),
  );
  if (bytes != null && context.mounted) {
    await saveOutput(context, ref, bytes, '${baseName(file)}.pdf');
  }
}

Future<void> htmlToPdf(BuildContext context, WidgetRef ref) async {
  final file = await pickOne(['html', 'htm']);
  if (file == null || !context.mounted) return;
  final bytes = await runTool(
    context,
    'Converting to PDF…',
    () async => PdfToolsService().htmlToPdf(await file.readAsString()),
  );
  if (bytes != null && context.mounted) {
    await saveOutput(context, ref, bytes, '${baseName(file)}.pdf');
  }
}

Future<void> pdfToJpg(BuildContext context, WidgetRef ref) async {
  final file = await pickOne(['pdf']);
  if (file == null || !context.mounted) return;
  final jpgs = await runTool(
    context,
    'Making images…',
    () => PdfToolsService().pdfToJpgs(file.path),
  );
  if (jpgs == null || jpgs.isEmpty || !context.mounted) return;
  final docs = await importOutputs(ref, {
    for (var i = 0; i < jpgs.length; i++)
      '${baseName(file)} page ${i + 1}.jpg': jpgs[i],
  });
  if (context.mounted) await showResultSheet(context, docs: docs);
}

Future<void> lockPdf(BuildContext context, WidgetRef ref) async {
  final file = await pickOne(['pdf']);
  if (file == null || !context.mounted) return;
  final password = await askPassword(context, confirm: true);
  if (password == null || !context.mounted) return;
  final bytes = await runTool(
    context,
    'Locking…',
    () async => PdfToolsService().lockPdf(await file.readAsBytes(), password),
  );
  if (bytes != null && context.mounted) {
    await saveOutput(
      context,
      ref,
      bytes,
      '${baseName(file)} (locked).pdf',
      allowOpen: false,
    );
  }
}

Future<void> unlockPdf(BuildContext context, WidgetRef ref) async {
  final file = await pickOne(['pdf']);
  if (file == null || !context.mounted) return;
  final password = await askPassword(context, confirm: false);
  if (password == null || !context.mounted) return;
  final bytes = await runTool(
    context,
    'Unlocking…',
    () async => PdfToolsService().unlockPdf(await file.readAsBytes(), password),
  );
  if (bytes != null && context.mounted) {
    await saveOutput(context, ref, bytes, '${baseName(file)} (unlocked).pdf');
  }
}

Future<void> excelToPdf(BuildContext context, WidgetRef ref) async {
  final file = await pickOne(['xlsx', 'xls']);
  if (file == null || !context.mounted) return;
  final bytes = await runTool(
    context,
    'Converting to PDF…',
    () async => OfficeConversionService().excelToPdf(
      await file.readAsBytes(),
      font: await loadUnicodeFont(),
    ),
  );
  if (bytes != null && context.mounted) {
    await saveOutput(context, ref, bytes, '${baseName(file)}.pdf');
  }
}

Future<void> pptToPdf(BuildContext context, WidgetRef ref) async {
  final file = await pickOne(['pptx']);
  if (file == null || !context.mounted) return;
  final bytes = await runTool(
    context,
    'Converting to PDF…',
    () async => OfficeConversionService().pptxToPdf(
      await file.readAsBytes(),
      font: await loadUnicodeFont(),
    ),
  );
  if (bytes != null && context.mounted) {
    await saveOutput(context, ref, bytes, '${baseName(file)}.pdf');
  }
}

Future<void> pdfToExcel(BuildContext context, WidgetRef ref) async {
  final file = await pickOne(['pdf']);
  if (file == null || !context.mounted) return;
  final bytes = await runTool(
    context,
    'Converting to Excel…',
    () async => OfficeConversionService().pdfToExcel(await file.readAsBytes()),
  );
  if (bytes != null && context.mounted) {
    await saveOutput(
      context,
      ref,
      bytes,
      '${baseName(file)}.xlsx',
      allowOpen: false,
    );
  }
}

Future<void> pdfToPpt(BuildContext context, WidgetRef ref) async {
  final file = await pickOne(['pdf']);
  if (file == null || !context.mounted) return;
  final bytes = await runTool(context, 'Converting to PowerPoint…', () async {
    final jpgs = await PdfToolsService().pdfToJpgs(file.path);
    if (jpgs.isEmpty) throw StateError('This PDF has no pages.');
    final first = await decodeImageFromList(jpgs.first);
    final pptx = OfficeConversionService().buildPptxFromImages(
      jpgs,
      widthPx: first.width,
      heightPx: first.height,
    );
    first.dispose();
    return pptx;
  });
  if (bytes != null && context.mounted) {
    await saveOutput(
      context,
      ref,
      bytes,
      '${baseName(file)}.pptx',
      allowOpen: false,
    );
  }
}
