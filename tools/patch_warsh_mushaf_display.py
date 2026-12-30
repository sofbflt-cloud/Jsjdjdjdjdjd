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

    # Replace the whole image subtree. Do not use BoxFit.cover or a scale
    # transform: either can crop the printed Qur'an at the edges on tall phones.
    # The page is trimmed safely in prepare_warsh_mushaf_images.py before it is
    # bundled, then contained at its original aspect ratio here.
    image_start = updated.find("                      final Widget image = ")
    image_end = updated.find("                      if (!_nightMode) {", image_start)
    if image_start < 0 or image_end < 0 or image_end <= image_start:
        raise SystemExit("Could not safely locate the Warsh page image subtree.")

    image_widget = """                      final Widget image = ClipRect(
                        child: Semantics(
                          image: true,
                          label: _pageDescription(page),
                          child: SizedBox.expand(
                            child: Image.asset(
                              _assetForPage(page),
                              fit: BoxFit.contain,
                              alignment: Alignment.center,
                              filterQuality: FilterQuality.high,
                              errorBuilder: (context, error, stackTrace) =>
                                  Center(
                                child: Padding(
                                  padding: const EdgeInsets.all(24),
                                  child: Text(
                                    _isArabic
                                        ? 'صور المصحف غير موجودة في هذه النسخة. أعد بناء التطبيق مع خطوة تجهيز صور ورش.'
                                        : 'Mushaf images are missing from this build. Rebuild the app with the Warsh image preparation step.',
                                    textAlign: TextAlign.center,
                                    style: theme.textTheme.bodyLarge,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
"""
    updated = updated[:image_start] + image_widget + updated[image_end:]

    # Replacing the zoom/pan image wrapper makes its old page-surface local
    # redundant. Remove its declaration from source archives that still
    # contain it, otherwise Flutter analysis fails with unused_local_variable.
    updated, page_surface_count = re.subn(
        r"(?ms)^[ \t]*(?:(?:final|const|var)\s+)?(?:[A-Za-z_]\w*(?:<[^;\n]+>)?\s+)?pageSurface\s*=.*?;\s*",
        "",
        updated,
    )
    if re.search(r"\bpageSurface\b", updated):
        raise SystemExit("Obsolete pageSurface reference remains after removing its unused declaration.")


    # The page itself must not capture one-finger drag gestures. PageView alone
    # owns horizontal swipes, so one swipe always advances exactly one page.
    # Older uploaded archives contain slightly different formatting for the
    # same controller members. Remove them by declaration/signature rather than
    # relying on a byte-for-byte indentation layout.
    updated, _ = re.subn(
        r"(?ms)^[ \t]*final\s+Map<[^;\n]*_zoomControllers\s*=.*?;\s*",
        "",
        updated,
    )
    updated, _ = re.subn(
        r"(?ms)^[ \t]*TransformationController\s+_zoomControllerForPage\s*\([^)]*\)\s*(?:=>.*?;|\{.*?^  \}\s*)",
        "",
        updated,
    )
    updated, _ = re.subn(
        r"(?ms)^[ \t]*for\s*\([^)]*_zoomControllers\.values[^)]*\)\s*\{.*?^[ \t]*\}\s*",
        "",
        updated,
    )
    # Remove the obsolete reset-zoom control as a whole widget, even when the
    # source archive formats its callback over multiple lines.
    updated, zoom_button_count = re.subn(
        r"(?ms)^[ \t]*TextButton\(\s*onPressed:\s*\(\)\s*=>\s*_zoomControllerForPage\([^)]*\)\.value\s*=\s*Matrix4\.identity\(\),\s*child:\s*Text\([^)]*(?:Reset zoom|إعادة التكبير)[^)]*\),\s*\),\s*",
        "",
        updated,
    )
    updated, _ = re.subn(
        r"(?m)^[ \t]*_zoomControllerForPage\([^;\n]*\)\.value\s*=\s*Matrix4\.identity\(\);\s*\n",
        "",
        updated,
    )
    # Some uploaded archives use TextButton.icon and format the callback
    # differently. Remove the complete button containing the obsolete zoom
    # controller, balancing Dart parentheses so nested callbacks stay valid.
    while "_zoomControllerForPage" in updated:
        marker_index = updated.find("_zoomControllerForPage")
        widget_start = updated.rfind("TextButton", 0, marker_index)
        if widget_start < 0:
            break
        opening = updated.find("(", widget_start)
        if opening < 0 or opening > marker_index:
            break

        depth = 0
        quote = None
        escaped = False
        line_comment = False
        block_comment = False
        widget_end = -1
        index = opening
        while index < len(updated):
            char = updated[index]
            following = updated[index + 1] if index + 1 < len(updated) else ""

            if line_comment:
                if char == "\n":
                    line_comment = False
                index += 1
                continue
            if block_comment:
                if char == "*" and following == "/":
                    block_comment = False
                    index += 2
                else:
                    index += 1
                continue
            if quote is not None:
                if escaped:
                    escaped = False
                elif char == "\\":
                    escaped = True
                elif char == quote:
                    quote = None
                index += 1
                continue
            if char == "/" and following == "/":
                line_comment = True
                index += 2
                continue
            if char == "/" and following == "*":
                block_comment = True
                index += 2
                continue
            if char == "'" or char == '"':
                quote = char
                index += 1
                continue
            if char == "(":
                depth += 1
            elif char == ")":
                depth -= 1
                if depth == 0:
                    widget_end = index
                    break
            index += 1

        if widget_end < 0:
            break
        cursor = widget_end + 1
        while cursor < len(updated) and updated[cursor] in " \t\r\n":
            cursor += 1
        if cursor < len(updated) and updated[cursor] == ",":
            cursor += 1
            while cursor < len(updated) and updated[cursor] in " \t\r\n":
                cursor += 1
        updated = updated[:widget_start] + updated[cursor:]

    if "_zoomControllers" in updated or "_zoomControllerForPage" in updated:
        leftovers = [
            line.strip()
            for line in updated.splitlines()
            if "_zoomControllers" in line or "_zoomControllerForPage" in line
        ]
        raise SystemExit(
            "Obsolete draggable/zoomable page controller code remains: "
            + " | ".join(leftovers[:8])
        )

    # Blend the trimmed scan perimeter into the app surface (also in dark mode)
    # instead of placing a white page card on top of the reader. The source
    # archive may wrap this declaration over several lines, so match the full
    # assignment rather than a specific formatting layout.
    updated, background_count = re.subn(
        r"(?ms)^([ \t]*)final\s+Color\s+background\s*=\s*.*?;",
        r"\1final Color background = _nightMode ? const Color(0xFF101010) : theme.scaffoldBackgroundColor;",
        updated,
        count=1,
    )
    if background_count != 1:
        candidates = [
            line.strip()
            for line in updated.splitlines()
            if "background" in line.lower() and ("Color" in line or "_nightMode" in line)
        ]
        raise SystemExit(
            "Could not locate the Warsh reader background declaration: "
            + " | ".join(candidates[:8])
        )

    # Keep the scanned paper edges square and clipped to the viewport, without
    # a rounded card or a second gesture surface.
    if "InteractiveViewer(" in updated or "Transform.scale(" in updated:
        raise SystemExit("The Warsh page must not have a draggable or scaled wrapper.")
    if "_nightMode ? const Color(0xFF101010) : theme.scaffoldBackgroundColor" not in updated:
        raise SystemExit("Warsh reader background is not blended with the app theme.")
    if "fit: BoxFit.contain," not in updated or "ClipRect(" not in image_widget:
        raise SystemExit("Warsh page full-page display verification failed.")

    # PageView must remain the sole gesture recognizer for normal page reading.
    page_view = updated.find("PageView.builder(")
    page_view_end = updated.find("itemBuilder:", page_view)
    if page_view < 0 or page_view_end < 0:
        raise SystemExit("Could not locate the Warsh PageView builder.")
    page_view_header = updated[page_view:page_view_end]
    if "physics:" not in page_view_header:
        updated = updated[:page_view_end] + "physics: const PageScrollPhysics(),\n                    " + updated[page_view_end:]

    if updated != source:
        reader.write_text(updated, encoding="utf-8")
    print("Warsh reader verified: uncropped square page edges; page swipes owned by PageView; no drag/pan wrapper.")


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
