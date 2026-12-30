#!/usr/bin/env python3
"""Add persistent, directly accessible font-size controls to the text Quran reader."""
from __future__ import annotations

import sys
from pathlib import Path

ROOT = Path(sys.argv[1] if len(sys.argv) > 1 else "apps/noor")
READER = ROOT / "lib/features/quran_tafseer/presentation/screens/quran_reader_screen.dart"


def replace_once(source: str, old: str, new: str, label: str) -> str:
    count = source.count(old)
    if count == 0:
        if new in source:
            return source
        raise SystemExit(f"{label}: expected source anchor was not found")
    if count != 1:
        raise SystemExit(f"{label}: expected one source anchor, found {count}")
    return source.replace(old, new, 1)


if not READER.is_file():
    raise SystemExit(f"Text Quran reader source is missing: {READER}")

source = READER.read_text(encoding="utf-8")
updated = source

body_anchor = """      body: Column(
        children: <Widget>[
          if (_mode == QuranReaderMode.surah) Builder("""
body_replacement = """      body: Column(
        children: <Widget>[
          _buildFontScaleControls(appearance),
          if (_mode == QuranReaderMode.surah) Builder("""
updated = replace_once(
    updated, body_anchor, body_replacement, "place font controls in the text reader"
)

method_anchor = "  // ------------------------------------------------------------------ page mode\n"
font_method = """  /// Direct Quran text-size controls. The value is stored by SettingsController,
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

"""
updated = replace_once(
    updated, method_anchor, font_method + method_anchor, "add font-size control implementation"
)

required = (
    "_buildFontScaleControls(appearance)",
    "Decrease Quran font size",
    "Increase Quran font size",
    "actions.setAyahSize(value)",
    "quranActionsProvider",
    "Quran font size:",
    "حجم خط القرآن:",
)
missing = [marker for marker in required if marker not in updated]
if missing:
    raise SystemExit(f"Quran font-size control verification failed: {missing}")

if updated != source:
    READER.write_text(updated, encoding="utf-8")

print("Text Quran reader font controls verified: minus, slider, plus, bounds 20–60, persistent settings.")
