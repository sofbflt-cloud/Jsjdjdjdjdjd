#!/usr/bin/env python3
"""Prayer-location, adhan-audio and reader/tasbih reliability pass for Rafeeqak."""
from __future__ import annotations

import os
import re
import sys
from pathlib import Path

ROOT = Path(sys.argv[1] if len(sys.argv) > 1 else "apps/noor")


def read(path: str) -> str:
    target = ROOT / path
    if not target.is_file():
        raise SystemExit("Required file missing: " + str(target))
    return target.read_text(encoding="utf-8")


def write(path: str, value: str) -> None:
    target = ROOT / path
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_text(value, encoding="utf-8")


def once(value: str, old: str, new: str, label: str) -> str:
    count = value.count(old)
    if count != 1:
        raise SystemExit(f"{label}: expected one match, found {count}")
    return value.replace(old, new, 1)


# 1. Release version and automatic location recovery.
version = read("pubspec.yaml")
version, count = re.subn(
    r"(?m)^version:\s*1\.2\.0\+(\d+)\s*$",
    lambda match: "version: 1.2.1+" + (
        re.sub(r"\D", "", os.environ.get("GITHUB_RUN_NUMBER", "")) or match.group(1)
    ),
    version,
    count=1,
)
if count != 1:
    raise SystemExit("Could not bump Rafeeqak to 1.2.1")
write("pubspec.yaml", version)

constants = read("lib/core/constants/app_constants.dart")
constants = once(
    constants,
    "static const String appVersion = '1.2.0';",
    "static const String appVersion = '1.2.1';",
    "Dart app version",
)
write("lib/core/constants/app_constants.dart", constants)

shell_path = "lib/features/shell/presentation/app_shell.dart"
shell = read(shell_path)
old_location_start = """  Future<void> _requestFirstRunPermissions() async {
    if (ref.read(settingsProvider).onboardingSeen) return;
    try {
      await ref.read(locationActionProvider.notifier).detect();
    } catch (_) {}
"""
new_location_start = """  Future<void> _requestFirstRunPermissions() async {
    final AppSettings initialSettings = ref.read(settingsProvider);
    final bool firstRun = !initialSettings.onboardingSeen;

    // Retry automatic location recovery on later launches only when permission
    // is already granted. A declined permission must never trigger a prompt loop.
    if (initialSettings.locationMode == 'auto') {
      try {
        final service = ref.read(locationServiceProvider);
        final bool canRefresh = firstRun ||
            (await service.hasPermission() && await service.isServiceEnabled());
        if (canRefresh) {
          await ref.read(locationActionProvider.notifier).detect();
        }
      } catch (_) {}
    }
    if (!firstRun) return;
"""
shell = once(shell, old_location_start, new_location_start,
              "automatic location refresh and first-run gate")

old_runway = """      final int pending =
          await ref.read(notificationServiceProvider).pendingCount();
      if (pending >= _minimumRunway) return;

      await repository.scheduleNotifications(
        days: AppConstants.notificationDaysAhead,
      );
"""
new_runway = """      // Rebuild the OS-owned plan on every launch. Pending alarms may still be
      // numerous while referring to an old city or an old clock/timezone.
      await repository.scheduleNotifications(
        days: AppConstants.notificationDaysAhead,
      );
"""
shell = once(shell, old_runway, new_runway, "always refresh prayer alarm plan")
shell = shell.replace("  static const int _minimumRunway = 25;\n", "")
write(shell_path, shell)

# 2. A location change is a scheduler change, not merely a screen refresh.
settings_path = "lib/features/settings/presentation/screens/settings_screen.dart"
settings = read(settings_path)
settings = once(
    settings,
    """    // The engine keys its cache on the coordinates, so refreshing is enough.
    ref.invalidate(monthPrayerTimesProvider);
""",
    """    await _reschedule(context, ref);
""",
    "reschedule after automatic location detection",
)
settings = once(
    settings,
    """        );
    ref.invalidate(monthPrayerTimesProvider);
  }

  /// Summer/winter time.""",
    """        );
    await _reschedule(context, ref);
  }

  /// Summer/winter time.""",
    "reschedule after manual city selection",
)
old_reschedule = """Future<void> _reschedule(BuildContext context, WidgetRef ref) async {
  final AppLocalizations l10n = context.l10n;
  final AppSettings settings = ref.read(settingsProvider);
  final PrayerRepository repository = ref.read(prayerRepositoryProvider);

  final int armed = settings.isAdhanEnabled
"""
new_reschedule = """Future<void> _reschedule(BuildContext context, WidgetRef ref) async {
  final AppLocalizations l10n = context.l10n;
  final AppSettings settings = ref.read(settingsProvider);
  final PrayerRepository repository = ref.read(prayerRepositoryProvider);

  ref.invalidate(dayPrayerTimesProvider(ref.read(todayProvider)));
  ref.invalidate(monthPrayerTimesProvider);
  ref.invalidate(nextPrayerProvider);

  final int armed = settings.isAdhanEnabled
"""
settings = once(settings, old_reschedule, new_reschedule,
                 "invalidate all prayer time views when location or clock changes")
write(settings_path, settings)

# 3. New Android channel IDs recreate channels whose old sound was frozen as silent.
sound_path = "lib/features/prayer_engine/domain/entities/adhan_sound.dart"
sound = read(sound_path)
replacements = {
    "static const String systemAdhanChannelId = 'awan.adhan-v2';":
        "static const String systemAdhanChannelId = 'awan.adhan-v3';",
    "static const String systemReminderChannelId = 'awan.adhan.reminder.sound';":
        "static const String systemReminderChannelId = 'awan.adhan.reminder.sound-v3';",
    "static const String silentReminderChannelId = 'awan.adhan.reminder-v2';":
        "static const String silentReminderChannelId = 'awan.adhan.reminder-v3';",
    "static const String vibrateChannelId = 'awan.adhan.vibrate-v2';":
        "static const String vibrateChannelId = 'awan.adhan.vibrate-v3';",
    "static const String quietChannelId = 'awan.adhan.quiet-v2';":
        "static const String quietChannelId = 'awan.adhan.quiet-v3';",
    "'awan.adhan.s-$key'":
        "'awan.adhan.s-$key-v3'",
    "'awan.adhan.reminder.s-$key'":
        "'awan.adhan.reminder.s-$key-v3'",
}
for old, new in replacements.items():
    sound = once(sound, old, new, "version adhan notification channel")
write(sound_path, sound)

notification_path = "lib/core/services/notification_service.dart"
notification = read(notification_path)
if "sound.adhanChannelId()" not in notification or \
   "RawResourceAndroidNotificationSound(raw)" not in notification:
    raise SystemExit("Bundled adhan raw-resource channel registration is missing")
if "fatherReminderNotificationId" not in notification:
    raise SystemExit("Daily remembrance notification was unexpectedly removed")

# 4. Fix preview player state order: configure audio attributes before prepare().
main_path = "android/app/src/main/kotlin/com/saip/awan/MainActivity.kt"
native = read(main_path)
old_preview = """    private fun playPreview(name: String?) {
        stopPreview()
        if (name == null) return
        val id = resources.getIdentifier(name, "raw", packageName)
        if (id == 0) return
        val player = MediaPlayer.create(this, id) ?: return
        player.setAudioAttributes(
            AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_ALARM)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build()
        )
        player.setOnCompletionListener { stopPreview() }
        previewPlayer = player
        player.start()
    }
"""
new_preview = """    private fun playPreview(name: String?) {
        stopPreview()
        if (name == null) return
        val id = resources.getIdentifier(name, "raw", packageName)
        if (id == 0) throw IllegalArgumentException("Missing bundled sound: $name")

        // Configure alarm audio before prepare. MediaPlayer.create() prepares
        // internally, making a later attributes change fragile on some devices.
        val player = MediaPlayer()
        try {
            player.setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_ALARM)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build()
            )
            player.setDataSource(
                this,
                android.net.Uri.parse("android.resource://" + packageName + "/" + id)
            )
            player.setVolume(1.0f, 1.0f)
            player.setOnCompletionListener { stopPreview() }
            player.prepare()
            previewPlayer = player
            player.start()
        } catch (error: Exception) {
            try { player.release() } catch (_: Exception) {}
            if (previewPlayer === player) previewPlayer = null
            throw error
        }
    }
"""
native = once(native, old_preview, new_preview, "repair native adhan preview playback")
write(main_path, native)

# If Flutter channel creation was delayed, recreate the requested raw clip natively.
alarm_path = "android/app/src/main/kotlin/com/saip/awan/AdhanAlarm.kt"
alarm = read(alarm_path)
old_ensure = """        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return channelId
        if (manager.getNotificationChannel(channelId) != null) return channelId
        if (manager.getNotificationChannel(FALLBACK_CHANNEL) == null) {
            val sound = Uri.parse(
                "android.resource://\${context.packageName}/" +
                    context.resources.getIdentifier(
                        "adhan_1",
                        "raw",
                        context.packageName
                    )
            )
            val channel = NotificationChannel(
                FALLBACK_CHANNEL,
                "الأذان",
                NotificationManager.IMPORTANCE_MAX
            ).apply {
                description = "تنبيه وقت الصلاة"
                enableVibration(true)
                setSound(
                    sound,
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_ALARM)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                        .build()
                )
            }
            manager.createNotificationChannel(channel)
        }
        return FALLBACK_CHANNEL
"""
new_ensure = """        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return channelId
        if (manager.getNotificationChannel(channelId) != null) return channelId

        // Normally Flutter creates these channels before planning alarms. This
        // native fallback recreates the requested clip if that call was delayed.
        val rawName = when {
            channelId.contains("s-adhan2") -> "adhan_2"
            channelId.contains("s-tanbih1") -> "tanbih_1"
            channelId.contains("s-tanbih2") -> "tanbih_2"
            channelId.contains("s-tanbih3") -> "tanbih_3"
            channelId.contains("s-adhan1") -> "adhan_1"
            else -> null
        }
        if (rawName != null) {
            val rawId = context.resources.getIdentifier(rawName, "raw", context.packageName)
            if (rawId != 0) {
                val sound = Uri.parse("android.resource://" + context.packageName + "/" + rawId)
                val channel = NotificationChannel(
                    channelId,
                    "الأذان",
                    NotificationManager.IMPORTANCE_MAX
                ).apply {
                    description = "تنبيه وقت الصلاة"
                    enableVibration(true)
                    setSound(
                        sound,
                        AudioAttributes.Builder()
                            .setUsage(AudioAttributes.USAGE_ALARM)
                            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                            .build()
                    )
                }
                manager.createNotificationChannel(channel)
                return channelId
            }
        }

        if (manager.getNotificationChannel(FALLBACK_CHANNEL) == null) {
            val soundId = context.resources.getIdentifier(
                "adhan_1", "raw", context.packageName
            )
            if (soundId != 0) {
                val sound = Uri.parse("android.resource://" + context.packageName + "/" + soundId)
                val fallback = NotificationChannel(
                    FALLBACK_CHANNEL,
                    "الأذان",
                    NotificationManager.IMPORTANCE_MAX
                ).apply {
                    description = "تنبيه وقت الصلاة"
                    enableVibration(true)
                    setSound(
                        sound,
                        AudioAttributes.Builder()
                            .setUsage(AudioAttributes.USAGE_ALARM)
                            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                            .build()
                    )
                }
                manager.createNotificationChannel(fallback)
            }
        }
        return FALLBACK_CHANNEL
"""
old_ensure = old_ensure.replace("\\${context.packageName}", "$" + "{context.packageName}")
alarm = once(alarm, old_ensure, new_ensure, "repair native adhan channel fallback")
write(alarm_path, alarm)

# 5. Reader palette: warm paper, clear ink and a restrained accent.
appearance_path = "lib/features/quran_tafseer/presentation/quran_appearance.dart"
appearance = read(appearance_path)
colors = {
    "QuranPalette.paper => const Color(0xFFFBF7EE)":
        "QuranPalette.paper => const Color(0xFFF1EBDD)",
    "QuranPalette.sepia => const Color(0xFFF2E4CB)":
        "QuranPalette.sepia => const Color(0xFFE9D9BD)",
    "QuranPalette.dark => const Color(0xFF15171A)":
        "QuranPalette.dark => const Color(0xFF1B211D)",
    "QuranPalette.oled => const Color(0xFF000000)":
        "QuranPalette.oled => const Color(0xFF050706)",
    "QuranPalette.paper => const Color(0xFFFFFFFF)":
        "QuranPalette.paper => const Color(0xFFFAF7EF)",
    "QuranPalette.sepia => const Color(0xFFFBF0DC)":
        "QuranPalette.sepia => const Color(0xFFF4E8D2)",
    "QuranPalette.dark => const Color(0xFF1F2226)":
        "QuranPalette.dark => const Color(0xFF242D26)",
    "QuranPalette.paper => const Color(0xFF2A241C)":
        "QuranPalette.paper => const Color(0xFF30291F)",
    "QuranPalette.sepia => const Color(0xFF3A2E1E)":
        "QuranPalette.sepia => const Color(0xFF392C1F)",
    "QuranPalette.dark => const Color(0xFFF0EAE0)":
        "QuranPalette.dark => const Color(0xFFF1EBDD)",
    "QuranPalette.oled => const Color(0xFFF5F5F5)":
        "QuranPalette.oled => const Color(0xFFF1EEE6)",
    "QuranPalette.paper => const Color(0xFF5C5347)":
        "QuranPalette.paper => const Color(0xFF746A59)",
    "QuranPalette.sepia => const Color(0xFF6B5A42)":
        "QuranPalette.sepia => const Color(0xFF79684E)",
    "QuranPalette.dark => const Color(0xFFA9A49B)":
        "QuranPalette.dark => const Color(0xFFB7BCAF)",
    "QuranPalette.oled => const Color(0xFF9E9E9E)":
        "QuranPalette.oled => const Color(0xFFA9ADA5)",
    "const Color(0xFF2F6A4F)":
        "const Color(0xFF496B4F)",
    "const Color(0xFF7FC0A0)":
        "const Color(0xFFA4C69A)",
    "double get lineHeight => 1.95;":
        "double get lineHeight => 1.88;",
}
for old, new in colors.items():
    appearance = once(appearance, old, new, "Quran reading palette")
write(appearance_path, appearance)

mushaf_path = "lib/features/quran_tafseer/presentation/widgets/mushaf_page_view.dart"
mushaf = read(mushaf_path)
mushaf = once(mushaf, "          color: Colors.white,\n",
               "          color: appearance.palette.background,\n",
               "use reader palette for Mushaf page")
mushaf = once(
    mushaf,
    "                              color: const Color(0xFF151515),",
    "                              color: appearance.palette.text,",
    "use reader ink for basmala",
)
mushaf = once(
    mushaf,
    "      color: const Color(0xFF181818),",
    "      color: appearance.palette.dim,",
    "use reader palette for running header",
)
mushaf = once(
    mushaf,
    """            color: marked
                ? const Color(0xFF286B45)
                : similar
                    ? const Color(0xFF426F56)
                    : const Color(0xFF111111),
            backgroundColor: marked ? const Color(0x1F5E9C6C) : null,""",
    """            color: marked || similar
                ? widget.appearance.palette.accent
                : widget.appearance.palette.text,
            backgroundColor: marked ? widget.appearance.palette.markWash : null,""",
    "use selected reader palette for verse spans",
)
mushaf = once(
    mushaf,
    "            height: 2.05,\n            color: const Color(0xFF111111),",
    "            height: widget.appearance.lineHeight,\n            color: widget.appearance.palette.text,",
    "improve Quran line spacing and contrast",
)
write(mushaf_path, mushaf)

reader_path = "lib/features/quran_tafseer/presentation/screens/quran_reader_screen.dart"
reader = read(reader_path)
reader = once(
    reader,
    """        backgroundColor: _mode == QuranReaderMode.pages
            ? Colors.black
            : appearance.palette.surface,
        foregroundColor: _mode == QuranReaderMode.pages
            ? Colors.white
            : appearance.palette.text,""",
    """        backgroundColor: appearance.palette.surface,
        foregroundColor: appearance.palette.text,""",
    "match Mushaf toolbar to page palette",
)
write(reader_path, reader)

# 6. Tasbih: moving beads and a visible completion arc.
tasbih_path = "lib/features/tasbih/presentation/screens/tasbih_screen.dart"
tasbih = read(tasbih_path)
tasbih = once(tasbih, "const Color green = Color(0xFF0C7257);",
              "const Color green = Color(0xFF174B3A);",
              "Tasbih deep green palette")
tasbih = once(
    tasbih,
    """    final Rect loop = Rect.fromCenter(
      center: Offset(cx, cy),
      width: rx * 2,
      height: ry * 2,
    );
    final Paint thread = Paint()
      ..color = color.withOpacity(0.48)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4;
    canvas.drawOval(loop, thread);

    final int activeIndex = completedCount <= 0
        ? 0
        : completedCount >= beadCount
            ? beadCount - 1
            : completedCount;
    for (int i = 0; i < beadCount; i++) {
      final double angle = -math.pi / 2 +
          i * spacing +
          math.sin(phase * math.pi * 2 + i * 0.21) * 0.018;
      final Offset centre = Offset(
        cx + rx * math.cos(angle),
        cy + ry * math.sin(angle),
      );
      final bool completed = i < completedCount;
      final bool active = i == activeIndex && completedCount > 0;
      final double radius = active ? beadRadius * 1.28 : beadRadius;""",
    """    final Rect loop = Rect.fromCenter(
      center: Offset(cx, cy),
      width: rx * 2,
      height: ry * 2,
    );
    final Paint thread = Paint()
      ..color = color.withOpacity(0.28)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.0;
    canvas.drawOval(loop, thread);

    final Paint progressArc = Paint()
      ..color = const Color(0xFFC6A15A)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.6
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(loop, -math.pi / 2,
        2 * math.pi * progress.clamp(0.0, 1.0).toDouble(), false, progressArc);

    final double movement = math.sin(phase * math.pi);
    final int activeIndex = completedCount <= 0
        ? 0
        : (completedCount - 1).clamp(0, beadCount - 1).toInt();
    for (int i = 0; i < beadCount; i++) {
      final double localWave = math.sin(phase * math.pi + i * 0.43);
      final double angle = -math.pi / 2 +
          i * spacing +
          movement * 0.12 +
          localWave * 0.025;
      final double radial = 1 + localWave * movement * 0.018;
      final Offset centre = Offset(
        cx + rx * math.cos(angle) * radial,
        cy + ry * math.sin(angle) * radial - localWave * movement * 4.2,
      );
      final bool completed = i < completedCount;
      final bool active = i == activeIndex;
      final double pulse = active ? movement * 0.24 : 0;
      final double radius = beadRadius * (active ? 1.18 + pulse : 1.0);""",
    "Tasbih animated bead string and progress arc",
)
tasbih = once(
    tasbih,
    "      final Color base = completed\n          ? Color.lerp(color, const Color(0xFFE1B95A), 0.42)!\n          : color;",
    "      final Color base = active\n          ? const Color(0xFFC6A15A)\n          : completed\n              ? Color.lerp(color, const Color(0xFFC6A15A), 0.35)!\n              : color;",
    "Tasbih active bead highlight",
)
write(tasbih_path, tasbih)

# 7. Tests: pin the new channel family and Algerian calculation path.
sound_test_path = "test/adhan_sound_test.dart"
sound_test = read(sound_test_path)
for old, new, label in (
    ("'awan.adhan.s-adhan1'", "'awan.adhan.s-adhan1-v3'", "Adhan 1 channel"),
    ("'awan.adhan.s-tanbih2'", "'awan.adhan.s-tanbih2-v3'", "Tanbih channel"),
    ("'awan.adhan.reminder.s-tanbih3'", "'awan.adhan.reminder.s-tanbih3-v3'", "reminder channel"),
    ("'awan.adhan-v2'", "'awan.adhan-v3'", "system channel"),
    ("'awan.adhan.reminder.sound'", "'awan.adhan.reminder.sound-v3'", "system reminder channel"),
    ("'awan.adhan.reminder-v2'", "'awan.adhan.reminder-v3'", "silent reminder channel"),
):
    sound_test = once(sound_test, old, new, "updated " + label + " test")
write(sound_test_path, sound_test)

write("test/algerian_prayer_times_test.dart", """import 'package:flutter_test/flutter_test.dart';

import 'package:awan/features/prayer_engine/domain/entities/prayer_entities.dart';
import 'package:awan/features/prayer_engine/domain/usecases/calculate_prayer_times.dart';

void main() {
  const PrayerCalcSpec constantine = PrayerCalcSpec(
    latitude: 36.3650,
    longitude: 6.6147,
    method: PrayerMethod.algerian,
    madhab: AsrMadhab.shafi,
    highLatitude: HighLatitude.middleOfTheNight,
  );
  const CalculatePrayerTimes engine = CalculatePrayerTimes();

  test('Algerian method calculates an ordered day at Algerian coordinates', () {
    for (final DateTime date in <DateTime>[
      DateTime(2026, 1, 15),
      DateTime(2026, 6, 15),
      DateTime(2026, 12, 15),
    ]) {
      final DayPrayerTimes day = engine.forDate(date: date, spec: constantine);
      final List<DateTime> times = <DateTime>[
        for (final PrayerName name in PrayerName.values) day.timeOf(name),
      ];
      for (int index = 0; index < times.length - 1; index++) {
        expect(times[index].isBefore(times[index + 1]), isTrue,
            reason: 'Prayer order must be valid on $date');
      }
      expect(times.first.hour, inInclusiveRange(2, 9));
      expect(times[2].hour, inInclusiveRange(10, 16));
      expect(times[4].hour, inInclusiveRange(15, 21));
      expect(times.last.hour, inInclusiveRange(17, 23));
    }
  });

  test('Algeria method key maps to the Algerian authority', () {
    expect(PrayerMethod.fromKey('algerian'), PrayerMethod.algerian);
  });
}
""")

raw_dir = ROOT / "android/app/src/main/res/raw"
for resource in ("adhan_1.mp3", "adhan_2.mp3", "tanbih_1.mp3", "tanbih_2.mp3", "tanbih_3.mp3"):
    if not (raw_dir / resource).is_file():
        raise SystemExit("Required adhan resource is missing: " + resource)

print("Rafeeqak prayer, audio, Quran and Tasbih reliability fixes applied.")
