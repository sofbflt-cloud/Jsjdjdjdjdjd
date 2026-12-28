#!/usr/bin/env python3
"""Apply the tested background-adhan Android implementation to clean assemblies.

The release workflow starts from a pinned upstream source archive, not from the
app directory committed on main. Keep these five product-owned files as
reviewable templates so the assembled APK retains the exact-alarm permission
flow and the native alarm receiver when the upstream archive is refreshed.
"""
from __future__ import annotations

import sys
from pathlib import Path

ROOT = Path(sys.argv[1]).resolve()
TEMPLATES = Path(__file__).resolve().parent / "templates" / "background_adhan"

FILES = {
    "notification_service.dart": (
        "lib/core/services/notification_service.dart",
        (
            "requestAdhanBackgroundAccess()",
            "requestExactAlarmsPermission()",
            "requestFullScreenIntentPermission()",
            "android_adhan_schedule_partial",
        ),
    ),
    "adhan_alerts_screen.dart": (
        "lib/features/settings/presentation/screens/adhan_alerts_screen.dart",
        (
            "_enableBackgroundAdhan",
            "requestAdhanBackgroundAccess()",
            "إغلاق التطبيق",
        ),
    ),
    "AdhanAlarm.kt": (
        "android/app/src/main/kotlin/com/saip/awan/AdhanAlarm.kt",
        (
            "setFullScreenIntent(open, isPrayerAdhan)",
            "fun schedule(context: Context, items: List<Map<String, Any?>>): Int",
            "setExactAndAllowWhileIdle",
        ),
    ),
    "MainActivity.kt": (
        "android/app/src/main/kotlin/com/saip/awan/MainActivity.kt",
        (
            "ADHAN_ALARMS_CHANNEL",
            "applyPrayerAlarmWindowFlags",
            "AdhanAlarm.schedule(this, items)",
        ),
    ),
    "AndroidManifest.xml": (
        "android/app/src/main/AndroidManifest.xml",
        (
            "android.permission.SCHEDULE_EXACT_ALARM",
            "android.permission.USE_FULL_SCREEN_INTENT",
            'android:showWhenLocked="true"',
            'android:turnScreenOn="true"',
        ),
    ),
}


def main() -> None:
    if not ROOT.is_dir():
        raise SystemExit(f"NOOR source directory does not exist: {ROOT}")

    for template_name, (relative_target, required) in FILES.items():
        template = TEMPLATES / template_name
        if not template.is_file():
            raise SystemExit(f"Background adhan template is missing: {template}")

        source = template.read_text(encoding="utf-8")
        missing = [marker for marker in required if marker not in source]
        if missing:
            raise SystemExit(
                f"Background adhan template {template_name} is incomplete: "
                + ", ".join(missing)
            )

        target = ROOT / relative_target
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(source, encoding="utf-8")

    # Cross-check the manifest and the native receiver after copying, so a
    # renamed package or missing receiver cannot silently create dead alarms.
    manifest = (ROOT / FILES["AndroidManifest.xml"][0]).read_text(encoding="utf-8")
    native = (ROOT / FILES["AdhanAlarm.kt"][0]).read_text(encoding="utf-8")
    if "com.saip.awan.ADHAN_ALARM" not in native:
        raise SystemExit("The native adhan broadcast action is missing.")
    if "AdhanAlarmReceiver" not in manifest or "AdhanBootReceiver" not in manifest:
        raise SystemExit("AndroidManifest is missing the adhan or boot receiver.")

    print(
        "Background adhan integration applied: exact alarms, sound channels, "
        "lock-screen full-screen intent, boot receiver and guided permissions."
    )


if __name__ == "__main__":
    main()
