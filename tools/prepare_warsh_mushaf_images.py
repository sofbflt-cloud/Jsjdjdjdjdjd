#!/usr/bin/env python3
"""Build a clean-edged, full-bleed image bundle for the verified Warsh Mushaf.

The original PDF is integrity-checked before extraction. Its page text is not
OCR'd, redrawn or re-typeset: only blank scan margins are trimmed at build time.
"""
from __future__ import annotations

import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import urllib.request
from pathlib import Path

from PIL import Image

EXPECTED_SIZE = 153_106_439
EXPECTED_SHA256 = "659cc4454e56b05aadc83dc2ca512c073d80ffad376071bcc7b1ff9aa59bff50"
EXPECTED_PAGES = 576
IMAGE_WIDTH = 750
IMAGE_HEIGHT = 1072
INK_THRESHOLD = 232
PADDING_X_FRACTION = 0.007
PADDING_Y_FRACTION = 0.007
SOURCE_URLS = (
    "https://www.islamdoc.com/Coran/WARSH__MADINAH.pdf",
)
ROOT = Path(sys.argv[1] if len(sys.argv) > 1 else "apps/noor")
OUTPUT = ROOT / "assets" / "warsh_mushaf"


def run(args: list[str]) -> str:
    result = subprocess.run(args, check=True, capture_output=True, text=True)
    return result.stdout


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def trim_outer_scan_margins(source: Image.Image) -> Image.Image:
    """Crop near-white scan margins while preserving printed ink and ornaments."""
    image = source.convert("RGB")
    grayscale = image.convert("L")
    ink_mask = grayscale.point(
        lambda value: 255 if value < INK_THRESHOLD else 0
    )
    bounds = ink_mask.getbbox()
    if bounds is None:
        return image

    left, top, right, bottom = bounds
    content_width = right - left
    content_height = bottom - top
    # Refuse an aggressive crop when the page does not look like a normal
    # printed scan (e.g. a mostly blank front-matter page).
    if content_width < image.width * 0.52 or content_height < image.height * 0.58:
        return image

    pad_x = max(8, round(image.width * PADDING_X_FRACTION))
    pad_y = max(8, round(image.height * PADDING_Y_FRACTION))
    crop = (
        max(0, left - pad_x),
        max(0, top - pad_y),
        min(image.width, right + pad_x),
        min(image.height, bottom + pad_y),
    )
    if crop[2] - crop[0] < image.width * 0.60:
        return image
    return image.crop(crop)


def save_clean_page(source: Path, destination: Path) -> tuple[int, int]:
    with Image.open(source) as opened:
        cleaned = trim_outer_scan_margins(opened)
    cleaned.save(
        destination,
        format="JPEG",
        quality=95,
        subsampling=0,
        optimize=True,
    )
    return cleaned.size


def download(destination: Path) -> None:
    local_source = os.environ.get("WARSH_MUSHAF_SOURCE_PDF")
    if local_source:
        source_path = Path(local_source)
        if not source_path.is_file():
            raise SystemExit(f"WARSH_MUSHAF_SOURCE_PDF is not a file: {source_path}")
        shutil.copyfile(source_path, destination)
        actual_size = destination.stat().st_size
        actual_hash = sha256(destination)
        if actual_size != EXPECTED_SIZE or actual_hash != EXPECTED_SHA256:
            destination.unlink(missing_ok=True)
            raise SystemExit(
                f"Local source integrity mismatch: bytes={actual_size}, sha256={actual_hash}"
            )
        return

    errors: list[str] = []
    for url in SOURCE_URLS:
        try:
            request = urllib.request.Request(
                url,
                headers={"User-Agent": "Noor-Warsh-Mushaf-Build/1.0"},
            )
            with urllib.request.urlopen(request, timeout=90) as response:
                with destination.open("wb") as output:
                    shutil.copyfileobj(response, output, length=1024 * 1024)
            actual_size = destination.stat().st_size
            actual_hash = sha256(destination)
            if actual_size != EXPECTED_SIZE or actual_hash != EXPECTED_SHA256:
                destination.unlink(missing_ok=True)
                raise ValueError(
                    f"Source integrity mismatch: bytes={actual_size}, sha256={actual_hash}"
                )
            return
        except Exception as error:
            destination.unlink(missing_ok=True)
            errors.append(f"{url}: {error}")
    raise SystemExit("Could not obtain the verified Warsh Mushaf:" + chr(10) + chr(10).join(errors))


def verify_pdf(pdf: Path) -> None:
    info = run(["pdfinfo", str(pdf)])
    match = re.search("^Pages:[ ]+([0-9]+)[ ]*$", info, re.MULTILINE)
    if match is None or int(match.group(1)) != EXPECTED_PAGES:
        reported = match.group(1) if match else "no page count"
        raise SystemExit(f"Expected {EXPECTED_PAGES} PDF pages; pdfinfo reported {reported}.")


def main() -> None:
    if not ROOT.is_dir():
        raise SystemExit(f"Flutter app directory is missing: {ROOT}")
    OUTPUT.mkdir(parents=True, exist_ok=True)

    with tempfile.TemporaryDirectory(prefix="warsh-mushaf-") as temporary:
        work = Path(temporary)
        pdf = work / "warsh_madinah_verified.pdf"
        download(pdf)
        verify_pdf(pdf)

        # The cover is the only page composed from multiple image/vector layers.
        cover_prefix = work / "cover"
        run([
            "pdftoppm", "-f", "1", "-l", "1", "-r", "144",
            "-jpeg", "-jpegopt", "quality=95", "-singlefile",
            str(pdf), str(cover_prefix),
        ])
        cover = Path(str(cover_prefix) + ".jpg")
        if not cover.is_file():
            raise SystemExit("The composite cover page was not rasterized.")
        with Image.open(cover) as image:
            image.verify()
        save_clean_page(cover, OUTPUT / "page_001.jpg")

        # Pages 2–576 are embedded JPEG scans; extract, trim only the blank
        # perimeter, and re-encode at high quality for a full-bleed app display.
        prefix = work / "page"
        run([
            "pdfimages", "-j", "-f", "2", "-l", str(EXPECTED_PAGES),
            str(pdf), str(prefix),
        ])
        extracted = sorted(work.glob("page-*.jpg"))
        if len(extracted) != EXPECTED_PAGES - 1:
            raise SystemExit(
                f"Expected {EXPECTED_PAGES - 1} embedded page scans, found {len(extracted)}."
            )

        for pdf_page, image_path in enumerate(extracted, start=2):
            with Image.open(image_path) as image:
                image.verify()
            with Image.open(image_path) as image:
                if image.size != (IMAGE_WIDTH, IMAGE_HEIGHT):
                    raise SystemExit(
                        f"PDF page {pdf_page} has unexpected scan dimensions {image.size}."
                    )
            saved_size = save_clean_page(
                image_path,
                OUTPUT / f"page_{pdf_page:03d}.jpg",
            )
            if saved_size[0] < 500 or saved_size[1] < 750:
                raise SystemExit(
                    f"Page {pdf_page} was cropped below the safe dimensions: {saved_size}."
                )

        pages = sorted(OUTPUT.glob("page_*.jpg"))
        expected_names = [
            f"page_{number:03d}.jpg"
            for number in range(1, EXPECTED_PAGES + 1)
        ]
        actual_names = [path.name for path in pages]
        if actual_names != expected_names:
            raise SystemExit("The generated image set is incomplete or out of order.")

        total_bytes = 0
        size_samples: list[list[int]] = []
        for number, image_path in enumerate(pages, start=1):
            with Image.open(image_path) as image:
                image.verify()
            with Image.open(image_path) as image:
                if image.width < 500 or image.height < 750:
                    raise SystemExit(f"Page {number} has invalid dimensions {image.size}.")
                if number in (1, 2, 288, 576):
                    size_samples.append([image.width, image.height])
            total_bytes += image_path.stat().st_size

        manifest = {
            "edition": "Madinah Mushaf — Warsh narration",
            "source_sha256": EXPECTED_SHA256,
            "source_bytes": EXPECTED_SIZE,
            "pdf_pages": EXPECTED_PAGES,
            "image_pages": EXPECTED_PAGES,
            "page_numbering": {
                "front_matter_pdf_pages": [1, 2, 3],
                "quran_printed_pages": 559,
                "quran_pdf_pages": [4, 562],
                "back_matter_pdf_pages": [563, 576],
                "surah_index_pdf_pages": [574, 575],
            },
            "embedded_scan_dimensions": [IMAGE_WIDTH, IMAGE_HEIGHT],
            "trimmed_outer_white_margins": True,
            "trim_ink_threshold_grayscale": INK_THRESHOLD,
            "trim_padding_fraction": [PADDING_X_FRACTION, PADDING_Y_FRACTION],
            "display_policy": "preserve full scanned page bounds; no viewport crop or rounded corners",
            "sample_clean_page_dimensions": size_samples,
            "cover_render_dpi": 144,
            "generated_image_bytes": total_bytes,
        }
        (OUTPUT / "manifest.json").write_text(
            json.dumps(manifest, ensure_ascii=False, indent=2) + chr(10),
            encoding="utf-8",
        )
        print(
            f"Warsh image bundle verified: {len(pages)}/{EXPECTED_PAGES} pages, "
            f"{total_bytes} bytes; blank scan borders trimmed without OCR."
        )


if __name__ == "__main__":
    main()
