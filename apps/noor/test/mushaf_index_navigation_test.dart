import 'package:flutter_test/flutter_test.dart';

import 'package:awan/features/quran_tafseer/domain/entities/quran_entities.dart';

void main() {
  final MushafIndex index = MushafIndex(
    totalPages: 4,
    bySurah: <int, List<AyahPosition>>{
      1: <AyahPosition>[
        const AyahPosition(page: 1, juz: 1, hizb: 1),
        const AyahPosition(page: 1, juz: 1, hizb: 2),
        const AyahPosition(page: 2, juz: 2, hizb: 3),
      ],
      2: <AyahPosition>[
        const AyahPosition(page: 3, juz: 2, hizb: 4),
        const AyahPosition(page: 4, juz: 3, hizb: 5),
      ],
    },
  );

  group('Mushaf index navigation', () {
    test('finds the first ayah of each juz across surahs', () {
      expect(index.firstRefOfJuz(1), const AyahRef(1, 1));
      expect(index.firstRefOfJuz(2), const AyahRef(1, 3));
      expect(index.firstRefOfJuz(3), const AyahRef(2, 2));
    });

    test('finds the first ayah of each hizb', () {
      expect(index.firstRefOfHizb(1), const AyahRef(1, 1));
      expect(index.firstRefOfHizb(2), const AyahRef(1, 2));
      expect(index.firstRefOfHizb(4), const AyahRef(2, 1));
    });

    test('page index starts at the first ayah of a page', () {
      expect(index.firstRefOfPage(1), const AyahRef(1, 1));
      expect(index.firstRefOfPage(2), const AyahRef(1, 3));
      expect(index.firstRefOfPage(3), const AyahRef(2, 1));
      expect(index.pageCount, 4);
    });

    test('out-of-range or missing index entries return null', () {
      expect(index.firstRefOfJuz(30), isNull);
      expect(index.firstRefOfHizb(60), isNull);
      expect(index.firstRefOfPage(5), isNull);
      expect(MushafIndex.empty.firstRefOfJuz(1), isNull);
      expect(MushafIndex.empty.firstRefOfHizb(1), isNull);
    });
  });
}
