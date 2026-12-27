#!/usr/bin/env python3
"""Second polish pass: clean Mushaf, compact tafsir and tactile digital tasbih."""
from __future__ import annotations
import shutil
import sys
from pathlib import Path

ROOT = Path(sys.argv[1] if len(sys.argv) > 1 else "apps/noor")
TOOLS = Path(__file__).resolve().parent

def read(relative: str) -> str:
    path = ROOT / relative
    if not path.is_file():
        raise SystemExit("Required source file missing: " + str(path))
    return path.read_text(encoding="utf-8")

def write(relative: str, value: str) -> None:
    path = ROOT / relative
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(value, encoding="utf-8")

def replace_once(source: str, old: str, new: str, label: str) -> str:
    count = source.count(old)
    if count != 1:
        raise SystemExit(f"{label}: expected one match, found {count}")
    return source.replace(old, new, 1)

def copy_template(filename: str, destination: str) -> None:
    source = TOOLS / "rafeeqak_templates" / filename
    if not source.is_file():
        raise SystemExit("Missing v2 template: " + str(source))
    target = ROOT / destination
    target.parent.mkdir(parents=True, exist_ok=True)
    template = source.read_text(encoding="utf-8")
    template = template.replace(chr(92) + chr(36) + "{", chr(36) + "{")
    target.write_text(template, encoding="utf-8")

copy_template(
    "mushaf_page_view_v2.dart",
    "lib/features/quran_tafseer/presentation/widgets/mushaf_page_view.dart",
)
copy_template(
    "tafsir_sheet_v2.dart",
    "lib/features/quran_tafseer/presentation/widgets/tafsir_sheet.dart",
)

# Every verse tap opens the compact commentary sheet.
reader_path = "lib/features/quran_tafseer/presentation/screens/quran_reader_screen.dart"
reader = read(reader_path)
reader = reader.replace(
    "import 'package:awan/features/knowledge_graph/presentation/screens/graph_screen.dart';\n",
    "",
)
reader = replace_once(
    reader,
    "onAyahTap: (AyahRef aref) => _openAyah(aref, numbering, similarIds),",
    "onAyahTap: _openAyah,",
    "page ayah callback",
)
reader = replace_once(
    reader,
    "onTap: () => _openAyah(aref, numbering, similarIds),",
    "onTap: () => _openAyah(aref),",
    "surah ayah callback",
)
start = reader.find("  /// Opening a verse:")
end = reader.find("\n  // ------------------------------------------------------------------- marker", start)
if start < 0 or end < 0:
    raise SystemExit("Could not locate Quran ayah action")
reader = reader[:start] + """  /// Tapping any verse opens its commentary over the page being read.
  void _openAyah(AyahRef aref) {
    _remember(aref);
    showTafsirSheet(context, ref, aref);
  }
""" + reader[end:]
write(reader_path, reader)

# Retain the tasbih count/history logic, replacing only screen composition.
tasbih_path = "lib/features/tasbih/presentation/screens/tasbih_screen.dart"
tasbih = read(tasbih_path)
method_path = TOOLS / "rafeeqak_templates" / "tasbih_build_method_v2.dart"
method = method_path.read_text(encoding="utf-8")
method = method.replace(chr(92) + chr(36) + "{", chr(36) + "{")
start = tasbih.find("  @override\n  Widget build(BuildContext context) {")
end = tasbih.find("\n}\n\nclass _TasbihStat", start)
if start < 0 or end < 0:
    raise SystemExit("Could not locate TasbihScreen build method")
tasbih = tasbih[:start] + method.rstrip() + tasbih[end:]
tasbih = replace_once(
    tasbih,
    "    final double rx = size.width * 0.43;\n    final double ry = size.height * 0.39;",
    "    final double rx = size.shortestSide * 0.405;\n    final double ry = size.shortestSide * 0.405;",
    "make the misbaha bead loop circular",
)
write(tasbih_path, tasbih)
print("Mushaf, ayah-to-tafsir interaction and tasbih v2 applied.")
