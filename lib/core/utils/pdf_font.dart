import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/widgets.dart' as pw;

pw.Font? _cached;

/// Unicode font for every PDF Serea generates; pdf's default Helvetica is
/// Latin-1 only, so ₹ or curly quotes would break.
Future<pw.Font> loadUnicodeFont() async => _cached ??=
    pw.Font.ttf(await rootBundle.load('assets/fonts/Roboto-Regular.ttf'));
