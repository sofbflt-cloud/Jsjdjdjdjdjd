import 'package:flutter_test/flutter_test.dart';
import 'package:awan/features/quran_audio/data/quran_audio_catalog.dart';

void main() {
  group('QuranReciter audio catalogue', () {
    test('exposes three independent reciter sources', () {
      expect(QuranReciter.all, hasLength(3));
      expect(
        QuranReciter.all.map((QuranReciter reciter) => reciter.id).toSet(),
        hasLength(3),
      );
    });

    test('maps each of the 114 surahs to numbered HTTPS MP3 sources', () {
      for (final QuranReciter reciter in QuranReciter.all) {
        for (int surah = 1; surah <= 114; surah++) {
          final List<String> urls = reciter.audioUrlsForSurah(surah);
          expect(urls, isNotEmpty);
          expect(Uri.parse(urls.first).scheme, 'https');
          final String number = surah.toString().padLeft(3, '0');
          expect(urls.first.endsWith(number + '.mp3'), isTrue);
        }
      }
    });

    test('rejects surah numbers outside the 1..114 range', () {
      for (final QuranReciter reciter in QuranReciter.all) {
        expect(() => reciter.audioUrlsForSurah(0), throwsA(isA<RangeError>()));
        expect(() => reciter.audioUrlsForSurah(115), throwsA(isA<RangeError>()));
      }
    });
  });
}
