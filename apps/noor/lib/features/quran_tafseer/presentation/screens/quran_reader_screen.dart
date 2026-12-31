import 'dart:async';

import 'package:flutter/material.dart';
import 'package:awan/features/quran_tafseer/presentation/widgets/mushaf_page_view.dart';

import 'package:awan/l10n/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:awan/core/l10n/l10n.dart';
import 'package:awan/core/providers/core_providers.dart';
import 'package:awan/features/quran_tafseer/domain/entities/quran_entities.dart';
import 'package:awan/features/quran_tafseer/presentation/providers/quran_providers.dart';
import 'package:awan/features/knowledge_graph/presentation/providers/knowledge_graph_providers.dart';
import 'package:awan/features/quran_tafseer/domain/entities/mushaf_numbering.dart';
import 'package:awan/features/quran_tafseer/presentation/quran_appearance.dart';
import 'package:awan/features/quran_tafseer/presentation/widgets/ayah_view.dart';
import 'package:awan/features/quran_tafseer/presentation/widgets/quran_settings_sheet.dart';
import 'package:awan/features/quran_tafseer/presentation/widgets/tafsir_sheet.dart';

/// How the reader pages through the text.
enum QuranReaderMode { pages, surah }

/// The reader.
///
/// Two honest ways to read the same text:
///
/// * [QuranReaderMode.pages] — like the printed Mushaf: one fixed page at a time,
///   604 of them, each with its own height. This is the default because it is what
///   makes «علامة الوقوف» exact: the marker *is* a page, so reopening the app lands
///   on the same words, not near them.
/// * [QuranReaderMode.surah] — the continuous flow, for reading a whole surah.
///
/// Nothing here needs the network: the text, the page map and the tafsir are all
/// bundled.
class QuranReaderScreen extends ConsumerStatefulWidget {
  const QuranReaderScreen({
    super.key,
    this.surah,
    this.ayah,
    this.page,
    this.mode = QuranReaderMode.pages,
  });

  /// Open at a verse…
  final int? surah;
  final int? ayah;

  /// …or at a Mushaf page.
  final int? page;

  final QuranReaderMode mode;

  @override
  ConsumerState<QuranReaderScreen> createState() => _QuranReaderScreenState();
}

class _QuranReaderScreenState extends ConsumerState<QuranReaderScreen> {
  PageController? _pageController;
  ScrollController? _scrollController;
  late QuranReaderMode _mode;

  int _currentPage = 1;
  int _currentSurah = 1;
  int _currentAyah = 1;

  Timer? _saveDebounce;

  @override
  void initState() {
    super.initState();
    _mode = widget.mode;
    _currentPage = widget.page ?? 1;
    _currentSurah = widget.surah ?? 1;
    _currentAyah = widget.ayah ?? 1;
  }

  @override
  void dispose() {
    _saveDebounce?.cancel();
    _pageController?.dispose();
    _scrollController?.dispose();
    super.dispose();
  }

  /// The resume point is written on a debounce: sliding through five pages costs
  /// one write, not five — and never a write per scroll frame.
  void _remember(AyahRef aref) {
    _currentSurah = aref.surah;
    _currentAyah = aref.ayah;
    _saveDebounce?.cancel();
    _saveDebounce = Timer(const Duration(milliseconds: 500), () {
      ref.read(quranActionsProvider).saveLastRead(aref);
    });
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final QuranAppearance appearance = ref.watch(quranAppearanceProvider);
    final AsyncValue<QuranText> textAsync = ref.watch(quranTextProvider);
    final AsyncValue<MushafIndex> indexAsync = ref.watch(mushafIndexProvider);
    final AyahRef? marker = ref.watch(quranStopMarkProvider).valueOrNull;

    // «إظهار المتشابهات»: tint the verses the corpus knows about, so a reader can
    // see where the graph has something to say. The id set is a single Isar scan
    // per session, and it is only watched while the tint is on.
    final bool tintSimilar = ref.watch(quranShowMutashabihatProvider);
    final MushafNumbering numbering = ref.watch(mushafNumberingProvider);
    final Set<int> similarIds = tintSimilar
        ? (ref.watch(mutashabihatInvolvedIdsProvider).valueOrNull ??
            const <int>{})
        : const <int>{};

    final QuranText? text = textAsync.valueOrNull;
    final MushafIndex index = indexAsync.valueOrNull ?? MushafIndex.empty;

    if (text == null) {
      return Scaffold(
        backgroundColor: appearance.palette.background,
        appBar: AppBar(backgroundColor: appearance.palette.surface),
        body: Center(
          child: textAsync.hasError
              ? const Icon(Icons.error_outline, size: 34)
              : const CircularProgressIndicator(),
        ),
      );
    }

    // Promote a verse request into a page request once the index is known.
    if (_mode == QuranReaderMode.pages && _pageController == null && index.bySurah.isNotEmpty) {
      final int start = index.pageOf(_currentSurah, _currentAyah) ?? _currentPage;
      _currentPage = start;
      _pageController = PageController(initialPage: start - 1);
    }
    if (_mode == QuranReaderMode.surah && _scrollController == null) {
      _scrollController = ScrollController();
    }

    return Scaffold(
      backgroundColor: appearance.palette.background,
      appBar: AppBar(
        backgroundColor: appearance.palette.surface,
        foregroundColor: appearance.palette.text,
        toolbarHeight: _mode == QuranReaderMode.pages ? 46 : kToolbarHeight,
        elevation: 0,
        title: _mode == QuranReaderMode.pages
            ? Text(
                '${l10n.page} ${arabicDigits(_currentPage)}',
                style: TextStyle(
                  fontFamily: appearance.font.family,
                  fontFamilyFallback: kQuranFallback,
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: appearance.palette.text,
                ),
              )
            : Text(
                text.surah(_currentSurah).nameAr,
                style: TextStyle(
                  fontFamily: appearance.font.family,
                  fontFamilyFallback: kQuranFallback,
                  fontSize: 18,
                  color: appearance.palette.text,
                ),
              ),
        actions: <Widget>[
          IconButton(
            tooltip: l10n.quranShowMutashabihat,
            icon: Icon(
              tintSimilar ? Icons.grain : Icons.grain_outlined,
              color: tintSimilar ? appearance.palette.accent : null,
            ),
            onPressed: () {
              ref
                  .read(settingsControllerProvider.notifier)
                  .setQuranShowMutashabihat(!tintSimilar);
              if (!tintSimilar) {
                // The corpus records 1298 of the 6236 ayat, so say what the tint
                // means once, instead of leaving the reader wondering why most
                // verses stay plain.
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(l10n.quranShowMutashabihatOn)),
                );
              }
            },
          ),
          IconButton(
            tooltip: l10n.readingSettings,
            icon: const Icon(Icons.text_fields),
            onPressed: () => showQuranSettingsSheet(context, ref),
          ),
          IconButton(
            tooltip: l10n.stopMarker,
            icon: Icon(
              marker == null ? Icons.bookmark_border : Icons.bookmark,
              color: marker == null ? null : appearance.palette.accent,
            ),
            onPressed: () => _toggleMarker(marker),
          ),
          IconButton(
            tooltip: l10n.modeSurah,
            icon: Icon(
              _mode == QuranReaderMode.pages
                  ? Icons.auto_stories_outlined
                  : Icons.grid_view_outlined,
            ),
            onPressed: () => setState(() {
              _mode = _mode == QuranReaderMode.pages
                  ? QuranReaderMode.surah
                  : QuranReaderMode.pages;
              _scrollController?.dispose();
              _scrollController = null;
              _pageController?.dispose();
              _pageController = null;
            }),
          ),
        ],
      ),
      body: Column(
        children: <Widget>[
          _buildFontScaleControls(appearance),
          if (_mode == QuranReaderMode.surah) Builder(
            builder: (BuildContext context) {
              final AyahRef? ref = _mode == QuranReaderMode.pages
                  ? index.firstRefOfPage(_currentPage)
                  : AyahRef(_currentSurah, _currentAyah);
              final int surahId = ref?.surah ?? _currentSurah;
              final Surah surah = text.surah(surahId);
              final double progress = _mode == QuranReaderMode.pages
                  ? (_currentPage / index.pageCount).clamp(0.0, 1.0).toDouble()
                  : (_currentAyah / surah.ayahCount).clamp(0.0, 1.0).toDouble();
              final String line = _mode == QuranReaderMode.pages
                  ? l10n.page + ' ' + arabicDigits(_currentPage) + ' / ' +
                      arabicDigits(index.pageCount)
                  : l10n.ayahWord + ' ' + arabicDigits(_currentAyah) + ' / ' +
                      arabicDigits(surah.ayahCount);
              return Container(
                margin: const EdgeInsets.fromLTRB(12, 8, 12, 2),
                padding: const EdgeInsets.fromLTRB(12, 7, 12, 9),
                decoration: BoxDecoration(
                  color: appearance.palette.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: appearance.palette.divider),
                ),
                child: Column(
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Icon(Icons.menu_book_rounded, color: appearance.palette.accent),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                surah.nameAr,
                                style: TextStyle(
                                  fontFamily: appearance.font.family,
                                  fontFamilyFallback: kQuranFallback,
                                  color: appearance.palette.text,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                line,
                                style: TextStyle(
                                  color: appearance.palette.dim,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          tooltip: Localizations.localeOf(context).languageCode == 'ar'
                              ? 'السابق'
                              : 'Previous',
                          onPressed: () {
                            if (_mode == QuranReaderMode.pages) {
                              if (_currentPage > 1) {
                                _pageController?.previousPage(
                                  duration: const Duration(milliseconds: 200),
                                  curve: Curves.easeOut,
                                );
                              }
                            } else if (_currentSurah > 1) {
                              _scrollController?.jumpTo(0);
                              setState(() {
                                _currentSurah--;
                                _currentAyah = 1;
                              });
                            }
                          },
                          icon: Icon(Icons.chevron_left, color: appearance.palette.accent),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          tooltip: Localizations.localeOf(context).languageCode == 'ar'
                              ? 'التالي'
                              : 'Next',
                          onPressed: () {
                            if (_mode == QuranReaderMode.pages) {
                              if (_currentPage < index.pageCount) {
                                _pageController?.nextPage(
                                  duration: const Duration(milliseconds: 200),
                                  curve: Curves.easeOut,
                                );
                              }
                            } else if (_currentSurah < 114) {
                              _scrollController?.jumpTo(0);
                              setState(() {
                                _currentSurah++;
                                _currentAyah = 1;
                              });
                            }
                          },
                          icon: Icon(Icons.chevron_right, color: appearance.palette.accent),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(
                        value: progress,
                        minHeight: 4,
                        color: appearance.palette.accent,
                        backgroundColor: appearance.palette.divider,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
          Expanded(
            child: _mode == QuranReaderMode.pages
                ? _buildPagesMode(
                    text, index, appearance, marker, numbering, similarIds)
                : _buildSurahMode(
                    text, index, appearance, marker, numbering, similarIds),
          ),
        ],
      ),
    );
  }

  /// Direct Quran text-size controls. The value is stored by SettingsController,
  /// so it is shared with the reading-settings sheet and survives app restarts.
  Widget _buildFontScaleControls(QuranAppearance appearance) {
    final bool isArabic =
        Localizations.localeOf(context).languageCode.toLowerCase() == 'ar';
    final double size = appearance.ayahSize.clamp(20.0, 60.0).toDouble();
    final QuranPalette palette = appearance.palette;
    final QuranActions actions = ref.read(quranActionsProvider);

    return Container(
      margin: const EdgeInsetsDirectional.fromSTEB(12, 6, 12, 2),
      padding: const EdgeInsetsDirectional.fromSTEB(6, 0, 6, 0),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: palette.divider),
      ),
      child: Row(
        children: <Widget>[
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: isArabic ? 'تصغير خط القرآن' : 'Decrease Quran font size',
            onPressed: size <= 20.0
                ? null
                : () {
                    actions.setAyahSize((size - 2).clamp(20.0, 60.0).toDouble());
                  },
            icon: Icon(Icons.text_decrease, color: palette.text),
          ),
          Expanded(
            child: Slider(
              value: size,
              min: 20,
              max: 60,
              divisions: 20,
              activeColor: palette.accent,
              onChanged: (double value) {
                actions.setAyahSize(value);
              },
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: isArabic ? 'تكبير خط القرآن' : 'Increase Quran font size',
            onPressed: size >= 60.0
                ? null
                : () {
                    actions.setAyahSize((size + 2).clamp(20.0, 60.0).toDouble());
                  },
            icon: Icon(Icons.text_increase, color: palette.text),
          ),
          Semantics(
            container: true,
            liveRegion: true,
            label: isArabic
                ? 'حجم خط القرآن: ${size.round()}'
                : 'Quran font size: ${size.round()}',
            child: SizedBox(
              width: 38,
              child: Center(
                child: ExcludeSemantics(
                  child: Text(
                    '${size.round()}',
                    style: TextStyle(
                      color: palette.text,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------------ page mode
  Widget _buildPagesMode(
    QuranText text,
    MushafIndex index,
    QuranAppearance appearance,
    AyahRef? marker,
    MushafNumbering numbering,
    Set<int> similarIds,
  ) {
    if (_pageController == null) {
      return const Center(child: CircularProgressIndicator());
    }
    return PageView.builder(
      controller: _pageController,
      itemCount: index.pageCount,
      onPageChanged: (int position) {
        setState(() => _currentPage = position + 1);
        final AyahRef? first = index.firstRefOfPage(position + 1);
        if (first != null) _remember(first);
      },
      itemBuilder: (BuildContext context, int position) => MushafPageView(
        page: position + 1,
        text: text,
        index: index,
        appearance: appearance,
        marker: marker,
        numbering: numbering,
        similarIds: similarIds,
        onAyahTap: _openAyah,
      ),
    );
  }

  // ----------------------------------------------------------------- surah mode
  Widget _buildSurahMode(
    QuranText text,
    MushafIndex index,
    QuranAppearance appearance,
    AyahRef? marker,
    MushafNumbering numbering,
    Set<int> similarIds,
  ) {
    final Surah surah = text.surah(_currentSurah);
    final List<String> ayahs = text.ayahsOf(surah.id);
    if (_scrollController == null) {
      return const Center(child: CircularProgressIndicator());
    }

    // The resume point in this mode is an estimate from the scroll fraction: the
    // tiles have different heights, so only the *page* mode can be exact. It is
    // used for "continue reading", never for the marker.
    void rememberFromScroll() {
      if (!_scrollController!.hasClients) return;
      final double max = _scrollController!.position.maxScrollExtent;
      if (max <= 0 || ayahs.isEmpty) return;
      final double ratio = (_scrollController!.offset / max).clamp(0.0, 1.0);
      final int ayah = (ratio * (ayahs.length - 1)).round() + 1;
      _remember(AyahRef(surah.id, ayah));
    }

    return NotificationListener<ScrollEndNotification>(
      onNotification: (ScrollEndNotification notification) {
        rememberFromScroll();
        return false;
      },
      child: ListView.builder(
        controller: _scrollController,
        padding: const EdgeInsets.only(bottom: 30),
        itemCount: ayahs.length + 1,
        itemBuilder: (BuildContext context, int position) {
          if (position == 0) {
            return SurahHeader(
              appearance: appearance,
              name: surah.nameAr,
              place: surah.isMeccan ? context.l10n.makki : context.l10n.madani,
              ayahCount: surah.ayahCount,
              ayahLabel: context.l10n.ayahWord,
              showBasmala: surah.bismillahPre,
            );
          }
          final int ayah = position;
          final AyahRef aref = AyahRef(surah.id, ayah);
          final AyahPosition? where = index.positionOf(surah.id, ayah);
          final bool pageStarts = position == 1 ||
              index.positionOf(surah.id, ayah - 1)?.page != where?.page;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (pageStarts && where != null)
                PageDivider(
                  appearance: appearance,
                  page: where.page,
                  juz: where.juz,
                  pageLabel: context.l10n.page,
                  juzLabel: context.l10n.juz,
                ),
              if (marker == aref) StopRibbon(appearance: appearance, label: context.l10n.stopMarker),
              AyahView(
                text: ayahs[ayah - 1],
                number: ayah,
                appearance: appearance,
                marked: marker == aref,
                similar: similarIds.contains(numbering.idOf(surah.id, ayah)),
                isSajda: where?.isSajda ?? false,
                sajdaLabel: context.l10n.sajdaAyah,
                onTap: () => _openAyah(aref),
              ),
            ],
          );
        },
      ),
    );
  }

  /// Tapping any verse opens its commentary over the page being read.
  void _openAyah(AyahRef aref) {
    _remember(aref);
    showTafsirSheet(context, ref, aref);
  }

  // ------------------------------------------------------------------- marker
  Future<void> _toggleMarker(AyahRef? marker) async {
    final AppLocalizations l10n = context.l10n;
    final QuranActions actions = ref.read(quranActionsProvider);

    if (marker != null) {
      await actions.clearStopMark();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.stopMarkerCleared)),
        );
      }
      return;
    }

    final MushafIndex index = ref.read(mushafIndexProvider).valueOrNull ?? MushafIndex.empty;
    final AyahRef target = _mode == QuranReaderMode.pages
        ? (index.firstRefOfPage(_currentPage) ?? AyahRef(_currentSurah, _currentAyah))
        : AyahRef(_currentSurah, _currentAyah);
    await actions.setStopMark(target);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.stopMarkerSet)),
      );
    }
  }
}

