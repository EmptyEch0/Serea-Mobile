/// Turns Word, Excel and PowerPoint files into PDF pages for the preview,
/// with the same converters as the Tools tab. Nothing is saved.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/providers.dart';
import '../../../core/services/office_conversion_service.dart';
import '../../../core/utils/docx_to_text_util.dart';
import '../../../core/utils/pdf_font.dart';

/// Whether the Word converter's fonts have every letter in [text]. They only
/// have Latin ones, so Hindi, Telugu or ₹ would come out as boxes.
bool canDrawAsPages(String text) => text.runes.every(
    (r) => r < 0x100 || (r >= 0x2010 && r <= 0x2026) || (r >= 0x200B && r <= 0x200D));

/// The pages, or null for a Word file that is better shown as text.
// ponytail: converts on the UI thread, like the Tools tab; move to an isolate
// if big files make the spinner stutter.
final officePagesProvider = FutureProvider.autoDispose
    .family<Uint8List?, ({String path, String extension})>((ref, file) async {
  final bytes = await File(file.path).readAsBytes();
  switch (file.extension.toLowerCase()) {
    case '.docx':
      if (!canDrawAsPages(docxToText(bytes))) return null;
      final docx = await ref.read(docxParserServiceProvider).parseDocxBytes(bytes);
      return ref.read(docxToPdfServiceProvider).generatePdfFromDocx(docx);
    case '.pptx':
      return OfficeConversionService().pptxToPdf(bytes, font: await loadUnicodeFont());
    default:
      return OfficeConversionService().excelToPdf(bytes, font: await loadUnicodeFont());
  }
});
