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
import '../../../core/services/compress_service.dart';
import '../../../core/services/office_conversion_service.dart';
import '../../../core/services/pdf_tools_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/pdf_font.dart';
import '../../../core/routing/app_router.dart';
import '../../../core/utils/file_utils.dart';
import '../../../shared/widgets/result_sheet.dart';
import '../../backup/backup_service.dart' show BackupException;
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
  if (e is BackupException) return e.message;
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
/// [note] is shown above the field.
Future<String?> askPassword(
  BuildContext context, {
  required bool confirm,
  int minLength = 1,
  String? note,
}) {
  final first = TextEditingController();
  final second = TextEditingController();
  String? error;
  return showDialog<String>(
    context: context,
    builder: (d) => StatefulBuilder(
      builder: (d, setState) => AlertDialog(
        title: Text(confirm ? 'Set a password' : 'Enter the password'),
        scrollable: true,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (note != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(note),
              ),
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
              } else if (first.text.length < minLength) {
                setState(() => error = 'Use at least $minLength characters.');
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

/// Asks how small the files must be. Returns the limit in bytes.
Future<int?> askSizeLimit(BuildContext context) => showDialog<int>(
  context: context,
  builder: (d) => SimpleDialog(
    title: const Text('Make each file smaller than'),
    children: [
      for (final kb in const [50, 100, 200, 500, 1000, 2000])
        SimpleDialogOption(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          // 1 KB = 1000 bytes, so the file passes whichever way a site counts.
          onPressed: () => Navigator.pop(d, kb * 1000),
          child: Text(kb < 1000 ? '$kb KB' : '${kb ~/ 1000} MB'),
        ),
    ],
  ),
);

const _officeExtensions = ['docx', 'xlsx', 'pptx'];

Future<void> compressFiles(BuildContext context, WidgetRef ref) async {
  final picked = await FilePicker.platform.pickFiles(
    type: FileType.custom,
    allowedExtensions: [
      ...['pdf', 'jpg', 'jpeg', 'png', 'webp'],
      ..._officeExtensions,
    ],
    allowMultiple: true,
  );
  final files = [for (final path in picked?.paths ?? []) File(path!)];
  if (files.isEmpty || !context.mounted) return;
  final limit = await askSizeLimit(context);
  if (limit == null || !context.mounted) return;

  var totalBefore = 0, totalAfter = 0, tooBig = 0;
  final outputs = await runTool(context, 'Compressing…', () async {
    final out = <String, Uint8List>{};
    for (final file in files) {
      final type = p.extension(file.path).toLowerCase();
      final isOffice = _officeExtensions.contains(type.replaceFirst('.', ''));
      final before = await file.length();
      final bytes = type == '.pdf'
          ? await CompressService().compressPdf(
              file.path,
              limit,
              font: await loadUnicodeFont(),
            )
          : isOffice
          ? await CompressService().compressOffice(
              await file.readAsBytes(),
              limit,
            )
          : await CompressService().compressImage(
              await file.readAsBytes(),
              limit,
            );
      if (bytes.length > limit) tooBig++;
      if (bytes.length >= before) continue;
      // Two picked files can share a name (photo.jpg and photo.png).
      final ext = isOffice || type == '.pdf' ? type : '.jpg';
      var name = '${baseName(file)} (compressed)$ext';
      for (var i = 2; out.containsKey(name); i++) {
        name = '${baseName(file)} (compressed $i)$ext';
      }
      out[name] = bytes;
      totalBefore += before;
      totalAfter += bytes.length;
    }
    return out;
  });
  if (outputs == null || !context.mounted) return;
  if (outputs.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          tooBig > 0
              ? "Couldn't make this any smaller."
              : 'Already small enough. Nothing to do.',
        ),
      ),
    );
    return;
  }
  final docs = await importOutputs(ref, outputs);
  if (!context.mounted) return;
  await showResultSheet(
    context,
    docs: docs,
    note:
        '${FileUtils.formatFileSize(totalBefore)} → '
        '${FileUtils.formatFileSize(totalAfter)}',
    warning: tooBig == 0
        ? null
        : "Couldn't get ${files.length == 1 ? 'this' : '$tooBig of ${files.length} files'} "
              'under the limit. This is as small as it goes.',
  );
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
