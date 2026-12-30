import 'package:flutter/foundation.dart';

@immutable
class QuranReciter {
  const QuranReciter({
    required this.id,
    required this.nameAr,
    required this.nameEn,
    required this.folder,
    required this.riwayah,
  });

  final String id;
  final String nameAr;
  final String nameEn;
  final String folder;
  final String riwayah;

  static const List<QuranReciter> all = <QuranReciter>[
    QuranReciter(
      id: 'mishary-alafasy',
      nameAr: 'مشاري راشد العفاسي',
      nameEn: 'Mishary Rashid Alafasy',
      folder: 'mishary-alafasy',
      riwayah: 'r1',
    ),
    QuranReciter(
      id: 'abdulbasit-abdulsamad',
      nameAr: 'عبد الباسط عبد الصمد',
      nameEn: 'Abdul Basit Abdus Samad',
      folder: 'abdulbasit-abdulsamad',
      riwayah: 'r3',
    ),
    QuranReciter(
      id: 'maher-muaiqly',
      nameAr: 'ماهر المعيقلي',
      nameEn: 'Maher Al Muaiqly',
      folder: 'maher-muaiqly',
      riwayah: 'r1',
    ),
  ];

  /// Primary MP3Quran CDN URL followed by an alternate host for the same surah.
  List<String> audioUrlsForSurah(int surahNumber) {
    if (surahNumber < 1 || surahNumber > 114) {
      throw RangeError.range(surahNumber, 1, 114, 'surahNumber');
    }
    final String number = surahNumber.toString().padLeft(3, '0');
    final String primary =
        'https://cdn.mp3quran.net/audio/$folder/$riwayah/$number.mp3';

    switch (id) {
      case 'mishary-alafasy':
        return <String>[
          primary,
          'https://cdn.islamic.network/quran/audio-surah/128/ar.alafasy/$surahNumber.mp3',
        ];
      case 'abdulbasit-abdulsamad':
        return <String>[
          primary,
          'https://cdn.islamic.network/quran/audio-surah/128/ar.abdulbasitmurattal/$surahNumber.mp3',
        ];
      case 'maher-muaiqly':
        return <String>[
          primary,
          'https://server12.mp3quran.net/maher/$number.mp3',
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
