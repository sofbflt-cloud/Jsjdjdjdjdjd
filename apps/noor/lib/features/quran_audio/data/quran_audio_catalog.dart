import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

@immutable
class QuranReciter {
  const QuranReciter({
    required this.id,
    required this.nameAr,
    required this.nameEn,
    required this.folder,
    required this.riwayah,
    this.riwayahLabel = '',
    this.server = '',
    this.surahNumbers = const <int>[],
  });

  final String id;
  final String nameAr;
  final String nameEn;
  /// Stable source folder code for the bundled fallback entries.
  final String folder;
  /// The exact MP3Quran recitation/riwayah identifier or fallback folder token.
  final String riwayah;
  /// Human-readable riwayah metadata supplied by the catalogue API.
  final String riwayahLabel;
  /// Exact audio base URL supplied by MP3Quran for dynamic catalogue entries.
  final String server;
  final List<int> surahNumbers;

  String get displayRiwayah => riwayahLabel.isEmpty ? riwayah : riwayahLabel;

  static const List<QuranReciter> all = <QuranReciter>[
    QuranReciter(
      id: 'mishary-alafasy',
      nameAr: 'مشاري راشد العفاسي',
      nameEn: 'Mishary Rashid Alafasy',
      folder: 'mishary-alafasy',
      riwayah: 'r1',
      riwayahLabel: 'بيانات الرواية غير متاحة دون اتصال',
    ),
    QuranReciter(
      id: 'abdulbasit-abdulsamad',
      nameAr: 'عبد الباسط عبد الصمد',
      nameEn: 'Abdul Basit Abdus Samad',
      folder: 'abdulbasit-abdulsamad',
      riwayah: 'r3',
      riwayahLabel: 'بيانات الرواية غير متاحة دون اتصال',
    ),
    QuranReciter(
      id: 'maher-muaiqly',
      nameAr: 'ماهر المعيقلي',
      nameEn: 'Maher Al Muaiqly',
      folder: 'maher-muaiqly',
      riwayah: 'r1',
      riwayahLabel: 'بيانات الرواية غير متاحة دون اتصال',
    ),
  ];

  bool supportsSurah(int surahId) =>
      surahNumbers.isEmpty || surahNumbers.contains(surahId);

  /// MP3Quran supplies reciter names, recitation/riwayah labels, audio servers
  /// and per-recitation surah coverage. Bundled voices are the offline fallback.
  static Future<List<QuranReciter>> loadCurated({Dio? client}) async {
    final Dio dio = client ??
        Dio(BaseOptions(
          connectTimeout: const Duration(seconds: 12),
          receiveTimeout: const Duration(seconds: 18),
        ));
    try {
      final List<Response<dynamic>> responses =
          await Future.wait<Response<dynamic>>(<Future<Response<dynamic>>>[
        dio.get<dynamic>('https://mp3quran.net/api/v3/reciters?language=ar'),
        dio.get<dynamic>('https://mp3quran.net/api/v3/reciters?language=eng'),
      ]);
      final List<dynamic> arabicRows =
          (responses[0].data as Map<String, dynamic>)['reciters'] as List<dynamic>;
      final List<dynamic> englishRows =
          (responses[1].data as Map<String, dynamic>)['reciters'] as List<dynamic>;
      final Map<String, Map<String, dynamic>> arabicById =
          <String, Map<String, dynamic>>{
        for (final dynamic row in arabicRows)
          (row as Map<String, dynamic>)['id'].toString():
              Map<String, dynamic>.from(row),
      };

      const List<String> allowed = <String>[
        'mishary', 'alafasy', 'abdulbasit', 'abdul basit', 'maher',
        'sudais', 'shuraim', 'husary', 'husari', 'shatri', 'yasser',
        'nasser', 'qatami', 'fares', 'abbad', 'hani', 'rifai', 'idris',
        'abkar', 'ghamdi', 'مشاري', 'العفاسي', 'عبد الباسط', 'السديس',
        'الشريم', 'الحصري', 'الشاطري', 'ياسر الدوسري', 'ناصر القطامي',
        'فارس عباد', 'هاني الرفاعي', 'إدريس أبكر', 'سعد الغامدي',
      ];

      final List<QuranReciter> result = <QuranReciter>[];
      for (final dynamic rawEnglish in englishRows) {
        final Map<String, dynamic> english =
            Map<String, dynamic>.from(rawEnglish as Map);
        final String reciterId = english['id'].toString();
        final Map<String, dynamic>? arabic = arabicById[reciterId];
        final String englishName = (english['name'] ?? '').toString();
        final String arabicName = (arabic?['name'] ?? englishName).toString();
        final String searchable = (englishName + ' ' + arabicName).toLowerCase();
        if (!allowed.any((String token) => searchable.contains(token.toLowerCase()))) {
          continue;
        }

        final Map<String, Map<String, dynamic>> arabicMoshaf =
            <String, Map<String, dynamic>>{};
        for (final dynamic raw in (arabic?['moshaf'] as List<dynamic>? ?? <dynamic>[])) {
          final Map<String, dynamic> item = Map<String, dynamic>.from(raw as Map);
          arabicMoshaf[item['id'].toString()] = item;
        }

        for (final dynamic rawMoshaf in (english['moshaf'] as List<dynamic>? ?? <dynamic>[])) {
          final Map<String, dynamic> moshaf =
              Map<String, dynamic>.from(rawMoshaf as Map);
          final String server = (moshaf['server'] ?? '').toString().trim();
          if (server.isEmpty) continue;
          final String moshafId = moshaf['id'].toString();
          final Map<String, dynamic>? localized = arabicMoshaf[moshafId];
          final String labelAr =
              (localized?['name'] ?? moshaf['name'] ?? 'غير محدد').toString();
          final String labelEn = (moshaf['name'] ?? labelAr).toString();
          final dynamic rawSurahs =
              moshaf['surah_list'] ?? moshaf['suras'] ?? localized?['surah_list'];
          final List<int> surahs = rawSurahs is List
              ? rawSurahs
                  .map((dynamic value) => int.tryParse(value.toString()) ?? 0)
                  .where((int value) => value >= 1 && value <= 114)
                  .toSet()
                  .toList()
              : rawSurahs is String
                  ? rawSurahs
                      .split(',')
                      .map((String value) => int.tryParse(value.trim()) ?? 0)
                      .where((int value) => value >= 1 && value <= 114)
                      .toSet()
                      .toList()
                  : <int>[];
          final int count = (moshaf['surah_total'] as num?)?.toInt() ?? 0;
          if (surahs.isEmpty && count > 0 && count < 114) continue;
          result.add(QuranReciter(
            id: 'mp3quran-' + reciterId + '-' + moshafId,
            nameAr: arabicName,
            nameEn: englishName,
            folder: server,
            riwayah: moshafId,
            riwayahLabel: labelAr + ' · ' + labelEn,
            server: server,
            surahNumbers: List<int>.unmodifiable(surahs),
          ));
        }
      }
      if (result.isEmpty) return all;
      result.sort((QuranReciter a, QuranReciter b) {
        final int nameOrder = a.nameAr.compareTo(b.nameAr);
        return nameOrder == 0
            ? a.riwayahLabel.compareTo(b.riwayahLabel)
            : nameOrder;
      });
      return List<QuranReciter>.unmodifiable(result.take(60));
    } catch (_) {
      return all;
    } finally {
      if (client == null) dio.close();
    }
  }

  List<String> audioUrlsForSurah(int surahNumber) {
    if (surahNumber < 1 || surahNumber > 114) {
      throw RangeError.range(surahNumber, 1, 114, 'surahNumber');
    }
    if (!supportsSurah(surahNumber)) return const <String>[];
    final String number = surahNumber.toString().padLeft(3, '0');
    if (server.isNotEmpty) {
      final String base = server.endsWith('/') ? server : server + '/';
      return <String>[base + number + '.mp3'];
    }
    final String primary =
        'https://cdn.mp3quran.net/audio/' + folder + '/' + riwayah + '/' + number + '.mp3';
    switch (id) {
      case 'mishary-alafasy':
        return <String>[
          primary,
          'https://cdn.islamic.network/quran/audio-surah/128/ar.alafasy/' +
              surahNumber.toString() + '.mp3',
        ];
      case 'abdulbasit-abdulsamad':
        return <String>[
          primary,
          'https://cdn.islamic.network/quran/audio-surah/128/ar.abdulbasitmurattal/' +
              surahNumber.toString() + '.mp3',
        ];
      case 'maher-muaiqly':
        return <String>[
          primary,
          'https://server12.mp3quran.net/maher/' + number + '.mp3',
        ];
      default:
        throw StateError('Unknown reciter source: ' + id);
    }
  }

  @override
  bool operator ==(Object other) => other is QuranReciter && other.id == id;

  @override
  int get hashCode => id.hashCode;
}
