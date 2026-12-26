import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:serea/features/scanner/data/scan_naming.dart';
import 'package:serea/features/scanner/data/searchable_pdf_builder.dart';

/// A line at [top] with text [height] px tall.
OcrLine line(String text, double top, double height) =>
    OcrLine(text, Rect.fromLTWH(50, top, text.length * height * 0.5, height));

void main() {
  test('picks the biggest text near the top', () {
    expect(
        suggestScanName([
          line('Receipt no. 1182', 20, 18),
          line('Fee Receipt', 60, 48),
          line('Received from the student the sum of', 140, 20),
          line('TOTAL', 900, 60),
        ]),
        'Fee Receipt');
  });

  test('skips dates, amounts and very short text', () {
    expect(
        suggestScanName([
          line('24/12/2026', 10, 60),
          line('₹1,250.00', 80, 60),
          line('A1', 150, 60),
          line('Electricity Bill', 220, 30),
          line('Thank you for paying on time', 600, 20),
        ]),
        'Electricity Bill');
  });

  test('cleans up characters a file name cannot have, and long headings', () {
    expect(suggestScanName([line('Marks:  2025/26 Report', 10, 40)]),
        'Marks 2025 26 Report');
    final long = suggestScanName([
      line('Department of Computer Science and Engineering Annual Report', 10, 40)
    ])!;
    expect(long.length, lessThanOrEqualTo(40));
    expect(long, 'Department of Computer Science and');
  });

  test('no usable text gives null, so the date name stays', () {
    expect(suggestScanName([]), isNull);
    expect(suggestScanName([line('12345', 10, 40)]), isNull);
  });

  test('ID cards are named by type, not by "Government of India"', () {
    String? id(String text) => suggestScanName(
        [line('GOVERNMENT OF INDIA', 10, 40), line(text, 80, 20)],
        idCard: true);
    expect(id('Permanent Account Number Card'), 'PAN card');
    expect(id('1234 5678 9012'), 'Aadhaar card');
    expect(id('Driving Licence'), 'Driving licence');
    // A 16-digit bank card isn't an Aadhaar.
    expect(id('1234 5678 9012 3456'), 'ID card');
    // The number itself must never end up in the file name.
    expect(id('1234 5678 9012'), isNot(contains('1234')));
  });

  test('a normal page that mentions a passport is not named as one', () {
    expect(
        suggestScanName([
          line('Admission Form', 10, 50),
          line('Attach a copy of your passport', 100, 20),
        ]),
        'Admission Form');
  });
}
