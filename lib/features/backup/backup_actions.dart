/// The Back up and Restore buttons in Settings.
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:share_plus/share_plus.dart';

import '../../core/config/providers.dart';
import '../../core/utils/file_utils.dart';
import '../home/providers/home_providers.dart';
import '../tools/presentation/tool_actions.dart';
import 'backup_service.dart';

/// Apps may create files here without asking, and they outlive an uninstall.
const _androidDownloads = '/storage/emulated/0/Download';

String backupFileName(DateTime t) =>
    'Serea backup ${DateFormat('yyyy-MM-dd HH-mm').format(t)}.zip';

Future<BackupService> _service(WidgetRef ref) async => BackupService(
  ref.read(hiveServiceProvider),
  await ref.read(fileServiceProvider).storageDirectory,
);

Future<void> backUp(BuildContext context, WidgetRef ref) async {
  final password = await askPassword(
    context,
    confirm: true,
    minLength: 8,
    note:
        "You need this password to restore. If you forget it, nobody can "
        'open the backup.',
  );
  if (password == null || !context.mounted) return;

  final name = backupFileName(DateTime.now());
  String? target;
  if (Platform.isAndroid) {
    target = p.join(_androidDownloads, name);
  } else {
    target = await FilePicker.platform.saveFile(fileName: name);
    if (target == null || !context.mounted) return;
  }

  final saved = await runTool(
    context,
    'Backing up… This can take a few minutes. Keep Serea open.',
    () async {
      // Built privately, so a half-written backup never shows up in Download.
      final tmp = await Directory.systemTemp.createTemp('serea_backup_out');
      try {
        final file = File(p.join(tmp.path, name));
        final made = await (await _service(ref)).create(file.path, password);
        await file.copy(target!);
        return (made: made, size: await file.length());
      } finally {
        await tmp.delete(recursive: true);
      }
    },
  );
  if (saved == null || !context.mounted) return;

  final (:documents, :missing) = saved.made;
  await showDialog<void>(
    context: context,
    builder: (d) => AlertDialog(
      title: const Text('Backup saved'),
      content: SingleChildScrollView(
        child: Text(
          [
            '$documents document${documents == 1 ? '' : 's'}, '
                '${FileUtils.formatFileSize(saved.size)}',
            Platform.isAndroid ? 'In Download: $name' : target!,
            if (missing > 0)
              '$missing not included, because the file is no longer in Serea.',
            if (Platform.isAndroid)
              "Keep a copy off this phone too. If you lose the phone, you'll "
                  'need it.',
          ].join('\n\n'),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Share.shareXFiles([XFile(target!)]),
          child: const Text('Share a copy'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(d),
          child: const Text('Done'),
        ),
      ],
    ),
  );
}

Future<void> restoreBackup(BuildContext context, WidgetRef ref) async {
  final file = await pickOne(['zip']);
  if (file == null || !context.mounted) return;
  final password = await askPassword(
    context,
    confirm: false,
    note:
        "Adds what's in the backup. Nothing already in Serea is changed or "
        'removed.',
  );
  if (password == null || !context.mounted) return;

  final r = await runTool(
    context,
    'Restoring… This can take a few minutes. Keep Serea open.',
    () async => (await _service(ref)).restore(file.path, password),
  );
  // Android gives us a copy of the picked file; it can be large.
  if (Platform.isAndroid) await FilePicker.platform.clearTemporaryFiles();
  if (r == null) return;
  ref.read(documentOperationsProvider.notifier).refreshLists();
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(
        'Restored ${r.added} document${r.added == 1 ? '' : 's'}.'
        '${r.alreadyHere > 0 ? ' ${r.alreadyHere} already here.' : ''}',
      ),
    ),
  );
}
