/// The user's own My Docs folders. Names are kept in settings so an empty
/// folder survives; folders on documents also count, so a restored backup
/// brings its folders back.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/providers.dart';
import '../../core/models/document_entity.dart';
import '../home/providers/home_providers.dart';
import 'my_docs.dart';

const myDocsFoldersKey = 'mydocs_folders';

/// Built-in categories, then the user's folders by name.
List<MyDocsCategory> allMyDocsCategories(
    List<String> saved, List<DocumentEntity> docs) {
  final custom = {
    for (final name in saved) MyDocsCategory.folder(name),
    for (final d in docs) ?myDocsCategoryOf(d),
  }..removeAll(MyDocsCategory.values);
  return [
    ...MyDocsCategory.values,
    ...custom.toList()
      ..sort((a, b) => a.label.toLowerCase().compareTo(b.label.toLowerCase())),
  ];
}

/// Why [name] can't be used for a folder, or null if it can.
String? folderNameError(String name, Iterable<MyDocsCategory> existing) {
  final n = name.trim().toLowerCase();
  if (n.isEmpty) return 'Enter a name';
  if (existing.any((c) => c.label.toLowerCase() == n || c.name.toLowerCase() == n)) {
    return 'You already have a folder with this name';
  }
  return null;
}

class MyDocsFolders extends Notifier<List<MyDocsCategory>> {
  @override
  List<MyDocsCategory> build() => allMyDocsCategories(
      _saved, ref.watch(allDocumentsProvider).valueOrNull ?? const []);

  List<String> get _saved => List<String>.from(ref
      .read(hiveServiceProvider)
      .settingsBox
      .get(myDocsFoldersKey, defaultValue: const <String>[]) as List);

  Future<void> _save(List<String> names) async {
    await ref.read(hiveServiceProvider).settingsBox.put(myDocsFoldersKey, names);
    ref.invalidateSelf();
  }

  Future<MyDocsCategory> create(String name) async {
    final folder = MyDocsCategory.folder(name.trim());
    await _save([..._saved, folder.name]);
    return folder;
  }

  Future<MyDocsCategory> rename(MyDocsCategory from, String name) async {
    final to = MyDocsCategory.folder(name.trim());
    await _moveAll(from, to);
    await _save([for (final n in _saved) if (n != from.name) n, to.name]);
    return to;
  }

  /// Removes the folder; its documents go to Other.
  Future<void> remove(MyDocsCategory folder) async {
    await _moveAll(folder, MyDocsCategory.other);
    await _save([for (final n in _saved) if (n != folder.name) n]);
  }

  Future<void> _moveAll(MyDocsCategory from, MyDocsCategory to) async {
    final repo = ref.read(documentRepositoryProvider);
    for (final d in await repo.getAll()) {
      if (myDocsCategoryOf(d) == from) {
        await repo.update(d.copyWith(tags: withMyDocsTags(d.tags, to)));
      }
    }
    ref.read(documentOperationsProvider.notifier).refreshLists();
  }
}

final myDocsFoldersProvider =
    NotifierProvider<MyDocsFolders, List<MyDocsCategory>>(MyDocsFolders.new);

/// Asks for a folder name that isn't taken. Null if cancelled.
Future<String?> askFolderName(BuildContext context, List<MyDocsCategory> existing,
        {String title = 'New folder', String initial = ''}) =>
    showDialog<String>(
      context: context,
      builder: (_) =>
          _FolderNameDialog(existing: existing, title: title, initial: initial),
    );

/// + New folder: asks for a name and creates it. Null if cancelled.
Future<MyDocsCategory?> createMyDocsFolder(BuildContext context, WidgetRef ref) async {
  final name = await askFolderName(context, ref.read(myDocsFoldersProvider));
  if (name == null) return null;
  return ref.read(myDocsFoldersProvider.notifier).create(name);
}

class _FolderNameDialog extends StatefulWidget {
  const _FolderNameDialog(
      {required this.existing, required this.title, required this.initial});

  final List<MyDocsCategory> existing;
  final String title;
  final String initial;

  @override
  State<_FolderNameDialog> createState() => _FolderNameDialogState();
}

class _FolderNameDialogState extends State<_FolderNameDialog> {
  late final _name = TextEditingController(text: widget.initial);
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _submit() {
    final error = folderNameError(_name.text, widget.existing);
    if (error != null) {
      setState(() => _error = error);
    } else {
      Navigator.pop(context, _name.text.trim());
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.title),
        content: TextField(
          controller: _name,
          autofocus: true,
          maxLength: 30,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
              labelText: 'Folder name',
              hintText: 'Medical, Bills, Vehicle…',
              errorText: _error,
              errorMaxLines: 3),
          onSubmitted: (_) => _submit(),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(onPressed: _submit, child: const Text('Save')),
        ],
      );
}
