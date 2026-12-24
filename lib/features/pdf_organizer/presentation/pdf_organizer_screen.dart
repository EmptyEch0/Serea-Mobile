import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:file_picker/file_picker.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/services/pdf_organizer_service.dart';

class PdfOrganizerScreen extends ConsumerStatefulWidget {
  const PdfOrganizerScreen({super.key});

  @override
  ConsumerState<PdfOrganizerScreen> createState() => _PdfOrganizerScreenState();
}

class _PdfOrganizerScreenState extends ConsumerState<PdfOrganizerScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  // ── Merge State ──
  final List<File> _mergeFiles = [];
  bool _isMerging = false;

  // ── Split State ──
  File? _splitFile;
  int _splitTotalPages = 0;
  final TextEditingController _splitRangesController = TextEditingController(text: '1-2, 3-5');
  bool _isSplitting = false;

  // ── Reorder State ──
  File? _reorderFile;
  int _reorderTotalPages = 0;
  List<int> _pageOrder = [];
  bool _isReordering = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _splitRangesController.dispose();
    super.dispose();
  }

  void _showSnackBar(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? AppColors.error : AppColors.success,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  // ── 1. Merge Handlers ──
  Future<void> _pickMergeFiles() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
      allowMultiple: true,
    );

    if (result != null && result.files.isNotEmpty) {
      final picked = result.files
          .where((f) => f.path != null)
          .map((f) => File(f.path!))
          .toList();

      setState(() {
        _mergeFiles.addAll(picked);
      });
    }
  }

  Future<void> _runMerge() async {
    if (_mergeFiles.length < 2) {
      _showSnackBar('Please select at least 2 PDF files to merge.', isError: true);
      return;
    }

    final savePath = await FilePicker.platform.saveFile(
      dialogTitle: 'Save Merged PDF',
      fileName: 'merged_document.pdf',
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );

    if (savePath == null) return;

    setState(() => _isMerging = true);

    try {
      final organizer = ref.read(pdfOrganizerServiceProvider);
      final paths = _mergeFiles.map((f) => f.path).toList();
      await organizer.mergePdfs(paths, savePath);

      _showSnackBar('Successfully merged ${_mergeFiles.length} PDFs to $savePath!');
    } catch (e) {
      _showSnackBar('Merge failed: $e', isError: true);
    } finally {
      setState(() => _isMerging = false);
    }
  }

  // ── 2. Split Handlers ──
  Future<void> _pickSplitFile() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );

    if (result != null && result.files.single.path != null) {
      final file = File(result.files.single.path!);
      final bytes = await file.readAsBytes();

      final doc = await PdfDocument.openData(bytes);
      final total = doc.pages.length;

      setState(() {
        _splitFile = file;
        _splitTotalPages = total;
        _splitRangesController.text = '1-${total > 1 ? (total / 2).ceil() : 1}, ${total > 1 ? (total / 2).ceil() + 1 : 1}-$total';
      });
    }
  }

  Future<void> _runSplit() async {
    if (_splitFile == null) return;

    final rawRanges = _splitRangesController.text.trim();
    if (rawRanges.isEmpty) {
      _showSnackBar('Please enter page ranges to split (e.g. 1-3, 4-6)', isError: true);
      return;
    }

    final saveDir = await FilePicker.platform.getDirectoryPath(
      dialogTitle: 'Select Output Directory for Split PDFs',
    );

    if (saveDir == null) return;

    final List<List<int>> ranges = [];
    final parts = rawRanges.split(',');

    for (final part in parts) {
      final sub = part.trim().split('-');
      if (sub.length == 2) {
        final start = int.tryParse(sub[0].trim());
        final end = int.tryParse(sub[1].trim());
        if (start != null && end != null) {
          ranges.add([start, end]);
        }
      } else if (sub.length == 1) {
        final single = int.tryParse(sub[0].trim());
        if (single != null) {
          ranges.add([single, single]);
        }
      }
    }

    if (ranges.isEmpty) {
      _showSnackBar('Invalid page range format. Example format: 1-3, 4-6', isError: true);
      return;
    }

    setState(() => _isSplitting = true);

    try {
      final organizer = ref.read(pdfOrganizerServiceProvider);
      final files = await organizer.splitPdf(_splitFile!.path, ranges, saveDir);

      _showSnackBar('Successfully created ${files.length} split PDF file(s) in $saveDir!');
    } catch (e) {
      _showSnackBar('Split failed: $e', isError: true);
    } finally {
      setState(() => _isSplitting = false);
    }
  }

  // ── 3. Reorder Handlers ──
  Future<void> _pickReorderFile() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );

    if (result != null && result.files.single.path != null) {
      final file = File(result.files.single.path!);
      final bytes = await file.readAsBytes();

      final doc = await PdfDocument.openData(bytes);
      final total = doc.pages.length;

      setState(() {
        _reorderFile = file;
        _reorderTotalPages = total;
        _pageOrder = List.generate(total, (i) => i + 1);
      });
    }
  }

  Future<void> _runReorder() async {
    if (_reorderFile == null || _pageOrder.isEmpty) return;

    final savePath = await FilePicker.platform.saveFile(
      dialogTitle: 'Save Reordered PDF',
      fileName: '${_reorderFile!.path.split(Platform.pathSeparator).last.replaceAll('.pdf', '')}_reordered.pdf',
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );

    if (savePath == null) return;

    setState(() => _isReordering = true);

    try {
      final organizer = ref.read(pdfOrganizerServiceProvider);
      await organizer.reorderPdfPages(_reorderFile!.path, _pageOrder, savePath);

      _showSnackBar('Saved reordered PDF to $savePath!');
    } catch (e) {
      _showSnackBar('Reorder failed: $e', isError: true);
    } finally {
      setState(() => _isReordering = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('PDF Page Organizer'),
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: AppColors.accent,
          labelColor: AppColors.accent,
          unselectedLabelColor: AppColors.textSecondary,
          tabs: const [
            Tab(icon: Icon(Icons.merge_type_rounded), text: 'Merge PDFs'),
            Tab(icon: Icon(Icons.call_split_rounded), text: 'Split PDF'),
            Tab(icon: Icon(Icons.swap_horizontal_circle_outlined), text: 'Reorder Pages'),
          ],
        ),
      ),
      body: SafeArea(
        child: TabBarView(
          controller: _tabController,
          children: [
            _buildMergeTab(theme),
            _buildSplitTab(theme),
            _buildReorderTab(theme),
          ],
        ),
      ),
    );
  }

  // ── Tab 1: Merge ──
  Widget _buildMergeTab(ThemeData theme) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Combine multiple PDF documents into one', style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          Text('Upload 2 or more PDF files to combine them in sequential order.', style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary)),
          const SizedBox(height: 24),

          OutlinedButton.icon(
            onPressed: _pickMergeFiles,
            icon: const Icon(Icons.add_rounded),
            label: const Text('Add PDF Files to Merge'),
            style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
          ),
          const SizedBox(height: 20),

          if (_mergeFiles.isNotEmpty) ...[
            ReorderableListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _mergeFiles.length,
              onReorder: (oldIdx, newIdx) {
                setState(() {
                  if (newIdx > oldIdx) newIdx -= 1;
                  final item = _mergeFiles.removeAt(oldIdx);
                  _mergeFiles.insert(newIdx, item);
                });
              },
              itemBuilder: (context, index) {
                final f = _mergeFiles[index];
                final name = f.path.split(Platform.pathSeparator).last;
                return Card(
                  key: ValueKey(f.path),
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: AppColors.accent.withValues(alpha: 0.1),
                      child: Text('${index + 1}', style: const TextStyle(color: AppColors.accent, fontWeight: FontWeight.bold)),
                    ),
                    title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.close_rounded, color: AppColors.error),
                          onPressed: () => setState(() => _mergeFiles.removeAt(index)),
                        ),
                        const Icon(Icons.drag_handle_rounded, color: AppColors.iconSecondary),
                      ],
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 24),

            ElevatedButton.icon(
              onPressed: _isMerging ? null : _runMerge,
              icon: const Icon(Icons.merge_type_rounded),
              label: Text(_isMerging ? 'Merging PDFs...' : 'Merge ${_mergeFiles.length} PDFs'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.accent,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ── Tab 2: Split ──
  Widget _buildSplitTab(ThemeData theme) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Extract page ranges into separate PDFs', style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          Text('Select a multi-page PDF document and enter range intervals e.g. 1-3, 4-6.', style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary)),
          const SizedBox(height: 24),

          ElevatedButton.icon(
            onPressed: _pickSplitFile,
            icon: const Icon(Icons.upload_file_rounded),
            label: Text(_splitFile == null ? 'Select PDF to Split' : 'Change Selected PDF'),
            style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
          ),
          const SizedBox(height: 20),

          if (_splitFile != null) ...[
            Card(
              child: ListTile(
                leading: const Icon(Icons.picture_as_pdf_rounded, color: AppColors.accent),
                title: Text(_splitFile!.path.split(Platform.pathSeparator).last),
                subtitle: Text('Total Pages: $_splitTotalPages'),
              ),
            ),
            const SizedBox(height: 20),

            TextField(
              controller: _splitRangesController,
              decoration: const InputDecoration(
                labelText: 'Page Ranges (Comma Separated)',
                hintText: 'e.g., 1-2, 3-5, 6-10',
                prefixIcon: Icon(Icons.call_split_rounded),
              ),
            ),
            const SizedBox(height: 24),

            ElevatedButton.icon(
              onPressed: _isSplitting ? null : _runSplit,
              icon: const Icon(Icons.download_rounded),
              label: Text(_isSplitting ? 'Splitting Pages...' : 'Split & Save PDF Files'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.accent,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ── Tab 3: Reorder ──
  Widget _buildReorderTab(ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Resequence PDF pages dynamically', style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              Text('Drag and drop page cards to rearrange the page sequence.', style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary)),
              const SizedBox(height: 16),

              ElevatedButton.icon(
                onPressed: _pickReorderFile,
                icon: const Icon(Icons.upload_file_rounded),
                label: Text(_reorderFile == null ? 'Select PDF to Reorder' : 'Change Selected PDF'),
              ),
            ],
          ),
        ),

        if (_reorderFile != null) ...[
          Expanded(
            child: ReorderableListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
              itemCount: _pageOrder.length,
              onReorder: (oldIdx, newIdx) {
                setState(() {
                  if (newIdx > oldIdx) newIdx -= 1;
                  final item = _pageOrder.removeAt(oldIdx);
                  _pageOrder.insert(newIdx, item);
                });
              },
              itemBuilder: (context, index) {
                final originalPageNum = _pageOrder[index];
                return Card(
                  key: ValueKey('page_$originalPageNum'),
                  margin: const EdgeInsets.only(bottom: 10),
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: AppColors.accent.withValues(alpha: 0.12),
                      child: Text('${index + 1}', style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.accent)),
                    ),
                    title: Text('Page $originalPageNum of $_reorderTotalPages'),
                    subtitle: Text('Target Position: ${index + 1}'),
                    trailing: const Icon(Icons.drag_handle_rounded, color: AppColors.iconSecondary),
                  ),
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(24),
            child: ElevatedButton.icon(
              onPressed: _isReordering ? null : _runReorder,
              icon: const Icon(Icons.save_rounded),
              label: Text(_isReordering ? 'Saving Reordered PDF...' : 'Save Reordered PDF'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.accent,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
