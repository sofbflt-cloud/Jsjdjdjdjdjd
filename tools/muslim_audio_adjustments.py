#!/usr/bin/env python3
"""Final Muslim branding, full bundled adhan, lock-screen, and prayer-offset UX."""
from __future__ import annotations
import base64
import json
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
icon = Image.open(BytesIO(icon_bytes)).convert("RGBA").resize(
    (1024, 1024), Image.Resampling.LANCZOS
)
for rel in (
    "img/icon_legacy.png",
    "img/adaptive_foreground.png",
    "img/logo_mark.png",
    "assets/images/muslim_mark.png",
):
    path = ROOT / rel
    path.parent.mkdir(parents=True, exist_ok=True)
    icon.save(path, format="PNG", optimize=True)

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
pubspec = re.sub(r"(?m)^version:\s*1\.0\.0\+\d+\s*$", "version: 1.0.0+3", pubspec, count=1)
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
# Migrate every old main-adhan choice to one of the bundled full recitations.
# Keep the second full adhan if selected; system/silent/chimes become Adhan 1.
adhan_pattern = (
    r"adhanSound:\s*adhanWire is String\s*"
    r"\?\s*AdhanSound\.fromWire\(adhanWire\)\s*"
    r":\s*\(pick<bool>\('notificationSound',\s*true\)\s*"
    r"\?\s*AdhanSound\.\w+\s*:\s*AdhanSound\.\w+\),"
)
app_settings, adhan_count = re.subn(
    adhan_pattern,
    "adhanSound: adhanWire == AdhanSound.adhanTwo.wire\\n"
    "          ? AdhanSound.adhanTwo\\n"
    "          : AdhanSound.adhanOne,",
    app_settings,
    count=1,
    flags=re.DOTALL,
)
if adhan_count != 1:
    raise RuntimeError(f"Could not migrate old adhan setting (matches: {adhan_count})")

# The pre-adhan reminder remains a short chime, never a full call to prayer.
pre_pattern = (
    r"preAdhanSound:\s*preAdhanWire is String\s*"
    r"\?\s*AdhanSound\.fromWire\(preAdhanWire\)\s*"
    r":\s*\(pick<bool>\('preAdhanSound',\s*false\)\s*"
    r"\?\s*AdhanSound\.\w+\s*:\s*AdhanSound\.silent\),"
)
app_settings, pre_count = re.subn(
    pre_pattern,
    "preAdhanSound: preAdhanWire is String\\n"
    "          ? (preAdhanWire == 'system' ? AdhanSound.tanbihOne : AdhanSound.fromWire(preAdhanWire))\\n"
    "          : (pick<bool>('preAdhanSound', false)\\n"
    "              ? AdhanSound.tanbihOne\\n"
    "              : AdhanSound.silent),",
    app_settings,
    count=1,
    flags=re.DOTALL,
)
if pre_count != 1:
    raise RuntimeError(f"Could not migrate old pre-adhan reminder (matches: {pre_count})")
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
import 'package:awan/core/settings/settings_controller.dart';
import 'package:awan/core/theme/app_settings_provider.dart';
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
