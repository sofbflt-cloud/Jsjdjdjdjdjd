#!/usr/bin/env python3
"""Final visual and notification reliability patch for the assembled Flutter app."""
from __future__ import annotations
import base64, re, sys
from io import BytesIO
from pathlib import Path
from PIL import Image

ROOT = Path(sys.argv[1] if len(sys.argv) > 1 else "apps/noor")
TOOL_DIR = Path(__file__).resolve().parent

def read(path: str) -> str:
    target = ROOT / path
    if not target.is_file():
        raise SystemExit(f"Required source file missing: {target}")
    return target.read_text(encoding="utf-8")

def write(path: str, value: str) -> None:
    target = ROOT / path
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_text(value, encoding="utf-8")

def replace_once(source: str, old: str, new: str, label: str) -> str:
    count = source.count(old)
    if count != 1:
        raise SystemExit(f"{label}: expected exactly one anchor, found {count}")
    return source.replace(old, new, 1)

# Use the attached image as a single black-and-silver lockup. Keep the Arabic
# calligraphy and English caption entirely inside Android's adaptive safe zone.
asset_path = TOOL_DIR / "assets/rafeeqak-icon.webp.b64"
if not asset_path.is_file():
    raise SystemExit(f"Missing supplied icon asset: {asset_path}")
source_bytes = base64.b64decode(asset_path.read_text(encoding="ascii").strip(), validate=True)
source = Image.open(BytesIO(source_bytes)).convert("RGB")
bounds = source.convert("L").point(lambda value: 255 if value > 30 else 0).getbbox()
if bounds is None:
    raise SystemExit("Supplied Quran icon is empty")
left, top, right, bottom = bounds
pad = 8
crop = source.crop((max(0, left-pad), max(0, top-pad),
                    min(source.width, right+pad), min(source.height, bottom+pad))).convert("RGBA")
gray = crop.convert("L")
crop.putalpha(gray.point(lambda value: max(0, min(255, (value-7)*255//76))))

def centered_art(size: int, safe: int) -> Image.Image:
    scale = min(safe/crop.width, safe/crop.height)
    resized = crop.resize((max(1, round(crop.width*scale)),
                           max(1, round(crop.height*scale))), Image.Resampling.LANCZOS)
    canvas = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    canvas.alpha_composite(resized, ((size-resized.width)//2, (size-resized.height)//2))
    return canvas

foreground = centered_art(1024, 620)
legacy = Image.new("RGBA", (1024, 1024), (0, 0, 0, 255))
legacy.alpha_composite(foreground)
small = centered_art(512, 310)
brand = Image.new("RGBA", (512, 512), (0, 0, 0, 255))
brand.alpha_composite(small)
(ROOT/"img").mkdir(parents=True, exist_ok=True)
(ROOT/"assets/images").mkdir(parents=True, exist_ok=True)
legacy.save(ROOT/"img/icon_legacy.png", optimize=True)
foreground.save(ROOT/"img/adaptive_foreground.png", optimize=True)
small.save(ROOT/"img/logo_mark.png", optimize=True)
brand.save(ROOT/"assets/images/rafiqak_logo.png", optimize=True)
box = foreground.getchannel("A").getbbox()
if box is None or box[0] < 150 or box[1] < 150 or box[2] > 874 or box[3] > 874:
    raise SystemExit(f"Adaptive artwork outside safe zone: {box}")
if legacy.getpixel((0, 0))[:3] != (0, 0, 0):
    raise SystemExit("Legacy icon background is not black")

pubspec = read("pubspec.yaml")
launcher = '''flutter_launcher_icons:
  android: true
  ios: true
  image_path: "img/icon_legacy.png"
  adaptive_icon_background: "#000000"
  adaptive_icon_foreground: "img/adaptive_foreground.png"
  remove_alpha_ios: true
  min_sdk_android: 23

'''
pubspec, count = re.subn(r"(?ms)^flutter_launcher_icons:\n.*?(?=^flutter_native_splash:)", launcher, pubspec, count=1)
if count != 1:
    raise SystemExit("Could not configure launcher icons")
splash = '''flutter_native_splash:
  color: "#000000"
  color_dark: "#000000"
  image: img/logo_mark.png
  image_dark: img/logo_mark.png
  android: true
  ios: false
  android_12:
    image: img/adaptive_foreground.png
    color: "#000000"
    color_dark: "#000000"
    icon_background_color: "#000000"
'''
pubspec, count = re.subn(r"(?ms)^flutter_native_splash:\n.*\Z", splash, pubspec, count=1)
if count != 1:
    raise SystemExit("Could not configure splash screen")
write("pubspec.yaml", pubspec)

# Page-mode previously displayed an empty AppBar title.
quran_path = "lib/features/quran_tafseer/presentation/screens/quran_reader_screen.dart"
quran = read(quran_path)
quran = replace_once(quran,
    """        title: _mode == QuranReaderMode.pages
            ? const SizedBox.shrink()
            : Text(""",
    """        title: _mode == QuranReaderMode.pages
            ? Text(
                '${l10n.page} ${arabicDigits(_currentPage)}',
                style: TextStyle(
                  fontFamily: appearance.font.family,
                  fontFamilyFallback: kQuranFallback,
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: appearance.palette.text,
                ),
              )
            : Text(""",
    "show current Mushaf page in toolbar")
write(quran_path, quran)

# Pre-adhan reminders use the inexact-safe plugin scheduler. Android's native
# prayer alarm path already tries exact scheduling and falls back on denial.
notification_path = "lib/core/services/notification_service.dart"
notifications = read(notification_path)
notifications = replace_once(notifications,
    "          androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,",
    "          // Reminders must remain deliverable when Android exact-alarm\n"
    "          // access is denied. Native prayer alarms keep their own fallback.\n"
    "          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,",
    "avoid dropping pre-adhan reminders when exact access is denied")
old_permissions = """  Future<bool> requestPermissions() async {
    await init();
    if (Platform.isAndroid) {
      final AndroidFlutterLocalNotificationsPlugin? android =
          _plugin.resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
      final bool granted =
          await android?.requestNotificationsPermission() ?? false;
      try {
        await android?.requestExactAlarmsPermission();
      } catch (_) {
        // Some OEM builds do not implement the intent; the alarm still fires
        // inexactly instead of failing the whole schedule.
      }
      return granted;
    }
    final IOSFlutterLocalNotificationsPlugin? ios =
        _plugin.resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin>();
    return await ios?.requestPermissions(alert: true, sound: true) ?? false;
  }"""
new_permissions = """  Future<bool> requestPermissions() async {
    await init();
    if (Platform.isAndroid) {
      try {
        final AndroidFlutterLocalNotificationsPlugin? android =
            _plugin.resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin>();
        if (android == null) {
          _lastError = 'android_notification_plugin_unavailable';
          return false;
        }
        // Older Android releases do not expose the runtime notification
        // permission; a null result there means no prompt is required.
        final bool granted =
            await android.requestNotificationsPermission() ?? true;
        if (!granted) {
          _lastError = 'notifications_permission_denied';
          return false;
        }
        try {
          final bool? exactGranted =
              await android.requestExactAlarmsPermission();
          if (exactGranted == false) {
            _lastError = 'exact_alarm_not_granted_using_inexact_fallback';
          }
        } catch (error) {
          _lastError = 'exact_alarm_permission:$error';
        }
        return true;
      } catch (error) {
        _lastError = 'notification_permission:$error';
        if (kDebugMode) {
          debugPrint('Notification permission request failed: $error');
        }
        return false;
      }
    }
    final IOSFlutterLocalNotificationsPlugin? ios =
        _plugin.resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin>();
    try {
      final bool granted =
          await ios?.requestPermissions(alert: true, sound: true) ?? false;
      if (!granted) _lastError = 'ios_notifications_permission_denied';
      return granted;
    } catch (error) {
      _lastError = 'ios_notification_permission:$error';
      return false;
    }
  }"""
notifications = replace_once(notifications, old_permissions, new_permissions,
                              "make permission outcomes explicit and non-fatal")
write(notification_path, notifications)

assert "androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle" not in notifications
assert "AndroidScheduleMode.inexactAllowWhileIdle" in notifications
assert "notifications_permission_denied" in notifications
assert "exact_alarm_not_granted_using_inexact_fallback" in notifications
print("Applied attached Quran icon, Mushaf toolbar and notification fallback fixes.")
