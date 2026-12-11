#!/usr/bin/env python3
"""Final Muslim branding, full bundled adhan, lock-screen, and prayer-offset UX."""
from __future__ import annotations
import base64
import json
import os
import re
import sys
from io import BytesIO
from pathlib import Path
from PIL import Image

ROOT = Path(sys.argv[1] if len(sys.argv) > 1 else "apps/noor")
REPO = Path(__file__).resolve().parents[1]

def read(rel: str) -> str:
    return (ROOT / rel).read_text(encoding="utf-8-sig")

def write(rel: str, value: str) -> None:
    path = ROOT / rel
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(value, encoding="utf-8")

def once(text: str, old: str, new: str, label: str) -> str:
    count = text.count(old)
    if count != 1:
        raise RuntimeError(f"{label}: expected one anchor, found {count}")
    return text.replace(old, new, 1)

# ---------------------------------------------------------------------------
# Monochrome Arabic "م" identity: same generated mark across Android, iOS,
# splash and About. The only graphic is the letter; no wordmark or ornament.
encoded = (REPO / "tools/assets/muslim_meem_icon.png.b64").read_text().strip()
icon_bytes = base64.b64decode(encoded, validate=True)
source_icon = Image.open(BytesIO(icon_bytes)).convert("RGBA")
source_icon.thumbnail((1024, 1024), Image.Resampling.LANCZOS)

# Android adaptive icons use a 108 dp canvas but only the central 72 dp is
# guaranteed to remain visible after launcher masking. Keep the actual mark
# inside 66% of the 1024 px canvas to avoid clipping on circle/squircle masks.
adaptive_foreground = Image.new("RGBA", (1024, 1024), (0, 0, 0, 0))
adaptive_mark = source_icon.copy()
adaptive_mark.thumbnail((670, 670), Image.Resampling.LANCZOS)
adaptive_foreground.alpha_composite(
    adaptive_mark,
    ((1024 - adaptive_mark.width) // 2, (1024 - adaptive_mark.height) // 2),
)

# Legacy launcher icons are opaque square PNGs with an inset mark. This keeps
# the same visual identity on pre-adaptive launchers and avoids edge clipping.
legacy_icon = Image.new("RGBA", (1024, 1024), (9, 39, 31, 255))
legacy_mark = source_icon.copy()
legacy_mark.thumbnail((820, 820), Image.Resampling.LANCZOS)
legacy_icon.alpha_composite(
    legacy_mark,
    ((1024 - legacy_mark.width) // 2, (1024 - legacy_mark.height) // 2),
)

icon_outputs = {
    "img/icon_legacy.png": legacy_icon,
    "img/adaptive_foreground.png": adaptive_foreground,
    "img/logo_mark.png": adaptive_foreground,
    "assets/images/muslim_mark.png": adaptive_foreground,
}
for rel, image in icon_outputs.items():
    path = ROOT / rel
    path.parent.mkdir(parents=True, exist_ok=True)
    image.save(path, format="PNG", optimize=True)
    with Image.open(path) as check:
        if check.size != (1024, 1024):
            raise RuntimeError(f"Icon must be 1024x1024: {rel} is {check.size}")

constants = read("lib/core/constants/app_constants.dart")
constants = once(
    constants,
    "static const String appNameEn = 'Muslim';",
    "static const String appNameEn = 'M | Muslim';",
    "English app identity",
)
write("lib/core/constants/app_constants.dart", constants)

for rel, locale in (("lib/l10n/app_ar.arb", "ar"), ("lib/l10n/app_en.arb", "en")):
    path = ROOT / rel
    data = json.loads(path.read_text(encoding="utf-8-sig"))
    data["appFullName"] = "م | مسلم" if locale == "ar" else "M | Muslim"
    if locale == "ar":
        data["prayerFocus"] = "متابعة الصلاة بإشعار"
        data["prayerFocusHint"] = "يرسل التطبيق إشعار متابعة بعد الأذان وفق المهلة المحددة دون فتح شاشة الهاتف تلقائياً."
    else:
        data["prayerFocus"] = "Prayer follow-up notification"
        data["prayerFocusHint"] = "Sends a follow-up notification after the adhan using your chosen delay. It does not wake or open the app screen."
    path.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

pubspec = read("pubspec.yaml")
build_number = re.sub(r"\D", "", os.environ.get("GITHUB_RUN_NUMBER", "")) or "3"
pubspec, version_replacements = re.subn(
    r"(?m)^version:\s*1\.0\.0\+\d+\s*$",
    f"version: 1.0.0+{build_number}",
    pubspec,
    count=1,
)
if version_replacements != 1:
    raise RuntimeError("Expected exactly one 1.0.0+N version entry in pubspec.yaml")
pubspec = pubspec.replace('adaptive_icon_background: "#F5F2EB"', 'adaptive_icon_background: "#FFFFFF"')
pubspec = pubspec.replace('color: "#F5F2EB"', 'color: "#FFFFFF"')
pubspec = pubspec.replace('color_dark: "#000000"', 'color_dark: "#FFFFFF"')
pubspec = pubspec.replace('icon_background_color: "#F5F2EB"', 'icon_background_color: "#FFFFFF"')
write("pubspec.yaml", pubspec)

manifest = read("android/app/src/main/AndroidManifest.xml")
manifest = re.sub(
    r"(?m)^\s*<uses-permission android:name=\"android\.permission\.USE_FULL_SCREEN_INTENT\" />\s*\n",
    "",
    manifest,
)
manifest = re.sub(r'(?m)^\s*android:showWhenLocked="true"\s*\n', "", manifest)
manifest = re.sub(r'(?m)^\s*android:turnScreenOn="true"\s*\n', "", manifest)
manifest = re.sub(r'android:label="[^"]+"', 'android:label="م | مسلم"', manifest, count=1)
write("android/app/src/main/AndroidManifest.xml", manifest)

plist = read("ios/Runner/Info.plist")
plist = re.sub(
    r"(<key>CFBundleDisplayName</key>\s*<string>)[^<]*(</string>)",
    r"\1م | مسلم\2",
    plist,
    count=1,
)
write("ios/Runner/Info.plist", plist)

# The full adhan is always the bundled adhan_1.mp3 by default. Migrate existing
# installations that saved the old system-alarm sound to the app's full adhan.
sound = read("lib/features/prayer_engine/domain/entities/adhan_sound.dart")
from_wire_start = sound.index("  static AdhanSound fromWire(String? wire) {")
from_wire_end = sound.index("\n  // ------------------------------------------------------------- channel ids", from_wire_start)
sound = sound[:from_wire_start] + """  static AdhanSound fromWire(String? wire) {
    // Older builds defaulted to the phone's alarm tone. Migrate that value
    // (and unknown values) to the bundled full adhan instead.
    if (wire == null || wire == 'system') return AdhanSound.adhanOne;
    for (final AdhanSound sound in AdhanSound.values) {
      if (sound.wire == wire) return sound;
    }
    return AdhanSound.adhanOne;
  }
""" + sound[from_wire_end:]
sound = sound.replace(
    "  /// A stored value back to a choice. An unknown or missing value is the system\n"
    "  /// tone, so a hand-edited preference cannot leave an alert mute.",
    "  /// A stored value back to a choice. Missing or unknown values migrate to\n"
    "  /// bundled Adhan 1 so the prayer alert always has an in-app recitation.",
)
write("lib/features/prayer_engine/domain/entities/adhan_sound.dart", sound)

app_settings = read("lib/core/settings/app_settings.dart")
app_settings = once(
    app_settings,
    "this.adhanSound = AdhanSound.system,",
    "this.adhanSound = AdhanSound.adhanOne,",
    "bundled adhan default",
)
app_settings = once(
    app_settings,
    "this.lockScreenAllDay = true,",
    "this.lockScreenAllDay = false,",
    "disable all-day lock-screen card by default",
)
# Every prayer alert is migrated to one of the two bundled full recitations.
# Preserve Adhan 2; old system, mute, short-beep and missing values become Adhan 1.
# Use stable field boundaries inside fromJson rather than matching one exact
# formatting variant from the upstream AppSettings source.
wire_at = app_settings.index("final Object? adhanWire")
pre_wire_at = app_settings.index("final Object? preAdhanWire", wire_at)

pre_start = app_settings.index("      preAdhanSound:", pre_wire_at)
pre_end = app_settings.index("      libraryCdnBaseUrl:", pre_start)
app_settings = (
    app_settings[:pre_start]
    + "      preAdhanSound: preAdhanWire is String\n"
      "          ? (preAdhanWire == 'system' ? AdhanSound.tanbihOne : AdhanSound.fromWire(preAdhanWire))\n"
      "          : (pick<bool>('preAdhanSound', false)\n"
      "              ? AdhanSound.tanbihOne\n"
      "              : AdhanSound.silent),\n"
    + app_settings[pre_end:]
)

adhan_start = app_settings.index("      adhanSound:", wire_at)
adhan_end = app_settings.index("      notificationVibration:", adhan_start)
app_settings = (
    app_settings[:adhan_start]
    + "      adhanSound: adhanWire == AdhanSound.adhanTwo.wire\n"
      "          ? AdhanSound.adhanTwo\n"
      "          : AdhanSound.adhanOne,\n"
    + app_settings[adhan_end:]
)
app_settings = once(
    app_settings,
    "lockScreenAllDay:\n"
    "          pick<bool>('lockScreenAllDay', defaults.lockScreenAllDay),",
    "lockScreenAllDay: false,",
    "migrate old all-day lock-screen card off",
)
write("lib/core/settings/app_settings.dart", app_settings)

notification_service = read("lib/core/services/notification_service.dart")
notification_service = notification_service.replace(
    "AdhanSound adhanSound = AdhanSound.system",
    "AdhanSound adhanSound = AdhanSound.adhanOne",
)
write("lib/core/services/notification_service.dart", notification_service)

alerts = read("lib/features/settings/presentation/screens/adhan_alerts_screen.dart")
alerts = once(
    alerts,
    "              await ref.read(settingsControllerProvider.notifier).setPrayerFocusEnabled(value);\n"
    "              if (value) await _requestFullScreenAccess(context);",
    "              await ref.read(settingsControllerProvider.notifier).setPrayerFocusEnabled(value);",
    "remove automatic full-screen permission prompt",
)
full_screen_button = """          OutlinedButton.icon(
            onPressed: () => _requestFullScreenAccess(context),
            icon: const Icon(Icons.open_in_new),
            label: Text(l10n.fullScreenPermission),
          ),
"""
alerts = once(alerts, full_screen_button, "", "remove full-screen permission button")

# No persistent lock-screen countdown card: only the adhan notification appears.
lock_start_marker = (
    "          SwitchListTile(\n"
    "            contentPadding: EdgeInsets.zero,\n"
    "            value: settings.lockScreenAllDay,"
)
lock_start = alerts.find(lock_start_marker)
if lock_start >= 0:
    lock_end = alerts.find("\n        ],\n      ),\n    );", lock_start)
    if lock_end < 0:
        raise RuntimeError("Could not find end of all-day lock-screen section")
    alerts = alerts[:lock_start] + alerts[lock_end:]
elif "settings.lockScreenAllDay" in alerts:
    raise RuntimeError("Unexpected all-day lock-screen section shape")

helper_start = alerts.find("  Future<void> _requestFullScreenAccess(BuildContext context) async {")
if helper_start >= 0:
    helper_end = alerts.find("  /// A new clip only takes effect", helper_start)
    if helper_end < 0:
        raise RuntimeError("Could not find next helper after full-screen permission")
    alerts = alerts[:helper_start] + alerts[helper_end:]

# Make the sound choice list explicit for each picker.
alerts = once(
    alerts,
    "            selected: settings.adhanSound,\n"
    "            onSelected: (AdhanSound sound) => _setAdhanSound(context, ref, sound),",
    "            selected: settings.adhanSound,\n"
    "            choices: const <AdhanSound>[AdhanSound.adhanOne, AdhanSound.adhanTwo],\n"
    "            onSelected: (AdhanSound sound) => _setAdhanSound(context, ref, sound),",
    "full adhan sound choices",
)
alerts = once(
    alerts,
    "            selected: settings.preAdhanSound,\n"
    "            onSelected: (AdhanSound sound) =>\n"
    "                _setPreAdhanSound(context, ref, sound),",
    "            selected: settings.preAdhanSound,\n"
    "            choices: const <AdhanSound>[\n"
    "              AdhanSound.silent,\n"
    "              AdhanSound.tanbihOne,\n"
    "              AdhanSound.tanbihTwo,\n"
    "              AdhanSound.tanbihThree,\n"
    "            ],\n"
    "            onSelected: (AdhanSound sound) =>\n"
    "                _setPreAdhanSound(context, ref, sound),",
    "pre-adhan reminder sound choices",
)
alerts = once(
    alerts,
    "    required this.onSelected,\n"
    "  });\n\n"
    "  final String title;",
    "    required this.onSelected,\n"
    "    required this.choices,\n"
    "  });\n\n"
    "  final String title;",
    "sound picker choices constructor",
)
alerts = once(
    alerts,
    "  final ValueChanged<AdhanSound> onSelected;\n",
    "  final ValueChanged<AdhanSound> onSelected;\n"
    "  final List<AdhanSound> choices;\n",
    "sound picker choices property",
)
alerts = once(
    alerts,
    "            for (final AdhanSound sound in <AdhanSound>[\n"
    "              AdhanSound.system,\n"
    "              ...AdhanSound.bundled,\n"
    "              AdhanSound.silent,\n"
    "            ])",
    "            for (final AdhanSound sound in widget.choices)",
    "remove system alarm from sound selection",
)
lock_helper_start = alerts.find("  Future<void> _setLockScreen(")
if lock_helper_start >= 0:
    lock_helper_end = alerts.find("  String _prayerName(", lock_helper_start)
    if lock_helper_end < 0:
        raise RuntimeError("Could not find next helper after lock-screen setter")
    alerts = alerts[:lock_helper_start] + alerts[lock_helper_end:]
write("lib/features/settings/presentation/screens/adhan_alerts_screen.dart", alerts)

sound_tests = read("test/adhan_sound_test.dart")
sound_tests = once(
    sound_tests,
    """    test('every choice round trips through its stored value', () {
      for (final AdhanSound sound in AdhanSound.values) {
        expect(AdhanSound.fromWire(sound.wire), sound);
      }
    });""",
    """    test('bundled choices round trip, while the old system value migrates', () {
      for (final AdhanSound sound in AdhanSound.values) {
        if (sound == AdhanSound.system) continue;
        expect(AdhanSound.fromWire(sound.wire), sound);
      }
      expect(AdhanSound.fromWire('system'), AdhanSound.adhanOne);
    });""",
    "update legacy system sound round-trip test",
)
sound_tests = once(
    sound_tests,
    """    test('an unknown or missing value means the system tone, never silence', () {
      // A hand-edited preference or a value from a newer build must not leave the
      // adhan mute without the reader asking for that.
      expect(AdhanSound.fromWire(null), AdhanSound.system);
      expect(AdhanSound.fromWire(''), AdhanSound.system);
      expect(AdhanSound.fromWire('beep'), AdhanSound.system);
    });""",
    """    test('a missing or unknown value migrates to bundled Adhan 1', () {
      expect(AdhanSound.fromWire(null), AdhanSound.adhanOne);
      expect(AdhanSound.fromWire(''), AdhanSound.adhanOne);
      expect(AdhanSound.fromWire('beep'), AdhanSound.adhanOne);
      expect(AdhanSound.fromWire('system'), AdhanSound.adhanOne);
    });""",
    "update missing sound migration test",
)
write("test/adhan_sound_test.dart", sound_tests)

# Remove the full-screen intent from the native notification builder. The normal
# notification content intent remains and only opens the app after a user tap.
alarm = read("android/app/src/main/kotlin/com/saip/awan/AdhanAlarm.kt")
alarm, removed = re.subn(
    r'\n\s*\.apply\s*\{\s*if \(payload\.startsWith\("prayer:"\)\s*\|\|\s*payload\.startsWith\("prayer-followup:"\)\)\s*setFullScreenIntent\(open,\s*true\)\s*\}',
    "",
    alarm,
    count=1,
)
if removed != 1:
    raise RuntimeError(f"Expected one full-screen adhan intent block, found {removed}")
write("android/app/src/main/kotlin/com/saip/awan/AdhanAlarm.kt", alarm)

main_activity = read("android/app/src/main/kotlin/com/saip/awan/MainActivity.kt")
fs_start = main_activity.find('                    "fullScreenAllowed" -> {')
if fs_start >= 0:
    fs_end = main_activity.find('                    "overlayAllowed" -> {', fs_start)
    if fs_end < 0:
        raise RuntimeError("Could not locate overlay permission branch after full-screen methods")
    main_activity = main_activity[:fs_start] + main_activity[fs_end:]
write("android/app/src/main/kotlin/com/saip/awan/MainActivity.kt", main_activity)

# ---------------------------------------------------------------------------
# Per-prayer minute adjustments.
write("lib/features/settings/presentation/screens/prayer_time_adjustments_screen.dart", """import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:awan/core/constants/app_constants.dart';
import 'package:awan/core/l10n/l10n.dart';
import 'package:awan/core/providers/core_providers.dart';
import 'package:awan/features/prayer_engine/domain/entities/prayer_entities.dart';
import 'package:awan/features/prayer_engine/domain/repositories/prayer_repository.dart';
import 'package:awan/features/prayer_engine/presentation/providers/prayer_providers.dart';

class PrayerTimeAdjustmentsScreen extends ConsumerWidget {
  const PrayerTimeAdjustmentsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final bool isArabic = Localizations.localeOf(context).languageCode == 'ar';

    return Scaffold(
      appBar: AppBar(
        title: Text(isArabic ? 'ضبط أوقات الصلاة' : 'Prayer time adjustments'),
        actions: <Widget>[
          TextButton(
            onPressed: () => _resetAll(context, ref),
            child: Text(isArabic ? 'إعادة ضبط' : 'Reset'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: <Widget>[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Icon(Icons.tune),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      isArabic
                          ? 'اضبط كل صلاة بشكل مستقل حسب توقيت الجامع القريب منك. القيمة الموجبة تؤخر الوقت، والسالبة تقدّمه. مثال: +6 دقائق للعشاء.'
                          : 'Adjust each prayer independently to match your nearby mosque. Positive values delay the time; negative values bring it earlier. Example: +6 minutes for Isha.',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(height: 1.6),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          for (final PrayerName prayer in PrayerName.obligatory)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                title: Text(_label(context, prayer)),
                subtitle: Text(
                  _offsetLabel(settings.adjustmentFor(prayer.key), isArabic),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    IconButton(
                      tooltip: isArabic ? 'تقديم دقيقة' : 'Move one minute earlier',
                      onPressed: settings.adjustmentFor(prayer.key) <= -60
                          ? null
                          : () => _setOffset(
                                context,
                                ref,
                                prayer,
                                settings.adjustmentFor(prayer.key) - 1,
                              ),
                      icon: const Icon(Icons.remove_circle_outline),
                    ),
                    SizedBox(
                      width: 48,
                      child: Text(
                        _signed(settings.adjustmentFor(prayer.key)),
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                              fontFeatures: const <FontFeature>[
                                FontFeature.tabularFigures(),
                              ],
                            ),
                      ),
                    ),
                    IconButton(
                      tooltip: isArabic ? 'تأخير دقيقة' : 'Delay one minute',
                      onPressed: settings.adjustmentFor(prayer.key) >= 60
                          ? null
                          : () => _setOffset(
                                context,
                                ref,
                                prayer,
                                settings.adjustmentFor(prayer.key) + 1,
                              ),
                      icon: const Icon(Icons.add_circle_outline),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  String _label(BuildContext context, PrayerName prayer) {
    final l10n = context.l10n;
    return switch (prayer) {
      PrayerName.fajr => l10n.fajr,
      PrayerName.dhuhr => l10n.dhuhr,
      PrayerName.asr => l10n.asr,
      PrayerName.maghrib => l10n.maghrib,
      PrayerName.isha => l10n.isha,
      PrayerName.sunrise => l10n.sunrise,
    };
  }

  String _signed(int value) => value > 0 ? '+$value' : '$value';

  String _offsetLabel(int value, bool isArabic) {
    if (value == 0) return isArabic ? 'بدون تعديل' : 'No adjustment';
    final String amount = value.abs().toString();
    if (isArabic) {
      return value > 0 ? 'تأخير $amount دقيقة' : 'تقديم $amount دقيقة';
    }
    return value > 0 ? 'Delayed by $amount min' : 'Advanced by $amount min';
  }

  Future<void> _setOffset(
    BuildContext context,
    WidgetRef ref,
    PrayerName prayer,
    int value,
  ) async {
    await ref.read(settingsControllerProvider.notifier).setAdjustment(
          prayer.key,
          value.clamp(-60, 60),
        );
    await _rearm(context, ref);
  }

  Future<void> _resetAll(BuildContext context, WidgetRef ref) async {
    final controller = ref.read(settingsControllerProvider.notifier);
    for (final PrayerName prayer in PrayerName.obligatory) {
      await controller.setAdjustment(prayer.key, 0);
    }
    await _rearm(context, ref);
  }

  Future<void> _rearm(BuildContext context, WidgetRef ref) async {
    final settings = ref.read(settingsProvider);
    final PrayerRepository repository = ref.read(prayerRepositoryProvider);
    if (settings.isAdhanEnabled) {
      await repository.scheduleNotifications(
        days: AppConstants.notificationDaysAhead,
      );
    }
    if (settings.isAutoSilentEnabled) {
      await repository.scheduleSilence(days: AppConstants.notificationDaysAhead);
    }
    await repository.refreshLockScreenCard();
    ref.invalidate(pendingAdhanCountProvider);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            Localizations.localeOf(context).languageCode == 'ar'
                ? 'تم تحديث مواقيت الصلاة والتنبيهات'
                : 'Prayer times and alerts updated',
          ),
        ),
      );
    }
  }
}
""")

settings_screen = read("lib/features/settings/presentation/screens/settings_screen.dart")
settings_screen = once(
    settings_screen,
    "import 'package:awan/features/settings/presentation/screens/adhan_alerts_screen.dart';\n",
    "import 'package:awan/features/settings/presentation/screens/adhan_alerts_screen.dart';\n"
    "import 'package:awan/features/settings/presentation/screens/prayer_time_adjustments_screen.dart';\n",
    "import prayer adjustment screen",
)
time_anchor = """              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.schedule_outlined),
                title: Text(l10n.daylightSaving),
                subtitle: Text(
                  '${_dstModeLabel(l10n, settings.dstMode)} · '
                  '${_dstDeviceLine(l10n)}',
                ),
                trailing: Icon(
                  Directionality.of(context) == TextDirection.rtl
                      ? Icons.chevron_left
                      : Icons.chevron_right,
                ),
                onTap: () => _pickDstMode(context, ref),
              ),
"""
time_replacement = time_anchor + """              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.tune),
                title: Text(
                  Localizations.localeOf(context).languageCode == 'ar'
                      ? 'ضبط أوقات الصلاة'
                      : 'Prayer time adjustments',
                ),
                subtitle: Text(
                  Localizations.localeOf(context).languageCode == 'ar'
                      ? 'تقديم أو تأخير كل صلاة بالدقائق'
                      : 'Advance or delay each prayer in minutes',
                ),
                trailing: Icon(
                  Directionality.of(context) == TextDirection.rtl
                      ? Icons.chevron_left
                      : Icons.chevron_right,
                ),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const PrayerTimeAdjustmentsScreen(),
                  ),
                ),
              ),
"""
settings_screen = once(settings_screen, time_anchor, time_replacement, "prayer adjustment settings entry")
settings_screen = settings_screen.replace("$", "$")
write("lib/features/settings/presentation/screens/settings_screen.dart", settings_screen)

write("test/prayer_adjustments_test.dart", """import 'package:flutter_test/flutter_test.dart';

import 'package:awan/features/prayer_engine/domain/entities/prayer_entities.dart';
import 'package:awan/features/prayer_engine/domain/usecases/calculate_prayer_times.dart';

void main() {
  const CalculatePrayerTimes calculate = CalculatePrayerTimes();
  final DateTime date = DateTime(2026, 4, 10);

  PrayerCalcSpec spec(Map<String, int> adjustments) => PrayerCalcSpec(
        latitude: 36.365,
        longitude: 6.6147,
        method: PrayerMethod.egyptian,
        madhab: AsrMadhab.shafi,
        highLatitude: HighLatitude.middleOfTheNight,
        adjustments: adjustments,
      );

  test('positive Isha adjustment delays only Isha', () {
    final base = calculate.forDate(date: date, spec: spec(const <String, int>{}));
    final adjusted = calculate.forDate(
      date: date,
      spec: spec(const <String, int>{'isha': 6}),
    );

    expect(
      adjusted.timeOf(PrayerName.isha),
      base.timeOf(PrayerName.isha).add(const Duration(minutes: 6)),
    );
    for (final PrayerName prayer in <PrayerName>[
      PrayerName.fajr,
      PrayerName.dhuhr,
      PrayerName.asr,
      PrayerName.maghrib,
    ]) {
      expect(adjusted.timeOf(prayer), base.timeOf(prayer));
    }
  });

  test('negative Fajr adjustment advances only Fajr', () {
    final base = calculate.forDate(date: date, spec: spec(const <String, int>{}));
    final adjusted = calculate.forDate(
      date: date,
      spec: spec(const <String, int>{'fajr': -3}),
    );

    expect(
      adjusted.timeOf(PrayerName.fajr),
      base.timeOf(PrayerName.fajr).subtract(const Duration(minutes: 3)),
    );
    for (final PrayerName prayer in <PrayerName>[
      PrayerName.dhuhr,
      PrayerName.asr,
      PrayerName.maghrib,
      PrayerName.isha,
    ]) {
      expect(adjusted.timeOf(prayer), base.timeOf(prayer));
    }
  });
}
""")

assert 'AdhanSound.adhanOne' in read("lib/core/settings/app_settings.dart")
assert "lockScreenAllDay: false" in read("lib/core/settings/app_settings.dart")
assert "Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS" in read("android/app/src/main/kotlin/com/saip/awan/MainActivity.kt")
assert 'setFullScreenIntent' not in read("android/app/src/main/kotlin/com/saip/awan/AdhanAlarm.kt")
assert 'USE_FULL_SCREEN_INTENT' not in read("android/app/src/main/AndroidManifest.xml")
assert 'showWhenLocked' not in read("android/app/src/main/AndroidManifest.xml")
assert 'turnScreenOn' not in read("android/app/src/main/AndroidManifest.xml")
assert 'AdhanSound.system,' not in read("lib/features/settings/presentation/screens/adhan_alerts_screen.dart")
assert (ROOT / "lib/features/settings/presentation/screens/prayer_time_adjustments_screen.dart").exists()
assert (ROOT / "test/prayer_adjustments_test.dart").exists()
print("Muslim audio, lock-screen, monochrome identity and prayer-offset changes applied.")


# ---------------------------------------------------------------------------
# Additional usability and reliability pass (2026-12).

# ---------------------------------------------------------------------------
# Additional usability and reliability pass (2026-12).
#
# Keep the prayer follow-up screen under normal Android lifecycle control:
# screen pinning can trap navigation, and holding the screen awake indefinitely
# makes the device appear stuck. The notification remains scheduled natively.
focus_path = "lib/features/prayer_engine/presentation/screens/prayer_commitment_screen.dart"
focus = read(focus_path)
focus = focus.replace("import 'package:flutter/services.dart';\n", "")
focus = focus.replace(
    "  static const MethodChannel _focus = MethodChannel('muslim/prayer_focus');\n"
    "  static const MethodChannel _clock = MethodChannel('awan/clock');\n\n",
    "",
)
focus = once(
    focus,
    "  void initState() {\n"
    "    super.initState();\n"
    "    _enableFocus();\n"
    "    _ticker = Timer.periodic(const Duration(seconds: 20), (_) {\n"
    "      if (mounted) setState(() => _now = DateTime.now());\n"
    "    });\n"
    "  }\n\n"
    "  Future<void> _enableFocus() async {\n"
    "    try {\n"
    "      await _clock.invokeMethod<void>('keepScreenOn', <String, Object?>{'on': true});\n"
    "    } catch (_) {}\n"
    "    try {\n"
    "      await _focus.invokeMethod<bool>('startPin');\n"
    "    } catch (_) {\n"
    "      // Android screen pinning remains controlled by the device owner/user.\n"
    "    }\n"
    "  }\n",
    "  void initState() {\n"
    "    super.initState();\n"
    "    // No kiosk mode and no forced wake lock: the user retains the normal\n"
    "    // power button, navigation and Android screen timeout controls.\n"
    "    _ticker = Timer.periodic(const Duration(seconds: 20), (_) {\n"
    "      if (mounted) setState(() => _now = DateTime.now());\n"
    "    });\n"
    "  }\n",
    "remove forced prayer-screen pinning",
)
focus = focus.replace(
    "      try {\n"
    "        await _clock.invokeMethod<void>('keepScreenOn', <String, Object?>{'on': false});\n"
    "      } catch (_) {}\n",
    "",
)
focus = once(
    focus,
    "  void dispose() {\n"
    "    _ticker?.cancel();\n"
    "    _clock.invokeMethod<void>('keepScreenOn', <String, Object?>{'on': false}).catchError((Object _) {});\n"
    "    _focus.invokeMethod<void>('stopPin').catchError((Object _) {});\n"
    "    super.dispose();\n"
    "  }\n",
    "  void dispose() {\n"
    "    _ticker?.cancel();\n"
    "    super.dispose();\n"
    "  }\n",
    "release prayer screen native lock",
)
write(focus_path, focus)

native_path = "android/app/src/main/kotlin/com/saip/awan/MainActivity.kt"
native = read(native_path)
pin_handlers = (
    "                    \"startPin\" -> {\n"
    "                        try {\n"
    "                            runOnUiThread { startLockTask() }\n"
    "                            result.success(true)\n"
    "                        } catch (_: Exception) {\n"
    "                            result.success(false)\n"
    "                        }\n"
    "                    }\n"
    "                    \"stopPin\" -> {\n"
    "                        try { runOnUiThread { stopLockTask() } } catch (_: Exception) {}\n"
    "                        result.success(null)\n"
    "                    }\n"
)
if pin_handlers in native:
    native = native.replace(pin_handlers, "", 1)
native = native.replace(
    "                        try { runOnUiThread { stopLockTask() } } catch (_: Exception) {}\n",
    "",
)
write(native_path, native)

# Tasbih: animate the actual beads along the string, not just the counter label.
tasbih_path = "lib/features/tasbih/presentation/screens/tasbih_screen.dart"
tasbih = read(tasbih_path)
tasbih = once(
    tasbih,
    "import 'dart:async';\n",
    "import 'dart:async';\nimport 'dart:math' as math;\n",
    "tasbih motion math import",
)
tasbih = once(
    tasbih,
    "class _TasbihScreenState extends State<TasbihScreen> {",
    "class _TasbihScreenState extends State<TasbihScreen> with TickerProviderStateMixin {",
    "tasbih animation ticker",
)
tasbih = once(
    tasbih,
    "  bool _loaded = false;\n",
    "  bool _loaded = false;\n"
    "  late final AnimationController _beadMotion;\n",
    "tasbih animation controller field",
)
tasbih = once(
    tasbih,
    "  void initState() {\n"
    "    super.initState();\n"
    "    unawaited(_load());\n"
    "  }\n",
    "  void initState() {\n"
    "    super.initState();\n"
    "    _beadMotion = AnimationController(\n"
    "      vsync: this,\n"
    "      duration: const Duration(milliseconds: 360),\n"
    "    );\n"
    "    unawaited(_load());\n"
    "  }\n\n"
    "  @override\n"
    "  void dispose() {\n"
    "    _beadMotion.dispose();\n"
    "    super.dispose();\n"
    "  }\n\n"
    "  void _animateBeads() {\n"
    "    unawaited(_beadMotion.forward(from: 0).then((_) {\n"
    "      if (mounted) _beadMotion.reverse();\n"
    "    }));\n"
    "  }\n",
    "tasbih animation lifecycle",
)
tasbih = once(
    tasbih,
    "    HapticFeedback.selectionClick();\n"
    "    setState(() {",
    "    HapticFeedback.selectionClick();\n"
    "    _animateBeads();\n"
    "    setState(() {",
    "animate beads on every tap",
)
tasbih = once(
    tasbih,
    "                          child: CustomPaint(painter: _TasbihBeadsPainter(\n"
    "                            color: green, progress: target == 0 ? 0 : _counts[_selected] / target)),",
    "                          child: AnimatedBuilder(\n"
    "                            animation: _beadMotion,\n"
    "                            builder: (BuildContext context, Widget? child) => CustomPaint(\n"
    "                              painter: _TasbihBeadsPainter(\n"
    "                                color: green,\n"
    "                                progress: target == 0 ? 0 : _counts[_selected] / target,\n"
    "                                phase: _beadMotion.value,\n"
    "                              ),\n"
    "                            ),\n"
    "                          ),",
    "animated tasbih beads",
)
tasbih = once(
    tasbih,
    "  const _TasbihBeadsPainter({required this.color, required this.progress});\n"
    "  final Color color;\n"
    "  final double progress;\n",
    "  const _TasbihBeadsPainter({required this.color, required this.progress, required this.phase});\n"
    "  final Color color;\n"
    "  final double progress;\n"
    "  final double phase;\n",
    "tasbih painter phase input",
)
tasbih = once(
    tasbih,
    "    for (int i = 0; i < 9; i++) {\n"
    "      final double x = unit * (i + 0.55);\n"
    "      final double normal = (i - 4).abs() / 4;\n"
    "      final double y = centreY + normal * size.height * 0.20;\n"
    "      final Offset centre = Offset(x, y);\n"
    "      final Rect rect = Rect.fromCircle(center: centre, radius: radius);",
    "    for (int i = 0; i < 9; i++) {\n"
    "      final double angle = phase * math.pi * 2 + i * 0.58;\n"
    "      final double movement = math.sin(angle);\n"
    "      final double x = unit * (i + 0.55) + movement * unit * 0.10;\n"
    "      final double normal = (i - 4).abs() / 4;\n"
    "      final double y = centreY + normal * size.height * 0.20 + movement * 4.5;\n"
    "      final double beadRadius = radius * (1 + 0.045 * math.sin(angle + 0.8));\n"
    "      final Offset centre = Offset(x, y);\n"
    "      final Rect rect = Rect.fromCircle(center: centre, radius: beadRadius);",
    "tasbih bead movement",
)
tasbih = once(
    tasbih,
    "      canvas.drawCircle(centre, radius, bead);\n"
    "      canvas.drawCircle(centre, radius, Paint()..color = Colors.white.withOpacity(0.28)\n"
    "        ..style = PaintingStyle.stroke..strokeWidth = 1.6);\n"
    "      canvas.drawCircle(Offset(x - radius * 0.30, y - radius * 0.34),\n"
    "        radius * 0.23, Paint()..color = Colors.white.withOpacity(0.78));",
    "      canvas.drawCircle(centre, beadRadius, bead);\n"
    "      canvas.drawCircle(centre, beadRadius, Paint()..color = Colors.white.withOpacity(0.28)\n"
    "        ..style = PaintingStyle.stroke..strokeWidth = 1.6);\n"
    "      canvas.drawCircle(Offset(x - beadRadius * 0.30, y - beadRadius * 0.34),\n"
    "        beadRadius * 0.23, Paint()..color = Colors.white.withOpacity(0.78));",
    "tasbih animated bead rendering",
)
tasbih = once(
    tasbih,
    "      oldDelegate.color != color || oldDelegate.progress != progress;",
    "      oldDelegate.color != color || oldDelegate.progress != progress || oldDelegate.phase != phase;",
    "tasbih repaint on animation phase",
)
write(tasbih_path, tasbih)

# Prayer adjustment cards show the computed clock time before and after offsets.
adjust_path = "lib/features/settings/presentation/screens/prayer_time_adjustments_screen.dart"
adjust = read(adjust_path)
adjust = once(
    adjust,
    "import 'package:awan/core/providers/core_providers.dart';\n",
    "import 'package:awan/core/providers/core_providers.dart';\n"
    "import 'package:awan/core/utils/labels.dart';\n",
    "prayer clock formatter import",
)
adjust = once(
    adjust,
    "    final settings = ref.watch(settingsProvider);\n"
    "    final bool isArabic = Localizations.localeOf(context).languageCode == 'ar';",
    "    final settings = ref.watch(settingsProvider);\n"
    "    final dayAsync = ref.watch(dayPrayerTimesProvider(ref.watch(todayProvider)));\n"
    "    final today = dayAsync.valueOrNull;\n"
    "    final bool isArabic = Localizations.localeOf(context).languageCode == 'ar';",
    "load computed prayer times",
)
adjust = once(
    adjust,
    "                title: Text(_label(context, prayer)),\n"
    "                subtitle: Text(\n"
    "                  _offsetLabel(settings.adjustmentFor(prayer.key), isArabic),\n"
    "                  style: Theme.of(context).textTheme.bodySmall,\n"
    "                ),",
    "                title: Row(\n"
    "                  children: <Widget>[\n"
    "                    Expanded(child: Text(_label(context, prayer))),\n"
    "                    if (today != null)\n"
    "                      Container(\n"
    "                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),\n"
    "                        decoration: BoxDecoration(\n"
    "                          color: Theme.of(context).colorScheme.primaryContainer,\n"
    "                          borderRadius: BorderRadius.circular(12),\n"
    "                        ),\n"
    "                        child: Text(\n"
    "                          formatClock(today.timeOf(prayer), settings.localeCode),\n"
    "                          style: Theme.of(context).textTheme.titleSmall?.copyWith(\n"
    "                                fontWeight: FontWeight.w900,\n"
    "                                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],\n"
    "                              ),\n"
    "                        ),\n"
    "                      ),\n"
    "                  ],\n"
    "                ),\n"
    "                subtitle: Column(\n"
    "                  crossAxisAlignment: CrossAxisAlignment.start,\n"
    "                  children: <Widget>[\n"
    "                    if (today != null)\n"
    "                      Text(\n"
    "                        (isArabic ? 'قبل التعديل: ' : 'Before adjustment: ') +\n"
    "                        formatClock(\n"
    "                          today.timeOf(prayer).subtract(\n"
    "                            Duration(minutes: settings.adjustmentFor(prayer.key)),\n"
    "                          ),\n"
    "                          settings.localeCode,\n"
    "                        ),\n"
    "                      )\n"
    "                    else\n"
    "                      Text(isArabic ? 'جارٍ حساب وقت الصلاة...' : 'Calculating prayer time...'),\n"
    "                    Text(\n"
    "                      (isArabic ? 'بعد التعديل: ' : 'Adjusted by: ') +\n"
    "                      _offsetLabel(settings.adjustmentFor(prayer.key), isArabic),\n"
    "                    ),\n"
    "                  ],\n"
    "                ),",
    "show base and adjusted prayer clock times",
)
write(adjust_path, adjust)

# Month view: replace the compressed wide table with readable daily cards.
month_path = "lib/features/prayer_engine/presentation/screens/monthly_timetable_screen.dart"
month = read(month_path)
month = month.replace(
    "                  ref.watch(settingsProvider).cityAr,",
    "                  ui.localeCode == 'ar'\n"
    "                      ? ref.watch(settingsProvider).cityAr\n"
    "                      : ref.watch(settingsProvider).cityEn,",
)
month_start = month.index("class _MonthTable extends StatelessWidget {")
month = month[:month_start] + r"""
class _MonthTable extends StatelessWidget {
  const _MonthTable({
    required this.days,
    required this.localeCode,
    required this.elderly,
  });

  final List<DayPrayerTimes> days;
  final String localeCode;
  final bool elderly;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final DateTime today = DateTime.now();

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final int columns = constraints.maxWidth >= 760 ? 3 : 2;
        const double horizontalPadding = 16;
        const double gap = 8;
        final double itemWidth =
            (constraints.maxWidth - horizontalPadding * 2 - gap * (columns - 1)) /
                columns;

        return ListView.separated(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          itemCount: days.length,
          separatorBuilder: (BuildContext context, int index) =>
              const SizedBox(height: 10),
          itemBuilder: (BuildContext context, int index) {
            final DayPrayerTimes day = days[index];
            final bool isToday = _isSameDay(day.date, today);

            return Card(
              margin: EdgeInsets.zero,
              elevation: isToday ? 2 : 0,
              color: isToday ? scheme.primaryContainer.withOpacity(0.36) : null,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: BorderSide(
                  color: isToday
                      ? scheme.primary.withOpacity(0.45)
                      : scheme.outlineVariant.withOpacity(0.65),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Container(
                          width: 44,
                          height: 44,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: isToday
                                ? scheme.primary
                                : scheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Text(
                            day.date.day.toString(),
                            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                  color: isToday ? scheme.onPrimary : scheme.onSurface,
                                  fontWeight: FontWeight.w900,
                                  fontFeatures: const <FontFeature>[
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                weekdayName(day.date, localeCode),
                                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w800,
                                    ),
                              ),
                              Text(
                                "${day.date.day}/${day.date.month}/${day.date.year}",
                                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                    ),
                              ),
                            ],
                          ),
                        ),
                        if (isToday)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: scheme.primary,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              localeCode == 'ar' ? 'اليوم' : 'Today',
                              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                    color: scheme.onPrimary,
                                    fontWeight: FontWeight.w800,
                                  ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: gap,
                      runSpacing: gap,
                      children: <Widget>[
                        for (final PrayerName prayer in PrayerName.values)
                          SizedBox(
                            width: itemWidth,
                            child: _PrayerTimeTile(
                              label: prayerLabel(context.l10n, prayer),
                              time: formatClock(day.timeOf(prayer), localeCode),
                              elderly: elderly,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
}

class _PrayerTimeTile extends StatelessWidget {
  const _PrayerTimeTile({
    required this.label,
    required this.time,
    required this.elderly,
  });

  final String label;
  final String time;
  final bool elderly;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withOpacity(0.48),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    fontSize: elderly ? 13 : null,
                    color: scheme.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
            ),
          ),
          const SizedBox(width: 6),
          Text(
            time,
            textDirection: TextDirection.ltr,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  fontSize: elderly ? 15 : null,
                  fontWeight: FontWeight.w900,
                  fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
                ),
          ),
        ],
      ),
    );
  }
}
"""
write(month_path, month)

# Quran reading surface: a narrower page width and clear surah opening basmala.
quran_path = "lib/features/quran_tafseer/presentation/screens/quran_reader_screen.dart"
quran = read(quran_path)
quran = once(
    quran,
    "            constraints: const BoxConstraints(maxWidth: 940),",
    "            constraints: const BoxConstraints(maxWidth: 760),",
    "comfortable Quran page width",
)
quran = once(
    quran,
    "                      _PageHeading(\n"
    "                        appearance: appearance,\n"
    "                        surahName: refs.isEmpty ? '' : text.surah(refs.first.surah).nameAr,\n"
    "                        juz: refs.isEmpty ? 1 : (index.positionOf(refs.first.surah, refs.first.ayah)?.juz ?? 1),\n"
    "                        page: page,\n"
    "                        pageLabel: l10n.page,\n"
    "                        juzLabel: l10n.juz,\n"
    "                      ),",
    "                      _PageHeading(\n"
    "                        appearance: appearance,\n"
    "                        surahName: refs.isEmpty ? '' : text.surah(refs.first.surah).nameAr,\n"
    "                        juz: refs.isEmpty ? 1 : (index.positionOf(refs.first.surah, refs.first.ayah)?.juz ?? 1),\n"
    "                        page: page,\n"
    "                        pageLabel: l10n.page,\n"
    "                        juzLabel: l10n.juz,\n"
    "                      ),\n"
    "                      if (refs.isNotEmpty && refs.first.ayah == 1 &&\n"
    "                          refs.first.surah != 1 && refs.first.surah != 9)\n"
    "                        Padding(\n"
    "                          padding: const EdgeInsets.fromLTRB(8, 14, 8, 8),\n"
    "                          child: Text(\n"
    "                            'بِسْمِ اللَّهِ الرَّحْمَٰنِ الرَّحِيمِ',\n"
    "                            textAlign: TextAlign.center,\n"
    "                            textDirection: TextDirection.rtl,\n"
    "                            style: TextStyle(\n"
    "                              fontFamily: appearance.font.family,\n"
    "                              fontFamilyFallback: kQuranFallback,\n"
    "                              fontSize: appearance.ayahSize * 0.9,\n"
    "                              color: palette.accent,\n"
    "                            ),\n"
    "                          ),\n"
    "                        ),",
    "surah basmala on printed page",
)
write(quran_path, quran)

# Assertions are intentional: a source update must fail before compilation if any
# of these reliability or interaction protections silently disappear.
assert "startLockTask()" not in read(native_path)
assert "stopLockTask()" not in read(native_path)
assert "startPin" not in read(focus_path)
assert "_animateBeads();" in read(tasbih_path)
assert "phase: _beadMotion.value" in read(tasbih_path)
assert "formatClock(today.timeOf(prayer)" in read(adjust_path)
assert "class _PrayerTimeTile" in read(month_path)
assert "maxWidth: 760" in read(quran_path)
print("Prayer focus, animated tasbih, prayer clock adjustments, monthly timetable and Quran layout updated.")
