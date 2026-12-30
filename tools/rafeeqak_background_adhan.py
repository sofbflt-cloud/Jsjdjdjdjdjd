#!/usr/bin/env python3
"""Apply the tested background-adhan Android implementation to clean assemblies.

The release workflow starts from a pinned upstream source archive, not from the
app directory committed on main. Keep the adhan domain model and native alarm
files as reviewable templates so upstream refreshes retain the alarm, lock-screen
recovery and playback contracts.
"""
from __future__ import annotations

import sys
from pathlib import Path

ROOT = Path(sys.argv[1]).resolve()
TEMPLATES = Path(__file__).resolve().parent / "templates" / "background_adhan"

FILES = {
    "app_shell.dart": (
        "lib/features/shell/presentation/app_shell.dart",
        (
            "allowSnoozed: isSnooze",
            "onStopAdhan:",
            "onSnooze:",
            "_scheduleMaintenanceRequested",
            "ref.listen<AppSettings>",
        ),
    ),
    "prayer_commitment_screen.dart": (
        "lib/features/prayer_engine/presentation/screens/prayer_commitment_screen.dart",
        (
            "onStopAdhan",
            "onSnooze",
            "إيقاف صوت الأذان",
            "تأجيل 5 دقائق",
            "minutes remaining",
            "prayerStarted",
        ),
    ),
    "adhan_sound.dart": (
        "lib/features/prayer_engine/domain/entities/adhan_sound.dart",
        (
            "quietChannelId = 'awan.adhan.quiet-v4'",
            "static Set<String> get allChannelIds",
            "static AdhanSound fromWire(String? wire)",
        ),
    ),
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
            "if (latest.isAutoSilentEnabled)",
            "requestAdhanBackgroundAccess()",
            "The full adhan will play for this prayer.",
            "إغلاق التطبيق",
        ),
    ),
    "AdhanAlarm.kt": (
        "android/app/src/main/kotlin/com/saip/awan/AdhanAlarm.kt",
        (
            "setFullScreenIntent(open, isPrayerAdhan && canUseFullScreen)",
            "fun rearmAfterClockChange(context: Context)",
            "fun snooze(context: Context, adhanPayload: String)",
            "MISSED_PRAYER_GRACE_MS",
            "class AdhanStopReceiver",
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
            'android:name=".AdhanStopReceiver"',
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
            "payload.startsWith(\"prayer-snooze:\")",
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
    if ("AdhanAlarmReceiver" not in manifest or
        "AdhanBootReceiver" not in manifest or
        "AdhanStopReceiver" not in manifest):
        raise SystemExit("AndroidManifest is missing an adhan, boot or stop receiver.")
    playback_path = ROOT / "android/app/src/main/kotlin/com/saip/awan/AdhanPlaybackService.kt"
    if ".AdhanPlaybackService" not in manifest or not playback_path.is_file():
        raise SystemExit("The full-length foreground adhan playback service is missing.")
    playback = playback_path.read_text(encoding="utf-8")
    if "FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK" not in playback or "player.setDataSource" not in playback:
        raise SystemExit("The adhan playback service is missing its foreground/audio contract.")
    if ("rearmAfterTimeZoneChange" not in native or
        "rearmAfterClockChange" not in native or
        "MISSED_PRAYER_GRACE_MS" not in native or
        "snooze(context: Context, adhanPayload: String)" not in native or
        "ACTION_MY_PACKAGE_REPLACED" not in native):
        raise SystemExit("Adhan recovery, clock changes, snooze or app-update handling is missing.")


    schedule_section = native.split("fun schedule(", 1)[1].split("fun cancelAll(", 1)[0]
    if schedule_section.count('val payload = entry.optString("payload")') != 1:
        raise SystemExit("AdhanAlarm.schedule must declare the payload only once.")
    if native.count("private fun cancelArmed(context: Context, manager: AlarmManager)") != 1:
        raise SystemExit("AdhanAlarm.cancelArmed declaration is malformed or duplicated.")
    main_activity = (ROOT / FILES["MainActivity.kt"][0]).read_text(encoding="utf-8")
    if '"stopPlayback"' not in main_activity or '"snooze"' not in main_activity:
        raise SystemExit("MainActivity is missing the adhan stop or snooze method-channel action.")
    app_shell = (ROOT / FILES["app_shell.dart"][0]).read_text(encoding="utf-8")
    if ("allowSnoozed: isSnooze" not in app_shell or
        "onStopAdhan:" not in app_shell or
        "onSnooze:" not in app_shell):
        raise SystemExit("AppShell does not route the snoozed event or focus controls.")
    focus_screen = (ROOT / FILES["prayer_commitment_screen.dart"][0]).read_text(encoding="utf-8")
    if ("تأجيل 5 دقائق" not in focus_screen or
        "إيقاف صوت الأذان" not in focus_screen or
        "minutes remaining" not in focus_screen):
        raise SystemExit("Prayer focus screen is missing stop, snooze or remaining-time controls.")
    print(
        "Background adhan integration applied: exact alarms, sound channels, "
        "lock-screen full-screen intent, boot receiver and guided permissions."
    )


if __name__ == "__main__":
    main()
