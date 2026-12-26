/// Every card on the Tools tab, in display order.
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../scanner/presentation/start_scan.dart';
import 'presentation/tool_actions.dart';

enum ToolSection {
  scan('Scan & QR'),
  toPdf('Convert to PDF'),
  fromPdf('Convert from PDF'),
  secure('Security & organize');

  const ToolSection(this.title);
  final String title;
}

class ToolDef {
  const ToolDef({
    required this.id,
    required this.label,
    required this.icon,
    required this.section,
    this.androidOnly = false,
    required this.run,
  });

  final String id;
  final String label;
  final IconData icon;
  final ToolSection section;
  final bool androidOnly;
  final Future<void> Function(BuildContext context, WidgetRef ref) run;
}

final List<ToolDef> allTools = [
  ToolDef(
    id: 'scan',
    label: 'Scan document',
    icon: Icons.document_scanner_rounded,
    section: ToolSection.scan,
    androidOnly: true,
    run: startScan,
  ),
  ToolDef(
    id: 'id_card',
    label: 'ID card',
    icon: Icons.badge_rounded,
    section: ToolSection.scan,
    androidOnly: true,
    run: scanIdCard,
  ),
  ToolDef(
    id: 'qr_scan',
    label: 'QR scan',
    icon: Icons.qr_code_scanner_rounded,
    section: ToolSection.scan,
    androidOnly: true,
    run: qrScan,
  ),
  ToolDef(
    id: 'create_qr',
    label: 'Create QR',
    icon: Icons.qr_code_2_rounded,
    section: ToolSection.scan,
    run: createQr,
  ),
  ToolDef(
    id: 'image_to_pdf',
    label: 'Image to PDF',
    icon: Icons.image_rounded,
    section: ToolSection.toPdf,
    run: startImageToPdf,
  ),
  ToolDef(
    id: 'word_to_pdf',
    label: 'Word to PDF',
    icon: Icons.description_rounded,
    section: ToolSection.toPdf,
    run: wordToPdf,
  ),
  ToolDef(
    id: 'excel_to_pdf',
    label: 'Excel to PDF',
    icon: Icons.table_chart_rounded,
    section: ToolSection.toPdf,
    run: excelToPdf,
  ),
  ToolDef(
    id: 'ppt_to_pdf',
    label: 'PPT to PDF',
    icon: Icons.slideshow_rounded,
    section: ToolSection.toPdf,
    run: pptToPdf,
  ),
  ToolDef(
    id: 'txt_to_pdf',
    label: 'TXT to PDF',
    icon: Icons.text_snippet_rounded,
    section: ToolSection.toPdf,
    run: txtToPdf,
  ),
  ToolDef(
    id: 'html_to_pdf',
    label: 'HTML to PDF',
    icon: Icons.code_rounded,
    section: ToolSection.toPdf,
    androidOnly: true,
    run: htmlToPdf,
  ),
  ToolDef(
    id: 'pdf_to_word',
    label: 'PDF to Word',
    icon: Icons.article_rounded,
    section: ToolSection.fromPdf,
    run: pdfToWord,
  ),
  ToolDef(
    id: 'pdf_to_excel',
    label: 'PDF to Excel',
    icon: Icons.grid_on_rounded,
    section: ToolSection.fromPdf,
    run: pdfToExcel,
  ),
  ToolDef(
    id: 'pdf_to_jpg',
    label: 'PDF to JPG',
    icon: Icons.photo_library_rounded,
    section: ToolSection.fromPdf,
    run: pdfToJpg,
  ),
  ToolDef(
    id: 'pdf_to_ppt',
    label: 'PDF to PPT',
    icon: Icons.co_present_rounded,
    section: ToolSection.fromPdf,
    run: pdfToPpt,
  ),
  ToolDef(
    id: 'lock_pdf',
    label: 'Lock PDF',
    icon: Icons.lock_rounded,
    section: ToolSection.secure,
    run: lockPdf,
  ),
  ToolDef(
    id: 'unlock_pdf',
    label: 'Unlock PDF',
    icon: Icons.lock_open_rounded,
    section: ToolSection.secure,
    run: unlockPdf,
  ),
  ToolDef(
    id: 'edit_pdf',
    label: 'Edit PDF',
    icon: Icons.edit_note_rounded,
    section: ToolSection.secure,
    run: editPdf,
  ),
  ToolDef(
    id: 'split_pdf',
    label: 'Split PDF',
    icon: Icons.call_split_rounded,
    section: ToolSection.secure,
    run: organizePdf,
  ),
  ToolDef(
    id: 'merge_pdf',
    label: 'Merge PDF',
    icon: Icons.merge_type_rounded,
    section: ToolSection.secure,
    run: organizePdf,
  ),
  ToolDef(
    id: 'compress',
    label: 'Compress',
    icon: Icons.compress_rounded,
    section: ToolSection.secure,
    run: compressFiles,
  ),
  ToolDef(
    id: 'print_pdf',
    label: 'Print PDF',
    icon: Icons.print_rounded,
    section: ToolSection.secure,
    run: printPdf,
  ),
];

List<ToolDef> toolsFor(TargetPlatform platform) =>
    platform == TargetPlatform.android
    ? allTools
    : allTools.where((t) => !t.androidOnly).toList();
