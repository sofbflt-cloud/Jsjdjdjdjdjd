import 'package:flutter_test/flutter_test.dart';
import 'package:awan/features/quran_audio/data/quran_download_manager.dart';

void main() {
  group('Quran audio storage identity', () {
    test('storage keys are stable and unique by reciter and surah', () {
      final String first =
          QuranAudioDownloadManager.storageKey('reciter-a', 1);
      expect(first, QuranAudioDownloadManager.storageKey('reciter-a', 1));
      expect(first, isNot(QuranAudioDownloadManager.storageKey('reciter-b', 1)));
      expect(first, isNot(QuranAudioDownloadManager.storageKey('reciter-a', 2)));
      expect(first, hasLength(64));
    });
  });
}
