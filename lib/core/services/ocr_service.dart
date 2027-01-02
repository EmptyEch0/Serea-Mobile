/// OCR Service for DocFusion AI.
///
/// Handles text extraction from image files (.png, .jpg, .jpeg, .webp, .bmp)
/// and automatic OCR fallback for scanned PDFs. Integrates with OCRCacheService.
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:pdfrx/pdfrx.dart' as pdfrx;

import '../../features/cache/data/services/cache_services.dart';
import '../../features/cache/data/cache_manager.dart';
import '../../features/scanner/data/ml_kit_ocr.dart';

final ocrServiceProvider = Provider<OcrService>((ref) {
  final cacheManager = ref.watch(cacheManagerProvider);
  final cacheService = OCRCacheService(cacheManager);
  return OcrService(cacheService);
});

class OcrService {
  final OCRCacheService _cacheService;

  OcrService(this._cacheService);

  /// Performs OCR text extraction on an image file or scanned PDF fallback.
  Future<String> extractTextFromImage(File file, {String? documentHash}) async {
    if (!await file.exists()) return '';

    // Check cache if documentHash is provided
    if (documentHash != null && documentHash.isNotEmpty) {
      final cachedText = await _cacheService.getOcrText(documentHash);
      if (cachedText != null && cachedText.trim().isNotEmpty) {
        return cachedText;
      }
    }

    final extractedText = Platform.isAndroid
        ? (await recognizeLines(file.path)).map((l) => l.text).join('\n')
        : ''; // ML Kit has no desktop version

    if (documentHash != null && documentHash.isNotEmpty && extractedText.trim().isNotEmpty) {
      await _cacheService.putOcrText(documentHash, extractedText);
    }

    return extractedText;
  }

  /// OCR Fallback for scanned PDFs that yield no Syncfusion text lines.
  Future<String> performPdfScannedOcr(File file) async =>
      Platform.isAndroid ? _ocrPdfPages(file) : '';

  /// Renders each page at 2x and runs ML Kit on it. Returns '' when no page
  /// has text, so the AI never sees a made-up sentence.
  // ponytail: OCRs every page in one go; add progress/page cap if long
  // scanned PDFs feel stuck.
  Future<String> _ocrPdfPages(File file) async {
    await pdfrx.pdfrxFlutterInitialize();
    final doc = await pdfrx.PdfDocument.openFile(file.path);
    final tmp = await Directory.systemTemp.createTemp('serea_ocr');
    final pages = <String>[];
    try {
      for (final page in doc.pages) {
        final w = page.width * 2, h = page.height * 2;
        final rendered = await page.render(
            width: w.toInt(), height: h.toInt(), fullWidth: w, fullHeight: h);
        if (rendered == null) continue;
        final image = await rendered.createImage();
        rendered.dispose();
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        image.dispose();
        final f = File(p.join(tmp.path, 'page_${page.pageNumber}.png'));
        await f.writeAsBytes(png!.buffer.asUint8List());
        pages.add((await recognizeLines(f.path)).map((l) => l.text).join('\n'));
      }
    } finally {
      await doc.dispose();
      await tmp.delete(recursive: true);
    }
    return pages.where((t) => t.trim().isNotEmpty).join('\n\n');
  }
}
