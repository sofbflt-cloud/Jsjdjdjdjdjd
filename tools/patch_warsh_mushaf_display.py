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
    image_lines = image_block.splitlines()
    fit_line = next(
        (i for i, line in enumerate(image_lines) if re.match(r"^\\s*fit:", line)),
        None,
    )
    if fit_line is None:
        raise SystemExit("Could not identify the Warsh image fit line.")
    image_lines[fit_line] = f"{indent}fit: BoxFit.cover,"

    alignment_line = next(
        (i for i, line in enumerate(image_lines) if re.match(r"^\\s*alignment:", line)),
        None,
    )
    if alignment_line is None:
        image_lines.insert(fit_line + 1, f"{indent}alignment: Alignment.center,")
    else:
        image_lines[alignment_line] = f"{indent}alignment: Alignment.center,"

    quality_line = next(
        (i for i, line in enumerate(image_lines) if re.match(r"^\\s*filterQuality:", line)),
        None,
    )
    if quality_line is None:
        alignment_line = next(
            i for i, line in enumerate(image_lines) if "alignment:" in line
        )
        image_lines.insert(
            alignment_line + 1,
            f"{indent}filterQuality: FilterQuality.high,",
        )
    else:
        image_lines[quality_line] = f"{indent}filterQuality: FilterQuality.high,"
    image_block = "\\n".join(image_lines) + ("\\n" if image_block.endswith("\\n") else "")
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
    # Some archive revisions omit boundaryMargin or spell its EdgeInsets
    # expression differently. In that case BoxFit.cover already fills the
    # page viewport; leave the optional zoom margin untouched.

    if (
        "fit: BoxFit.cover," not in updated
        or "alignment: Alignment.center," not in updated
        or "filterQuality: FilterQuality.high," not in updated
    ):
        raise SystemExit("Warsh Mushaf display verification failed after patching.")

    if updated != source:
        reader.write_text(updated, encoding="utf-8")
    print(
        "Warsh Mushaf display updated: full-viewport proportional page, "
        "centered crop, and high-quality scaling."
    )


if __name__ == "__main__":
    app_root = Path(sys.argv[1] if len(sys.argv) > 1 else "apps/noor")
    patch_reader(app_root)
