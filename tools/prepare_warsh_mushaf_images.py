#!/usr/bin/env python3
"""Build-time, lossless image bundle for the verified 576-page Warsh Mushaf.

The source pages are not OCR'd or re-typeset. PDF image objects are extracted
as-is; only page 1 is rasterized because it contains multiple composited layers.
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
        except Exception as error:  # report the source that failed, never accept an unverified file
            destination.unlink(missing_ok=True)
            errors.append(f"{url}: {error}")
    raise SystemExit("Could not obtain the verified Warsh Mushaf:\n" + "\n".join(errors))


def verify_pdf(pdf: Path) -> None:
    info = run(["pdfinfo", str(pdf)])
    match = re.search(r"^Pages:\s+(\d+)\s*$", info, re.MULTILINE)
    if match is None or int(match.group(1)) != EXPECTED_PAGES:
        raise SystemExit(f"Expected {EXPECTED_PAGES} PDF pages; pdfinfo reported {match.group(1) if match else 'no page count'}.")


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
        # Render the whole page (no crop) at 2x its 72-dpi source dimensions.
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
        shutil.copyfile(cover, OUTPUT / "page_001.jpg")

        # Pages 2–576 are single embedded JPEG scans. Extracting the image
        # objects avoids an unnecessary recompression and preserves full margins.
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
            shutil.copyfile(
                image_path,
                OUTPUT / f"page_{pdf_page:03d}.jpg",
            )

        pages = sorted(OUTPUT.glob("page_*.jpg"))
        expected_names = [f"page_{number:03d}.jpg" for number in range(1, EXPECTED_PAGES + 1)]
        actual_names = [path.name for path in pages]
        if actual_names != expected_names:
            raise SystemExit("The generated image set is incomplete or out of order.")

        # Verify every stored JPEG and report total uncompressed asset bytes.
        total_bytes = 0
        for number, image_path in enumerate(pages, start=1):
            with Image.open(image_path) as image:
                image.verify()
                if number > 1 and image.size != (IMAGE_WIDTH, IMAGE_HEIGHT):
                    raise SystemExit(f"Page {number} changed dimensions unexpectedly.")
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
            "cover_render_dpi": 144,
            "generated_image_bytes": total_bytes,
        }
        (OUTPUT / "manifest.json").write_text(
            json.dumps(manifest, ensure_ascii=False, indent=2) + "\n",
            encoding="utf-8",
        )
        print(
            f"Warsh image bundle verified: {len(pages)}/{EXPECTED_PAGES} pages, "
            f"{total_bytes} bytes; no OCR or Quran-text extraction."
        )


if __name__ == "__main__":
    main()
