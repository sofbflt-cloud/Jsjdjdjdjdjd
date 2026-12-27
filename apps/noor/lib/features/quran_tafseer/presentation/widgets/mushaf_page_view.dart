import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import 'package:awan/features/quran_tafseer/domain/entities/mushaf_numbering.dart';
import 'package:awan/features/quran_tafseer/domain/entities/quran_entities.dart';
import 'package:awan/features/quran_tafseer/presentation/quran_appearance.dart';
import 'package:awan/features/quran_tafseer/presentation/widgets/ayah_ornament.dart';
import 'package:awan/features/quran_tafseer/presentation/widgets/ayah_view.dart';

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

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        return ColoredBox(
          color: appearance.palette.background,
          child: SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: IntrinsicHeight(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 10, 18, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      _MushafRunningHead(
                        surahName: surahName,
                        juz: juz,
                        appearance: appearance,
                      ),
                      if (startsSurah) ...<Widget>[
                        const SizedBox(height: 18),
                        MushafSurahBanner(surahName: surahName),
                        const SizedBox(height: 26),
                      ] else
                        const SizedBox(height: 14),
                      if (showBasmala)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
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
                            ),
                          ),
                        ),
                      if (markedPage)
                        StopRibbon(
                          appearance: appearance,
                          label: 'علامة الوقوف',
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
                      const SizedBox(height: 15),
                      MushafPageNumber(page: page),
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
      fontSize: 14,
      color: appearance.palette.dim,
      fontWeight: FontWeight.w500,
    );
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(0, 7, 0, 8),
        child: Row(
          children: <Widget>[
            Text('الجزء ' + part, style: style),
            const Spacer(),
            Text(surahName, style: style),
          ],
        ),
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
        sizeFactor: 1.0,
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
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: Text.rich(
          TextSpan(children: spans),
          textAlign: TextAlign.justify,
          textDirection: TextDirection.rtl,
          style: TextStyle(
            fontFamily: widget.appearance.font.family,
            fontFamilyFallback: kQuranFallback,
            fontSize: widget.appearance.ayahSize *
                widget.appearance.font.sizeFactor *
                1.03,
            height: widget.appearance.lineHeight,
            color: widget.appearance.palette.text,
            letterSpacing: 0.08,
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
      height: 64,
      margin: const EdgeInsets.symmetric(horizontal: 1),
      decoration: BoxDecoration(
        color: const Color(0xFFF4F1E6),
        border: Border.all(color: const Color(0xFF345C3E), width: 2),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0x16000000),
            blurRadius: 3,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: Stack(
        alignment: Alignment.center,
        children: <Widget>[
          Positioned.fill(child: CustomPaint(painter: _MushafBannerPainter())),
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 62, vertical: 5),
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              color: const Color(0xFFF8F6EC),
              border: Border.all(color: const Color(0xFF587B54), width: 1.2),
              borderRadius: BorderRadius.circular(18),
            ),
            alignment: Alignment.center,
            child: Text(
              'سورة ' + surahName,
              maxLines: 1,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontFamily: 'AmiriQuran',
                fontSize: 23,
                height: 1.2,
                color: Color(0xFF161616),
                fontWeight: FontWeight.w600,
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
    final Paint green = Paint()
      ..color = const Color(0xFF3E7046)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1;
    final Paint pink = Paint()
      ..color = const Color(0xFFC65C8C)
      ..style = PaintingStyle.fill;
    final Paint leaf = Paint()
      ..color = const Color(0xFF4F8756)
      ..style = PaintingStyle.fill;
    canvas.drawRect(
      Rect.fromLTWH(4, 4, size.width - 8, size.height - 8),
      green,
    );
    for (final double side in <double>[20, size.width - 20]) {
      final Offset center = Offset(side, size.height / 2);
      canvas.drawCircle(center, 7, green);
      canvas.drawCircle(center, 4.2, pink);
      canvas.drawCircle(Offset(center.dx, center.dy - 12), 3.1, pink);
      canvas.drawCircle(Offset(center.dx, center.dy + 12), 3.1, pink);
      canvas.drawCircle(Offset(center.dx - 11, center.dy), 3.1, pink);
      canvas.drawCircle(Offset(center.dx + 11, center.dy), 3.1, pink);
      for (int i = 0; i < 4; i++) {
        final double y = 12 + i * 10;
        final Path leafPath = Path()
          ..moveTo(side < size.width / 2 ? 34 : size.width - 34, y)
          ..quadraticBezierTo(
            side < size.width / 2 ? 48 : size.width - 48,
            y - 8,
            side < size.width / 2 ? 58 : size.width - 58,
            y,
          );
        canvas.drawPath(leafPath, green);
        canvas.drawCircle(
          Offset(side < size.width / 2 ? 47 : size.width - 47, y - 3),
          2.2,
          leaf,
        );
      }
    }
    canvas.drawLine(
      Offset(5, size.height - 5),
      Offset(size.width - 5, size.height - 5),
      green,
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
    return Align(
      alignment: Alignment.centerRight,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 58,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: const Color(0xFFEAF0DF),
              border: Border.all(color: const Color(0xFF3E7046), width: 1.4),
              borderRadius: BorderRadius.circular(7),
            ),
            child: Text(
              _digits(page),
              style: const TextStyle(
                fontFamily: 'AmiriQuran',
                fontSize: 17,
                color: Color(0xFF234F31),
                height: 1.1,
              ),
            ),
          ),
          const SizedBox(width: 4),
          const Icon(Icons.local_florist, size: 25, color: Color(0xFF4D8050)),
          const Icon(Icons.filter_vintage, size: 18, color: Color(0xFFC65C8C)),
        ],
      ),
    );
  }
}
