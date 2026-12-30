import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:xml/xml.dart';

enum ReligiousAudioCategory { podcast, hadith, stories }

class ReligiousAudioTrack {
  const ReligiousAudioTrack({
    required this.id,
    required this.title,
    required this.publisher,
    required this.description,
    required this.audioUrl,
    required this.sourceUrl,
    required this.publishedAt,
    required this.categories,
  });

  final String id;
  final String title;
  final String publisher;
  final String description;
  final String audioUrl;
  final String sourceUrl;
  final DateTime? publishedAt;
  final Set<ReligiousAudioCategory> categories;
}

class ReligiousAudioCatalog {
  ReligiousAudioCatalog._();

  static final Dio _dio = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 18),
    receiveTimeout: const Duration(seconds: 25),
  ));

  static const List<String> _feeds = <String>[
    // قصص الأنبياء — Podcast Record (Simplecast RSS).
    'https://feeds.simplecast.com/_1G3PqYA',
    // قصص القرآن — علم ينتفع به (Spreaker RSS).
    'https://www.spreaker.com/show/5787010/episodes/feed',
    // السيرة النبوية — مصطفى حسني (RSS).
    'https://anchor.fm/s/ef0fe82c/podcast/rss',
    // Hadith4 — Hadith Islamic audio platform (RSS).
    'https://anchor.fm/s/e968f954/podcast/rss',
    // القرآن الكريم-حديث — Hadith Islamic audio platform (RSS).
    'https://anchor.fm/s/11080c24c/podcast/rss',
  ];

  static Future<List<ReligiousAudioTrack>> load() async {
    final List<ReligiousAudioTrack> tracks = <ReligiousAudioTrack>[];
    for (final String feedUrl in _feeds) {
      try {
        final Response<String> response = await _dio.get<String>(
          feedUrl,
          options: Options(responseType: ResponseType.plain),
        );
        final String xml = response.data ?? '';
        if (xml.isEmpty) continue;
        final XmlDocument document = XmlDocument.parse(xml);
        final Iterable<XmlElement> channels = document.findAllElements('channel');
        final XmlElement? channel = channels.isEmpty ? null : channels.first;
        final String publisher = channel == null
            ? Uri.parse(feedUrl).host
            : _childText(channel, 'title').ifEmpty(Uri.parse(feedUrl).host);

        for (final XmlElement item in document.findAllElements('item')) {
          final String title = _childText(item, 'title');
          final String description = _childText(item, 'description') +
              ' ' + _childText(item, 'summary');
          final String? audioUrl = _enclosureUrl(item);
          if (title.isEmpty || audioUrl == null) continue;
          final DateTime? publishedAt = _parseDate(_childText(item, 'pubDate'));
          final String identity =
              sha256.convert(utf8.encode(audioUrl)).toString();
          tracks.add(ReligiousAudioTrack(
            id: identity,
            title: title,
            publisher: publisher,
            description: _plainText(description),
            audioUrl: audioUrl,
            sourceUrl: feedUrl,
            publishedAt: publishedAt,
            categories: _classify(publisher + ' ' + title + ' ' + description),
          ));
        }
      } catch (_) {
        // Feeds are independent: a failing publisher does not hide the others.
      }
    }
    final Map<String, ReligiousAudioTrack> unique =
        <String, ReligiousAudioTrack>{};
    for (final ReligiousAudioTrack track in tracks) {
      unique.putIfAbsent(track.audioUrl, () => track);
    }
    final List<ReligiousAudioTrack> result = unique.values.toList();
    if (result.isEmpty) {
      throw const SocketException('No religious audio feed returned playable episodes.');
    }
    result.sort((ReligiousAudioTrack a, ReligiousAudioTrack b) {
      return (b.publishedAt ?? DateTime.fromMillisecondsSinceEpoch(0))
          .compareTo(a.publishedAt ?? DateTime.fromMillisecondsSinceEpoch(0));
    });
    return result;
  }

  static Set<ReligiousAudioCategory> _classify(String text) {
    final String value = text.toLowerCase();
    final Set<ReligiousAudioCategory> result = <ReligiousAudioCategory>{
      ReligiousAudioCategory.podcast,
    };
    const List<String> hadithTerms = <String>[
      'حديث', 'أحاديث', 'الحديث', 'البخاري', 'مسلم', 'الترمذي',
      'سنن أبي داود', 'السنة النبوية', 'hadith', 'sahih', 'sunnah',
    ];
    const List<String> storyTerms = <String>[
      'قصة', 'قصص', 'السيرة', 'النبي', 'الأنبياء', 'الصحابة',
      'غزوة', 'حكاية', 'story', 'stories', 'seerah', 'prophet',
    ];
    if (hadithTerms.any(value.contains)) result.add(ReligiousAudioCategory.hadith);
    if (storyTerms.any(value.contains)) result.add(ReligiousAudioCategory.stories);
    return result;
  }

  static String _childText(XmlElement element, String localName) {
    for (final XmlElement child in element.childElements) {
      if (child.name.local == localName) return child.innerText.trim();
    }
    return '';
  }

  static String? _enclosureUrl(XmlElement item) {
    for (final XmlElement child in item.childElements) {
      if (child.name.local == 'enclosure' || child.name.local == 'content') {
        final String? url = child.getAttribute('url');
        if (url != null && url.startsWith('http')) return url;
      }
    }
    return null;
  }

  static DateTime? _parseDate(String value) {
    if (value.isEmpty) return null;
    try {
      return DateTime.parse(value).toLocal();
    } catch (_) {
      try {
        return HttpDate.parse(value).toLocal();
      } catch (_) {
        return null;
      }
    }
  }

  static String _plainText(String value) {
    return value
        .replaceAll(RegExp(r'<[^>]*>'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }
}

extension _NonEmptyString on String {
  String ifEmpty(String fallback) => isEmpty ? fallback : this;
}
