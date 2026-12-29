#!/usr/bin/env python3
"""Make the scanned Warsh Mushaf page fill the reader viewport cleanly.

This runs after quran-source-overrides.tar.xz is extracted in CI, so the
layout improvement is applied to the exact reader sources used for the APK.
"""
from __future__ import annotations

import re
import sys
from pathlib import Path


def patch_reader(root: Path) -> None:
    reader = (
        root
        / "lib/features/quran_tafseer/presentation/screens/"
        / "warsh_mushaf_reader_screen.dart"
    )
    if not reader.is_file():
        raise SystemExit(f"Warsh reader source is missing: {reader}")

    source = reader.read_text(encoding="utf-8")
    updated = source

    # Keep page proportions, but fill the available viewport. The source
    # scans include a wide outer paper border; BoxFit.cover removes the
    # unused gutters while retaining a sharp, undistorted page.
    image_start = updated.find("Image.asset(")
    if image_start < 0:
        raise SystemExit("Could not locate the Warsh page Image.asset widget.")

    image_end = updated.find("errorBuilder:", image_start)
    if image_end < 0:
        image_end = min(len(updated), image_start + 3000)
    image_block = updated[image_start:image_end]

    fit_match = re.search(r"(?m)^([ \t]*)fit:\s*BoxFit\.(?:contain|cover),", image_block)
    if fit_match is None:
        raise SystemExit("Could not locate the Warsh page image fit setting.")

    indent = fit_match.group(1)
    replacement = (
        f"{indent}fit: BoxFit.cover,\n"
        f"{indent}alignment: Alignment.center,\n"
        f"{indent}filterQuality: FilterQuality.high,"
    )
    image_block = (
        image_block[:fit_match.start()]
        + replacement
        + image_block[fit_match.end():]
    )
    updated = updated[:image_start] + image_block + updated[image_end:]

    # Do not allow the zoom surface to expose blank space around the image.
    margin_pattern = re.compile(
        r"(?m)^([ \t]*)boundaryMargin:\s*(?:const )?EdgeInsets\.all\(24\),$"
    )
    margin_match = margin_pattern.search(updated)
    if margin_match is not None:
        indent = margin_match.group(1)
        viewer_replacement = (
            f"{indent}boundaryMargin: EdgeInsets.zero,\n"
            f"{indent}clipBehavior: Clip.hardEdge,"
        )
        updated = (
            updated[:margin_match.start()]
            + viewer_replacement
            + updated[margin_match.end():]
        )
    elif not (
        "boundaryMargin: EdgeInsets.zero," in updated
        and "clipBehavior: Clip.hardEdge," in updated
    ):
        raise SystemExit("Could not safely update the Warsh zoom viewport bounds.")

    if (
        "fit: BoxFit.cover," not in updated
        or "alignment: Alignment.center," not in updated
        or "filterQuality: FilterQuality.high," not in updated
        or "boundaryMargin: EdgeInsets.zero," not in updated
        or "clipBehavior: Clip.hardEdge," not in updated
    ):
        raise SystemExit("Warsh Mushaf display verification failed after patching.")

    if updated != source:
        reader.write_text(updated, encoding="utf-8")
    print(
        "Warsh Mushaf display updated: full-viewport proportional page, "
        "centered crop, high-quality scaling, and clipped zoom bounds."
    )


if __name__ == "__main__":
    app_root = Path(sys.argv[1] if len(sys.argv) > 1 else "apps/noor")
    patch_reader(app_root)
