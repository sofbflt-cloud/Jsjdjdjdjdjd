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
patch(
    "lib/features/adhkar/presentation/screens/adhkar_screen.dart",
    "import 'package:awan/features/adhkar/data/adhkar_reminders.dart';\n",
    "",
    "remove unused adhkar reminders import",
)

patch(
    "lib/features/hadith/presentation/screens/hadith_research_screen.dart",
    "import 'package:awan/features/hadith/presentation/providers/hadith_providers.dart';\n",
    "",
    "remove unused hadith research provider import",
)
patch(
    "lib/features/shell/presentation/app_shell.dart",
    "import 'package:awan/core/settings/settings_controller.dart';\n",
    "",
    "remove unused shell settings controller import",
)

patch(
    "test/hadith_test.dart",
    "(books as List<dynamic>).map((dynamic b) => (b as Map)['key']).toList(),",
    "books.map((dynamic b) => (b as Map)['key']).toList(),",
    "remove redundant hadith test cast",
)

# The workflow extracts a bundled Quran UI source archive after checkout. That
# archive can carry an older notification_service.dart and overwrite the
# diagnostics API added by the Adhan reliability work. Restore that narrow
# method after the extraction, before analysis, so the checked-out branch and
# the exact source being compiled remain consistent.
notification_service = ROOT / "lib/core/services/notification_service.dart"
if not notification_service.is_file():
    raise SystemExit(f"Required notification service is missing: {notification_service}")

diagnostics_method = """  /// Reads the native AlarmManager plan instead of trusting a stale Dart-side
  /// approximation of the number of registered alarms.
  Future<Map<String, Object?>> readAdhanScheduleDiagnostics() async {
    if (!Platform.isAndroid) {
      return <String, Object?>{
        'pending': await pendingCount(),
        'exactAllowed': true,
        'exactArmed': 0,
        'fallbackArmed': 0,
        'scheduledAt': 0,
      };
    }
    try {
      final Map<String, Object?>? diagnostics =
          await _adhanAlarms.invokeMapMethod<String, Object?>('diagnostics');
      return <String, Object?>{
        'pending': (diagnostics?['pending'] as num?)?.toInt() ?? 0,
        'exactAllowed': diagnostics?['exactAllowed'] == true,
        'exactArmed': (diagnostics?['exactArmed'] as num?)?.toInt() ?? 0,
        'fallbackArmed': (diagnostics?['fallbackArmed'] as num?)?.toInt() ?? 0,
        'scheduledAt': (diagnostics?['scheduledAt'] as num?)?.toInt() ?? 0,
      };
    } catch (error) {
      _lastError = 'adhan_schedule_diagnostics:$error';
      return <String, Object?>{
        'pending': 0,
        'exactAllowed': false,
        'exactArmed': 0,
        'fallbackArmed': 0,
        'scheduledAt': 0,
        'error': error.toString(),
      };
    }
  }

"""

notification_source = notification_service.read_text(encoding="utf-8")
if "Future<Map<String, Object?>> readAdhanScheduleDiagnostics()" not in notification_source:
    insertion_anchor = "  Future<List<PendingNotificationRequest>> _pendingOrEmpty() async {"
    count = notification_source.count(insertion_anchor)
    if count != 1:
        raise SystemExit(
            "Adhan diagnostics restoration: expected one _pendingOrEmpty anchor, "
            f"found {count}"
        )
    notification_source = notification_source.replace(
        insertion_anchor, diagnostics_method + insertion_anchor, 1
    )
    notification_service.write_text(notification_source, encoding="utf-8")

if "Future<Map<String, Object?>> readAdhanScheduleDiagnostics()" not in notification_service.read_text(encoding="utf-8"):
    raise SystemExit("Adhan schedule diagnostics API was not restored after source overrides.")


# Re-read the source and fail if any of the five reviewed diagnostics remain.
checks = {
    "lib/core/utils/maps_launcher.dart": "        return launchUrl(uri, mode: LaunchMode.externalApplication);",
    "lib/features/adhkar/presentation/screens/adhkar_screen.dart": "import 'package:awan/features/adhkar/data/adhkar_reminders.dart';",
    "lib/features/hadith/presentation/screens/hadith_research_screen.dart": "import 'package:awan/features/hadith/presentation/providers/hadith_providers.dart';",
    "lib/features/shell/presentation/app_shell.dart": "import 'package:awan/core/settings/settings_controller.dart';",
    "test/hadith_test.dart": "(books as List<dynamic>).map((dynamic b) => (b as Map)['key']).toList(),",
}
for relative, forbidden in checks.items():
    if forbidden in (ROOT / relative).read_text(encoding="utf-8"):
        raise SystemExit(f"Reviewed Dart analyzer warning remains in {relative}")

print("Applied and verified reviewed handwritten Dart analyzer fixes.")
