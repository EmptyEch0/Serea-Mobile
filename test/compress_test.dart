import 'dart:io';
import 'dart:math';

import 'package:archive/archive.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:pdf/widgets.dart' as pw;
import 'package:pdfrx/pdfrx.dart' as pdfrx;
import 'package:serea/core/services/compress_service.dart';
import 'package:serea/core/services/pdf_tools_service.dart';
import 'package:serea/core/services/text_extraction_service.dart';
import 'package:serea/features/scanner/data/searchable_pdf_builder.dart';
import 'package:serea/features/tools/presentation/tool_actions.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

import 'helpers/pdf_helpers.dart';

/// A photo-like picture: noise on a gradient, so it doesn't compress for free.
img.Image photo(int w, int h) {
  final rnd = Random(1);
  final image = img.Image(width: w, height: h);
  for (final px in image) {
    final n = rnd.nextInt(40);
    px.setRgb(px.x * 200 ~/ w + n, px.y * 200 ~/ h + n, 120 + n);
  }
  return image;
}

/// Mean colour difference (0-255) between a picture and its smaller copy.
double averageError(img.Image small, img.Image big) {
  final ref = img.copyResize(big,
      width: small.width,
      height: small.height,
      interpolation: img.Interpolation.average);
  final rgb = small.convert(numChannels: 3);
  var sum = 0.0;
  for (final a in rgb) {
    final b = ref.getPixel(a.x, a.y);
    sum += (a.r - b.r).abs() + (a.g - b.g).abs() + (a.b - b.b).abs();
  }
  return sum / (rgb.width * rgb.height * 3);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final svc = CompressService();
  final font = pw.Font.ttf(File('assets/fonts/Roboto-Regular.ttf')
      .readAsBytesSync()
      .buffer
      .asByteData());

  // Page rendering needs the native pdfium library, which only a Windows
  // build provides.
  final pdfium = File('build/windows/x64/runner/Release/pdfium.dll').absolute;
  final noPdfium = pdfium.existsSync() ? false : 'run flutter build windows first';
  setUpAll(() {
    if (pdfium.existsSync()) pdfrx.Pdfrx.pdfiumModulePath = pdfium.path;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/path_provider'),
            (_) async => Directory.systemTemp.path);
  });

  test('image gets under the limit and keeps its shape', () async {
    final original = img.encodeJpg(photo(1600, 1200), quality: 95);
    expect(original.length, greaterThan(200000));
    final out = await svc.compressImage(original, 100000);
    expect(out.length, lessThanOrEqualTo(100000));
    final d = img.decodeJpg(out)!;
    expect(d.width / d.height, closeTo(4 / 3, 0.02));
  });

  test('image already under the limit is returned untouched', () async {
    final small = img.encodeJpg(photo(50, 50));
    expect(await svc.compressImage(small, 100000), same(small));
  });

  test('transparent PNG gets a white background, not black', () async {
    final image = img.Image(width: 900, height: 900, numChannels: 4);
    final noisy = photo(900, 300);
    for (final px in noisy) {
      image.setPixelRgba(px.x, px.y, px.r, px.g, px.b, 255);
    }
    final out = await svc.compressImage(img.encodePng(image), 60000);
    final d = img.decodeJpg(out)!;
    expect(d.getPixel(d.width ~/ 2, d.height - 5).r, greaterThan(240));
  });

  test('unreadable image fails with a clear message', () async {
    await expectLater(
        svc.compressImage(Uint8List(300000), 100000), throwsA(anything));
  });

  test('PDF already under the limit is returned untouched', () async {
    final f = await writeTemp('a.pdf', makePdf(['hello']));
    expect(await svc.compressPdf(f.path, 200000, font: font),
        await f.readAsBytes());
  });

  test('locked PDF asks to unlock it first', () async {
    final locked = await PdfToolsService().lockPdf(makePdf(['x']), '1234');
    final f = await writeTemp('l.pdf', locked);
    Object? error;
    try {
      await svc.compressPdf(f.path, 10, font: font);
    } catch (e) {
      error = e;
    }
    expect(toolErrorMessage(error!), passwordProtectedMessage);
  });

  Uint8List office(Map<String, List<int>> files) {
    final a = Archive();
    files.forEach((name, b) => a.addFile(ArchiveFile(name, b.length, b)));
    return ZipEncoder().encodeBytes(a);
  }

  for (final folder in ['word', 'xl', 'ppt']) {
    test('$folder file: pictures shrink, everything else is identical',
        () async {
      final xml = '<doc>Marks 92</doc>'.codeUnits;
      final original = office({
        '[Content_Types].xml': xml,
        '$folder/main.xml': xml,
        '$folder/media/image1.jpg': img.encodeJpg(photo(1600, 1200), quality: 95),
        '$folder/media/image2.png': img.encodePng(photo(900, 600)),
        '$folder/media/image3.emf': List.filled(500, 7),
      });
      expect(original.length, greaterThan(800000));
      final out = await svc.compressOffice(original, 200000);
      expect(out.length, lessThanOrEqualTo(200000));

      final before = ZipDecoder().decodeBytes(original);
      final after = ZipDecoder().decodeBytes(out);
      expect(after.map((f) => f.name), before.map((f) => f.name));
      for (final name in [
        '[Content_Types].xml',
        '$folder/main.xml',
        '$folder/media/image3.emf',
      ]) {
        expect(after.findFile(name)!.content, before.findFile(name)!.content);
      }
      // Still the format their names promise, and the same shape.
      final jpg = img.decodeJpg(after.findFile('$folder/media/image1.jpg')!.content)!;
      final png = img.decodePng(after.findFile('$folder/media/image2.png')!.content)!;
      expect(jpg.width / jpg.height, closeTo(4 / 3, 0.02));
      expect(png.width / png.height, closeTo(3 / 2, 0.02));
      // And still look like the original picture.
      for (final (small, big) in [(jpg, photo(1600, 1200)), (png, photo(900, 600))]) {
        expect(averageError(small, big), lessThan(15));
      }
    });
  }

  test('Office pictures keep transparency and their rotation tag', () async {
    final logo = img.Image(width: 900, height: 900, numChannels: 4);
    for (final px in photo(900, 300)) {
      logo.setPixelRgba(px.x, px.y, px.r, px.g, px.b, 255);
    }
    final sideways = photo(1600, 1200)..exif.imageIfd.orientation = 6;
    final original = office({
      'word/media/a.png': img.encodePng(logo),
      'word/media/b.jpeg': img.encodeJpg(sideways, quality: 95),
    });
    final out = ZipDecoder().decodeBytes(await svc.compressOffice(original, 300000));
    final a = img.decodePng(out.findFile('word/media/a.png')!.content)!;
    expect(a.getPixel(a.width ~/ 2, a.height - 5).a, 0);
    final b = out.findFile('word/media/b.jpeg')!.content;
    expect(img.decodeJpgExif(b)!.imageIfd.orientation, 6);
    // decodeJpg applies the tag, so stored-sideways comes out upright.
    final upright = img.decodeJpg(b)!;
    expect(upright.height / upright.width, closeTo(4 / 3, 0.02));
  });

  test('Office file with nothing to shrink never gets bigger', () async {
    final original = office({'xl/a.xml': List.filled(100, 65)});
    final out = await svc.compressOffice(original, 10);
    expect(out.length, lessThanOrEqualTo(original.length));
  });

  test('locked or broken Office file gets a clear message', () async {
    Object? error;
    try {
      await svc.compressOffice(Uint8List.fromList(List.filled(5000, 9)), 10);
    } catch (e) {
      error = e;
    }
    expect(toolErrorMessage(error!), officeUnreadableMessage);
  });

  test('scanned PDF shrinks, keeps page sizes, and the AI can still read it',
      () async {
    final page = ScanPage(
      imageBytes: img.encodeJpg(photo(1240, 1754), quality: 95),
      widthPx: 1240,
      heightPx: 1754,
      lines: const [OcrLine('Fee paid ₹500', Rect.fromLTWH(100, 200, 500, 40))],
    );
    final original = await buildSearchablePdf([page, page], font: font);
    final f = await writeTemp('scan.pdf', original);
    expect(original.length, greaterThan(1000000));

    final out = await svc.compressPdf(f.path, 300000, font: font);
    expect(out.length, lessThanOrEqualTo(300000));

    final before = PdfDocument(inputBytes: original);
    final after = PdfDocument(inputBytes: out);
    expect(after.pages.count, 2);
    expect(after.pages[0].size.width, closeTo(before.pages[0].size.width, 1));
    expect(after.pages[0].size.height, closeTo(before.pages[0].size.height, 1));
    final small = await writeTemp('small.pdf', out);
    final read = await TextExtractionService().extractText(small.path, '.pdf');
    expect(read.pages[1].text, contains('Fee paid ₹500'));
  }, skip: noPdfium);

  test('an impossible limit gives the smallest version, never a bigger file',
      () async {
    final f = await writeTemp('t.pdf', makePdf(['a', 'b', 'c']));
    final original = await f.readAsBytes();
    final out = await svc.compressPdf(f.path, 10, font: font);
    expect(out.length, lessThanOrEqualTo(original.length));
  }, skip: noPdfium);
}
