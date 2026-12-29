import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:awan/features/quran_tafseer/presentation/screens/warsh_mushaf_reader_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Warsh index maps all 114 surahs into the printed page range', () {
    expect(WarshMushafReaderScreen.surahStartPageCount, 114);
    for (int surah = 1; surah <= 114; surah++) {
      final int printedPage =
          WarshMushafReaderScreen.printedPageForSurah(surah);
      final int pdfPage = WarshMushafReaderScreen.pdfPageForSurah(surah);
      expect(printedPage, inInclusiveRange(1, 559));
      expect(pdfPage, printedPage + 3);
    }
    expect(WarshMushafReaderScreen.printedPageForSurah(1), 1);
    expect(WarshMushafReaderScreen.printedPageForSurah(3), 43);
    expect(WarshMushafReaderScreen.printedPageForSurah(19), 266);
    expect(WarshMushafReaderScreen.printedPageForSurah(29), 356);
    expect(WarshMushafReaderScreen.printedPageForSurah(56), 487);
    expect(WarshMushafReaderScreen.printedPageForSurah(57), 491);
    expect(WarshMushafReaderScreen.printedPageForSurah(83), 541);
    expect(WarshMushafReaderScreen.printedPageForSurah(84), 543);
    expect(WarshMushafReaderScreen.printedPageForSurah(86), 545);
    expect(WarshMushafReaderScreen.printedPageForSurah(114), 559);
    expect(WarshMushafReaderScreen.pdfPageForSurah(114), 562);
  });

  test('Warsh juz index maps all 30 juz to the printed edition pages', () {
    // Page numbers read visually from the printed juz headers in this edition.
    const List<int> expected = <int>[
      3, 22, 39, 56, 73, 88, 108, 121, 143, 158,
      177, 195, 213, 231, 249, 263, 273, 301, 326, 345,
      359, 382, 401, 415, 438, 452, 477, 497, 512, 533,
    ];
    expect(WarshMushafReaderScreen.juzStartPageCount, 30);
    for (int juz = 1; juz <= 30; juz++) {
      expect(WarshMushafReaderScreen.printedPageForJuz(juz), expected[juz - 1]);
      expect(WarshMushafReaderScreen.pdfPageForJuz(juz), expected[juz - 1] + 3);
    }
    expect(() => WarshMushafReaderScreen.printedPageForJuz(31), throwsRangeError);
  });

  test('build contains the complete verified 576-page image set', () async {
    final Map<String, dynamic> manifest = jsonDecode(
      await rootBundle.loadString('assets/warsh_mushaf/manifest.json'),
    ) as Map<String, dynamic>;
    expect(manifest['pdf_pages'], 576);
    expect(manifest['image_pages'], 576);
    expect(manifest['source_sha256'],
        '659cc4454e56b05aadc83dc2ca512c073d80ffad376071bcc7b1ff9aa59bff50');
    expect(
      (manifest['page_numbering'] as Map<String, dynamic>)['quran_pdf_pages'],
      <int>[4, 562],
    );

    for (final String page in <String>[
      'page_001.jpg',
      'page_002.jpg',
      'page_288.jpg',
      'page_576.jpg',
    ]) {
      final ByteData bytes =
          await rootBundle.load('assets/warsh_mushaf/$page');
      expect(bytes.lengthInBytes, greaterThan(1000), reason: page);
      final List<int> header = bytes.buffer.asUint8List(
        bytes.offsetInBytes,
        bytes.lengthInBytes,
      );
      expect(header[0], 0xFF, reason: page);
      expect(header[1], 0xD8, reason: page);
      expect(header[2], 0xFF, reason: page);
    }
  });
}
