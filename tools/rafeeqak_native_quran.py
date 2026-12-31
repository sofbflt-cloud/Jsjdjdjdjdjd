#!/usr/bin/env python3
"""Switch the Quran entry points to the bundled in-app Mushaf and add a complete navigation index."""
from __future__ import annotations
import sys
from pathlib import Path
ROOT = Path(sys.argv[1] if len(sys.argv) > 1 else "apps/noor")

def read(relative: str) -> str:
    path = ROOT / relative
    if not path.is_file():
        raise SystemExit(f"Required Quran source is missing: {path}")
    return path.read_text(encoding="utf-8")

def write(relative: str, content: str) -> None:
    path = ROOT / relative
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(content, encoding="utf-8")

def replace_once(source: str, old: str, new: str, label: str) -> str:
    count = source.count(old)
    if count == 0 and new in source:
        return source
    if count != 1:
        raise SystemExit(f"{label}: expected one source anchor, found {count}")
    return source.replace(old, new, 1)

entities_path = "lib/features/quran_tafseer/domain/entities/quran_entities.dart"
entities = read(entities_path)
index_anchor = """  /// The first verse of [page] — what a page marker should point at.
  AyahRef? firstRefOfPage(int page) {
    final List<AyahRef> refs = pageRefs(page);
    return refs.isEmpty ? null : refs.first;
  }
"""
index_methods = index_anchor + """
  /// First verse in a juz. The underlying data is ordered by surah and ayah.
  AyahRef? firstRefOfJuz(int juz) =>
      _firstRefWhere((AyahPosition position) => position.juz == juz);

  /// First verse in a hizb.
  AyahRef? firstRefOfHizb(int hizb) =>
      _firstRefWhere((AyahPosition position) => position.hizb == hizb);

  AyahRef? _firstRefWhere(bool Function(AyahPosition) matches) {
    final List<int> surahs = bySurah.keys.toList()..sort();
    for (final int surah in surahs) {
      final List<AyahPosition> positions = _positions(surah);
      for (int i = 0; i < positions.length; i++) {
        if (matches(positions[i])) return AyahRef(surah, i + 1);
      }
    }
    return null;
  }
"""
if "firstRefOfJuz(int juz)" not in entities or "firstRefOfHizb(int hizb)" not in entities:
    entities = replace_once(
        entities,
        index_anchor,
        index_methods,
        "Mushaf index navigation methods",
    )
elif "AyahRef? _firstRefWhere(" not in entities:
    raise SystemExit("Existing Mushaf index methods are incomplete.")
write(entities_path, entities)

home_path = "lib/features/quran_tafseer/presentation/screens/quran_home_screen.dart"
home = read(home_path)
if "final bool isArabic =" not in home:
    home = replace_once(
        home,
        "  Widget build(BuildContext context, WidgetRef ref) {\n"
        "    final AppLocalizations l10n = context.l10n;\n",
        "  Widget build(BuildContext context, WidgetRef ref) {\n"
        "    final AppLocalizations l10n = context.l10n;\n"
        "    final bool isArabic = Localizations.localeOf(context).languageCode.toLowerCase() == 'ar';\n",
        "Quran index language flag",
    )
if "WarshMushafReaderScreen" not in home and "onPressed: () => _showMushafIndex(" not in home:
    home = replace_once(
        home,
        """        actions: <Widget>[
              IconButton(
                tooltip: l10n.searchQuran,
    """,
        """        actions: <Widget>[
              IconButton(
                tooltip: isArabic ? 'فهرس المصحف' : 'Mushaf index',
                icon: const Icon(Icons.toc_rounded),
                onPressed: () => _showMushafIndex(
                  context,
                  ref,
                  textAsync.valueOrNull,
                  index,
                  appearance,
                  isArabic,
                ),
              ),
              IconButton(
                tooltip: l10n.searchQuran,
    """,
        "Quran home index action",
    )
open_anchor = """  void _open(BuildContext context, WidgetRef ref, AyahRef aref) {
    ref.read(quranActionsProvider).saveLastRead(aref);
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => QuranReaderScreen(surah: aref.surah, ayah: aref.ayah),
      ),
    );
  }
"""
open_replacement = open_anchor + """
  Future<void> _showMushafIndex(
    BuildContext context,
    WidgetRef ref,
    QuranText? text,
    MushafIndex index,
    QuranAppearance appearance,
    bool isArabic,
  ) async {
    if (text == null || index.bySurah.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(isArabic
              ? 'فهرس المصحف قيد التحميل، حاول مرة أخرى.'
              : 'The Mushaf index is still loading. Please try again.'),
        ),
      );
      return;
    }

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: appearance.palette.surface,
      builder: (BuildContext sheetContext) => _MushafIndexSheet(
        text: text,
        index: index,
        appearance: appearance,
        isArabic: isArabic,
        onSelect: (AyahRef target) {
          Navigator.of(sheetContext).pop();
          _open(context, ref, target);
        },
      ),
    );
  }
"""
if "Future<void> _showMushafIndex(" not in home:
    home = replace_once(
        home,
        open_anchor,
        open_replacement,
        "Quran home index sheet entry point",
    )
if "class _MushafIndexSheet" not in home and "WarshMushafReaderScreen" not in home:
    home += r'''

enum _MushafIndexKind { juz, hizb, page }

class _MushafIndexSheet extends StatelessWidget {
  const _MushafIndexSheet({
    required this.text,
    required this.index,
    required this.appearance,
    required this.isArabic,
    required this.onSelect,
  });

  final QuranText text;
  final MushafIndex index;
  final QuranAppearance appearance;
  final bool isArabic;
  final ValueChanged<AyahRef> onSelect;

  @override
  Widget build(BuildContext context) {
    final QuranPalette palette = appearance.palette;
    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.78,
      child: DefaultTabController(
        length: 3,
        child: Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 15, 18, 8),
              child: Row(
                children: <Widget>[
                  Icon(Icons.menu_book_rounded, color: palette.accent),
                  const SizedBox(width: 9),
                  Text(
                    isArabic ? 'فهرس المصحف' : 'Mushaf index',
                    style: TextStyle(
                      color: palette.text,
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: isArabic ? 'إغلاق' : 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(Icons.close, color: palette.dim),
                  ),
                ],
              ),
            ),
            TabBar(
              labelColor: palette.accent,
              unselectedLabelColor: palette.dim,
              indicatorColor: palette.accent,
              tabs: <Widget>[
                Tab(text: isArabic ? 'الأجزاء' : 'Juz'),
                Tab(text: isArabic ? 'الأحزاب' : 'Hizb'),
                Tab(text: isArabic ? 'الصفحات' : 'Pages'),
              ],
            ),
            Expanded(
              child: TabBarView(
                children: <Widget>[
                  _MushafIndexList(
                    kind: _MushafIndexKind.juz,
                    text: text,
                    index: index,
                    appearance: appearance,
                    isArabic: isArabic,
                    onSelect: onSelect,
                  ),
                  _MushafIndexList(
                    kind: _MushafIndexKind.hizb,
                    text: text,
                    index: index,
                    appearance: appearance,
                    isArabic: isArabic,
                    onSelect: onSelect,
                  ),
                  _MushafIndexList(
                    kind: _MushafIndexKind.page,
                    text: text,
                    index: index,
                    appearance: appearance,
                    isArabic: isArabic,
                    onSelect: onSelect,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MushafIndexList extends StatelessWidget {
  const _MushafIndexList({
    required this.kind,
    required this.text,
    required this.index,
    required this.appearance,
    required this.isArabic,
    required this.onSelect,
  });

  final _MushafIndexKind kind;
  final QuranText text;
  final MushafIndex index;
  final QuranAppearance appearance;
  final bool isArabic;
  final ValueChanged<AyahRef> onSelect;

  int get _count => switch (kind) {
        _MushafIndexKind.juz => 30,
        _MushafIndexKind.hizb => 60,
        _MushafIndexKind.page => index.pageCount,
      };

  AyahRef? _target(int number) => switch (kind) {
        _MushafIndexKind.juz => index.firstRefOfJuz(number),
        _MushafIndexKind.hizb => index.firstRefOfHizb(number),
        _MushafIndexKind.page => index.firstRefOfPage(number),
      };

  String _title(int number) {
    final String digit = arabicDigits(number);
    return switch (kind) {
      _MushafIndexKind.juz =>
        isArabic ? 'الجزء $digit' : 'Juz $number',
      _MushafIndexKind.hizb =>
        isArabic ? 'الحزب $digit' : 'Hizb $number',
      _MushafIndexKind.page =>
        isArabic ? 'الصفحة $digit' : 'Page $number',
    };
  }

  @override
  Widget build(BuildContext context) {
    final QuranPalette palette = appearance.palette;
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 20),
      itemCount: _count,
      separatorBuilder: (_, __) => Divider(
        height: 1,
        color: palette.divider.withOpacity(0.65),
      ),
      itemBuilder: (BuildContext context, int position) {
        final int number = position + 1;
        final AyahRef? target = _target(number);
        final String subtitle = target == null
            ? (isArabic ? 'غير متاح في الفهرس' : 'Not available in index')
            : text.surah(target.surah).nameAr +
                (isArabic ? ' · الآية ' : ' · Ayah ') +
                arabicDigits(target.ayah);
        return ListTile(
          dense: true,
          enabled: target != null,
          title: Text(
            _title(number),
            style: TextStyle(
              color: palette.text,
              fontWeight: FontWeight.w700,
            ),
          ),
          subtitle: Text(
            subtitle,
            style: TextStyle(color: palette.dim, fontSize: 12),
          ),
          trailing: Icon(Icons.chevron_left, color: palette.accent),
          onTap: target == null ? null : () => onSelect(target),
        );
      },
    );
  }
}
'''
write(home_path, home)

shortcut_path = "lib/features/quran_tafseer/presentation/widgets/quran_shortcut_card.dart"
shortcut = read(shortcut_path)
shortcut = replace_once(shortcut,
    "import 'package:awan/features/quran_tafseer/presentation/screens/quran_pdf_reader_screen.dart';",
    "import 'package:awan/features/quran_tafseer/presentation/screens/quran_home_screen.dart';",
    "Quran shortcut internal reader import")
shortcut = replace_once(shortcut,
    "builder: (_) => const QuranPdfReaderScreen(),",
    "builder: (_) => const QuranHomeScreen(),",
    "Quran shortcut internal reader route")
shortcut = replace_once(shortcut,
    "مصحف المدينة برواية ورش · 576 صفحة",
    "فهرس السور والأجزاء · التفسير",
    "Quran shortcut Arabic description")
shortcut = replace_once(shortcut,
    "Madinah Mushaf · Warsh narration · 576 pages",
    "Surah and Juz index · Tafsir",
    "Quran shortcut English description")
shortcut = replace_once(shortcut,
    "import 'package:awan/features/quran_tafseer/presentation/screens/quran_home_screen.dart';",
    "import 'package:awan/features/quran_tafseer/presentation/screens/warsh_mushaf_reader_screen.dart';",
    "Quran shortcut image reader import")
shortcut = replace_once(shortcut,
    "builder: (_) => const QuranHomeScreen(),",
    "builder: (_) => const WarshMushafReaderScreen(),",
    "Quran shortcut image reader route")
shortcut = replace_once(shortcut,
    "فهرس السور والأجزاء · التفسير",
    "المصحف المصوّر · ورش عن نافع · 576 صفحة",
    "Quran shortcut Arabic image description")
shortcut = replace_once(shortcut,
    "Surah and Juz index · Tafsir",
    "Offline image Mushaf · Warsh narration · 576 pages",
    "Quran shortcut English image description")
write(shortcut_path, shortcut)

settings_path = "lib/features/settings/presentation/screens/settings_screen.dart"
settings = read(settings_path)
settings = replace_once(settings,
    "import 'package:awan/features/quran_tafseer/presentation/screens/quran_home_screen.dart';\n",
    "import 'package:awan/features/quran_tafseer/presentation/screens/quran_home_screen.dart';\n"
    "import 'package:awan/features/quran_tafseer/presentation/screens/warsh_mushaf_reader_screen.dart';\n",
    "Quran image reader Settings import")
old_quran_setting = """              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.menu_book_outlined),
                title: Text(l10n.quran),
                subtitle: Text('${l10n.surahIndex} · ${l10n.tafsir}'),
                trailing: Icon(
                  Directionality.of(context) == TextDirection.rtl
                      ? Icons.chevron_left
                      : Icons.chevron_right,
                ),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const QuranHomeScreen()),
                ),
              ),"""
new_quran_setting = """              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.menu_book_outlined),
                title: Text(ui.isArabic ? 'مصحف المدينة — ورش' : 'Madinah Mushaf — Warsh'),
                subtitle: Text(ui.isArabic
                    ? '576 صفحة مصوّرة · يعمل دون إنترنت'
                    : '576 scanned pages · Works offline'),
                trailing: Icon(
                  Directionality.of(context) == TextDirection.rtl
                      ? Icons.chevron_left
                      : Icons.chevron_right,
                ),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const WarshMushafReaderScreen()),
                ),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.text_snippet_outlined),
                title: Text(ui.isArabic
                    ? 'النص والبحث والتفسير (رواية حفص)'
                    : 'Text, search and tafsir (Hafs)'),
                subtitle: Text(ui.isArabic
                    ? 'المحتوى النصي الحالي منفصل عن مصحف ورش المصوّر'
                    : 'The existing text corpus is separate from the Warsh image Mushaf'),
                trailing: Icon(
                  Directionality.of(context) == TextDirection.rtl
                      ? Icons.chevron_left
                      : Icons.chevron_right,
                ),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const QuranHomeScreen()),
                ),
              ),"""
settings = replace_once(settings, old_quran_setting, new_quran_setting, "Quran settings entry points")
write(settings_path, settings)

shell_path = "lib/features/shell/presentation/app_shell.dart"
shell = read(shell_path)
for old_import, new_import, label in (
    ("import 'dart:io';\n", "", "remove unused shell dart:io import"),
    ("import 'package:path_provider/path_provider.dart';\n", "", "remove shell path-provider import"),
    ("import 'package:awan/features/quran_tafseer/presentation/screens/quran_pdf_reader_screen.dart';\n", "", "remove PDF reader shell import"),
):
    shell = replace_once(shell, old_import, new_import, label)
shell = replace_once(
    shell,
    "  static const String _warshPromptSeenKey = 'warsh_mushaf_first_launch_prompt_seen_v1';\n"
    "  static const int _warshMushafExpectedBytes = 153106439;\n",
    "",
    "remove first-launch PDF prompt state",
)
shell = replace_once(shell, "    await _maybePromptForWarshMushaf();\n", "", "remove blocking first-launch PDF prompt")
prompt_start = shell.find("  Future<void> _maybePromptForWarshMushaf() async {")
if prompt_start >= 0:
    prompt_end = shell.find("  Future<void> _requestFirstRunPermissions() async {", prompt_start)
    if prompt_end < 0:
        raise SystemExit("Could not find the first-run permission method after the removed PDF prompt.")
    shell = shell[:prompt_start] + shell[prompt_end:]
if "QuranPdfReaderScreen" in shell or "_warshPromptSeenKey" in shell:
    raise SystemExit("The old PDF route or first-launch prompt remains in AppShell.")
write(shell_path, shell)

mushaf_path = "lib/features/quran_tafseer/presentation/widgets/mushaf_page_view.dart"
mushaf = read(mushaf_path)
page_start = mushaf.find("    return LayoutBuilder(", mushaf.find("class MushafPageView"))
page_end = mushaf.find("\n  }\n}\n\nclass _MushafPageHeader", page_start)
new_page_layout = """    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double pageHeight =
            constraints.maxHeight.isFinite ? constraints.maxHeight : 680;
        return SizedBox.expand(
          child: ColoredBox(
            color: palette.surface,
            child: SingleChildScrollView(
              physics: const ClampingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(22, 16, 22, 16),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: (pageHeight - 32).clamp(0.0, pageHeight).toDouble(),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    _MushafPageHeader(
                      surahName: surahName,
                      juz: juz,
                      appearance: appearance,
                    ),
                    const SizedBox(height: 9),
                    Divider(height: 1, thickness: 0.8, color: palette.divider),
                    if (startsSurah) ...<Widget>[
                      const SizedBox(height: 22),
                      _SurahTitle(surahName: surahName, appearance: appearance),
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
                    Divider(height: 1, thickness: 0.8, color: palette.divider),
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
        );
      },
    );"""
if page_start >= 0 and page_end > page_start:
    mushaf = mushaf[:page_start] + new_page_layout + mushaf[page_end:]
elif "SizedBox.expand(" not in mushaf or "mainAxisAlignment: MainAxisAlignment.spaceBetween" not in mushaf:
    raise SystemExit("Could not locate the Mushaf page layout to remove its outer frame.")
write(mushaf_path, mushaf)

# Attach the tap recognizer to the actual Arabic text span. A recognizer on an
# outer TextSpan that only contains children has no direct text range, so
# Flutter paints the verse but never dispatches the tap to its callback.
ornament_path = "lib/features/quran_tafseer/presentation/widgets/ayah_ornament.dart"
ornament = read(ornament_path)
if "import 'package:flutter/gestures.dart';" not in ornament:
    ornament = replace_once(
        ornament,
        "import 'package:flutter/material.dart';\n",
        "import 'package:flutter/gestures.dart';\n"
        "import 'package:flutter/material.dart';\n",
        "Quran verse gesture recognizer import",
    )
ornament = replace_once(
    ornament,
    """InlineSpan ayahWithMedallion({
  required String text,
  required int ayah,
  required QuranAppearance appearance,
  required QuranPalette palette,
  double sizeFactor = 1,
}) {""",
    """InlineSpan ayahWithMedallion({
  required String text,
  required int ayah,
  required QuranAppearance appearance,
  required QuranPalette palette,
  GestureRecognizer? recognizer,
  double sizeFactor = 1,
}) {""",
    "Quran verse medallion recognizer parameter",
)
ornament = replace_once(
    ornament,
    "      TextSpan(text: text),",
    "      TextSpan(text: text, recognizer: recognizer),",
    "Quran verse recognizer on direct text range",
)
write(ornament_path, ornament)

mushaf = read(mushaf_path)
old_verse_call = """        sizeFactor: 0.98,
      );"""
new_verse_call = """        sizeFactor: 0.98,
        recognizer: recognizer,
      );"""
mushaf = replace_once(
    mushaf,
    old_verse_call,
    new_verse_call,
    "pass recognizer to Quran verse text",
)
old_outer_recognizer = """        TextSpan(
          recognizer: recognizer,
          style: TextStyle("""
new_outer_recognizer = """        TextSpan(
          style: TextStyle("""
mushaf = replace_once(
    mushaf,
    old_outer_recognizer,
    new_outer_recognizer,
    "remove recognizer from empty outer verse span",
)
write(mushaf_path, mushaf)

# Verify the recognizer is attached to the direct verse text in the generated
# source, not merely present on a parent span with no text of its own.
ornament_check = read(ornament_path)
mushaf_check = read(mushaf_path)
if "TextSpan(text: text, recognizer: recognizer)" not in ornament_check:
    raise SystemExit("The Quran verse tap recognizer is not attached to its Arabic text.")
if "recognizer: recognizer" not in mushaf_check:
    raise SystemExit("The page reader is not passing its ayah tap recognizer to the text span.")
if "TextSpan(\n          recognizer: recognizer," in mushaf_check:
    raise SystemExit("The ayah tap recognizer is still attached to an outer empty span.")

for relative in (
    "lib/features/quran_tafseer/presentation/widgets/quran_shortcut_card.dart",
    "lib/features/shell/presentation/app_shell.dart",
):
    content = read(relative)
    if "QuranPdfReaderScreen" in content or "quran_pdf_reader_screen.dart" in content:
        raise SystemExit(f"The user-facing Quran route still points to a PDF reader: {relative}")
if "firstRefOfJuz" not in read(entities_path) or "firstRefOfHizb" not in read(entities_path):
    raise SystemExit("The bundled Mushaf juz/hizb index navigation methods were not applied.")
home_check = read(home_path)
if "WarshMushafReaderScreen" not in home_check or "printedPageForSurah" not in home_check:
    raise SystemExit("The scanned Warsh reader and its printed surah index were not applied.")

print("Scanned Warsh image reader enabled from Quran home; existing verse search, bookmarks and tafsir reader remain available; obsolete PDF viewer route removed.")
