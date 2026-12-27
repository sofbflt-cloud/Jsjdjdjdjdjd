import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:awan/core/l10n/l10n.dart';
import 'package:awan/core/providers/core_providers.dart';
import 'package:awan/features/quran_tafseer/domain/entities/quran_entities.dart';
import 'package:awan/features/quran_tafseer/presentation/providers/quran_providers.dart';
import 'package:awan/features/quran_tafseer/presentation/quran_appearance.dart';
import 'package:awan/features/quran_tafseer/presentation/widgets/ayah_ornament.dart';

/// Compact, expandable tafsir panel that stays over the page being read.
Future<void> showTafsirSheet(
  BuildContext context,
  WidgetRef ref,
  AyahRef aref,
) {
  final QuranAppearance appearance = ref.read(quranAppearanceProvider);
  return showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: appearance.palette.background,
    barrierColor: Colors.black54,
    builder: (BuildContext sheetContext) => _TafsirSheet(aref: aref),
  );
}

class _TafsirSheet extends ConsumerWidget {
  const _TafsirSheet({required this.aref});

  final AyahRef aref;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final QuranAppearance appearance = ref.watch(quranAppearanceProvider);
    final QuranPalette palette = appearance.palette;
    final AsyncValue<QuranText> quran = ref.watch(quranTextProvider);
    final int tafsirId = ref.watch(settingsProvider).activeTafsirId;
    final AsyncValue<TafsirText> tafsir = ref.watch(tafsirProvider(tafsirId));

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.43,
      minChildSize: 0.29,
      maxChildSize: 0.78,
      snap: true,
      snapSizes: const <double>[0.43, 0.66, 0.78],
      builder: (BuildContext sheetContext, ScrollController controller) {
        return Material(
          color: palette.background,
          child: ListView(
            controller: controller,
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 22),
            children: <Widget>[
              Row(
                children: <Widget>[
                  Icon(Icons.menu_book_rounded, color: palette.accent, size: 19),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '\${l10n.quranTitle} · \${arabicDigits(aref.surah)}:\${arabicDigits(aref.ayah)}',
                      style: TextStyle(
                        color: palette.dim,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: l10n.copyAyah,
                    visualDensity: VisualDensity.compact,
                    onPressed: () async {
                      final String verse = quran.valueOrNull
                              ?.ayah(aref.surah, aref.ayah)?.text ??
                          '';
                      if (verse.isEmpty) return;
                      await Clipboard.setData(ClipboardData(text: verse));
                      if (sheetContext.mounted) {
                        ScaffoldMessenger.of(sheetContext).showSnackBar(
                          SnackBar(content: Text(l10n.copied)),
                        );
                      }
                    },
                    icon: Icon(Icons.copy_all_outlined, color: palette.dim, size: 19),
                  ),
                  IconButton(
                    tooltip: Localizations.localeOf(sheetContext).languageCode == 'ar'
                        ? 'إغلاق'
                        : 'Close',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => Navigator.of(sheetContext).pop(),
                    icon: Icon(Icons.close, color: palette.dim, size: 20),
                  ),
                ],
              ),
              const SizedBox(height: 5),
              quran.when(
                data: (QuranText value) => Text.rich(
                  ayahWithMedallion(
                    text: value.ayah(aref.surah, aref.ayah)?.text ?? '',
                    ayah: aref.ayah,
                    appearance: appearance,
                    palette: palette,
                    sizeFactor: 0.84,
                  ),
                  textDirection: TextDirection.rtl,
                  textAlign: TextAlign.justify,
                  style: TextStyle(
                    fontFamily: appearance.font.family,
                    fontFamilyFallback: kQuranFallback,
                    fontSize: appearance.ayahSize *
                        appearance.font.sizeFactor * 0.84,
                    height: 1.8,
                    color: palette.text,
                  ),
                ),
                loading: () => const SizedBox(
                  height: 32,
                  child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
                ),
                error: (Object error, StackTrace stack) => Text(
                  l10n.error,
                  style: TextStyle(color: palette.dim),
                ),
              ),
              const SizedBox(height: 11),
              Divider(color: palette.divider, height: 1),
              const SizedBox(height: 10),
              tafsir.when(
                data: (TafsirText value) {
                  final String? commentary =
                      value.textFor(aref.surah, aref.ayah)?.trim();
                  final bool isArabic =
                      Localizations.localeOf(sheetContext).languageCode == 'ar';
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  value.name.isEmpty ? l10n.tafsir : value.name,
                                  style: TextStyle(
                                    color: palette.accent,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                if (value.author.isNotEmpty)
                                  Text(
                                    value.author,
                                    style: TextStyle(
                                      color: palette.dim,
                                      fontSize: 10.5,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          _TafsirSizeControls(
                            onSmaller: () => ref
                                .read(quranActionsProvider)
                                .setTafsirSize(appearance.tafsirSize - 1.5),
                            onBigger: () => ref
                                .read(quranActionsProvider)
                                .setTafsirSize(appearance.tafsirSize + 1.5),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (commentary == null || commentary.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: Text(
                            isArabic
                                ? 'لا يتوفر تفسير لهذه الآية ضمن النسخة المحمّلة.'
                                : 'No tafsir is available for this verse in the downloaded edition.',
                            textDirection:
                                isArabic ? TextDirection.rtl : TextDirection.ltr,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: palette.dim,
                              fontSize: appearance.tafsirSize * 0.9,
                              height: 1.65,
                            ),
                          ),
                        )
                      else
                        Text(
                          commentary,
                          textDirection: TextDirection.rtl,
                          textAlign: TextAlign.justify,
                          style: TextStyle(
                            fontSize: appearance.tafsirSize,
                            height: 1.8,
                            color: palette.text,
                          ),
                        ),
                    ],
                  );
                },
                loading: () => const Padding(
                  padding: EdgeInsets.all(14),
                  child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
                ),
                error: (Object error, StackTrace stack) => Text(
                  l10n.error,
                  style: TextStyle(color: palette.dim),
                ),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  FilledButton.tonalIcon(
                    onPressed: () async {
                      await ref.read(quranActionsProvider).setStopMark(aref);
                      if (sheetContext.mounted) {
                        Navigator.of(sheetContext).pop();
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(l10n.stopMarkerSet)),
                        );
                      }
                    },
                    icon: const Icon(Icons.bookmark_add_outlined, size: 17),
                    label: Text(l10n.setStopHere),
                  ),
                  OutlinedButton.icon(
                    onPressed: () =>
                        ref.read(quranActionsProvider).toggleBookmark(aref),
                    icon: const Icon(Icons.star_border, size: 17),
                    label: Text(l10n.bookmark),
                  ),
                ],
              ),
              const SizedBox(height: 7),
            ],
          ),
        );
      },
    );
  }
}

class _TafsirSizeControls extends StatelessWidget {
  const _TafsirSizeControls({
    required this.onSmaller,
    required this.onBigger,
  });

  final VoidCallback onSmaller;
  final VoidCallback onBigger;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: '−',
            onPressed: onSmaller,
            icon: const Icon(Icons.text_decrease, size: 18),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: '+',
            onPressed: onBigger,
            icon: const Icon(Icons.text_increase, size: 18),
          ),
        ],
      );
}