import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:awan/features/quran_tafseer/domain/entities/quran_entities.dart';
import 'package:awan/features/quran_tafseer/presentation/providers/quran_providers.dart';
import 'package:awan/features/quran_tafseer/presentation/quran_appearance.dart';

/// Stand-alone tafsir browser: choose one surah and either one ayah or the
/// complete surah. The Quran text and Al-Muyassar edition are bundled offline.
class TafsirLibraryScreen extends ConsumerStatefulWidget {
  const TafsirLibraryScreen({super.key});

  @override
  ConsumerState<TafsirLibraryScreen> createState() =>
      _TafsirLibraryScreenState();
}

class _TafsirLibraryScreenState extends ConsumerState<TafsirLibraryScreen> {
  int _surahNumber = 1;

  /// Zero means the complete surah; 1..n means one selected ayah.
  int _ayahSelection = 0;

  @override
  Widget build(BuildContext context) {
    final QuranAppearance appearance = ref.watch(quranAppearanceProvider);
    final QuranPalette palette = appearance.palette;
    final bool isArabic =
        Localizations.localeOf(context).languageCode.toLowerCase() == 'ar';
    final AsyncValue<QuranText> quranAsync = ref.watch(quranTextProvider);
    final AsyncValue<TafsirText> tafsirAsync = ref.watch(tafsirProvider(16));

    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        elevation: 0,
        backgroundColor: palette.surface,
        foregroundColor: palette.text,
        title: Text(
          isArabic ? 'التفسير' : 'Tafsir',
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      body: quranAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (Object error, StackTrace stack) => _MessageState(
          message: isArabic
              ? 'تعذّر تحميل نص القرآن.'
              : 'Could not load the Quran text.',
          color: palette.dim,
        ),
        data: (QuranText quran) => tafsirAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (Object error, StackTrace stack) => _MessageState(
            message: isArabic
                ? 'تعذّر تحميل التفسير الميسّر.'
                : 'Could not load Al-Muyassar tafsir.',
            color: palette.dim,
          ),
          data: (TafsirText tafsir) =>
              _buildTafsir(context, quran, tafsir, appearance, isArabic),
        ),
      ),
    );
  }

  Widget _buildTafsir(
    BuildContext context,
    QuranText quran,
    TafsirText tafsir,
    QuranAppearance appearance,
    bool isArabic,
  ) {
    final QuranPalette palette = appearance.palette;
    final Surah surah = quran.surah(_surahNumber);
    final int ayahCount = surah.ayahCount;
    if (_ayahSelection > ayahCount) {
      _ayahSelection = 0;
    }

    final String editionName = tafsir.name.isEmpty
        ? (isArabic ? 'التفسير الميسّر' : 'Al-Muyassar')
        : tafsir.name;
    final String selectionLabel = _ayahSelection == 0
        ? (isArabic ? 'السورة كاملة' : 'Complete surah')
        : (isArabic
            ? 'الآية ${arabicDigits(_ayahSelection)}'
            : 'Ayah $_ayahSelection');

    return Column(
      children: <Widget>[
        Container(
          width: double.infinity,
          margin: const EdgeInsets.fromLTRB(14, 14, 14, 10),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: palette.accent.withOpacity(0.28)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Icon(Icons.menu_book_rounded, color: palette.accent),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      isArabic ? 'تصفّح التفسير' : 'Browse tafsir',
                      style: TextStyle(
                        color: palette.text,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: palette.markWash,
                      borderRadius: BorderRadius.circular(30),
                    ),
                    child: Text(
                      isArabic ? 'دون إنترنت' : 'Offline',
                      style: TextStyle(
                        color: palette.accent,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Directionality(
                textDirection: TextDirection.rtl,
                child: Row(
                  children: <Widget>[
                    Expanded(
                      flex: 5,
                      child: DropdownButtonFormField<int>(
                        value: _surahNumber,
                        isExpanded: true,
                        menuMaxHeight: 420,
                        decoration: _selectorDecoration(
                          palette,
                          isArabic ? 'السورة' : 'Surah',
                        ),
                        items: quran.surahs
                            .map(
                              (Surah item) => DropdownMenuItem<int>(
                                value: item.id,
                                child: Text(
                                  isArabic
                                      ? '${arabicDigits(item.id)}. ${item.nameAr}'
                                      : '${item.id}. ${item.nameEn}',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: (int? value) {
                          if (value == null) return;
                          setState(() {
                            _surahNumber = value;
                            _ayahSelection = 0;
                          });
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 4,
                      child: DropdownButtonFormField<int>(
                        value: _ayahSelection,
                        isExpanded: true,
                        menuMaxHeight: 420,
                        decoration: _selectorDecoration(
                          palette,
                          isArabic ? 'الآية' : 'Ayah',
                        ),
                        items: <DropdownMenuItem<int>>[
                          DropdownMenuItem<int>(
                            value: 0,
                            child: Text(
                              isArabic ? 'السورة كاملة' : 'Whole surah',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          for (int number = 1; number <= ayahCount; number++)
                            DropdownMenuItem<int>(
                              value: number,
                              child: Text(
                                isArabic
                                    ? 'الآية ${arabicDigits(number)}'
                                    : 'Ayah $number',
                              ),
                            ),
                        ],
                        onChanged: (int? value) {
                          if (value != null) {
                            setState(() => _ayahSelection = value);
                          }
                        },
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 13),
              Divider(height: 1, color: palette.divider),
              const SizedBox(height: 10),
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      editionName,
                      style: TextStyle(
                        color: palette.accent,
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  Text(
                    selectionLabel,
                    style: TextStyle(
                      color: palette.dim,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              if (tafsir.author.isNotEmpty || tafsir.source.isNotEmpty) ...<Widget>[
                const SizedBox(height: 3),
                Text(
                  <String>[
                    tafsir.author,
                    tafsir.source,
                  ].where((String item) => item.trim().isNotEmpty).join(' · '),
                  style: TextStyle(color: palette.dim, fontSize: 10.5),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ],
          ),
        ),
        Expanded(
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 24),
              itemCount: _ayahSelection == 0 ? ayahCount : 1,
              itemBuilder: (BuildContext context, int index) {
                final int ayahNumber =
                    _ayahSelection == 0 ? index + 1 : _ayahSelection;
                final String verse =
                    quran.ayah(_surahNumber, ayahNumber)?.text ?? '';
                final String? commentary =
                    tafsir.textFor(_surahNumber, ayahNumber)?.trim();

                return _TafsirVerseCard(
                  surahName: surah.nameAr,
                  ayahNumber: ayahNumber,
                  verse: verse,
                  commentary: commentary,
                  appearance: appearance,
                  isArabic: isArabic,
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  InputDecoration _selectorDecoration(QuranPalette palette, String label) =>
      InputDecoration(
        labelText: label,
        labelStyle: TextStyle(color: palette.dim, fontSize: 12),
        filled: true,
        fillColor: palette.background,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 11, vertical: 12),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(13),
          borderSide: BorderSide(color: palette.divider),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(13),
          borderSide: BorderSide(color: palette.accent, width: 1.4),
        ),
      );
}

class _TafsirVerseCard extends StatelessWidget {
  const _TafsirVerseCard({
    required this.surahName,
    required this.ayahNumber,
    required this.verse,
    required this.commentary,
    required this.appearance,
    required this.isArabic,
  });

  final String surahName;
  final int ayahNumber;
  final String verse;
  final String? commentary;
  final QuranAppearance appearance;
  final bool isArabic;

  @override
  Widget build(BuildContext context) {
    final QuranPalette palette = appearance.palette;
    final String heading = isArabic
        ? 'سورة $surahName · الآية ${arabicDigits(ayahNumber)}'
        : '$surahName · Ayah $ayahNumber';

    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.fromLTRB(17, 15, 17, 17),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: palette.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: palette.markWash,
                  shape: BoxShape.circle,
                ),
                child: Text(
                  arabicDigits(ayahNumber),
                  style: TextStyle(
                    color: palette.accent,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  heading,
                  style: TextStyle(
                    color: palette.accent,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 13),
          if (verse.isNotEmpty)
            Container(
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: palette.background,
                borderRadius: BorderRadius.circular(13),
              ),
              child: Text(
                verse,
                textAlign: TextAlign.justify,
                textDirection: TextDirection.rtl,
                style: TextStyle(
                  fontFamily: appearance.font.family,
                  fontFamilyFallback: kQuranFallback,
                  fontSize: appearance.ayahSize * appearance.font.sizeFactor,
                  height: 2,
                  color: palette.text,
                ),
              ),
            ),
          const SizedBox(height: 13),
          Row(
            children: <Widget>[
              Icon(Icons.auto_stories_outlined,
                  color: palette.accent, size: 17),
              const SizedBox(width: 7),
              Text(
                isArabic ? 'التفسير' : 'Commentary',
                style: TextStyle(
                  color: palette.accent,
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          Text(
            commentary == null || commentary.isEmpty
                ? (isArabic
                    ? 'لا يتوفر تفسير لهذه الآية في النسخة المحمّلة.'
                    : 'No commentary is available for this ayah in the bundled edition.')
                : commentary,
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.justify,
            style: TextStyle(
              color: commentary == null || commentary.isEmpty
                  ? palette.dim
                  : palette.text,
              fontSize: appearance.tafsirSize,
              height: 1.85,
            ),
          ),
        ],
      ),
    );
  }
}

class _MessageState extends StatelessWidget {
  const _MessageState({required this.message, required this.color});

  final String message;
  final Color color;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(color: color),
          ),
        ),
      );
}
