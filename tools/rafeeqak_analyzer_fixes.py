#!/usr/bin/env python3
"""Idempotent fixes for reviewed handwritten Dart analyzer warnings."""
from __future__ import annotations

import sys
from pathlib import Path

ROOT = Path(sys.argv[1] if len(sys.argv) > 1 else "apps/noor")


def patch(relative: str, old: str, new: str, label: str) -> None:
    target = ROOT / relative
    if not target.is_file():
        raise SystemExit(f"Required analyzer-fix source file is missing: {target}")
    source = target.read_text(encoding="utf-8")
    count = source.count(old)
    if count == 0:
        if new in source:
            return
        raise SystemExit(f"{label}: expected original or already-fixed text")
    if count != 1:
        raise SystemExit(f"{label}: expected one match, found {count}")
    target.write_text(source.replace(old, new, 1), encoding="utf-8")


patch(
    "lib/core/utils/maps_launcher.dart",
    "        return launchUrl(uri, mode: LaunchMode.externalApplication);",
    "        return await launchUrl(uri, mode: LaunchMode.externalApplication);",
    "await Google Maps launch fallback",
)
adhkar_path = "lib/features/adhkar/presentation/screens/adhkar_screen.dart"
adhkar_source = (ROOT / adhkar_path).read_text(encoding="utf-8")
if "AdhkarReminderSettings" not in adhkar_source and "AdhkarReminders" not in adhkar_source:
    patch(
        adhkar_path,
        "import 'package:awan/features/adhkar/data/adhkar_reminders.dart';\\n",
        "",
        "remove unused adhkar reminders import",
    )

patch(
    "lib/features/hadith/presentation/screens/hadith_research_screen.dart",
    "import 'package:awan/features/hadith/presentation/providers/hadith_providers.dart';\n",
    "",
    "remove unused hadith research provider import",
)
shell_path = "lib/features/shell/presentation/app_shell.dart"
shell_source = (ROOT / shell_path).read_text(encoding="utf-8")
if "settingsControllerProvider" not in shell_source and "SettingsController" not in shell_source:
    patch(
        shell_path,
        "import 'package:awan/core/settings/settings_controller.dart';\\n",
        "",
        "remove unused shell settings controller import",
    )

patch(
    "test/hadith_test.dart",
    "(books as List<dynamic>).map((dynamic b) => (b as Map)['key']).toList(),",
    "books.map((dynamic b) => (b as Map)['key']).toList(),",
    "remove redundant hadith test cast",
)

# Re-read the source and fail if any of the five reviewed diagnostics remain.
checks = {
    "lib/core/utils/maps_launcher.dart": "        return launchUrl(uri, mode: LaunchMode.externalApplication);",
    "lib/features/hadith/presentation/screens/hadith_research_screen.dart": "import 'package:awan/features/hadith/presentation/providers/hadith_providers.dart';",
    "test/hadith_test.dart": "(books as List<dynamic>).map((dynamic b) => (b as Map)['key']).toList(),",
}
for relative, forbidden in checks.items():
    if forbidden in (ROOT / relative).read_text(encoding="utf-8"):
        raise SystemExit(f"Reviewed Dart analyzer warning remains in {relative}")

adhkar_source = (ROOT / "lib/features/adhkar/presentation/screens/adhkar_screen.dart").read_text(encoding="utf-8")
if "AdhkarReminderSettings" not in adhkar_source and "AdhkarReminders" not in adhkar_source:
    if "import 'package:awan/features/adhkar/data/adhkar_reminders.dart';" in adhkar_source:
        raise SystemExit("Unused adhkar reminders import remains")

shell_source = (ROOT / "lib/features/shell/presentation/app_shell.dart").read_text(encoding="utf-8")
if "settingsControllerProvider" not in shell_source and "SettingsController" not in shell_source:
    if "import 'package:awan/core/settings/settings_controller.dart';" in shell_source:
        raise SystemExit("Unused settings controller import remains")

print("Applied and verified reviewed handwritten Dart analyzer fixes.")
