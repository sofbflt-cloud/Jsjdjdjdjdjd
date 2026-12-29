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
    expect(WarshMushafReaderScreen.printedPageForSurah(114), 559);
    expect(WarshMushafReaderScreen.pdfPageForSurah(114), 562);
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
      final Uint8List header = bytes.buffer.asUint8List(
        bytes.offsetInBytes,
        bytes.lengthInBytes,
      );
      expect(header[0], 0xFF, reason: page);
      expect(header[1], 0xD8, reason: page);
      expect(header[2], 0xFF, reason: page);
    }
  });
}
