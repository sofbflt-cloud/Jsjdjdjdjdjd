import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xml/xml.dart';

enum ReligiousAudioCategory { podcast, hadith, stories, seerah }

class ReligiousAudioTrack {
  const ReligiousAudioTrack({
    required this.id,
    required this.collectionId,
    required this.title,
    required this.publisher,
    required this.creator,
    required this.description,
    required this.audioUrl,
    required this.sourceUrl,
    required this.publishedAt,
    required this.duration,
    required this.episodeNumber,
    required this.categories,
  });

  final String id;
  final String collectionId;
  final String title;
  final String publisher;
  final String creator;
  final String description;
  final String audioUrl;
  final String sourceUrl;
  final DateTime? publishedAt;
  final Duration? duration;
  final int? episodeNumber;
  final Set<ReligiousAudioCategory> categories;

  String get primaryCategory {
    if (categories.contains(ReligiousAudioCategory.seerah)) return 'seerah';
    if (categories.contains(ReligiousAudioCategory.hadith)) return 'hadith';
    if (categories.contains(ReligiousAudioCategory.stories)) return 'stories';
    return 'podcasts';
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'collectionId': collectionId,
        'title': title,
        'publisher': publisher,
        'creator': creator,
        'description': description,
        'audioUrl': audioUrl,
        'sourceUrl': sourceUrl,
        'publishedAt': publishedAt?.toUtc().toIso8601String(),
        'durationMs': duration?.inMilliseconds,
        'episodeNumber': episodeNumber,
        'categories': categories.map((ReligiousAudioCategory item) => item.name).toList(),
      };

  static ReligiousAudioTrack? fromJson(Map<String, dynamic> value) {
    final String audioUrl = (value['audioUrl'] ?? '').toString();
    if (!audioUrl.startsWith('https://')) return null;
    final String rawDate = (value['publishedAt'] ?? '').toString();
    final dynamic rawCategories = value['categories'];
    final Set<ReligiousAudioCategory> categories =
        <ReligiousAudioCategory>{};
    if (rawCategories is List) {
      for (final dynamic raw in rawCategories) {
        for (final ReligiousAudioCategory category
            in ReligiousAudioCategory.values) {
          if (raw.toString() == category.name) categories.add(category);
        }
      }
    }
    // Keep one canonical domain per item. Older caches may contain multiple
    // tags; normalizing them prevents duplicate storage keys and ensures
    // category-level pause/retry/storage controls address the same task.
    final ReligiousAudioCategory? canonicalCategory =
        categories.contains(ReligiousAudioCategory.seerah)
            ? ReligiousAudioCategory.seerah
            : categories.contains(ReligiousAudioCategory.hadith)
                ? ReligiousAudioCategory.hadith
                : categories.contains(ReligiousAudioCategory.stories)
                    ? ReligiousAudioCategory.stories
                    : categories.contains(ReligiousAudioCategory.podcast)
                        ? ReligiousAudioCategory.podcast
                        : null;
    categories
      ..clear()
      ..add(canonicalCategory ?? ReligiousAudioCategory.podcast);
    if (categories.isEmpty) {
      categories.add(ReligiousAudioCategory.podcast);
    }
    return ReligiousAudioTrack(
      id: (value['id'] ?? '').toString(),
      collectionId: (value['collectionId'] ?? '').toString(),
      title: (value['title'] ?? '').toString(),
      publisher: (value['publisher'] ?? '').toString(),
      creator: (value['creator'] ?? '').toString(),
      description: (value['description'] ?? '').toString(),
      audioUrl: audioUrl,
      sourceUrl: (value['sourceUrl'] ?? '').toString(),
      publishedAt: rawDate.isEmpty ? null : DateTime.tryParse(rawDate),
      duration: (value['durationMs'] as num?) == null
          ? null
          : Duration(milliseconds: (value['durationMs'] as num).toInt()),
      episodeNumber: (value['episodeNumber'] as num?)?.toInt(),
      categories: categories,
    );
  }
}

class ReligiousAudioCatalog {
  ReligiousAudioCatalog._();

  static final Dio _dio = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 18),
    receiveTimeout: const Duration(seconds: 25),
  ));
  static const String _cacheKey = 'religious_audio_catalog_v1';

  static const List<String> _feeds = <String>[
    // بودكاست المسلم — Arabic Islamic podcast.
    'https://anchor.fm/s/895cb7f8/podcast/rss',
    // سكن | بودكاست ميزان — Islamic family/lifestyle series.
    'https://anchor.fm/s/11aff21a0/podcast/rss',
    // قصص القرآن — علم ينتفع به (Spreaker RSS).
    'https://www.spreaker.com/show/5787010/episodes/feed',
    // السيرة النبوية — مصطفى حسني (RSS).
    'https://anchor.fm/s/ef0fe82c/podcast/rss',
    // الشيخ بدر المشاري — السيرة النبوية (RSS.com).
    'https://media.rss.com/prophetic-seerah-badr-mishary/feed.xml',
    // صحيح البخاري — Arabic hadith collection (RSS).
    'https://anchor.fm/s/56e3ce10/podcast/rss',
    // مختصر صحيح البخاري — Podcast Record (Simplecast RSS).
    'https://feeds.simplecast.com/CYPh14B4',
  ];

  static Future<List<ReligiousAudioTrack>> load() async {
    final SharedPreferences preferences =
        await SharedPreferences.getInstance();
    final List<ReligiousAudioTrack> cached =
        _decodeCache(preferences.getString(_cacheKey));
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
        final String collectionId =
            sha256.convert(utf8.encode(feedUrl)).toString().substring(0, 20);

        for (final XmlElement item in document.findAllElements('item')) {
          final String title = _childText(item, 'title');
          final String description = _childText(item, 'description') +
              ' ' + _childText(item, 'summary');
          final String? audioUrl = _enclosureUrl(item);
          if (title.isEmpty || audioUrl == null) continue;
          final DateTime? publishedAt =
              _parseDate(_childText(item, 'pubDate'));
          final String identity =
              sha256.convert(utf8.encode(audioUrl)).toString();
          final String creator = _childText(item, 'author').ifEmpty(
            _childText(item, 'creator').ifEmpty(publisher),
          );
          tracks.add(ReligiousAudioTrack(
            id: identity,
            collectionId: collectionId,
            title: title,
            publisher: publisher,
            creator: creator,
            description: _plainText(description),
            audioUrl: audioUrl,
            sourceUrl: feedUrl,
            publishedAt: publishedAt,
            duration: _parseDuration(_childText(item, 'duration')),
            episodeNumber: int.tryParse(_childText(item, 'episode')),
            categories: _classify(publisher + ' ' + title + ' ' + description),
          ));
        }
      } catch (_) {
        // Each feed is independent; an offline or malformed feed is skipped.
      }
    }

    final Map<String, ReligiousAudioTrack> unique =
        <String, ReligiousAudioTrack>{};
    for (final ReligiousAudioTrack track in tracks) {
      unique.putIfAbsent(track.audioUrl, () => track);
    }
    final List<ReligiousAudioTrack> result = unique.values.toList();
    if (result.isEmpty) {
      if (cached.isNotEmpty) return cached;
      throw const SocketException(
        'No religious audio feed returned playable episodes.',
      );
    }
    result.sort((ReligiousAudioTrack a, ReligiousAudioTrack b) {
      final int series = a.publisher.compareTo(b.publisher);
      if (series != 0) return series;
      final int aOrder = a.episodeNumber ?? 0;
      final int bOrder = b.episodeNumber ?? 0;
      if (aOrder > 0 && bOrder > 0) return aOrder.compareTo(bOrder);
      return (a.publishedAt ?? DateTime.fromMillisecondsSinceEpoch(0))
          .compareTo(b.publishedAt ?? DateTime.fromMillisecondsSinceEpoch(0));
    });
    await preferences.setString(
      _cacheKey,
      jsonEncode(result.map((ReligiousAudioTrack item) => item.toJson()).toList()),
    );
    return result;
  }

  static List<ReligiousAudioTrack> _decodeCache(String? raw) {
    if (raw == null || raw.isEmpty) return <ReligiousAudioTrack>[];
    try {
      final dynamic decoded = jsonDecode(raw);
      if (decoded is! List) return <ReligiousAudioTrack>[];
      return decoded
          .whereType<Map>()
          .map((Map item) => ReligiousAudioTrack.fromJson(
              Map<String, dynamic>.from(item)))
          .whereType<ReligiousAudioTrack>()
          .toList(growable: false);
    } catch (_) {
      return <ReligiousAudioTrack>[];
    }
  }

  static Set<ReligiousAudioCategory> _classify(String text) {
    final String value = text.toLowerCase();
    final Set<ReligiousAudioCategory> result =
        <ReligiousAudioCategory>{};
    const List<String> hadithTerms = <String>[
      'حديث', 'أحاديث', 'الحديث', 'البخاري', 'مسلم', 'الترمذي',
      'سنن أبي داود', 'السنة النبوية', 'hadith', 'sahih', 'sunnah',
    ];
    const List<String> seerahTerms = <String>[
      'السيرة النبوية', 'سيرة الرسول', 'سيرة المصطفى',
      'السيرة', 'seerah', 'sira', 'prophet biography',
    ];
    const List<String> storyTerms = <String>[
      'قصة', 'قصص', 'الأنبياء', 'الصحابة', 'غزوة', 'حكاية',
      'story', 'stories', 'prophet stories', 'قصص القرآن',
    ];
    if (seerahTerms.any(value.contains)) {
      result.add(ReligiousAudioCategory.seerah);
    } else if (hadithTerms.any(value.contains)) {
      result.add(ReligiousAudioCategory.hadith);
    } else if (storyTerms.any(value.contains)) {
      result.add(ReligiousAudioCategory.stories);
    } else {
      result.add(ReligiousAudioCategory.podcast);
    }
    return result;
  }

  static Duration? _parseDuration(String value) {
    if (value.trim().isEmpty) return null;
    final List<int> parts = value.trim().split(':')
        .map((String part) => int.tryParse(part) ?? -1)
        .toList(growable: false);
    if (parts.isEmpty || parts.any((int part) => part < 0)) return null;
    if (parts.length == 3) {
      return Duration(hours: parts[0], minutes: parts[1], seconds: parts[2]);
    }
    if (parts.length == 2) {
      return Duration(minutes: parts[0], seconds: parts[1]);
    }
    if (parts.length == 1) return Duration(seconds: parts[0]);
    return null;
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
        if (url != null && url.startsWith('https://')) return url;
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
