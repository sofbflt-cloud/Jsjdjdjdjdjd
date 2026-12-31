import 'package:flutter_test/flutter_test.dart';
import 'package:awan/features/religious_audio/data/religious_audio_catalog.dart';

void main() {
  group('Religious audio catalogue cache', () {
    ReligiousAudioTrack track(List<String> categories) {
      return ReligiousAudioTrack.fromJson(<String, dynamic>{
        'id': 'episode-1',
        'collectionId': 'series-1',
        'title': 'حلقة تجريبية',
        'publisher': 'سلسلة تجريبية',
        'creator': 'الراوي',
        'description': '',
        'audioUrl': 'https://example.org/audio.mp3',
        'sourceUrl': 'https://example.org/feed.xml',
        'categories': categories,
      })!;
    }

    test('restores seerah without incorrectly adding podcast category', () {
      final ReligiousAudioTrack restored = track(<String>['seerah']);
      expect(restored.categories, contains(ReligiousAudioCategory.seerah));
      expect(
        restored.categories,
        isNot(contains(ReligiousAudioCategory.podcast)),
      );
      expect(restored.primaryCategory, 'seerah');
    });

    test('removes the legacy implicit podcast tag from seerah cache records', () {
      final ReligiousAudioTrack restored =
          track(<String>['podcast', 'seerah']);
      expect(restored.primaryCategory, 'seerah');
      expect(restored.categories, isNot(contains(ReligiousAudioCategory.podcast)));
    });

    test('restores hadith and stories as their own domains', () {
      expect(track(<String>['hadith']).primaryCategory, 'hadith');
      expect(track(<String>['stories']).primaryCategory, 'stories');
    });

    test('normalizes ambiguous legacy tags to one canonical domain', () {
      final ReligiousAudioTrack restored =
          track(<String>['hadith', 'stories', 'podcast']);
      expect(restored.primaryCategory, 'hadith');
      expect(
        restored.categories,
        <ReligiousAudioCategory>{ReligiousAudioCategory.hadith},
      );
    });

    test('uses podcast only when a cached item has no category metadata', () {
      final ReligiousAudioTrack restored = track(const <String>[]);
      expect(
        restored.categories,
        <ReligiousAudioCategory>{ReligiousAudioCategory.podcast},
      );
      expect(restored.primaryCategory, 'podcasts');
    });
  });
}
