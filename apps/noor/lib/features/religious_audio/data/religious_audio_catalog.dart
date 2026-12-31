import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xml/xml.dart';

enum ReligiousAudioCategory { podcast, hadith, stories, seerah }

enum ReligiousAudioFeedFormat { auto, rss, atom, jsonFeed, restJson }

class ReligiousAudioFeedSource {
  const ReligiousAudioFeedSource({
    required this.id,
    required this.url,
    required this.category,
    this.language = 'ar',
    this.format = ReligiousAudioFeedFormat.auto,
  });

  final String id;
  final String url;
  final ReligiousAudioCategory category;
  final String language;
  final ReligiousAudioFeedFormat format;
}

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
    this.sourceId = '',
    this.language = 'ar',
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
  final String sourceId;
  final String language;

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
        'sourceId': sourceId,
        'language': language,
      };

  static ReligiousAudioTrack? fromJson(Map<String, dynamic> value) {
    final String audioUrl = (value['audioUrl'] ?? '').toString();
    final String title = (value['title'] ?? '').toString().trim();
    if (!_isSecureAudioUrl(audioUrl) || title.isEmpty) return null;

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

    // Old cache records sometimes stored several overlapping tags. Keep one
    // stable storage domain so pause/retry/delete always address the same key.
    final ReligiousAudioCategory canonicalCategory =
        categories.contains(ReligiousAudioCategory.seerah)
            ? ReligiousAudioCategory.seerah
            : categories.contains(ReligiousAudioCategory.hadith)
                ? ReligiousAudioCategory.hadith
                : categories.contains(ReligiousAudioCategory.stories)
                    ? ReligiousAudioCategory.stories
                    : ReligiousAudioCategory.podcast;
    categories
      ..clear()
      ..add(canonicalCategory);

    return ReligiousAudioTrack(
      id: (value['id'] ?? '').toString(),
      collectionId: (value['collectionId'] ?? '').toString(),
      title: title,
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
      sourceId: (value['sourceId'] ?? '').toString(),
      language: (value['language'] ?? 'ar').toString(),
    );
  }
}

class ReligiousAudioCatalog {
  ReligiousAudioCatalog._();

  static final Dio _dio = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 8),
    receiveTimeout: const Duration(seconds: 14),
    sendTimeout: const Duration(seconds: 8),
    followRedirects: true,
    maxRedirects: 4,
    headers: const <String, String>{
      'Accept': 'application/feed+json, application/json, application/rss+xml, application/atom+xml, application/xml, text/xml, */*',
    },
  ));

  static const String _cacheKey = 'religious_audio_catalog_v2';
  static const String _legacyCacheKey = 'religious_audio_catalog_v1';
  static const Duration _cacheLifetime = Duration(hours: 12);
  static Future<List<ReligiousAudioTrack>>? _refreshing;
  static List<ReligiousAudioTrack> _memoryCache = <ReligiousAudioTrack>[];
  static DateTime? _memoryCacheAt;

  /// All endpoints are public publisher RSS/JSON feeds. The parser accepts
  /// RSS 2.0, Atom, JSON Feed and common REST JSON episode envelopes.
  static const List<ReligiousAudioFeedSource> sources =
      <ReligiousAudioFeedSource>[
    ReligiousAudioFeedSource(
      id: 'muslim-podcast',
      url: 'https://anchor.fm/s/895cb7f8/podcast/rss',
      category: ReligiousAudioCategory.podcast,
    ),
    ReligiousAudioFeedSource(
      id: 'mizan-family',
      url: 'https://anchor.fm/s/11aff21a0/podcast/rss',
      category: ReligiousAudioCategory.podcast,
    ),
    // Spreaker public REST API (JSON) mirrors the RSS show catalogue.
    ReligiousAudioFeedSource(
      id: 'quran-stories-spreaker-api',
      url: 'https://api.spreaker.com/v2/shows/5787010/episodes?limit=100',
      category: ReligiousAudioCategory.stories,
      format: ReligiousAudioFeedFormat.restJson,
    ),
    ReligiousAudioFeedSource(
      id: 'quran-stories-spreaker',
      url: 'https://www.spreaker.com/show/5787010/episodes/feed',
      category: ReligiousAudioCategory.stories,
    ),
    ReligiousAudioFeedSource(
      id: 'prophetic-stories-podcast-record',
      url: 'https://feeds.simplecast.com/_1G3PqYA',
      category: ReligiousAudioCategory.stories,
    ),
    ReligiousAudioFeedSource(
      id: 'seerah-mostafa-hosny',
      url: 'https://anchor.fm/s/ef0fe82c/podcast/rss',
      category: ReligiousAudioCategory.seerah,
    ),
    ReligiousAudioFeedSource(
      id: 'seerah-badr-mishary',
      url: 'https://media.rss.com/prophetic-seerah-badr-mishary/feed.xml',
      category: ReligiousAudioCategory.seerah,
    ),
    ReligiousAudioFeedSource(
      id: 'seerah-ayman-hossam',
      url: 'https://anchor.fm/s/10c8f2d2c/podcast/rss',
      category: ReligiousAudioCategory.seerah,
    ),
    ReligiousAudioFeedSource(
      id: 'seerah-yasir-qadhi',
      url: 'https://anchor.fm/s/1789206c/podcast/rss',
      category: ReligiousAudioCategory.seerah,
      language: 'en',
    ),
    ReligiousAudioFeedSource(
      id: 'sahih-bukhari-audio',
      url: 'https://anchor.fm/s/56e3ce10/podcast/rss',
      category: ReligiousAudioCategory.hadith,
    ),
    ReligiousAudioFeedSource(
      id: 'mukhtasar-sahih-bukhari',
      url: 'https://feeds.simplecast.com/CYPh14B4',
      category: ReligiousAudioCategory.hadith,
    ),
    ReligiousAudioFeedSource(
      id: 'bukhari-tawheed-uthaymeen',
      url: 'https://anchor.fm/s/119d7f2d4/podcast/rss',
      category: ReligiousAudioCategory.hadith,
    ),
    ReligiousAudioFeedSource(
      id: 'bukhari-faith-uthaymeen',
      url: 'https://anchor.fm/s/119d7d394/podcast/rss',
      category: ReligiousAudioCategory.hadith,
    ),
  ];

  /// Returns disk/memory cache immediately when present, then refreshes stale
  /// data in the background. The screen can explicitly force a visible refresh.
  static Future<List<ReligiousAudioTrack>> load({
    bool forceRefresh = false,
  }) async {
    final SharedPreferences preferences =
        await SharedPreferences.getInstance();

    if (!forceRefresh &&
        _memoryCache.isNotEmpty &&
        _memoryCacheAt != null &&
        DateTime.now().difference(_memoryCacheAt!) < _cacheLifetime) {
      return List<ReligiousAudioTrack>.unmodifiable(_memoryCache);
    }

    final _CatalogCache cache = _readCache(preferences);
    if (!forceRefresh && cache.items.isNotEmpty) {
      _memoryCache = cache.items;
      _memoryCacheAt = cache.savedAt;
      if (cache.savedAt == null ||
          DateTime.now().difference(cache.savedAt!) >= _cacheLifetime) {
        unawaited(_refreshInBackground(preferences, cache.items));
      }
      return List<ReligiousAudioTrack>.unmodifiable(cache.items);
    }

    return _refresh(preferences, cache.items);
  }

  static Future<List<ReligiousAudioTrack>> refresh() =>
      load(forceRefresh: true);

  static Future<void> _refreshInBackground(
    SharedPreferences preferences,
    List<ReligiousAudioTrack> fallback,
  ) async {
    try {
      await _refresh(preferences, fallback);
    } catch (_) {
      // Cached episodes remain playable when a feed is offline or malformed.
    }
  }

  static Future<List<ReligiousAudioTrack>> _refresh(
    SharedPreferences preferences,
    List<ReligiousAudioTrack> fallback,
  ) {
    final Future<List<ReligiousAudioTrack>>? current = _refreshing;
    if (current != null) return current;

    final Future<List<ReligiousAudioTrack>> operation =
        _loadFromSources(preferences, fallback);
    _refreshing = operation;
    return operation.whenComplete(() {
      if (identical(_refreshing, operation)) _refreshing = null;
    });
  }

  static Future<List<ReligiousAudioTrack>> _loadFromSources(
    SharedPreferences preferences,
    List<ReligiousAudioTrack> fallback,
  ) async {
    final List<_FeedResult> results = await Future.wait<_FeedResult>(
      sources.map(_loadSource),
      eagerError: false,
    );

    final Map<String, ReligiousAudioTrack> merged =
        <String, ReligiousAudioTrack>{};
    final Set<String> successfulSources = <String>{};

    for (final _FeedResult result in results) {
      if (result.success) {
        successfulSources.add(result.source.id);
        for (final ReligiousAudioTrack track in result.tracks) {
          merged.putIfAbsent(track.audioUrl, () => track);
        }
      }
    }

    // A failed feed must not erase its last known episodes. Successful feeds
    // replace only their own cache slice; healthy sources continue to refresh.
    for (final ReligiousAudioTrack track in fallback) {
      if (track.sourceId.isEmpty ||
          !successfulSources.contains(track.sourceId)) {
        merged.putIfAbsent(track.audioUrl, () => track);
      }
    }

    if (successfulSources.isEmpty && fallback.isNotEmpty) {
      // A total upstream outage must not refresh the cache timestamp. Otherwise
      // stale episodes would be treated as fresh for another full cache window.
      return List<ReligiousAudioTrack>.unmodifiable(fallback);
    }
    if (merged.isEmpty) {
      if (fallback.isNotEmpty) return fallback;
      throw const SocketException(
        'No religious audio feed returned playable episodes.',
      );
    }

    final List<ReligiousAudioTrack> result = merged.values.toList()
      ..sort((ReligiousAudioTrack a, ReligiousAudioTrack b) {
        final int series = a.publisher.compareTo(b.publisher);
        if (series != 0) return series;
        final int aOrder = a.episodeNumber ?? 0;
        final int bOrder = b.episodeNumber ?? 0;
        if (aOrder > 0 && bOrder > 0) return aOrder.compareTo(bOrder);
        return (a.publishedAt ?? DateTime.fromMillisecondsSinceEpoch(0))
            .compareTo(b.publishedAt ?? DateTime.fromMillisecondsSinceEpoch(0));
      });

    final DateTime savedAt = DateTime.now();
    final String encoded = jsonEncode(<String, dynamic>{
      'savedAt': savedAt.toUtc().toIso8601String(),
      'items': result
          .map((ReligiousAudioTrack item) => item.toJson())
          .toList(growable: false),
      'sourceStatus': <String, bool>{
        for (final _FeedResult sourceResult in results)
          sourceResult.source.id: sourceResult.success,
      },
    });
    await preferences.setString(_cacheKey, encoded);
    _memoryCache = result;
    _memoryCacheAt = savedAt;
    return List<ReligiousAudioTrack>.unmodifiable(result);
  }

  static Future<_FeedResult> _loadSource(
    ReligiousAudioFeedSource source,
  ) async {
    try {
      final Response<String> response = await _dio.get<String>(
        source.url,
        options: Options(
          responseType: ResponseType.plain,
          receiveTimeout: const Duration(seconds: 14),
        ),
      );
      final String body = response.data ?? '';
      if (body.trim().isEmpty) return _FeedResult(source, const [], false);
      final List<ReligiousAudioTrack> tracks =
          parseFeedPayload(body, source);
      return _FeedResult(source, tracks, tracks.isNotEmpty);
    } on DioException catch (error) {
      // Per-source timeouts/errors are isolated; one unavailable publisher
      // never blocks the other audio providers.
      return _FeedResult(source, const [], false, error: error.message);
    } catch (error) {
      return _FeedResult(source, const [], false, error: error.toString());
    }
  }

  /// Public pure parser: useful for fixture tests and for adding another API
  /// without changing the playback or download schema.
  static List<ReligiousAudioTrack> parseFeedPayload(
    String payload,
    ReligiousAudioFeedSource source,
  ) {
    final String body = payload.trim();
    if (body.isEmpty) return <ReligiousAudioTrack>[];

    final bool jsonPayload = source.format == ReligiousAudioFeedFormat.jsonFeed ||
        source.format == ReligiousAudioFeedFormat.restJson ||
        (source.format == ReligiousAudioFeedFormat.auto &&
            (body.startsWith('{') || body.startsWith('[')));
    if (jsonPayload) return _parseJsonPayload(body, source);
    return _parseXmlPayload(body, source);
  }

  static List<ReligiousAudioTrack> _parseXmlPayload(
    String body,
    ReligiousAudioFeedSource source,
  ) {
    final XmlDocument document = XmlDocument.parse(body);
    final XmlElement root = document.rootElement;
    final List<XmlElement> rssItems =
        document.findAllElements('item').toList(growable: false);
    final List<XmlElement> atomEntries =
        document.findAllElements('entry').toList(growable: false);
    final List<XmlElement> entries =
        rssItems.isNotEmpty ? rssItems : atomEntries;
    final List<XmlElement> channels =
        document.findAllElements('channel').toList(growable: false);
    final XmlElement? channel = channels.isEmpty ? null : channels.first;
    final String publisher = _firstNonEmpty(<String>[
      if (channel != null) _childText(channel, 'title'),
      _childText(root, 'title'),
      Uri.parse(source.url).host,
    ]);
    final String collectionId =
        sha256.convert(utf8.encode(source.url)).toString().substring(0, 20);

    return entries.map((XmlElement entry) {
      final String title = _childText(entry, 'title').trim();
      final String description = _firstNonEmpty(<String>[
        _childText(entry, 'description'),
        _childText(entry, 'summary'),
        _childText(entry, 'content'),
        _childText(entry, 'encoded'),
      ]);
      final String? audioUrl = _xmlAudioUrl(entry);
      if (title.isEmpty || audioUrl == null) return null;

      final String date = _firstNonEmpty(<String>[
        _childText(entry, 'pubDate'),
        _childText(entry, 'published'),
        _childText(entry, 'updated'),
        _childText(entry, 'date'),
      ]);
      final List<XmlElement> authorElements = entry.childElements
          .where((XmlElement child) => child.name.local == 'author')
          .toList(growable: false);
      final String nestedAuthor = authorElements.isEmpty
          ? ''
          : authorElements.first.descendants
              .whereType<XmlElement>()
              .where((XmlElement child) => child.name.local == 'name')
              .map((XmlElement child) => child.innerText.trim())
              .firstWhere((String value) => value.isNotEmpty, orElse: () => '');
      final String creator = _firstNonEmpty(<String>[
        _childText(entry, 'author'),
        nestedAuthor,
        _childText(entry, 'creator'),
        _childText(entry, 'name'),
        publisher,
      ]);
      final String identity = sha256.convert(utf8.encode(audioUrl)).toString();
      final String classificationText = '$publisher $title $description';
      return ReligiousAudioTrack(
        id: identity,
        collectionId: collectionId,
        title: title,
        publisher: publisher,
        creator: creator,
        description: _plainText(description),
        audioUrl: audioUrl,
        sourceUrl: source.url,
        publishedAt: _parseDate(date),
        duration: _parseDuration(_firstNonEmpty(<String>[
          _childText(entry, 'duration'),
          _childText(entry, 'itunes:duration'),
        ])),
        episodeNumber: int.tryParse(_firstNonEmpty(<String>[
          _childText(entry, 'episode'),
          _childText(entry, 'episodeNumber'),
        ])),
        categories: _classify(classificationText, source.category),
        sourceId: source.id,
        language: source.language,
      );
    }).whereType<ReligiousAudioTrack>().toList(growable: false);
  }

  static List<ReligiousAudioTrack> _parseJsonPayload(
    String body,
    ReligiousAudioFeedSource source,
  ) {
    final dynamic decoded = jsonDecode(body);
    final Map<String, dynamic> outer = decoded is Map
        ? Map<String, dynamic>.from(decoded)
        : <String, dynamic>{'items': decoded};
    final dynamic response = outer['response'];
    final Map<String, dynamic>? responseRoot = response is Map
        ? Map<String, dynamic>.from(response)
        : null;
    final bool spreakerApi = responseRoot != null;
    final Map<String, dynamic> root = responseRoot ?? outer;
    final dynamic rawItems =
        root['items'] ?? root['episodes'] ?? root['results'] ?? root['data'];
    if (rawItems is! List) return <ReligiousAudioTrack>[];

    final dynamic rawShow = root['show'];
    final String publisher = _firstNonEmpty(<String>[
      if (rawShow is Map)
        (rawShow['title'] ?? rawShow['name'] ?? '').toString(),
      (root['title'] ?? root['name'] ?? root['show'] ?? '').toString(),
      Uri.parse(source.url).host,
    ]);
    final String collectionId =
        sha256.convert(utf8.encode(source.url)).toString().substring(0, 20);
    final List<ReligiousAudioTrack> tracks = <ReligiousAudioTrack>[];

    for (final dynamic raw in rawItems) {
      if (raw is! Map) continue;
      final Map<String, dynamic> item = Map<String, dynamic>.from(raw);
      final String title =
          (item['title'] ?? item['name'] ?? '').toString().trim();
      final String visibility =
          (item['visibility'] ?? 'PUBLIC').toString().toUpperCase();
      final String encodingStatus =
          (item['encoding_status'] ?? 'READY').toString().toUpperCase();
      if (visibility != 'PUBLIC' ||
          encodingStatus != 'READY' ||
          item['type']?.toString().toUpperCase() == 'LIVE') {
        continue;
      }
      final String audioUrl = _jsonAudioUrl(item);
      if (title.isEmpty || !_isSecureAudioUrl(audioUrl)) continue;

      final String description = _firstNonEmpty(<String>[
        (item['summary'] ?? '').toString(),
        (item['description'] ?? '').toString(),
        (item['content_text'] ?? '').toString(),
      ]);
      final String creator = _firstNonEmpty(<String>[
        (item['author'] is Map
                ? ((item['author'] as Map)['name'] ??
                    (item['author'] as Map)['fullname'])
                : item['author'])
            ?.toString() ??
            '',
        (item['creator'] ?? item['speaker'] ?? '').toString(),
        publisher,
      ]);
      final String rawDate = _firstNonEmpty(<String>[
        (item['date_published'] ?? '').toString(),
        (item['publishedAt'] ?? '').toString(),
        (item['published_at'] ?? '').toString(),
        (item['pubDate'] ?? '').toString(),
      ]);
      final String identity = sha256.convert(utf8.encode(audioUrl)).toString();

      tracks.add(ReligiousAudioTrack(
        id: (item['id'] ?? item['episode_id'] ?? identity).toString(),
        collectionId: collectionId,
        title: title,
        publisher: publisher,
        creator: creator,
        description: _plainText(description),
        audioUrl: audioUrl,
        sourceUrl: (item['site_url'] ?? item['episode_link'] ?? source.url).toString(),
        publishedAt: spreakerApi ? _parseSpreakerDate(rawDate) : _parseDate(rawDate),
        duration: _jsonDuration(
          item,
          durationInMilliseconds: spreakerApi || item.containsKey('playback_url'),
        ),
        episodeNumber: (item['episodeNumber'] ??
                item['episode_number'] ??
                item['number']) is num
            ? ((item['episodeNumber'] ??
                        item['episode_number'] ??
                        item['number']) as num)
                    .toInt()
            : null,
        categories: _classify('$publisher $title $description', source.category),
        sourceId: source.id,
        language: source.language,
      ));
    }
    return tracks;
  }

  static String _jsonAudioUrl(Map<String, dynamic> item) {
    for (final String key in <String>[
      'playback_url',
      'media_url',
      'audioUrl',
      'audio_url',
      'enclosure_url',
      'audio',
      'url',
    ]) {
      final dynamic raw = item[key];
      if (raw is String && _isSecureAudioUrl(raw)) return raw;
    }

    final dynamic enclosure = item['enclosure'];
    if (enclosure is Map) {
      final dynamic url = enclosure['url'] ?? enclosure['href'];
      if (url is String && _isSecureAudioUrl(url)) return url;
    }

    final dynamic attachments = item['attachments'];
    if (attachments is List) {
      for (final dynamic attachment in attachments) {
        if (attachment is! Map) continue;
        final String mime =
            (attachment['mime_type'] ?? attachment['type'] ?? '')
                .toString()
                .toLowerCase();
        final dynamic url = attachment['url'] ?? attachment['href'];
        if (url is String &&
            _isSecureAudioUrl(url) &&
            (mime.isEmpty || mime.startsWith('audio/'))) {
          return url;
        }
      }
    }
    return '';
  }

  static Duration? _jsonDuration(
    Map<String, dynamic> item, {
    bool durationInMilliseconds = false,
  }) {
    final dynamic milliseconds = item['durationMs'] ??
        item['duration_ms'] ??
        (durationInMilliseconds ? item['duration'] : null);
    if (milliseconds is num && milliseconds > 0) {
      return Duration(milliseconds: milliseconds.toInt());
    }
    final dynamic seconds =
        item['duration_in_seconds'] ?? item['durationSeconds'];
    if (seconds is num && seconds > 0) {
      return Duration(seconds: seconds.round());
    }
    return _parseDuration((item['duration'] ?? '').toString());
  }

  static String? _xmlAudioUrl(XmlElement item) {
    for (final XmlElement child in item.childElements) {
      final String localName = child.name.local.toLowerCase();
      if (localName == 'enclosure' || localName == 'content') {
        final String? url =
            child.getAttribute('url') ?? child.getAttribute('href');
        if (url != null && _isSecureAudioUrl(url)) return url;
      }
      if (localName == 'link') {
        final String? rel = child.getAttribute('rel');
        final String? type = child.getAttribute('type');
        final String? url =
            child.getAttribute('href') ?? child.getAttribute('url');
        if (url != null &&
            _isSecureAudioUrl(url) &&
            (rel == 'enclosure' || (type ?? '').startsWith('audio/'))) {
          return url;
        }
      }
    }
    return null;
  }

  static Set<ReligiousAudioCategory> _classify(
    String text,
    ReligiousAudioCategory fallback,
  ) {
    final String value = text.toLowerCase();
    const List<String> hadithTerms = <String>[
      'حديث',
      'أحاديث',
      'الحديث',
      'البخاري',
      'مسلم',
      'الترمذي',
      'سنن أبي داود',
      'السنة النبوية',
      'hadith',
      'sahih',
      'sunnah',
    ];
    const List<String> seerahTerms = <String>[
      'السيرة النبوية',
      'سيرة الرسول',
      'سيرة المصطفى',
      'السيرة',
      'seerah',
      'sira',
      'prophet biography',
    ];
    const List<String> storyTerms = <String>[
      'قصة',
      'قصص',
      'الأنبياء',
      'الصحابة',
      'غزوة',
      'حكاية',
      'story',
      'stories',
      'prophet stories',
      'قصص القرآن',
    ];

    if (seerahTerms.any(value.contains)) {
      return <ReligiousAudioCategory>{ReligiousAudioCategory.seerah};
    }
    if (hadithTerms.any(value.contains)) {
      return <ReligiousAudioCategory>{ReligiousAudioCategory.hadith};
    }
    if (storyTerms.any(value.contains)) {
      return <ReligiousAudioCategory>{ReligiousAudioCategory.stories};
    }
    return <ReligiousAudioCategory>{fallback};
  }

  static _CatalogCache _readCache(SharedPreferences preferences) {
    final String? current = preferences.getString(_cacheKey);
    if (current != null && current.isNotEmpty) {
      try {
        final dynamic decoded = jsonDecode(current);
        if (decoded is Map) {
          final Map<String, dynamic> value =
              Map<String, dynamic>.from(decoded);
          final List<ReligiousAudioTrack> items =
              _decodeItems(value['items']);
          final DateTime? savedAt =
              DateTime.tryParse((value['savedAt'] ?? '').toString());
          if (items.isNotEmpty) return _CatalogCache(items, savedAt);
        }
      } catch (_) {
        // Read the legacy key below before falling back to an empty cache.
      }
    }

    final String? legacy = preferences.getString(_legacyCacheKey);
    return _CatalogCache(_decodeItems(legacy == null
        ? null
        : _decodeLegacyItems(legacy)), null);
  }

  static dynamic _decodeLegacyItems(String value) {
    try {
      return jsonDecode(value);
    } catch (_) {
      return null;
    }
  }

  static List<ReligiousAudioTrack> _decodeItems(dynamic decoded) {
    try {
      final dynamic value = decoded is String ? jsonDecode(decoded) : decoded;
      if (value is! List) return <ReligiousAudioTrack>[];
      return value
          .whereType<Map>()
          .map((Map item) => ReligiousAudioTrack.fromJson(
              Map<String, dynamic>.from(item)))
          .whereType<ReligiousAudioTrack>()
          .toList(growable: false);
    } catch (_) {
      return <ReligiousAudioTrack>[];
    }
  }

  static String _childText(XmlElement element, String localName) {
    for (final XmlElement child in element.childElements) {
      if (child.name.local == localName) return child.innerText.trim();
    }
    return '';
  }

  static String _firstNonEmpty(Iterable<String> values) {
    for (final String value in values) {
      if (value.trim().isNotEmpty) return value.trim();
    }
    return '';
  }

  static DateTime? _parseSpreakerDate(String value) {
    if (value.trim().isEmpty) return null;
    try {
      // Spreaker documents its API timestamps as UTC without a trailing Z.
      final String normalized = value.replaceFirst(' ', 'T');
      return DateTime.parse(
        normalized.endsWith('Z') ? normalized : normalized + 'Z',
      ).toLocal();
    } catch (_) {
      return _parseDate(value);
    }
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

  static String _plainText(String value) {
    return value
        .replaceAll(RegExp(r'<[^>]*>'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }
}

class _CatalogCache {
  const _CatalogCache(this.items, this.savedAt);

  final List<ReligiousAudioTrack> items;
  final DateTime? savedAt;
}

class _FeedResult {
  const _FeedResult(this.source, this.tracks, this.success, {this.error});

  final ReligiousAudioFeedSource source;
  final List<ReligiousAudioTrack> tracks;
  final bool success;
  final String? error;
}

bool _isSecureAudioUrl(String value) {
  final Uri? uri = Uri.tryParse(value);
  if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return false;
  return true;
}
