#!/usr/bin/env python3
"""Apply the tested background-adhan Android implementation to clean assemblies.

The release workflow starts from a pinned upstream source archive, not from the
app directory committed on main. Keep these seven product-owned files as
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
            "readAndroidPermissionStatus()",
            "_initializing",
            "permissionStatus",
            "readAdhanAudioStatus()",
            "openAdhanSoundSettings()",
            "openAdhanDndSettings()",
            "_initializing",
            "scheduledDate:",
            "notificationDetails:",
        ),
    ),
    "adhkar_reminders.dart": (
        "lib/features/adhkar/data/adhkar_reminders.dart",
        (
            "Future<void> rearmDefaults()",
            "enableDefaultsForFirstRun()",
            "matchDateTimeComponents: DateTimeComponents.time",
            "scheduledDate:",
            "notificationDetails:",
        ),
    ),
    "adhan_alerts_screen.dart": (
        "lib/features/settings/presentation/screens/adhan_alerts_screen.dart",
        (
            "_enableBackgroundAdhan",
            "_adhanRearmInFlight",
            "if (settings.isAutoSilentEnabled)",
            "requestAdhanBackgroundAccess()",
            "The full adhan will play for this prayer.",
            "إغلاق التطبيق",
        ),
    ),
    "AdhanAlarm.kt": (
        "android/app/src/main/kotlin/com/saip/awan/AdhanAlarm.kt",
        (
            "setFullScreenIntent(open, isPrayerAdhan && canUseFullScreen)",
            "val isFullAdhan = channel.contains(\"s-adhan1\") || channel.contains(\"s-adhan2\")",
            "AdhanPlaybackService.start(context, title, body, channel, countdown, payload)",
            "rearmAfterTimeZoneChange",
            "fun schedule(context: Context, items: List<Map<String, Any?>>): Int",
            "setExactAndAllowWhileIdle",
            "setAlarmClock(",
            "actualPrayerAlarm",
            "AlarmClockInfo",
        ),
    ),
    "MainActivity.kt": (
        "android/app/src/main/kotlin/com/saip/awan/MainActivity.kt",
        (
            "ADHAN_ALARMS_CHANNEL",
            "NotificationManagerCompat",
            "permissionStatus",
            "adhanAudioStatus",
            "openAdhanSoundSettings",
            "openAdhanDndSettings",
            "isNotificationPolicyAccessGranted",
            "alarmExecutor",
            "runOnUiThread { result.success(scheduled) }",
            "scheduleWindows(context: Context, arguments: Any?)",
            "cancelWindows(context: Context)",
            "applyPrayerAlarmWindowFlags",
            "AdhanAlarm.schedule(appContext, items)",
        ),
    ),
    "AndroidManifest.xml": (
        "android/app/src/main/AndroidManifest.xml",
        (
            "android.permission.SCHEDULE_EXACT_ALARM",
            "android.permission.USE_FULL_SCREEN_INTENT",
            "android.permission.FOREGROUND_SERVICE_MEDIA_PLAYBACK",
            'android:name=".AdhanPlaybackService"',
            'android:showWhenLocked="true"',
            'android:turnScreenOn="true"',
        ),
    ),
    "AdhanPlaybackService.kt": (
        "android/app/src/main/kotlin/com/saip/awan/AdhanPlaybackService.kt",
        (
            "class AdhanPlaybackService",
            "FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK",
            "AUDIOFOCUS_LOSS_TRANSIENT_CAN_DUCK",
            "isPhoneCallActive()",
            "Permanent audio-focus loss outside a call; keeping adhan audible.",
            "START_REDELIVER_INTENT",
            "STREAM_ALARM",
            "player.setDataSource(this, soundUri)",
            "ACTION_STOP",
            "R.raw.adhan_1",
            "R.raw.adhan_2",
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
    playback_path = ROOT / "android/app/src/main/kotlin/com/saip/awan/AdhanPlaybackService.kt"
    if ".AdhanPlaybackService" not in manifest or not playback_path.is_file():
        raise SystemExit("The full-length foreground adhan playback service is missing.")
    playback = playback_path.read_text(encoding="utf-8")
    if "FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK" not in playback or "player.setDataSource" not in playback:
        raise SystemExit("The adhan playback service is missing its foreground/audio contract.")
    if "rearmAfterTimeZoneChange" not in native or "ACTION_MY_PACKAGE_REPLACED" not in native:
        raise SystemExit("Adhan alarm recovery after timezone changes and app updates is missing.")

    print(
        "Background adhan integration applied: exact alarms, sound channels, "
        "lock-screen full-screen intent, boot receiver and guided permissions."
    )


if __name__ == "__main__":
    main()
