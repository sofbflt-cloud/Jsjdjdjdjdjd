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

    test('unified item keys include domain, collection and item identity', () {
      final String podcast = QuranAudioDownloadManager.storageKeyFor(
        'podcasts', 'series-a', 'episode-1',
      );
      expect(podcast, hasLength(64));
      expect(podcast, QuranAudioDownloadManager.storageKeyFor(
        'podcasts', 'series-a', 'episode-1',
      ));
      expect(podcast, isNot(QuranAudioDownloadManager.storageKeyFor(
        'hadith', 'series-a', 'episode-1',
      )));
      expect(podcast, isNot(QuranAudioDownloadManager.storageKeyFor(
        'podcasts', 'series-b', 'episode-1',
      )));
      expect(podcast, isNot(QuranAudioDownloadManager.storageKeyFor(
        'podcasts', 'series-a', 'episode-2',
      )));
    });

    test('accepts each supported offline audio domain', () {
      for (final String domain in <String>[
        'quran', 'podcasts', 'hadith', 'stories', 'seerah',
      ]) {
        expect(
          QuranAudioDownloadManager.storageKeyFor(
            domain, 'collection-1', domain == 'quran' ? '1' : 'item-1',
          ),
          hasLength(64),
        );
      }
    });

    test('rejects an unsupported audio domain during manifest restoration', () {
      final AudioDownloadItem? restored = AudioDownloadItem.fromJson(
        <String, dynamic>{
          'domain': 'unknown',
          'collectionId': 'series-1',
          'itemId': 'episode-1',
          'title': 'عنوان',
          'creator': 'الراوي',
          'streamUrls': <String>['https://example.org/audio.mp3'],
        },
      );
      expect(restored, isNull);
      expect(
        () => QuranAudioDownloadManager.storageKeyFor(
          'unknown', 'series-1', 'episode-1',
        ),
        throwsArgumentError,
      );
    });

    test('rejects invalid Quran item ids before deriving storage keys', () {
      expect(
        () => QuranAudioDownloadManager.storageKeyFor(
          'quran', 'reciter-a', '115',
        ),
        throwsRangeError,
      );
    });

    test('all five audio domains have stable isolated storage keys', () {
      const Set<String> expected = <String>{
        'quran', 'podcasts', 'hadith', 'stories', 'seerah',
      };
      expect(AudioDownloadItem.supportedDomains, expected);
      final Set<String> keys = expected
          .map((String domain) =>
              QuranAudioDownloadManager.storageKeyFor(
                domain,
                'collection-1',
                domain == 'quran' ? '1' : 'item-1',
              ))
          .toSet();
      expect(keys, hasLength(5));
      expect(
        () => QuranAudioDownloadManager.storageKeyFor(
          'unknown', 'collection-1', 'item-1',
        ),
        throwsArgumentError,
      );
    });

    test('normalized religious audio item round-trips its metadata', () {
      final AudioDownloadItem item = AudioDownloadItem(
        domain: 'seerah',
        collectionId: 'series-1',
        itemId: 'episode-12',
        title: 'السيرة النبوية',
        creator: 'الشيخ',
        streamUrls: const <String>['https://example.org/audio.mp3'],
        category: 'seerah',
        durationMs: 420000,
        sortOrder: 12,
        publishedAt: DateTime.utc(2025, 1, 1),
      );
      final AudioDownloadItem? restored =
          AudioDownloadItem.fromJson(item.toJson());
      expect(restored?.domain, 'seerah');
      expect(restored?.collectionId, 'series-1');
      expect(restored?.itemId, 'episode-12');
      expect(restored?.durationMs, 420000);
      expect(restored?.sortOrder, 12);
      expect(restored?.streamUrls.single, item.streamUrls.single);
    });
  });
}
