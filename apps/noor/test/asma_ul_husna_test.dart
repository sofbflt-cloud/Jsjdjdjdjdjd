import 'package:flutter_test/flutter_test.dart';
import 'package:awan/features/asma_ul_husna/data/allah_names.dart';

void main() {
  group('Asma ul Husna catalog', () {
    test('contains the complete 1–99 learning enumeration', () {
      expect(kAllahNames, hasLength(99));
      expect(
        kAllahNames.map((AllahName name) => name.number).toSet(),
        hasLength(99),
      );
      expect(
        kAllahNames.map((AllahName name) => name.number).toList(),
        List<int>.generate(99, (int index) => index + 1),
      );
    });

    test('every entry has Arabic text, transliteration and meanings', () {
      for (final AllahName name in kAllahNames) {
        expect(name.arabic.trim(), isNotEmpty);
        expect(name.transliteration.trim(), isNotEmpty);
        expect(name.meaningAr.trim(), isNotEmpty);
        expect(name.meaningEn.trim(), isNotEmpty);
      }
    });
  });
}
