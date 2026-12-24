/// On-device OCR (Google ML Kit, bundled Latin model, works offline).
/// Android only: ML Kit has no desktop implementation.
import 'dart:io';

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import 'searchable_pdf_builder.dart';

TextRecognizer? _recognizer; // lives for the app's lifetime

Future<List<OcrLine>> recognizeLines(String imagePath) async {
  if (!Platform.isAndroid) {
    throw UnsupportedError('On-device OCR is only available on Android.');
  }
  final recognized = await (_recognizer ??= TextRecognizer())
      .processImage(InputImage.fromFilePath(imagePath));
  return [
    for (final block in recognized.blocks)
      for (final line in block.lines) OcrLine(line.text, line.boundingBox),
  ];
}
