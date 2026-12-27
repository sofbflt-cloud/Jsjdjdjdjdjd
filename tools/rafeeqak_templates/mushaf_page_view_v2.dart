import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import 'package:awan/core/l10n/l10n.dart';

import 'package:awan/features/quran_tafseer/domain/entities/mushaf_numbering.dart';
import 'package:awan/features/quran_tafseer/domain/entities/quran_entities.dart';
import 'package:awan/features/quran_tafseer/presentation/quran_appearance.dart';
import 'package:awan/features/quran_tafseer/presentation/widgets/ayah_ornament.dart';
import 'package:awan/features/quran_tafseer/presentation/widgets/ayah_view.dart';

/// Quiet, page-first Mushaf design with ample line spacing and clear Arabic
/// hierarchy. The paper, ink and accents follow the selected reading palette.
class MushafPageView extends StatelessWidget {
  const MushafPageView({
    super.key,
    required this.page,
    required this.text,
    required this.index,
    required this.appearance,
    required this.marker,
    required this.numbering,
    required this.similarIds,
    required this.onAyahTap,
  });

  final int page;
  final QuranText text;
  final MushafIndex index;
  final QuranAppearance appearance;
  final AyahRef? marker;
  final MushafNumbering numbering;
  final Set<int> similarIds;
  final void Function(AyahRef) onAyahTap;

  @override
  Widget build(BuildContext context) {
    final List<AyahRef> refs = index.pageRefs(page);
    final AyahRef? first = refs.isEmpty ? null : refs.first;
    final String surahName =
        first == null ? '' : text.surah(first.surah).nameAr;
    final int juz = first == null
        ? 1
        : (index.positionOf(first.surah, first.ayah)?.juz ?? 1);
    final bool startsSurah = first?.ayah == 1;
    final bool showBasmala =
        startsSurah && first!.surah != 1 && first.surah != 9;
    final bool markedPage =
        marker != null && refs.any((AyahRef item) => item == marker);
    final QuranPalette palette = appearance.palette;

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double pageHeight =
            constraints.maxHeight.isFinite ? constraints.maxHeight : 680;
        return ColoredBox(
          color: palette.background,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 5, 8, 7),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: palette.surface,
                border: Border.all(color: palette.divider, width: 0.8),
                borderRadius: BorderRadius.circular(3),
              ),
              child: SingleChildScrollView(
                physics: const ClampingScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(19, 15, 19, 14),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: pageHeight - 38),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      _MushafPageHeader(
                        surahName: surahName,
                        juz: juz,
                        appearance: appearance,
                      ),
                      const SizedBox(height: 9),
                      Divider(
                        height: 1,
                        thickness: 0.8,
                        color: palette.divider,
                      ),
                      if (startsSurah) ...<Widget>[
                        const SizedBox(height: 22),
                        _SurahTitle(
                          surahName: surahName,
                          appearance: appearance,
                        ),
                        const SizedBox(height: 20),
                      ] else
                        const SizedBox(height: 17),
                      if (showBasmala)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 14),
                          child: Text(
                            'بِسْمِ اللَّهِ الرَّحْمَٰنِ الرَّحِيمِ',
                            textAlign: TextAlign.center,
                            textDirection: TextDirection.rtl,
                            style: TextStyle(
                              fontFamily: appearance.font.family,
                              fontFamilyFallback: kQuranFallback,
                              fontSize: appearance.ayahSize *
                                  appearance.font.sizeFactor * 0.94,
                              height: 1.9,
                              color: palette.text,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      if (markedPage)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 9),
                          child: StopRibbon(
                            appearance: appearance,
                            label: context.l10n.stopMarker,
                          ),
                        ),
                      _MushafInlineText(
                        refs: refs,
                        text: text,
                        appearance: appearance,
                        marker: marker,
                        numbering: numbering,
                        similarIds: similarIds,
                        onAyahTap: onAyahTap,
                      ),
                      const SizedBox(height: 21),
                      Divider(
                        height: 1,
                        thickness: 0.8,
                        color: palette.divider,
                      ),
                      const SizedBox(height: 9),
                      Center(
                        child: Text(
                          arabicDigits(page),
                          style: TextStyle(
                            fontFamily: appearance.font.family,
                            fontFamilyFallback: kQuranFallback,
                            fontSize: 14,
                            color: palette.dim,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _MushafPageHeader extends StatelessWidget {
  const _MushafPageHeader({
    required this.surahName,
    required this.juz,
    required this.appearance,
  });

  final String surahName;
  final int juz;
  final QuranAppearance appearance;

  @override
  Widget build(BuildContext context) {
    final TextStyle style = TextStyle(
      fontFamily: appearance.font.family,
      fontFamilyFallback: kQuranFallback,
      fontSize: 12,
      color: appearance.palette.dim,
      fontWeight: FontWeight.w700,
    );
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Row(
        children: <Widget>[
          Text('الجزء \${arabicDigits(juz)}', style: style),
          const Spacer(),
          Flexible(
            child: Text(
              surahName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: style.copyWith(color: appearance.palette.accent),
            ),
          ),
        ],
      ),
    );
  }
}

class _SurahTitle extends StatelessWidget {
  const _SurahTitle({
    required this.surahName,
    required this.appearance,
  });

  final String surahName;
  final QuranAppearance appearance;

  @override
  Widget build(BuildContext context) {
    final Color accent = appearance.palette.accent;
    return Row(
      children: <Widget>[
        Expanded(child: Divider(color: accent.withOpacity(0.38))),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 13),
          child: Column(
            children: <Widget>[
              Icon(Icons.auto_awesome, size: 15, color: accent),
              const SizedBox(height: 3),
              Text(
                'سُورَةُ $surahName',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: appearance.font.family,
                  fontFamilyFallback: kQuranFallback,
                  fontSize: 21,
                  height: 1.35,
                  color: accent,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
        Expanded(child: Divider(color: accent.withOpacity(0.38))),
      ],
    );
  }
}

class _MushafInlineText extends StatefulWidget {
  const _MushafInlineText({
    required this.refs,
    required this.text,
    required this.appearance,
    required this.marker,
    required this.numbering,
    required this.similarIds,
    required this.onAyahTap,
  });

  final List<AyahRef> refs;
  final QuranText text;
  final QuranAppearance appearance;
  final AyahRef? marker;
  final MushafNumbering numbering;
  final Set<int> similarIds;
  final void Function(AyahRef) onAyahTap;

  @override
  State<_MushafInlineText> createState() => _MushafInlineTextState();
}

class _MushafInlineTextState extends State<_MushafInlineText> {
  final List<TapGestureRecognizer> _recognizers = <TapGestureRecognizer>[];

  @override
  void dispose() {
    for (final TapGestureRecognizer recognizer in _recognizers) {
      recognizer.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    for (final TapGestureRecognizer recognizer in _recognizers) {
      recognizer.dispose();
    }
    _recognizers.clear();

    final List<InlineSpan> spans = <InlineSpan>[];
    for (final AyahRef aref in widget.refs) {
      final TapGestureRecognizer recognizer = TapGestureRecognizer()
        ..onTap = () => widget.onAyahTap(aref);
      _recognizers.add(recognizer);

      final String ayahText =
          widget.text.ayah(aref.surah, aref.ayah)?.text ?? '';
      final bool marked = widget.marker == aref;
      final bool similar = widget.similarIds.contains(
        widget.numbering.idOf(aref.surah, aref.ayah),
      );
      final InlineSpan verse = ayahWithMedallion(
        text: ayahText,
        ayah: aref.ayah,
        appearance: widget.appearance,
        palette: widget.appearance.palette,
        sizeFactor: 0.98,
      );
      spans.add(
        TextSpan(
          recognizer: recognizer,
          style: TextStyle(
            color: marked || similar
                ? widget.appearance.palette.accent
                : widget.appearance.palette.text,
            backgroundColor:
                marked ? widget.appearance.palette.markWash : null,
          ),
          children: <InlineSpan>[verse, const TextSpan(text: ' ')],
        ),
      );
    }

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 1),
        child: Text.rich(
          TextSpan(children: spans),
          textAlign: TextAlign.justify,
          textDirection: TextDirection.rtl,
          style: TextStyle(
            fontFamily: widget.appearance.font.family,
            fontFamilyFallback: kQuranFallback,
            fontSize: widget.appearance.ayahSize *
                widget.appearance.font.sizeFactor,
            height: widget.appearance.lineHeight,
            color: widget.appearance.palette.text,
            letterSpacing: 0,
          ),
        ),
      ),
    );
  }
}