#!/usr/bin/env python3
"""Apply the new Mushaf, dhikr, tasbih, dua and daily reminder features."""
from __future__ import annotations

import re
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


def write(relative: str, content: str) -> None:
    path = ROOT / relative
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(content, encoding="utf-8")


def replace_once(source: str, old: str, new: str, label: str) -> str:
    count = source.count(old)
    if count != 1:
        raise SystemExit(label + ": expected one match, found " + str(count))
    return source.replace(old, new, 1)


# Recreate the extra screens from templates stored in the repository.
templates = {
    "mushaf_page_view.dart": "lib/features/quran_tafseer/presentation/widgets/mushaf_page_view.dart",
    "names_of_allah_screen.dart": "lib/features/asma_ul_husna/presentation/screens/names_of_allah_screen.dart",
    "dua_screen.dart": "lib/features/dua/presentation/screens/dua_screen.dart",
}
for filename, destination in templates.items():
    source = TOOLS / "rafeeqak_templates" / filename
    if not source.is_file():
        raise SystemExit("Feature template missing: " + str(source))
    target = ROOT / destination
    target.parent.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(source, target)

# ---------------------------------------------------------------------------
# Quran reader: remove the extra dashboard strip in page mode and use the
# inline Madani-style page renderer. Surah mode and tafsir behaviour remain.
reader_path = "lib/features/quran_tafseer/presentation/screens/quran_reader_screen.dart"
reader = read(reader_path)
reader = replace_once(
    reader,
    "import 'package:flutter/material.dart';",
    "import 'package:flutter/material.dart';\n"
    "import 'package:awan/features/quran_tafseer/presentation/widgets/mushaf_page_view.dart';",
    "Mushaf page widget import",
)
old_appbar = """        backgroundColor: appearance.palette.surface,
        foregroundColor: appearance.palette.text,
        elevation: 0,
        title: Text(
          _mode == QuranReaderMode.pages
              ? '${l10n.page} ${arabicDigits(_currentPage)}'
              : text.surah(_currentSurah).nameAr,
          style: TextStyle(
            fontFamily: appearance.font.family,
            fontFamilyFallback: kQuranFallback,
            fontSize: 18,
            color: appearance.palette.text,
          ),
        ),
        actions: <Widget>["""
new_appbar = """        backgroundColor: _mode == QuranReaderMode.pages
            ? Colors.black
            : appearance.palette.surface,
        foregroundColor: _mode == QuranReaderMode.pages
            ? Colors.white
            : appearance.palette.text,
        toolbarHeight: _mode == QuranReaderMode.pages ? 46 : kToolbarHeight,
        elevation: 0,
        title: _mode == QuranReaderMode.pages
            ? const SizedBox.shrink()
            : Text(
                text.surah(_currentSurah).nameAr,
                style: TextStyle(
                  fontFamily: appearance.font.family,
                  fontFamilyFallback: kQuranFallback,
                  fontSize: 18,
                  color: appearance.palette.text,
                ),
              ),
        actions: <Widget>["""
reader = replace_once(reader, old_appbar, new_appbar, "Mushaf compact toolbar")
reader = replace_once(
    reader,
    "      body: Column(\n        children: <Widget>[\n          Builder(",
    "      body: Column(\n        children: <Widget>[\n          if (_mode == QuranReaderMode.surah) Builder(",
    "Hide top dashboard panel while reading Mushaf pages",
)
reader = replace_once(
    reader,
    "itemBuilder: (BuildContext context, int position) => _MushafPage(",
    "itemBuilder: (BuildContext context, int position) => MushafPageView(",
    "Use inline Mushaf renderer",
)
old_page_widget = reader.find("/// One printed page: its heading")
if old_page_widget < 0:
    raise SystemExit("Old Mushaf card widget was not found")
reader = reader[:old_page_widget]
write(reader_path, reader)

# ---------------------------------------------------------------------------
# Tasbih: complete a 33/34 count, keep its round history, and advance to the
# next dhikr automatically. Draw a full 33/34-bead moving string.
tasbih_path = "lib/features/tasbih/presentation/screens/tasbih_screen.dart"
tasbih = read(tasbih_path)
old_increment = """    setState(() {
      if (_counts[_selected] + 1 >= _targets[_selected]) {
        _counts[_selected] = 0;
        _rounds[_selected]++;
        HapticFeedback.mediumImpact();
      } else {
        _counts[_selected]++;
      }
    });
    await _save();"""
new_increment = """    bool completed = false;
    setState(() {
      final int current = _selected;
      if (_counts[current] + 1 >= _targets[current]) {
        _counts[current] = 0;
        _rounds[current]++;
        _selected = (current + 1) % _targets.length;
        completed = true;
      } else {
        _counts[current]++;
      }
    });
    if (completed) HapticFeedback.mediumImpact();
    await _save();"""
tasbih = replace_once(tasbih, old_increment, new_increment, "Tasbih auto-next transition")
tasbih = replace_once(
    tasbih,
    """                                progress: target == 0 ? 0 : _counts[_selected] / target,
                                phase: _beadMotion.value,""",
    """                                progress: target == 0 ? 0 : _counts[_selected] / target,
                                beadCount: target,
                                completedCount: _counts[_selected],
                                phase: _beadMotion.value,""",
    "Tasbih bead painter data",
)
painter_start = tasbih.find("class _TasbihBeadsPainter extends CustomPainter")
if painter_start < 0:
    raise SystemExit("Tasbih bead painter was not found")
tasbih = tasbih[:painter_start] + """class _TasbihBeadsPainter extends CustomPainter {
  const _TasbihBeadsPainter({
    required this.color,
    required this.progress,
    required this.beadCount,
    required this.completedCount,
    required this.phase,
  });

  final Color color;
  final double progress;
  final int beadCount;
  final int completedCount;
  final double phase;

  @override
  void paint(Canvas canvas, Size size) {
    final double cx = size.width / 2;
    final double cy = size.height / 2;
    final double rx = size.width * 0.43;
    final double ry = size.height * 0.39;
    final double spacing = 2 * math.pi / beadCount;
    final double beadRadius = (size.width / beadCount * 0.44).clamp(4.2, 7.2);
    final Rect loop = Rect.fromCenter(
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
      final double radius = active ? beadRadius * 1.28 : beadRadius;
      final Rect beadRect = Rect.fromCircle(center: centre, radius: radius);
      final Color base = completed
          ? Color.lerp(color, const Color(0xFFE1B95A), 0.42)!
          : color;
      final Paint bead = Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.35, -0.42),
          radius: 1.15,
          colors: <Color>[
            Color.lerp(base, Colors.white, 0.82)!,
            Color.lerp(base, Colors.white, 0.18)!,
            base,
            Color.lerp(base, Colors.black, 0.42)!,
          ],
          stops: const <double>[0, 0.24, 0.68, 1],
        ).createShader(beadRect);
      canvas.drawCircle(centre, radius, bead);
      canvas.drawCircle(
        centre,
        radius,
        Paint()
          ..color = Colors.white.withOpacity(0.48)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      );
      canvas.drawCircle(
        Offset(centre.dx - radius * 0.28, centre.dy - radius * 0.33),
        radius * 0.23,
        Paint()..color = Colors.white.withOpacity(0.82),
      );
      if (active) {
        canvas.drawCircle(
          centre,
          radius + 3,
          Paint()
            ..color = const Color(0xFFDDB65B).withOpacity(0.72)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5,
        );
      }
    }

    final Offset top = Offset(cx, cy - ry - beadRadius * 1.35);
    canvas.drawCircle(top, beadRadius * 1.15,
        Paint()..color = const Color(0xFFD5B36A));
    canvas.drawLine(
      Offset(cx, top.dy - beadRadius),
      Offset(cx, 5),
      Paint()
        ..color = color.withOpacity(0.55)
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(covariant _TasbihBeadsPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.progress != progress ||
      oldDelegate.beadCount != beadCount ||
      oldDelegate.completedCount != completedCount ||
      oldDelegate.phase != phase;
}
"""
write(tasbih_path, tasbih)

# ---------------------------------------------------------------------------
# Adhkar: preserve morning/evening counters and add a third tab with more
# general adhkar for everyday situations.
adhkar_path = "lib/features/adhkar/presentation/screens/adhkar_screen.dart"
adhkar = read(adhkar_path)
adhkar = replace_once(adhkar, "    length: 2,", "    length: 3,", "Adhkar tab controller")
adhkar = replace_once(
    adhkar,
    """            Tab(text: l10n.adhkarMorning),
            Tab(text: l10n.adhkarEvening),""",
    """            Tab(text: l10n.adhkarMorning),
            Tab(text: l10n.adhkarEvening),
            const Tab(text: 'أذكار متنوعة'),""",
    "Additional adhkar tab",
)
evening_child = """            _SessionList(
              session: AdhkarSession.evening,
              chapter: data,
              progress: progress.valueOrNull?[AdhkarSession.evening],
            ),"""
adhkar = replace_once(
    adhkar,
    evening_child,
    evening_child + "\n            const _AdditionalAdhkarList(),",
    "Additional adhkar tab content",
)
adhkar += """

class _AdditionalAdhkarList extends StatelessWidget {
  const _AdditionalAdhkarList();

  static const List<({String title, String text, String source})> _items =
      <({String title, String text, String source})>[
    (title: 'الاستغفار', text: 'أَسْتَغْفِرُ اللَّهَ وَأَتُوبُ إِلَيْهِ', source: 'ذكر مطلق'),
    (title: 'التسبيح', text: 'سُبْحَانَ اللَّهِ وَبِحَمْدِهِ', source: 'صحيح مسلم'),
    (title: 'كلمة التوحيد', text: 'لَا إِلَهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ، لَهُ الْمُلْكُ وَلَهُ الْحَمْدُ وَهُوَ عَلَى كُلِّ شَيْءٍ قَدِيرٌ', source: 'صحيح البخاري وصحيح مسلم'),
    (title: 'كنز من كنوز الجنة', text: 'لَا حَوْلَ وَلَا قُوَّةَ إِلَّا بِاللَّهِ', source: 'صحيح البخاري وصحيح مسلم'),
    (title: 'التسبيح والتحميد', text: 'سُبْحَانَ اللَّهِ، وَالْحَمْدُ لِلَّهِ، وَلَا إِلَهَ إِلَّا اللَّهُ، وَاللَّهُ أَكْبَرُ', source: 'ذكر مطلق'),
    (title: 'الصلاة على النبي ﷺ', text: 'اللَّهُمَّ صَلِّ وَسَلِّمْ عَلَى نَبِيِّنَا مُحَمَّدٍ', source: 'الصلاة على النبي من أفضل الذكر'),
    (title: 'دعاء الكرب', text: 'لَا إِلَهَ إِلَّا اللَّهُ الْعَظِيمُ الْحَلِيمُ، لَا إِلَهَ إِلَّا اللَّهُ رَبُّ الْعَرْشِ الْعَظِيمِ، لَا إِلَهَ إِلَّا اللَّهُ رَبُّ السَّمَوَاتِ وَرَبُّ الْأَرْضِ وَرَبُّ الْعَرْشِ الْكَرِيمِ', source: 'صحيح البخاري وصحيح مسلم'),
    (title: 'دعاء عند دخول المنزل', text: 'بِسْمِ اللَّهِ وَلَجْنَا، وَبِسْمِ اللَّهِ خَرَجْنَا، وَعَلَى رَبِّنَا تَوَكَّلْنَا', source: 'أبو داود'),
    (title: 'دعاء بعد الطعام', text: 'الْحَمْدُ لِلَّهِ الَّذِي أَطْعَمَنِي هَذَا وَرَزَقَنِيهِ مِنْ غَيْرِ حَوْلٍ مِنِّي وَلَا قُوَّةٍ', source: 'أبو داود والترمذي'),
    (title: 'دعاء لبس الثوب', text: 'الْحَمْدُ لِلَّهِ الَّذِي كَسَانِي هَذَا الثَّوْبَ وَرَزَقَنِيهِ مِنْ غَيْرِ حَوْلٍ مِنِّي وَلَا قُوَّةٍ', source: 'أبو داود والترمذي'),
    (title: 'دعاء دخول المسجد', text: 'اللَّهُمَّ افْتَحْ لِي أَبْوَابَ رَحْمَتِكَ', source: 'صحيح مسلم'),
    (title: 'دعاء الخروج من المسجد', text: 'اللَّهُمَّ إِنِّي أَسْأَلُكَ مِنْ فَضْلِكَ', source: 'صحيح مسلم'),
  ];

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(13, 14, 13, 26),
      children: <Widget>[
        Card(
          color: colors.primaryContainer,
          child: const Padding(
            padding: EdgeInsets.all(14),
            child: Text(
              'مجموعة من الأذكار اليومية وأذكار الأحوال المختلفة. يمكنك قراءتها في أي وقت.',
              textAlign: TextAlign.center,
              style: TextStyle(height: 1.7, fontWeight: FontWeight.w600),
            ),
          ),
        ),
        const SizedBox(height: 10),
        for (final item in _items)
          Card(
            margin: const EdgeInsets.only(bottom: 9),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text(
                    item.title,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          color: colors.primary,
                          fontWeight: FontWeight.w900,
                        ),
                  ),
                  const SizedBox(height: 8),
                  SelectableText(
                    item.text,
                    textDirection: TextDirection.rtl,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                          height: 1.9,
                          fontSize: 19,
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    'المصدر: ' + item.source,
                    textAlign: TextAlign.end,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
"""
write(adhkar_path, adhkar)

# Home: Names of Allah and Duas use the same home shortcut tile component.
quick_path = "lib/features/prayer_engine/presentation/widgets/quick_actions.dart"
quick = read(quick_path)
quick = replace_once(
    quick,
    "import 'package:awan/features/adhkar/presentation/screens/adhkar_screen.dart';",
    "import 'package:awan/features/adhkar/presentation/screens/adhkar_screen.dart';\n"
    "import 'package:awan/features/asma_ul_husna/presentation/screens/names_of_allah_screen.dart';\n"
    "import 'package:awan/features/dua/presentation/screens/dua_screen.dart';",
    "Home actions imports",
)
adhkar_tile = """      _Action(
        icon: Icons.wb_twilight_rounded,
        label: l10n.adhkarTitle,
        builder: () => const AdhkarScreen(),
      ),"""
quick = replace_once(
    quick,
    adhkar_tile,
    adhkar_tile + """
      _Action(
        icon: Icons.auto_awesome_rounded,
        label: 'أسماء الله الحسنى',
        builder: () => const NamesOfAllahScreen(),
      ),
      _Action(
        icon: Icons.volunteer_activism_outlined,
        label: 'الأدعية',
        builder: () => const DuaScreen(),
      ),""",
    "Home names and dua buttons",
)
write(quick_path, quick)

# ---------------------------------------------------------------------------
# Daily silent notification for the developer's father. Use one repeating
# system alarm at 09:00 local time; preserve it when prayer alarms are replanned.
notification_path = "lib/core/services/notification_service.dart"
notification = read(notification_path)
notification = replace_once(
    notification,
    """      _initialized = true;
    } catch (error) {""",
    """      _initialized = true;
      try {
        await _scheduleFatherReminder();
      } catch (error) {
        _lastError = '$error';
        if (kDebugMode) debugPrint('Father reminder schedule failed: $error');
      }
    } catch (error) {""",
    "Schedule daily father reminder at initialization",
)
timezone_anchor = """  /// `zonedSchedule` is meaningless without a real local zone.
  Future<void> _initTimeZone() async {"""
reminder_method = """  static const int fatherReminderNotificationId = 972001;
  static const String fatherReminderChannelId = 'rafeeqak.father-reminder.v1';

  Future<void> _scheduleFatherReminder() async {
    if (Platform.isAndroid) {
      final AndroidFlutterLocalNotificationsPlugin? android =
          _plugin.resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
      await android?.createNotificationChannel(
        const AndroidNotificationChannel(
          fatherReminderChannelId,
          'دعاء لوالد المطوّر',
          description: 'تذكير يومي بالدعاء له بالرحمة والمغفرة',
          importance: Importance.defaultImportance,
          playSound: false,
          enableVibration: false,
        ),
      );
    }

    final tz.TZDateTime now = tz.TZDateTime.now(tz.local);
    tz.TZDateTime first = tz.TZDateTime(
      tz.local, now.year, now.month, now.day, 9,
    );
    if (!first.isAfter(now)) first = first.add(const Duration(days: 1));
    await _plugin.zonedSchedule(
      fatherReminderNotificationId,
      'دعاء لوالد المطوّر',
      'لا تنسوا الدعاء لوالد مطوّر رفيقك بالرحمة والمغفرة وقراءة الفاتحة لروحه.',
      first,
      const NotificationDetails(
        android: AndroidNotificationDetails(
          fatherReminderChannelId,
          'دعاء لوالد المطوّر',
          channelDescription: 'تذكير يومي بالدعاء له بالرحمة والمغفرة',
          importance: Importance.defaultImportance,
          priority: Priority.defaultPriority,
          playSound: false,
          enableVibration: false,
          category: AndroidNotificationCategory.reminder,
          visibility: NotificationVisibility.private,
        ),
        iOS: DarwinNotificationDetails(
          presentAlert: true,
          presentSound: false,
          presentBadge: false,
          interruptionLevel: InterruptionLevel.passive,
        ),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      matchDateTimeComponents: DateTimeComponents.time,
      payload: 'father:mercy',
    );
  }

""" + timezone_anchor
notification = replace_once(
    notification,
    timezone_anchor,
    reminder_method,
    "Daily father reminder method",
)
notification = replace_once(
    notification,
    """      final bool isSalawat = request.id > _salawatReminderBaseId &&
          request.id <= _salawatReminderBaseId + _salawatAndroidSlots;
      if (!isSalawat) await _plugin.cancel(request.id);""",
    """      final bool isSalawat = request.id > _salawatReminderBaseId &&
          request.id <= _salawatReminderBaseId + _salawatAndroidSlots;
      final bool isFatherReminder =
          request.id == fatherReminderNotificationId;
      if (!isSalawat && !isFatherReminder) {
        await _plugin.cancel(request.id);
      }""",
    "Preserve father reminder during prayer schedule replacement",
)
write(notification_path, notification)

notification = replace_once(
    notification,
    """      final bool granted =
          await android?.requestNotificationsPermission() ?? false;""",
    """      final bool granted =
          await android?.requestNotificationsPermission() ?? false;
      if (granted) await _scheduleFatherReminder();""",
    "Reschedule father reminder after notification permission grant",
)

# Set version 1.2.0 after the original Rafeeqak patch set 1.1.1.
pubspec_path = "pubspec.yaml"
pubspec = read(pubspec_path)
pubspec, count = re.subn(
    r"(?m)^version: 1\.1\.1\+(\d+)\s*$",
    r"version: 1.2.0+\1",
    pubspec,
    count=1,
)
if count != 1:
    raise SystemExit("Could not set feature release version 1.2.0")
write(pubspec_path, pubspec)
constants_path = "lib/core/constants/app_constants.dart"
constants = read(constants_path)
constants = replace_once(
    constants,
    "static const String appVersion = '1.1.1';",
    "static const String appVersion = '1.2.0';",
    "Dart application version",
)
write(constants_path, constants)

write("test/new_content_test.dart", """import 'package:flutter_test/flutter_test.dart';
import 'package:awan/features/asma_ul_husna/presentation/screens/names_of_allah_screen.dart';
import 'package:awan/features/dua/presentation/screens/dua_screen.dart';

void main() {
  test('Names of Allah collection has 99 entries', () {
    expect(NamesOfAllahScreen.names, hasLength(99));
    expect(NamesOfAllahScreen.names.first, 'الله');
    expect(NamesOfAllahScreen.names.last, 'الصَّبُور');
  });

  test('dua collection includes Quran and Sunnah categories', () {
    expect(DuaScreen.duas, isNotEmpty);
    expect(DuaScreen.duas.any((item) => item.category == 'القرآن الكريم'), isTrue);
    expect(DuaScreen.duas.any((item) => item.category == 'من السنة'), isTrue);
  });
}
""")

import subprocess
subprocess.run([sys.executable, str(TOOLS / "rafeeqak_reliability.py"), str(ROOT)], check=True)

print("Rafeeqak features integrated.")
