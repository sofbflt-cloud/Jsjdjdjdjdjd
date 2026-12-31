import 'package:flutter_test/flutter_test.dart';

import 'package:awan/features/religious_audio/data/religious_audio_catalog.dart';

void main() {
  ReligiousAudioTrack cachedTrack(List<String> categories) {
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

  const ReligiousAudioFeedSource storiesSource = ReligiousAudioFeedSource(
    id: 'stories-fixture',
    url: 'https://example.org/stories/feed.xml',
    category: ReligiousAudioCategory.stories,
  );

  const ReligiousAudioFeedSource hadithSource = ReligiousAudioFeedSource(
    id: 'hadith-fixture',
    url: 'https://example.org/hadith/feed.json',
    category: ReligiousAudioCategory.hadith,
    format: ReligiousAudioFeedFormat.jsonFeed,
  );

  group('Religious audio catalogue cache', () {
    test('restores seerah without incorrectly adding podcast category', () {
      final ReligiousAudioTrack restored = cachedTrack(<String>['seerah']);
      expect(restored.categories, contains(ReligiousAudioCategory.seerah));
      expect(
        restored.categories,
        isNot(contains(ReligiousAudioCategory.podcast)),
      );
      expect(restored.primaryCategory, 'seerah');
    });

    test('removes the legacy implicit podcast tag from seerah cache records', () {
      final ReligiousAudioTrack restored =
          cachedTrack(<String>['podcast', 'seerah']);
      expect(restored.primaryCategory, 'seerah');
      expect(
        restored.categories,
        isNot(contains(ReligiousAudioCategory.podcast)),
      );
    });

    test('restores hadith and stories as their own domains', () {
      expect(cachedTrack(<String>['hadith']).primaryCategory, 'hadith');
      expect(cachedTrack(<String>['stories']).primaryCategory, 'stories');
    });

    test('normalizes ambiguous legacy tags to one canonical domain', () {
      final ReligiousAudioTrack restored =
          cachedTrack(<String>['hadith', 'stories', 'podcast']);
      expect(restored.primaryCategory, 'hadith');
      expect(
        restored.categories,
        <ReligiousAudioCategory>{ReligiousAudioCategory.hadith},
      );
    });

    test('uses podcast only when a cached item has no category metadata', () {
      final ReligiousAudioTrack restored = cachedTrack(const <String>[]);
      expect(
        restored.categories,
        <ReligiousAudioCategory>{ReligiousAudioCategory.podcast},
      );
      expect(restored.primaryCategory, 'podcasts');
    });
  });

  group('multi-format source parsing', () {
    test('parses RSS enclosure audio and uses source category fallback', () {
      const String rss = '''
        <rss version="2.0"><channel>
          <title>سلسلة القصص</title>
          <item>
            <title>حلقة نوح عليه السلام</title>
            <description>قصة من قصص الأنبياء</description>
            <enclosure url="https://cdn.example.org/noah.mp3" type="audio/mpeg"/>
            <pubDate>Wed, 02 Oct 2024 10:00:00 GMT</pubDate>
            <itunes:duration xmlns:itunes="http://www.itunes.com/dtds/podcast-1.0.dtd">12:34</itunes:duration>
          </item>
        </channel></rss>
      ''';
      final List<ReligiousAudioTrack> items =
          ReligiousAudioCatalog.parseFeedPayload(rss, storiesSource);
      expect(items, hasLength(1));
      expect(items.single.title, 'حلقة نوح عليه السلام');
      expect(items.single.duration, const Duration(minutes: 12, seconds: 34));
      expect(items.single.primaryCategory, 'stories');
      expect(items.single.sourceId, storiesSource.id);
    });

    test('parses Atom rel=enclosure and creator metadata', () {
      const String atom = '''
        <feed xmlns="http://www.w3.org/2005/Atom">
          <title>السيرة النبوية</title>
          <entry>
            <title>الهجرة النبوية</title>
            <summary>أحداث الهجرة</summary>
            <author><name>الراوي</name></author>
            <published>2025-01-02T10:00:00Z</published>
            <link rel="enclosure" type="audio/mpeg" href="https://cdn.example.org/hijra.mp3"/>
          </entry>
        </feed>
      ''';
      const ReligiousAudioFeedSource seerahSource = ReligiousAudioFeedSource(
        id: 'seerah-fixture',
        url: 'https://example.org/seerah/atom.xml',
        category: ReligiousAudioCategory.seerah,
      );
      final List<ReligiousAudioTrack> items =
          ReligiousAudioCatalog.parseFeedPayload(atom, seerahSource);
      expect(items, hasLength(1));
      expect(items.single.creator, 'الراوي');
      expect(items.single.primaryCategory, 'seerah');
    });

    test('parses JSON Feed attachments and API-style REST episode objects', () {
      const String jsonFeed = '''
        {
          "version": "https://jsonfeed.org/version/1.1",
          "title": "حديث",
          "items": [{
            "id": "hadith-1",
            "title": "الحديث الأول",
            "content_text": "من صحيح البخاري",
            "date_published": "2026-01-01T10:00:00Z",
            "attachments": [{
              "url": "https://cdn.example.org/hadith.mp3",
              "mime_type": "audio/mpeg"
            }]
          }]
        }
      ''';
      final List<ReligiousAudioTrack> feedItems =
          ReligiousAudioCatalog.parseFeedPayload(jsonFeed, hadithSource);
      expect(feedItems, hasLength(1));
      expect(feedItems.single.id, 'hadith-1');
      expect(feedItems.single.primaryCategory, 'hadith');

      const String restJson = '''
        {
          "data": [{
            "id": "rest-1",
            "title": "درس صوتي",
            "audio_url": "https://cdn.example.org/rest.mp3",
            "duration_in_seconds": 180
          }]
        }
      ''';
      final List<ReligiousAudioTrack> apiItems =
          ReligiousAudioCatalog.parseFeedPayload(
        restJson,
        const ReligiousAudioFeedSource(
          id: 'rest-source',
          url: 'https://api.example.org/v1/episodes',
          category: ReligiousAudioCategory.podcast,
          format: ReligiousAudioFeedFormat.restJson,
        ),
      );
      expect(apiItems, hasLength(1));
      expect(apiItems.single.duration, const Duration(minutes: 3));
    });

    test('rejects non-HTTPS audio URLs and entries without a title', () {
      const String payload = '''
        {
          "items": [
            {"title": "غير آمن", "audio_url": "http://example.org/audio.mp3"},
            {"audio_url": "https://example.org/no-title.mp3"}
          ]
        }
      ''';
      expect(
        ReligiousAudioCatalog.parseFeedPayload(
          payload,
          const ReligiousAudioFeedSource(
            id: 'invalid',
            url: 'https://example.org/feed.json',
            category: ReligiousAudioCategory.podcast,
          ),
        ),
        isEmpty,
      );
    });
  });
}
