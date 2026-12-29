#!/usr/bin/env python3
"""Apply the Warsh reader and tafsir UI after uploaded Quran source overrides."""
from __future__ import annotations

import re
import sys
from pathlib import Path


def patch_reader(root: Path) -> None:
    reader = root / "lib/features/quran_tafseer/presentation/screens/warsh_mushaf_reader_screen.dart"
    if not reader.is_file():
        raise SystemExit(f"Warsh reader source is missing: {reader}")

    source = reader.read_text(encoding="utf-8")
    updated = source
    image_start = updated.find("Image.asset(")
    if image_start < 0:
        raise SystemExit("Could not locate the Warsh page Image.asset widget.")
    image_end = updated.find("errorBuilder:", image_start)
    if image_end < 0:
        image_end = min(len(updated), image_start + 3000)
    image_block = updated[image_start:image_end]
    fit_match = re.search(r"(?m)^([ ]*)fit: *BoxFit[.](?:contain|cover),", image_block)
    if fit_match is None:
        raise SystemExit("Could not locate the Warsh page image fit setting.")

    image_lines = image_block.splitlines()
    fit_line = next((i for i, line in enumerate(image_lines) if line.lstrip().startswith("fit:")), None)
    if fit_line is None:
        raise SystemExit("Could not identify the Warsh image fit line.")
    indent = image_lines[fit_line][:len(image_lines[fit_line]) - len(image_lines[fit_line].lstrip())]
    image_lines[fit_line] = indent + "fit: BoxFit.cover,"

    alignment_line = next((i for i, line in enumerate(image_lines) if line.lstrip().startswith("alignment:")), None)
    if alignment_line is None:
        image_lines.insert(fit_line + 1, indent + "alignment: Alignment.center,")
    else:
        image_lines[alignment_line] = indent + "alignment: Alignment.center,"

    quality_line = next((i for i, line in enumerate(image_lines) if line.lstrip().startswith("filterQuality:")), None)
    if quality_line is None:
        alignment_line = next(i for i, line in enumerate(image_lines) if "alignment:" in line)
        image_lines.insert(alignment_line + 1, indent + "filterQuality: FilterQuality.high,")
    else:
        image_lines[quality_line] = indent + "filterQuality: FilterQuality.high,"

    newline = chr(10)
    image_block = newline.join(image_lines) + (newline if updated[image_start:image_end].endswith(newline) else "")
    updated = updated[:image_start] + image_block + updated[image_end:]

    margin_pattern = re.compile(r"(?m)^([ ]*)boundaryMargin: *(?:const )?EdgeInsets[.]all[(]24[)],$")
    margin_match = margin_pattern.search(updated)
    if margin_match is not None:
        indent = margin_match.group(1)
        replacement = indent + "boundaryMargin: EdgeInsets.zero," + newline + indent + "clipBehavior: Clip.hardEdge,"
        updated = updated[:margin_match.start()] + replacement + updated[margin_match.end():]

    if "fit: BoxFit.cover," not in updated or "alignment: Alignment.center," not in updated or "filterQuality: FilterQuality.high," not in updated:
        raise SystemExit("Warsh Mushaf display verification failed after patching.")
    if updated != source:
        reader.write_text(updated, encoding="utf-8")
    print("Warsh reader updated: full viewport, zero viewer margin, sharp scaling.")


def patch_quran_home(root: Path) -> None:
    home = root / "lib/features/quran_tafseer/presentation/screens/quran_home_screen.dart"
    if not home.is_file():
        raise SystemExit(f"Quran home screen source is missing: {home}")
    source = home.read_text(encoding="utf-8")
    updated = source

    newline = chr(10)
    import_line = "import 'package:awan/features/quran_tafseer/presentation/screens/quran_search_screen.dart';"
    tafsir_import = "import 'package:awan/features/quran_tafseer/presentation/screens/tafsir_library_screen.dart';"
    if tafsir_import not in updated:
        if import_line not in updated:
            raise SystemExit("Could not find the Quran home screen import anchor.")
        updated = updated.replace(import_line, import_line + newline + tafsir_import, 1)

    anchor = "            const SizedBox(height: 10)," + newline + "            _ResumeCard("
    if "TafsirLibraryScreen()" not in updated:
        if updated.count(anchor) != 1:
            raise SystemExit("Could not safely locate the Quran home resume-card anchor.")
        card = """            const SizedBox(height: 10),\n            Card(
              elevation: 0,
              color: palette.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: palette.accent.withOpacity(0.32)),
              ),
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                leading: Icon(Icons.menu_book_rounded, color: palette.accent, size: 30),
                title: Text(
                  isArabic ? 'التفسير' : 'Tafsir',
                  style: TextStyle(color: palette.text, fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  isArabic
                      ? 'اختر سورة أو آية لعرض التفسير الميسّر'
                      : 'Choose a surah or ayah to read Al-Muyassar tafsir',
                  style: TextStyle(color: palette.dim),
                ),
                trailing: Icon(Icons.chevron_left, color: palette.accent),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const TafsirLibraryScreen(),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
"""
        card = card.replace(chr(92) + "n", newline)
        updated = updated.replace(anchor, card + "            _ResumeCard(", 1)

    if tafsir_import not in updated or "TafsirLibraryScreen()" not in updated:
        raise SystemExit("Tafsir entry-point verification failed.")
    if updated != source:
        home.write_text(updated, encoding="utf-8")
    print("Quran home updated: Tafsir entry added.")


if __name__ == "__main__":
    app_root = Path(sys.argv[1] if len(sys.argv) > 1 else "apps/noor")
    patch_reader(app_root)
    patch_quran_home(app_root)
