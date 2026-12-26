/// Suggests a name for a scan from the text on its first page.
import 'dart:math' as math;

import 'searchable_pdf_builder.dart';

const _maxLength = 40;

/// Only checked in ID card mode: an ordinary form can mention a passport.
final _idTypes = {
  'PAN card': RegExp('permanent account|income tax dep', caseSensitive: false),
  'Driving licence': RegExp('driving licen[cs]e', caseSensitive: false),
  'Passport': RegExp('passport', caseSensitive: false),
  'Voter ID': RegExp('election commission|elector', caseSensitive: false),
  // Last: 12 digits in fours, but not the first 12 of a 16-digit bank card.
  'Aadhaar card': RegExp(
      r'aadhaar|unique identification|(?<![\d ])\d{4} \d{4} \d{4}(?! ?\d)',
      caseSensitive: false),
};

/// The page's heading: the biggest text in its top half. Null when nothing
/// looks like one. With [idCard], the kind of card instead.
String? suggestScanName(List<OcrLine> lines, {bool idCard = false}) {
  if (idCard) {
    final text = lines.map((l) => l.text).join('\n');
    for (final MapEntry(key: name, value: pattern) in _idTypes.entries) {
      if (pattern.hasMatch(text)) return name;
    }
    return 'ID card';
  }

  final bottom = lines.fold(0.0, (m, l) => math.max(m, l.box.bottom));
  OcrLine? heading;
  for (final l in lines) {
    final letters = RegExp(r'\p{L}', unicode: true).allMatches(l.text).length;
    // Mostly letters, so dates, amounts and numbers don't count.
    if (letters < 4 || letters * 2 < l.text.length) continue;
    if (lines.length > 1 && l.box.top > bottom / 2) continue;
    // A little margin, so of two similar lines the upper one wins.
    if (heading == null || l.box.height > heading.box.height * 1.1) heading = l;
  }
  if (heading == null) return null;

  final name = heading.text
      .replaceAll(RegExp(r'[\\/:*?"<>|\s]+'), ' ')
      .trim();
  if (name.length <= _maxLength) return name;
  final cut = name.lastIndexOf(' ', _maxLength);
  return name.substring(0, cut > 0 ? cut : _maxLength).trim();
}
