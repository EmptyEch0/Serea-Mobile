/// Review a scan before saving: name it, reorder/remove/add pages, pick
/// PDF/JPG, then save with an OCR text layer so Serea's AI can read it.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:path/path.dart' as p;

import '../../../core/config/providers.dart';
import '../../../core/models/document_entity.dart';
import '../../../core/routing/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/file_utils.dart';
import '../../../core/utils/pdf_font.dart';
import '../../../shared/widgets/result_sheet.dart';
import '../../home/providers/home_providers.dart';
import '../../mydocs/my_docs.dart';
import '../data/ml_kit_ocr.dart';
import '../data/scan_naming.dart';
import '../data/scan_session.dart';
import '../data/searchable_pdf_builder.dart';
import 'start_scan.dart';

enum ScanSaveFormat { pdf, jpg, both }

class ReviewScanScreen extends ConsumerStatefulWidget {
  const ReviewScanScreen({super.key, required this.session, this.myDocsCategory});

  final ScanSession session;

  /// When set, saved documents also go into this My Docs category.
  final MyDocsCategory? myDocsCategory;

  @override
  ConsumerState<ReviewScanScreen> createState() => _ReviewScanScreenState();
}

class _ReviewScanScreenState extends ConsumerState<ReviewScanScreen> {
  final _defaultName = defaultScanName(DateTime.now());
  late final _name = TextEditingController(text: _defaultName);
  late List<String> _pages = widget.session.pagePaths;
  var _format = ScanSaveFormat.pdf;
  final _progress = ValueNotifier<String>('');
  var _saving = false;

  /// Front and back on one page. On when scanning into My Docs > ID cards.
  late var _idCard = widget.myDocsCategory == MyDocsCategory.id;

  @override
  void initState() {
    super.initState();
    _suggestName();
  }

  /// Names the scan after its heading, unless the user got there first.
  Future<void> _suggestName() async {
    if (!Platform.isAndroid || _pages.isEmpty) return;
    try {
      final lines = await recognizeLines(_pages.first);
      final name = suggestScanName(lines, idCard: _idCard);
      if (name == null || !mounted || _saving || _name.text != _defaultName) {
        return;
      }
      _name.text = name;
    } catch (_) {
      // Only a suggestion: the date name stays.
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _progress.dispose();
    super.dispose();
  }

  Future<void> _addMore() async {
    await startScan(context, ref, appendTo: widget.session);
    final all = widget.session.pagePaths;
    setState(() => _pages = [..._pages, ...all.where((x) => !_pages.contains(x))]);
  }

  Future<void> _remove(String path) async {
    await widget.session.removePage(path);
    setState(() => _pages = _pages.where((x) => x != path).toList());
    if (_pages.isEmpty && mounted) {
      await widget.session.delete();
      if (mounted) context.pop();
    }
  }

  void _view(String path) => showDialog<void>(
        context: context,
        builder: (_) => Dialog(
          insetPadding: const EdgeInsets.all(12),
          child: InteractiveViewer(child: Image.file(File(path))),
        ),
      );

  Future<DocumentEntity> _import(File file) async {
    final ops = ref.read(documentOperationsProvider.notifier);
    final doc = await ops.importDocument(file);
    var tags = doc.tags.contains('scan') ? doc.tags : [...doc.tags, 'scan'];
    if (widget.myDocsCategory != null) {
      tags = withMyDocsTags(tags, widget.myDocsCategory!);
    }
    await ref.read(documentRepositoryProvider).update(doc.copyWith(tags: tags));
    ref.invalidate(allDocumentsProvider);
    return doc;
  }

  Future<void> _save({required bool askAi}) async {
    setState(() => _saving = true);
    final dialog = showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        content: Row(children: [
          const CircularProgressIndicator(),
          const SizedBox(width: 20),
          Expanded(
            child: ValueListenableBuilder(
              valueListenable: _progress,
              builder: (_, text, __) => Text(text),
            ),
          ),
        ]),
      ),
    );
    try {
      final name = FileUtils.safeFileName(_name.text);
      final tmp = await Directory.systemTemp.createTemp('serea_scan');
      final docs = <DocumentEntity>[];
      var anyText = false;

      if (_format != ScanSaveFormat.jpg) {
        final pages = <ScanPage>[];
        for (var i = 0; i < _pages.length; i++) {
          _progress.value = Platform.isAndroid
              ? 'Reading text ${i + 1}/${_pages.length}'
              : 'Preparing page ${i + 1}/${_pages.length}';
          final bytes = await File(_pages[i]).readAsBytes();
          final image = await decodeImageFromList(bytes);
          final lines = Platform.isAndroid
              ? await recognizeLines(_pages[i])
              : const <OcrLine>[];
          anyText |= lines.isNotEmpty;
          pages.add(ScanPage(
              imageBytes: bytes,
              widthPx: image.width,
              heightPx: image.height,
              lines: lines));
          image.dispose();
        }
        _progress.value = 'Building PDF';
        final pdf = File(p.join(tmp.path, '$name.pdf'));
        final font = await loadUnicodeFont();
        await pdf.writeAsBytes(_idCard
            ? await buildIdCardPdf(pages, font: font)
            : await buildSearchablePdf(pages, font: font));
        docs.add(await _import(pdf));
      }
      if (_format != ScanSaveFormat.pdf) {
        for (var i = 0; i < _pages.length; i++) {
          final jpg = await File(_pages[i])
              .copy(p.join(tmp.path, '$name (${i + 1}).jpg'));
          docs.add(await _import(jpg));
        }
      }
      await widget.session.delete();
      if (!mounted) return;
      Navigator.of(context, rootNavigator: true).pop(); // progress dialog
      await dialog;
      if (!mounted) return;

      if (askAi) {
        context.pushReplacement(AppRoutes.docChatPath(docs.first.id));
        return;
      }
      final host = rootNavigatorKey.currentContext!;
      context.pop();
      showResultSheet(host,
          docs: docs,
          warning: _format != ScanSaveFormat.jpg && Platform.isAndroid && !anyText
              ? "No text found. The AI can't read this one."
              : null);
    } catch (e) {
      if (!mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      setState(() => _saving = false);
      // The pages stay in the pending session, so nothing is lost.
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text("Couldn't save: $e")));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Review scan')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            TextField(
              controller: _name,
              decoration: const InputDecoration(
                  labelText: 'Name', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 20),
            Text('${_pages.length} page(s) · drag to reorder',
                style: const TextStyle(color: AppColors.textSecondary)),
            const SizedBox(height: 8),
            SizedBox(
              height: 190,
              child: ReorderableListView(
                scrollDirection: Axis.horizontal,
                onReorder: (from, to) => setState(() {
                  if (to > from) to--;
                  _pages.insert(to, _pages.removeAt(from));
                }),
                footer: Platform.isAndroid
                    ? _AddPageTile(onTap: _saving ? null : _addMore)
                    : null,
                children: [
                  for (var i = 0; i < _pages.length; i++)
                    _PageTile(
                      key: ValueKey(_pages[i]),
                      path: _pages[i],
                      number: i + 1,
                      onTap: () => _view(_pages[i]),
                      onRemove: _saving ? null : () => _remove(_pages[i]),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            const Text('Save as',
                style: TextStyle(
                    fontWeight: FontWeight.w600, color: AppColors.textPrimary)),
            const SizedBox(height: 8),
            SegmentedButton<ScanSaveFormat>(
              segments: const [
                ButtonSegment(value: ScanSaveFormat.pdf, label: Text('PDF')),
                ButtonSegment(value: ScanSaveFormat.jpg, label: Text('JPG')),
                ButtonSegment(value: ScanSaveFormat.both, label: Text('Both')),
              ],
              selected: {_format},
              onSelectionChanged: (s) => setState(() => _format = s.first),
            ),
            if (_format != ScanSaveFormat.jpg)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('ID card'),
                subtitle: const Text('Front and back on one page'),
                value: _idCard,
                onChanged:
                    _saving ? null : (on) => setState(() => _idCard = on),
              ),
            const SizedBox(height: 28),
            Row(children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _saving ? null : () => _save(askAi: false),
                  child: const Text('Save'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.icon(
                  onPressed: _saving ? null : () => _save(askAi: true),
                  icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                  label: const Text('Save & Ask AI'),
                ),
              ),
            ]),
          ],
        ),
      ),
    );
  }
}

class _PageTile extends StatelessWidget {
  const _PageTile({
    super.key,
    required this.path,
    required this.number,
    required this.onTap,
    required this.onRemove,
  });

  final String path;
  final int number;
  final VoidCallback onTap;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 10),
      child: GestureDetector(
        onTap: onTap,
        child: Stack(children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.file(File(path),
                width: 130, height: 190, fit: BoxFit.cover, cacheWidth: 260),
          ),
          Positioned(
            left: 6,
            bottom: 6,
            child: CircleAvatar(
              radius: 12,
              backgroundColor: AppColors.accent,
              child: Text('$number',
                  style: const TextStyle(color: Colors.white, fontSize: 12)),
            ),
          ),
          Positioned(
            right: 0,
            top: 0,
            child: IconButton(
              onPressed: onRemove,
              icon: const CircleAvatar(
                radius: 12,
                backgroundColor: Colors.black54,
                child: Icon(Icons.close_rounded, size: 16, color: Colors.white),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

class _AddPageTile extends StatelessWidget {
  const _AddPageTile({required this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: 100,
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.divider),
        ),
        child: const Icon(Icons.add_a_photo_outlined, color: AppColors.accent),
      ),
    );
  }
}
