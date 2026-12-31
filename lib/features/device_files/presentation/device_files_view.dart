/// Files tab → "On this phone": every document and photo already on the
/// phone, with search and type chips. Opens on "Docs" so photos don't bury
/// the documents.
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:path/path.dart' as p;
import 'package:share_plus/share_plus.dart';

import '../../../core/routing/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/date_utils.dart';
import '../../home/providers/home_providers.dart';
import '../../mydocs/my_docs.dart';
import '../../tools/presentation/tool_actions.dart';
import '../device_files.dart';

enum DeviceFilter {
  docs('Docs'),
  pdf('PDF'),
  word('Word'),
  excel('Excel'),
  ppt('PPT'),
  txt('TXT'),
  images('Images');

  const DeviceFilter(this.label);
  final String label;

  bool matches(DeviceFile f) {
    final ext = p.extension(f.name).toLowerCase();
    return switch (this) {
      docs => !isImageFile(f.path),
      pdf => ext == '.pdf',
      word => ext == '.doc' || ext == '.docx',
      excel => ext == '.xls' || ext == '.xlsx' || ext == '.csv',
      ppt => ext == '.pptx',
      txt => ext == '.txt',
      images => isImageFile(f.path),
    };
  }
}

class DeviceFilesView extends ConsumerStatefulWidget {
  const DeviceFilesView({super.key});

  @override
  ConsumerState<DeviceFilesView> createState() => _DeviceFilesViewState();
}

class _DeviceFilesViewState extends ConsumerState<DeviceFilesView>
    with WidgetsBindingObserver {
  static const _root = '/storage/emulated/0';
  bool? _access;
  List<DeviceFile>? _files;
  var _query = '';
  var _filter = DeviceFilter.docs;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Coming back from Android's settings page after granting access.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _access != true) _check();
  }

  Future<void> _check() async {
    final access = await hasAllFilesAccess();
    if (!mounted) return;
    setState(() => _access = access);
    if (access && _files == null) await _scan();
  }

  Future<void> _scan() async {
    final files = await compute(scanForDocuments, _root);
    if (mounted) setState(() => _files = files);
  }

  Future<void> _open(DeviceFile f) async {
    final doc = await runTool(context, 'Opening…', () async {
      final doc = await ref
          .read(documentOperationsProvider.notifier)
          .importDocument(File(f.path));
      ref.invalidate(allDocumentsProvider);
      return doc;
    });
    if (doc != null && mounted) context.push(AppRoutes.previewPath(doc.id));
  }

  Future<void> _addToMyDocs(DeviceFile f) async {
    final c = await pickMyDocsCategory(context);
    if (c == null || !mounted) return;
    final doc = await ref
        .read(documentOperationsProvider.notifier)
        .importDocument(File(f.path));
    await addToMyDocs(ref, doc, c);
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Added to ${c.label}')));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_access == null) return const Center(child: CircularProgressIndicator());
    if (_access == false) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.folder_open_rounded, size: 48, color: AppColors.accent),
            const SizedBox(height: 16),
            const Text(
              'Serea needs "All files access" to list the documents already on your phone.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () async {
                await requestAllFilesAccess();
                await _check();
              },
              child: const Text('Allow access'),
            ),
          ]),
        ),
      );
    }
    final q = _query.toLowerCase();
    final shown = (_files ?? const <DeviceFile>[])
        .where((f) => _filter.matches(f) && f.name.toLowerCase().contains(q))
        .toList();
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        child: TextField(
          onChanged: (v) => setState(() => _query = v),
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.search_rounded),
            hintText: 'Search',
            isDense: true,
            border: OutlineInputBorder(),
          ),
        ),
      ),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(children: [
          for (final f in DeviceFilter.values) ...[
            ChoiceChip(
              label: Text(f.label),
              selected: _filter == f,
              onSelected: (_) => setState(() => _filter = f),
            ),
            const SizedBox(width: 8),
          ],
        ]),
      ),
      Expanded(
        child: _files == null
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(
                onRefresh: _scan,
                child: shown.isEmpty
                    ? ListView(children: const [
                        SizedBox(height: 80),
                        Center(
                            child: Text('Nothing here',
                                style: TextStyle(color: AppColors.textSecondary))),
                      ])
                    : ListView.builder(
                        itemCount: shown.length,
                        itemBuilder: (context, i) {
                          final f = shown[i];
                          return ListTile(
                            leading: Icon(
                              isImageFile(f.path)
                                  ? Icons.image_rounded
                                  : Icons.description_rounded,
                              color: AppColors.accent,
                            ),
                            title: Text(f.name,
                                maxLines: 1, overflow: TextOverflow.ellipsis),
                            subtitle: Text(
                                '${f.folder} · ${AppDateUtils.relativeDate(f.modified)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis),
                            onTap: () => _open(f),
                            trailing: PopupMenuButton<String>(
                              onSelected: (a) => switch (a) {
                                'preview' => _open(f),
                                'share' => Share.shareXFiles([XFile(f.path)]),
                                _ => _addToMyDocs(f),
                              },
                              itemBuilder: (_) => const [
                                PopupMenuItem(value: 'preview', child: Text('Preview')),
                                PopupMenuItem(value: 'share', child: Text('Share')),
                                PopupMenuItem(value: 'mydocs', child: Text('Add to My Docs')),
                              ],
                            ),
                          );
                        },
                      ),
              ),
      ),
    ]);
  }
}
