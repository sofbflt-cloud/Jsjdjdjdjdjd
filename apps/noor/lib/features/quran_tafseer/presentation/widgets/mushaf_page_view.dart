import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import 'package:awan/features/quran_tafseer/domain/entities/mushaf_numbering.dart';
import 'package:awan/features/quran_tafseer/domain/entities/quran_entities.dart';
import 'package:awan/features/quran_tafseer/presentation/quran_appearance.dart';
import 'package:awan/features/quran_tafseer/presentation/widgets/ayah_ornament.dart';
import 'package:awan/features/quran_tafseer/presentation/widgets/ayah_view.dart';

/// A page-first Mushaf surface: warm paper, readable Uthmani text, clear
/// running heads and verse interactions without dashboard cards in the reader.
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

  static const Color _paper = Color(0xFFFFFEF8);
  static const Color _backdrop = Color(0xFFEDE9DF);
  static const Color _ink = Color(0xFF191B17);
  static const Color _green = Color(0xFF315E42);
  static const Color _gold = Color(0xFFB69A5B);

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

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double pageHeight =
            constraints.maxHeight.isFinite ? constraints.maxHeight : 680;
        return ColoredBox(
          color: appearance.palette.background,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(7, 5, 7, 7),
            child: Container(
              decoration: BoxDecoration(
                color: _paper,
                borderRadius: BorderRadius.circular(7),
                border: Border.all(color: _gold, width: 1.15),
                boxShadow: const <BoxShadow>[
                  BoxShadow(
                    color: Color(0x18000000),
                    blurRadius: 8,
                    offset: Offset(0, 2),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: SingleChildScrollView(
                  physics: const ClampingScrollPhysics(),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: pageHeight - 12),
                    child: IntrinsicHeight(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(17, 12, 17, 13),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            _MushafRunningHead(
                              surahName: surahName,
                              juz: juz,
                              appearance: appearance,
                            ),
                            const SizedBox(height: 8),
                            const Divider(
                              height: 1,
                              thickness: 1,
                              color: Color(0xFFD9CFB6),
                            ),
                            if (startsSurah) ...<Widget>[
                              const SizedBox(height: 19),
                              MushafSurahBanner(surahName: surahName),
                              const SizedBox(height: 23),
                            ] else
                              const SizedBox(height: 14),
                            if (showBasmala)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: Text(
                                  'بِسْمِ اللَّهِ الرَّحْمَٰنِ الرَّحِيمِ',
                                  textAlign: TextAlign.center,
                                  textDirection: TextDirection.rtl,
                                  style: TextStyle(
                                    fontFamily: appearance.font.family,
                                    fontFamilyFallback: kQuranFallback,
                                    fontSize: appearance.ayahSize *
                                        appearance.font.sizeFactor,
                                    height: 1.9,
                              color: appearance.palette.text,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            if (markedPage)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: StopRibbon(
                                  appearance: appearance,
                                  label: 'علامة الوقوف',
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
                            const Spacer(),
                            const SizedBox(height: 18),
                            const Divider(
                              height: 1,
                              thickness: 1,
                              color: Color(0xFFD9CFB6),
                            ),
                            const SizedBox(height: 9),
                            MushafPageNumber(page: page),
                          ],
                        ),
                      ),
                    ),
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

class _MushafRunningHead extends StatelessWidget {
  const _MushafRunningHead({
    required this.surahName,
    required this.juz,
    required this.appearance,
  });

  final String surahName;
  final int juz;
  final QuranAppearance appearance;

  static const List<String> _juzNames = <String>[
    'الأول', 'الثاني', 'الثالث', 'الرابع', 'الخامس', 'السادس',
    'السابع', 'الثامن', 'التاسع', 'العاشر', 'الحادي عشر', 'الثاني عشر',
    'الثالث عشر', 'الرابع عشر', 'الخامس عشر', 'السادس عشر', 'السابع عشر',
    'الثامن عشر', 'التاسع عشر', 'العشرون', 'الحادي والعشرون',
    'الثاني والعشرون', 'الثالث والعشرون', 'الرابع والعشرون',
    'الخامس والعشرون', 'السادس والعشرون', 'السابع والعشرون',
    'الثامن والعشرون', 'التاسع والعشرون', 'الثلاثون',
  ];

  @override
  Widget build(BuildContext context) {
    final String part = juz >= 1 && juz <= _juzNames.length
        ? _juzNames[juz - 1]
        : _juzNames.first;
    final TextStyle style = TextStyle(
      fontFamily: appearance.font.family,
      fontFamilyFallback: kQuranFallback,
      fontSize: 13,
      color: appearance.palette.dim,
      fontWeight: FontWeight.w700,
    );
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Row(
        children: <Widget>[
          Text('الجزء $part', style: style),
          const Spacer(),
          Flexible(
            child: Text(
              surahName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.end,
              style: style,
            ),
          ),
        ],
      ),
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
            backgroundColor: marked ? widget.appearance.palette.markWash : null,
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

class MushafSurahBanner extends StatelessWidget {
  const MushafSurahBanner({super.key, required this.surahName});
  final String surahName;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 57,
      decoration: BoxDecoration(
        color: const Color(0xFFF5F1E5),
        border: Border.all(color: const Color(0xFF426B4C), width: 1.5),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: <Widget>[
          Positioned.fill(child: CustomPaint(painter: _MushafBannerPainter())),
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 47, vertical: 6),
            padding: const EdgeInsets.symmetric(horizontal: 9),
            decoration: BoxDecoration(
              color: const Color(0xFFFFFEF8),
              border: Border.all(color: const Color(0xFFB69A5B), width: 1),
              borderRadius: BorderRadius.circular(20),
            ),
            alignment: Alignment.center,
            child: Text(
              'سورة $surahName',
              maxLines: 1,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontFamily: 'AmiriQuran',
                fontSize: 22,
                height: 1.15,
                color: Color(0xFF234B34),
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MushafBannerPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final Paint stroke = Paint()
      ..color = const Color(0xFF66865E)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1;
    final Paint gold = Paint()
      ..color = const Color(0xFFB69A5B)
      ..style = PaintingStyle.fill;

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(5, 5, size.width - 10, size.height - 10),
        const Radius.circular(5),
      ),
      stroke,
    );
    for (final double x in <double>[19, size.width - 19]) {
      final Offset center = Offset(x, size.height / 2);
      canvas.drawCircle(center, 7, stroke);
      canvas.drawCircle(center, 3.5, gold);
      canvas.drawLine(
        Offset(x - 12, center.dy),
        Offset(x + 12, center.dy),
        stroke,
      );
      canvas.drawLine(
        Offset(x, center.dy - 12),
        Offset(x, center.dy + 12),
        stroke,
      );
    }
    canvas.drawLine(
      Offset(11, size.height - 9),
      Offset(size.width - 11, size.height - 9),
      stroke,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class MushafPageNumber extends StatelessWidget {
  const MushafPageNumber({super.key, required this.page});
  final int page;

  String _digits(int value) {
    const String western = '0123456789';
    const String arabic = '٠١٢٣٤٥٦٧٨٩';
    return value.toString().split('').map((String character) {
      final int index = western.indexOf(character);
      return index < 0 ? character : arabic[index];
    }).join();
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        constraints: const BoxConstraints(minWidth: 48),
        height: 27,
        padding: const EdgeInsets.symmetric(horizontal: 9),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: const Color(0xFFF5F1E5),
          border: Border.all(color: const Color(0xFFB69A5B), width: 1),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Text(
          _digits(page),
          style: const TextStyle(
            fontFamily: 'AmiriQuran',
            fontSize: 16,
            height: 1.1,
            color: Color(0xFF315E42),
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}