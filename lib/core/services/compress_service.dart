/// Makes PDFs, images and Office files smaller to fit an upload limit.
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:archive/archive.dart';
import 'package:image/image.dart' as img;
import 'package:pdf/widgets.dart' as pw;
import 'package:syncfusion_flutter_pdf/pdf.dart';

import '../../features/scanner/data/searchable_pdf_builder.dart';
import 'pdf_tools_service.dart';

const officeUnreadableMessage =
    "Can't open this file. It may be damaged or have a password.";

class CompressService {
  /// A .docx, .xlsx or .pptx of at most [maxBytes], or the smallest version
  /// found. Only pictures lose quality; text, formulas and layout don't change.
  Future<Uint8List> compressOffice(Uint8List bytes, int maxBytes) async =>
      bytes.length <= maxBytes
      ? bytes
      : await Isolate.run(() => _shrinkOffice(bytes, maxBytes));

  /// [bytes] as a JPG of at most [maxBytes], or the smallest version found.
  /// Returned untouched when it already fits.
  Future<Uint8List> compressImage(Uint8List bytes, int maxBytes) async =>
      bytes.length <= maxBytes
      ? bytes
      : await Isolate.run(() => _shrinkImage(bytes, maxBytes));

  /// The PDF at [path] in at most [maxBytes], or the smallest version found.
  ///
  /// Tries a lossless re-save first. If that isn't enough, each page becomes a
  /// picture with its text kept invisibly on top, so it stays searchable and
  /// readable by the AI. Links and form fields don't survive that step.
  Future<Uint8List> compressPdf(
    String path,
    int maxBytes, {
    required pw.Font font,
  }) async {
    final original = await File(path).readAsBytes();
    if (original.length <= maxBytes) return original;

    final (resaved, pages) = await Isolate.run(() => _resave(original));
    var best = resaved.length < original.length ? resaved : original;

    // Sharpest first; stop at the first one that fits.
    const levels = [(2.0, 70), (1.5, 60), (1.2, 45), (1.0, 35), (0.75, 30)];
    for (final (scale, quality) in levels) {
      if (best.length <= maxBytes) break;
      final scans = <ScanPage>[];
      var total = 0;
      await for (final jpg in PdfToolsService().pageJpgs(
        path,
        scale: scale,
        quality: quality,
      )) {
        total += jpg.bytes.length;
        // Too big already: go straight to the next level.
        if (total > maxBytes && scale != levels.last.$1) break;
        final page = pages[scans.length];
        final s = jpg.width / page.width;
        scans.add(
          ScanPage(
            imageBytes: jpg.bytes,
            widthPx: jpg.width,
            heightPx: jpg.height,
            widthPt: page.width,
            lines: [
              for (final (text, b) in page.lines)
                OcrLine(
                  text,
                  Rect.fromLTRB(b.left * s, b.top * s, b.right * s, b.bottom * s),
                ),
            ],
          ),
        );
      }
      if (scans.length != pages.length) continue;
      final out = await buildSearchablePdf(scans, font: font);
      if (out.length < best.length) best = out;
    }
    return best;
  }
}

typedef _PageText = ({double width, List<(String, Rect)> lines});

/// Lossless re-save, plus each page's width and text lines.
(Uint8List, List<_PageText>) _resave(Uint8List pdf) {
  final doc = PdfDocument(inputBytes: pdf);
  try {
    final extractor = PdfTextExtractor(doc);
    final pages = <_PageText>[
      for (var i = 0; i < doc.pages.count; i++)
        (
          width: doc.pages[i].size.width,
          lines: [
            for (final l in extractor.extractTextLines(
              startPageIndex: i,
              endPageIndex: i,
            ))
              if (l.text.trim().isNotEmpty) (l.text, l.bounds),
          ],
        ),
    ];
    doc.compressionLevel = PdfCompressionLevel.best;
    return (Uint8List.fromList(doc.saveSync()), pages);
  } finally {
    doc.dispose();
  }
}

Uint8List _shrinkOffice(Uint8List bytes, int maxBytes) {
  // Office files are zips. A password-protected one isn't.
  final Map<String, Uint8List> parts;
  try {
    parts = {
      for (final f in ZipDecoder().decodeBytes(bytes))
        if (f.isFile) f.name: f.content,
    };
  } catch (_) {
    throw const PdfPasswordException(officeUnreadableMessage);
  }
  if (parts.isEmpty) throw const PdfPasswordException(officeUnreadableMessage);

  Uint8List zip() {
    final archive = Archive();
    parts.forEach((name, b) => archive.addFile(ArchiveFile(name, b.length, b)));
    return ZipEncoder().encodeBytes(archive, level: DeflateLevel.bestCompression);
  }

  var best = bytes;
  void keepSmaller(Uint8List out) {
    if (out.length < best.length) best = out;
  }

  keepSmaller(zip());
  final pictures = [
    for (final name in parts.keys)
      if (RegExp(r'/media/.*\.(jpe?g|png)$', caseSensitive: false)
          .hasMatch(name))
        name,
  ];
  // Each level starts from the previous one's smaller pictures, so a big
  // photo is only decoded at full size once.
  const levels = [(1920, 80), (1400, 65), (1000, 50), (720, 40), (480, 30)];
  for (final (side, quality) in levels) {
    if (best.length <= maxBytes || pictures.isEmpty) break;
    for (final name in pictures) {
      final smaller = _shrinkPicture(parts[name]!, side, quality);
      if (smaller != null) parts[name] = smaller;
    }
    keepSmaller(zip());
  }
  return best;
}

/// A smaller picture in the same format, or null if there isn't one. The
/// format must stay: the document refers to its pictures by file name.
Uint8List? _shrinkPicture(Uint8List bytes, int side, int quality) {
  final isPng = img.PngDecoder().isValidFile(bytes);
  final img.Image? image;
  int? orientation;
  try {
    if (isPng) {
      image = img.decodePng(bytes);
    } else {
      // decodeJpg would rotate the pixels to match the photo's rotation tag,
      // but the document's layout expects them as stored. So read them raw
      // and put the tag back below. The rest of the metadata goes.
      final jpeg = img.JpegData()..read(bytes);
      orientation = jpeg.exif.imageIfd.orientation;
      jpeg.exif.imageIfd.orientation = null;
      image = jpeg.getImage()..exif = img.ExifData();
    }
  } catch (_) {
    return null; // Leave a picture we can't read as it is.
  }
  if (image == null || image.numFrames > 1) return null;

  final longest = math.max(image.width, image.height);
  var sized = longest <= side
      ? image
      : img.copyResize(
          image.hasPalette
              ? image.convert(numChannels: image.palette!.numChannels)
              : image,
          width: math.max(1, image.width * side ~/ longest),
          height: math.max(1, image.height * side ~/ longest),
          interpolation: img.Interpolation.average,
        );
  if (orientation != null) sized.exif.imageIfd.orientation = orientation;
  if (isPng && !sized.hasPalette && sized.numChannels == 3) {
    // 256 colours is about a third of the size. Not for transparent ones:
    // the palette would lose the transparency.
    // (The faster octree method leaves dark blotches on photos.)
    sized = img.quantize(sized, method: img.QuantizeMethod.neuralNet);
  }
  final out = isPng
      ? img.encodePng(sized, level: 9)
      : img.encodeJpg(sized, quality: quality);
  return out.length < bytes.length ? out : null;
}

Uint8List _shrinkImage(Uint8List bytes, int maxBytes) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) throw const FormatException("Can't read this image.");
  final upright = img.bakeOrientation(decoded);
  // JPG has no transparency, so put the picture on white.
  final image = img.compositeImage(
    img.Image(width: upright.width, height: upright.height)
      ..clear(img.ColorRgb8(255, 255, 255)),
    upright,
  );

  var best = bytes;
  final longest = math.max(image.width, image.height);
  for (var side = math.min(longest, 2400); side >= 300; side = side * 3 ~/ 4) {
    final sized = side == longest
        ? image
        : img.copyResize(
            image,
            width: math.max(1, image.width * side ~/ longest),
            height: math.max(1, image.height * side ~/ longest),
            interpolation: img.Interpolation.average,
          );
    for (final quality in const [80, 60, 40]) {
      final out = img.encodeJpg(sized, quality: quality);
      if (out.length < best.length) best = out;
      if (out.length <= maxBytes) return out;
    }
  }
  return best;
}
