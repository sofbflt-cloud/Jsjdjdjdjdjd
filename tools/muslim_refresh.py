#!/usr/bin/env python3
"""Reproducible Muslim app refresh applied after fetching pinned upstream source."""
from __future__ import annotations
import json, re, sys
from pathlib import Path
from PIL import Image, ImageDraw

ROOT = Path(sys.argv[1] if len(sys.argv) > 1 else "apps/noor")

def read(rel):
    return (ROOT / rel).read_text(encoding="utf-8-sig")

def write(rel, value):
    path = ROOT / rel
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(value, encoding="utf-8")

def once(text, old, new, label):
    n = text.count(old)
    if n != 1:
        raise RuntimeError("%s: expected one anchor, got %s" % (label, n))
    return text.replace(old, new, 1)

# App identity and store version. Keep the Dart package name "awan" because the
# existing code imports package:awan and changing it would break every import.
pub = read("pubspec.yaml")
pub = re.sub(r"(?m)^description:.*$", 'description: "م | مسلم — مواقيت الصلاة والقرآن والأذكار"', pub, count=1)
pub = re.sub(r"(?m)^version:.*$", "version: 1.0.0+2", pub, count=1)
write("pubspec.yaml", pub)

p = "lib/core/constants/app_constants.dart"
s = read(p)
s = once(s, "static const String appNameAr = 'أَوَان';", "static const String appNameAr = 'م | مسلم';", "Arabic app name")
s = once(s, "static const String appNameEn = 'Awan';", "static const String appNameEn = 'Muslim';", "English app name")
s = once(s, "static const String appVersion = '1.27.1+34';", "static const String appVersion = '1.0.0';", "app version")
s = s.replace("defaultValue: 'omaryounesEG/awan',", "defaultValue: 'sofbflt-cloud/Jsjdjdjdjdjd',")
write(p, s)

# Persist the focus-screen and 48-hour salawat preferences in the existing settings blob.
p = "lib/core/settings/app_settings.dart"
s = read(p)
s = once(s, "    this.lockScreenAllDay = true,\n",
          "    this.lockScreenAllDay = true,\n"
          "    this.prayerFocusEnabled = true,\n"
          "    this.prayerFocusDelayMinutes = 15,\n"
          "    this.salawatReminderEnabled = true,\n", "new settings defaults")
s = once(s, "  final bool lockScreenAllDay;\n",
          "  final bool lockScreenAllDay;\n"
          "  /// Show a prayer commitment screen at adhan and until a response.\n"
          "  final bool prayerFocusEnabled;\n"
          "  /// Minutes after adhan before the screen changes to its reminder state.\n"
          "  final int prayerFocusDelayMinutes;\n"
          "  /// Send a gentle salawat reminder on a 48-hour cadence.\n"
          "  final bool salawatReminderEnabled;\n", "new settings fields")
s = once(s, "    bool? lockScreenAllDay,\n",
          "    bool? lockScreenAllDay,\n"
          "    bool? prayerFocusEnabled,\n"
          "    int? prayerFocusDelayMinutes,\n"
          "    bool? salawatReminderEnabled,\n", "new copyWith parameters")
s = once(s, "      lockScreenAllDay: lockScreenAllDay ?? this.lockScreenAllDay,\n",
          "      lockScreenAllDay: lockScreenAllDay ?? this.lockScreenAllDay,\n"
          "      prayerFocusEnabled: prayerFocusEnabled ?? this.prayerFocusEnabled,\n"
          "      prayerFocusDelayMinutes: prayerFocusDelayMinutes ?? this.prayerFocusDelayMinutes,\n"
          "      salawatReminderEnabled: salawatReminderEnabled ?? this.salawatReminderEnabled,\n", "new copyWith values")
s = once(s, "        'lockScreenAllDay': lockScreenAllDay,\n",
          "        'lockScreenAllDay': lockScreenAllDay,\n"
          "        'prayerFocusEnabled': prayerFocusEnabled,\n"
          "        'prayerFocusDelayMinutes': prayerFocusDelayMinutes,\n"
          "        'salawatReminderEnabled': salawatReminderEnabled,\n", "new settings json fields")
s = once(s,
          "      lockScreenAllDay:\n          pick<bool>('lockScreenAllDay', defaults.lockScreenAllDay),\n",
          "      lockScreenAllDay:\n          pick<bool>('lockScreenAllDay', defaults.lockScreenAllDay),\n"
          "      prayerFocusEnabled:\n          pick<bool>('prayerFocusEnabled', defaults.prayerFocusEnabled),\n"
          "      prayerFocusDelayMinutes: pick<int>(\n"
          "        'prayerFocusDelayMinutes', defaults.prayerFocusDelayMinutes,\n"
          "      ).clamp(5, 60),\n"
          "      salawatReminderEnabled:\n          pick<bool>('salawatReminderEnabled', defaults.salawatReminderEnabled),\n",
          "settings json decode")
write(p, s)

p = "lib/core/settings/settings_controller.dart"
s = read(p)
anchor = "  Future<void> setLockScreenAllDay(bool value) =>\n      _commit(state.copyWith(lockScreenAllDay: value));\n"
extra = anchor + "\n" + (
    "  Future<void> setPrayerFocusEnabled(bool value) =>\n"
    "      _commit(state.copyWith(prayerFocusEnabled: value));\n\n"
    "  Future<void> setPrayerFocusDelayMinutes(int value) => _commit(\n"
    "        state.copyWith(prayerFocusDelayMinutes: value.clamp(5, 60)),\n"
    "      );\n\n"
    "  Future<void> setSalawatReminderEnabled(bool value) =>\n"
    "      _commit(state.copyWith(salawatReminderEnabled: value));\n"
)
s = once(s, anchor, extra, "settings controller setters")
write(p, s)

# Localized identity and the new prayer/permission controls.
def update_arb(rel, locale):
    path = ROOT / rel
    data = json.loads(path.read_text(encoding="utf-8-sig"))
    if locale == "ar":
        data["appName"] = "م | مسلم"
        data["appFullName"] = "م | مسلم"
        data["tagline"] = "رفيقك للصلاة والقرآن والذكر"
        values = {
            "developer": "المطوّر",
            "prayerFocus": "تأكيد الصلاة",
            "prayerFocusHint": "تظهر شاشة الصلاة عند الأذان، وتتغير بعد المهلة التي تختارها. اختر حالتك ثم أكّد.",
            "prayerFocusDelay": "إظهار التذكير بعد الأذان",
            "salawatReminder": "التذكير بالصلاة على النبي ﷺ",
            "salawatReminderDesc": "إشعار هادئ كل 48 ساعة للصلاة على النبي ﷺ.",
            "fullScreenPermission": "السماح بشاشة الصلاة الكاملة",
            "fullScreenPermissionDesc": "يسمح للنظام بفتح شاشة الصلاة فوق شاشة القفل عند الأذان، حسب إصدار Android وموافقتك.",
            "prayerFocusOnTime": "صليت في الوقت",
            "prayerFocusLate": "صليت متأخراً",
            "prayerFocusMissed": "فاتتني الصلاة",
            "confirmPrayer": "تأكيد العهد",
            "prayerTimeNow": "حان وقت صلاة",
            "prayerTimePassed": "مرّ {minutes} دقيقة على أذان",
            "@prayerTimePassed": {"placeholders": {"minutes": {"type": "int"}}},
            "prayerFocusHadithTitle": "قال رسول الله ﷺ",
            "prayerFocusHadith": "العهد الذي بيننا وبينهم الصلاة، فمن تركها فقد كفر",
            "prayerFocusHintLine": "ستبقى هذه الشاشة حتى تؤكد حالتك في الصلاة.",
            "prayerFocusPinned": "وضع التركيز للصلاة مفعّل",
        }
    else:
        data["appName"] = "Muslim"
        data["appFullName"] = "Muslim"
        data["tagline"] = "Prayer, Qur'an and remembrance"
        values = {
            "developer": "Developer",
            "prayerFocus": "Prayer commitment",
            "prayerFocusHint": "The prayer screen appears at adhan and updates after your chosen delay. Select your status and confirm.",
            "prayerFocusDelay": "Reminder after adhan",
            "salawatReminder": "Salawat reminder",
            "salawatReminderDesc": "A gentle notification every 48 hours to send blessings upon the Prophet ﷺ.",
            "fullScreenPermission": "Allow full-screen prayer alerts",
            "fullScreenPermissionDesc": "Allows Android to open the prayer screen over the lock screen at adhan, subject to Android version and your permission.",
            "prayerFocusOnTime": "I prayed on time",
            "prayerFocusLate": "I prayed late",
            "prayerFocusMissed": "I missed the prayer",
            "confirmPrayer": "Confirm",
            "prayerTimeNow": "Time for",
            "prayerTimePassed": "{minutes} minutes since",
            "@prayerTimePassed": {"placeholders": {"minutes": {"type": "int"}}},
            "prayerFocusHadithTitle": "The Messenger of Allah ﷺ said",
            "prayerFocusHadith": "The covenant between us and them is prayer; whoever abandons it has disbelieved.",
            "prayerFocusHintLine": "This screen stays until you confirm your prayer status.",
            "prayerFocusPinned": "Prayer focus mode is active",
        }
    data.update(values)
    path.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

update_arb("lib/l10n/app_ar.arb", "ar")
update_arb("lib/l10n/app_en.arb", "en")

# Compact About page: remove the updates tile and the open-source licences button.
write("lib/features/settings/presentation/screens/about_screen.dart", """import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:awan/core/constants/app_constants.dart';
import 'package:awan/core/l10n/l10n.dart';
import 'package:awan/l10n/app_localizations.dart';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.about)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(22, 24, 22, 36),
        children: <Widget>[
          Center(
            child: Column(
              children: <Widget>[
                Image.asset('assets/images/muslim_mark.png', width: 112, height: 112),
                const SizedBox(height: 12),
                Text(l10n.appFullName, style: Theme.of(context).textTheme.headlineSmall),
                const SizedBox(height: 6),
                Text(l10n.tagline, style: Theme.of(context).textTheme.bodyMedium),
              ],
            ),
          ),
          const SizedBox(height: 28),
          Card(
            child: Column(
              children: <Widget>[
                ListTile(
                  leading: const Icon(Icons.tag),
                  title: Text(l10n.version),
                  trailing: const Directionality(
                    textDirection: TextDirection.ltr,
                    child: Text(appVersion),
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.offline_bolt_outlined),
                  title: Text(l10n.offline),
                  subtitle: Text(l10n.cachedResults),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.shield_outlined),
                  title: Text(l10n.privacy),
                  subtitle: Text(l10n.privacyDesc),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: ListTile(
              leading: const Icon(Icons.person_outline),
              title: Text(l10n.developer),
              subtitle: const Text('@mouhamed_ma', textDirection: TextDirection.ltr),
              trailing: const Icon(Icons.send_outlined),
              onTap: () => launchUrl(Uri.parse('https://t.me/mouhamed_ma')),
            ),
          ),
        ],
      ),
    );
  }
}

/// The displayed app version is checked against pubspec.yaml by a regression test.
const String appVersion = AppConstants.appVersion;
""")

p = "test/about_version_test.dart"
s = read(p)
s = s.replace(".split(':')[1]\n        .trim();", ".split(':')[1]\n        .trim()\n        .split('+')\n        .first;")
write(p, s)

# New reusable persistence for one response per prayer/day.
write("lib/features/prayer_engine/presentation/services/prayer_confirmation_store.dart", """import 'package:shared_preferences/shared_preferences.dart';

class PrayerConfirmationStore {
  const PrayerConfirmationStore();

  String _key(String prayerKey, DateTime at) {
    final String month = at.month.toString().padLeft(2, '0');
    final String day = at.day.toString().padLeft(2, '0');
    return 'muslim.prayer.confirmed.' + at.year.toString() + '-' + month + '-' + day + '.' + prayerKey;
  }

  Future<String?> status(String prayerKey, DateTime at) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    return prefs.getString(_key(prayerKey, at));
  }

  Future<bool> isConfirmed(String prayerKey, DateTime at) async =>
      (await status(prayerKey, at)) != null;

  Future<void> confirm(String prayerKey, DateTime at, String value) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key(prayerKey, at), value);
  }
}
""")

# Full-screen visual modelled on the supplied reference. The same screen changes
# from "adhan now" to "minutes elapsed" and cannot be dismissed with Back.
write("lib/features/prayer_engine/presentation/screens/prayer_commitment_screen.dart", """import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:awan/core/l10n/l10n.dart';
import 'package:awan/features/prayer_engine/domain/entities/prayer_entities.dart';
import 'package:awan/l10n/app_localizations.dart';

class PrayerCommitmentScreen extends StatefulWidget {
  const PrayerCommitmentScreen({
    super.key,
    required this.prayer,
    required this.prayerAt,
    required this.delayMinutes,
    required this.onConfirm,
  });

  final PrayerName prayer;
  final DateTime prayerAt;
  final int delayMinutes;
  final Future<void> Function(String status) onConfirm;

  @override
  State<PrayerCommitmentScreen> createState() => _PrayerCommitmentScreenState();
}

class _PrayerCommitmentScreenState extends State<PrayerCommitmentScreen> {
  static const MethodChannel _focus = MethodChannel('muslim/prayer_focus');
  static const MethodChannel _clock = MethodChannel('awan/clock');

  Timer? _ticker;
  String _selected = 'on_time';
  bool _saving = false;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _enableFocus();
    _ticker = Timer.periodic(const Duration(seconds: 20), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  Future<void> _enableFocus() async {
    try {
      await _clock.invokeMethod<void>('keepScreenOn', <String, Object?>{'on': true});
    } catch (_) {}
    try {
      await _focus.invokeMethod<bool>('startPin');
    } catch (_) {
      // Android screen pinning remains controlled by the device owner/user.
    }
  }

  Future<void> _finish() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await widget.onConfirm(_selected);
      try {
        await _clock.invokeMethod<void>('keepScreenOn', <String, Object?>{'on': false});
      } catch (_) {}
      try {
        await _focus.invokeMethod<void>('complete');
      } catch (_) {}
      if (mounted) Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _clock.invokeMethod<void>('keepScreenOn', <String, Object?>{'on': false}).catchError((Object _) {});
    _focus.invokeMethod<void>('stopPin').catchError((Object _) {});
    super.dispose();
  }

  String _prayerName(AppLocalizations l10n) => switch (widget.prayer) {
        PrayerName.fajr => l10n.fajr,
        PrayerName.dhuhr => l10n.dhuhr,
        PrayerName.asr => l10n.asr,
        PrayerName.maghrib => l10n.maghrib,
        PrayerName.isha => l10n.isha,
        PrayerName.sunrise => l10n.sunrise,
      };

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    const Color green = Color(0xFF0C7257);
    const Color paper = Color(0xFFF7F3E9);
    final bool delayed = !_now.isBefore(widget.prayerAt.add(Duration(minutes: widget.delayMinutes)));
    final int elapsed = _now.difference(widget.prayerAt).inMinutes.clamp(0, 9999);
    final String name = _prayerName(l10n);

    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: paper,
        body: SafeArea(
          child: LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) {
              final double scale = (constraints.maxWidth / 390).clamp(0.82, 1.18);
              return SingleChildScrollView(
                padding: EdgeInsets.symmetric(horizontal: 24 * scale, vertical: 16),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight - 32),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          const Icon(Icons.lock_outline, color: green),
                          const Spacer(),
                          Text(
                            _now.hour.toString().padLeft(2, '0') + ':' +
                                _now.minute.toString().padLeft(2, '0'),
                            style: TextStyle(fontSize: 18 * scale, fontWeight: FontWeight.w800, color: Colors.black54),
                          ),
                        ],
                      ),
                      SizedBox(height: 14 * scale),
                      SizedBox(
                        width: 246 * scale,
                        height: 246 * scale,
                        child: Stack(
                          alignment: Alignment.center,
                          children: <Widget>[
                            for (final double inset in <double>[0, 18, 36])
                              Container(
                                width: (246 - inset * 2) * scale,
                                height: (246 - inset * 2) * scale,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: green.withOpacity(inset == 36 ? 0.55 : 0.18),
                                    width: 2,
                                  ),
                                ),
                              ),
                            Column(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                Text(
                                  delayed ? l10n.prayerTimePassed(elapsed) : l10n.prayerTimeNow,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(color: green, fontWeight: FontWeight.w700, fontSize: 14 * scale),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  name,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(color: green, fontSize: 35 * scale, height: 1.12, fontWeight: FontWeight.w900),
                                ),
                                const SizedBox(height: 9),
                                Icon(Icons.lock, color: green, size: 23 * scale),
                              ],
                            ),
                          ],
                        ),
                      ),
                      SizedBox(height: 10 * scale),
                      Column(
                        children: <Widget>[
                          Text(l10n.prayerFocusHadithTitle, style: TextStyle(color: green, fontSize: 19 * scale, fontWeight: FontWeight.w900)),
                          const SizedBox(height: 10),
                          Text(
                            '«' + l10n.prayerFocusHadith + '»',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 21 * scale, height: 1.45, color: const Color(0xFF282A27), fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            l10n.prayerFocusHintLine,
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Colors.black54, fontSize: 13 * scale, fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                      SizedBox(height: 20 * scale),
                      Column(
                        children: <Widget>[
                          _statusTile(l10n.prayerFocusOnTime, 'on_time', scale, green),
                          _statusTile(l10n.prayerFocusLate, 'late', scale, green),
                          _statusTile(l10n.prayerFocusMissed, 'missed', scale, green),
                          const SizedBox(height: 14),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: green,
                                foregroundColor: Colors.white,
                                padding: EdgeInsets.symmetric(vertical: 17 * scale),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(48)),
                              ),
                              onPressed: _saving ? null : _finish,
                              icon: _saving
                                  ? SizedBox(width: 19 * scale, height: 19 * scale, child: const CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                  : const Icon(Icons.check_circle_outline),
                              label: Text(l10n.confirmPrayer, style: TextStyle(fontSize: 17 * scale, fontWeight: FontWeight.w900)),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: <Widget>[
                          const Icon(Icons.circle, color: green, size: 8),
                          const SizedBox(width: 8),
                          Text(l10n.prayerFocusPinned, style: TextStyle(color: Colors.black45, fontSize: 12 * scale, fontWeight: FontWeight.w700)),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _statusTile(String title, String value, double scale, Color green) {
    final bool selected = _selected == value;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        border: Border.all(color: selected ? green : green.withOpacity(0.25), width: selected ? 2 : 1.2),
        borderRadius: BorderRadius.circular(17),
        color: selected ? green.withOpacity(0.04) : Colors.transparent,
      ),
      child: RadioListTile<String>(
        value: value,
        groupValue: _selected,
        onChanged: (String? next) => setState(() => _selected = next ?? value),
        activeColor: green,
        title: Text(title, textAlign: TextAlign.end, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17 * scale)),
        controlAffinity: ListTileControlAffinity.trailing,
        contentPadding: EdgeInsets.symmetric(horizontal: 8 * scale),
        dense: true,
      ),
    );
  }
}
""")

# Wrap each Mushaf page in a responsive framed surface with a maximum reading width.
p = "lib/features/quran_tafseer/presentation/screens/quran_reader_screen.dart"
s = read(p)
start = s.index("  @override\n  Widget build(BuildContext context) {", s.index("class _MushafPage"))
end_marker = "\n  }\n}\n\n/// The running head of a Mushaf page."
end = s.index(end_marker, start) + len("\n  }")
new_build = """  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final QuranPalette palette = appearance.palette;
    final List<AyahRef> refs = index.pageRefs(page);
    final bool isMarked = isMarkedPage(marker, index, page);

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final bool wide = constraints.maxWidth >= 720;
        final double side = wide ? 24 : 9;
        final double textInset = wide ? 22 : 7;
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 940),
            child: Container(
              margin: EdgeInsets.fromLTRB(side, 10, side, 22),
              decoration: BoxDecoration(
                color: palette.surface,
                border: Border.all(color: palette.divider, width: 1.2),
                borderRadius: BorderRadius.circular(22),
                boxShadow: <BoxShadow>[
                  BoxShadow(
                    color: palette.text.withOpacity(0.06),
                    blurRadius: 16,
                    offset: const Offset(0, 5),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(21),
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(wide ? 28 : 13, wide ? 22 : 14, wide ? 28 : 13, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      _PageHeading(
                        appearance: appearance,
                        surahName: refs.isEmpty ? '' : text.surah(refs.first.surah).nameAr,
                        juz: refs.isEmpty ? 1 : (index.positionOf(refs.first.surah, refs.first.ayah)?.juz ?? 1),
                        page: page,
                        pageLabel: l10n.page,
                        juzLabel: l10n.juz,
                      ),
                      if (isMarked) StopRibbon(appearance: appearance, label: l10n.stopMarker),
                      for (final AyahRef aref in refs)
                        AyahView(
                          text: text.ayah(aref.surah, aref.ayah)?.text ?? '',
                          number: aref.ayah,
                          appearance: appearance,
                          marked: marker == aref,
                          similar: similarIds.contains(numbering.idOf(aref.surah, aref.ayah)),
                          isSajda: index.positionOf(aref.surah, aref.ayah)?.isSajda ?? false,
                          sajdaLabel: l10n.sajdaAyah,
                          padding: EdgeInsets.symmetric(horizontal: textInset, vertical: wide ? 15 : 10),
                          onTap: () => onAyahTap(aref),
                        ),
                      const SizedBox(height: 12),
                      Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
                          decoration: BoxDecoration(
                            color: palette.markWash,
                            borderRadius: BorderRadius.circular(30),
                            border: Border.all(color: palette.divider),
                          ),
                          child: Text(
                            arabicDigits(page),
                            style: TextStyle(
                              fontFamily: appearance.font.family,
                              fontFamilyFallback: kQuranFallback,
                              fontSize: 15,
                              color: palette.dim,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }"""
s = s[:start] + new_build + s[end:]
write(p, s)

# About is now brand/developer oriented; no update tile and no licence button.
write("lib/features/settings/presentation/screens/about_screen.dart", """import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:awan/core/constants/app_constants.dart';
import 'package:awan/core/l10n/l10n.dart';
import 'package:awan/l10n/app_localizations.dart';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.about)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(22, 24, 22, 36),
        children: <Widget>[
          Center(
            child: Column(
              children: <Widget>[
                Image.asset('assets/images/muslim_mark.png', width: 112, height: 112),
                const SizedBox(height: 12),
                Text(l10n.appFullName, style: Theme.of(context).textTheme.headlineSmall),
                const SizedBox(height: 6),
                Text(l10n.tagline, style: Theme.of(context).textTheme.bodyMedium),
              ],
            ),
          ),
          const SizedBox(height: 28),
          Card(
            child: Column(
              children: <Widget>[
                ListTile(
                  leading: const Icon(Icons.tag),
                  title: Text(l10n.version),
                  trailing: const Directionality(
                    textDirection: TextDirection.ltr,
                    child: Text(appVersion),
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.offline_bolt_outlined),
                  title: Text(l10n.offline),
                  subtitle: Text(l10n.cachedResults),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.shield_outlined),
                  title: Text(l10n.privacy),
                  subtitle: Text(l10n.privacyDesc),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: ListTile(
              leading: const Icon(Icons.person_outline),
              title: Text(l10n.developer),
              subtitle: const Text('@mouhamed_ma', textDirection: TextDirection.ltr),
              trailing: const Icon(Icons.send_outlined),
              onTap: () => launchUrl(Uri.parse('https://t.me/mouhamed_ma')),
            ),
          ),
        ],
      ),
    );
  }
}

const String appVersion = AppConstants.appVersion;
""")

# Settings for confirmation delay, full-screen access and salawat cadence.
p = "lib/features/settings/presentation/screens/adhan_alerts_screen.dart"
s = read(p)
s = s.replace("import 'package:flutter/material.dart';", "import 'package:flutter/material.dart';\nimport 'package:flutter/services.dart';")
anchor = "          SizedBox(height: 10.h),\n          for (final PrayerName prayer in PrayerName.obligatory)\n"
block = """          SizedBox(height: 10.h),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: settings.prayerFocusEnabled,
            title: Text(l10n.prayerFocus),
            subtitle: Text(l10n.prayerFocusHint),
            onChanged: (bool value) async {
              await ref.read(settingsControllerProvider.notifier).setPrayerFocusEnabled(value);
              if (value) await _requestFullScreenAccess(context);
            },
          ),
          if (settings.prayerFocusEnabled)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.prayerFocusDelay),
              trailing: DropdownButton<int>(
                value: settings.prayerFocusDelayMinutes,
                items: <int>[5, 10, 15, 20, 30, 60].map(
                  (int minutes) => DropdownMenuItem<int>(
                    value: minutes,
                    child: Text('$minutes'),
                  ),
                ).toList(),
                onChanged: (int? value) async {
                  if (value != null) {
                    await ref.read(settingsControllerProvider.notifier)
                        .setPrayerFocusDelayMinutes(value);
                  }
                },
              ),
            ),
          const Divider(height: 20),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: settings.salawatReminderEnabled,
            title: Text(l10n.salawatReminder),
            subtitle: Text(l10n.salawatReminderDesc),
            onChanged: (bool value) async {
              await ref.read(settingsControllerProvider.notifier)
                  .setSalawatReminderEnabled(value);
              final service = ref.read(notificationServiceProvider);
              if (value) {
                await service.topUpSalawatReminders();
              } else {
                await service.cancelSalawatReminders();
              }
            },
          ),
          OutlinedButton.icon(
            onPressed: () => _requestFullScreenAccess(context),
            icon: const Icon(Icons.open_in_new),
            label: Text(l10n.fullScreenPermission),
          ),
          const SizedBox(height: 12),
          for (final PrayerName prayer in PrayerName.obligatory)
"""
s = once(s, anchor, block, "adhan settings additions")
# Insert a helper before the first private setter method.
helper_anchor = "  /// A new clip only takes effect on the next plan, so the schedule is re-armed\n"
helper = """  static const MethodChannel _focusChannel = MethodChannel('muslim/prayer_focus');

  Future<void> _requestFullScreenAccess(BuildContext context) async {
    try {
      final bool allowed =
          await _focusChannel.invokeMethod<bool>('fullScreenAllowed') ?? true;
      if (!allowed) {
        await _focusChannel.invokeMethod<void>('openFullScreenSettings');
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('راجع إعدادات إشعارات التطبيق للسماح بالتنبيه الكامل.')),
        );
      }
    }
  }

"""
s = once(s, helper_anchor, helper + helper_anchor, "full screen settings helper")
write(p, s)

# First-run permissions and prayer focus coordination in the app shell.
p = "lib/features/shell/presentation/app_shell.dart"
s = read(p)
s = s.replace("import 'package:flutter/material.dart';", "import 'package:flutter/material.dart';\nimport 'package:flutter/services.dart';")
s = s.replace("import 'package:awan/core/settings/app_settings.dart';", "import 'package:awan/core/settings/app_settings.dart';\nimport 'package:awan/core/settings/settings_controller.dart';\nimport 'package:awan/core/utils/clock_shift.dart';\nimport 'package:awan/features/prayer_engine/domain/entities/prayer_entities.dart';\nimport 'package:awan/features/prayer_engine/presentation/screens/prayer_commitment_screen.dart';\nimport 'package:awan/features/prayer_engine/presentation/services/prayer_confirmation_store.dart';")
s = once(s, "  static const int _minimumRunway = 25;\n",
          "  static const int _minimumRunway = 25;\n"
          "  static const MethodChannel _prayerFocusChannel = MethodChannel('muslim/prayer_focus');\n"
          "  final PrayerConfirmationStore _confirmationStore = const PrayerConfirmationStore();\n"
          "  Timer? _focusPollTimer;\n"
          "  bool _focusVisible = false;\n", "shell focus fields")
s = once(s,
          "    WidgetsBinding.instance.addPostFrameCallback((_) {\n"
          "      ref.read(nextPrayerProvider.notifier).setActive(true);\n"
          "      _topUpAdhanSchedule();\n"
          "      _armSilenceWindows();\n"
          "    });",
          "    _prayerFocusChannel.setMethodCallHandler((MethodCall call) async {\n"
          "      if (call.method == 'openPrayerFocus' && call.arguments is String) {\n"
          "        await _openPrayerFocusFromPayload(call.arguments as String);\n"
          "      }\n"
          "    });\n"
          "    WidgetsBinding.instance.addPostFrameCallback((_) {\n"
          "      ref.read(nextPrayerProvider.notifier).setActive(true);\n"
          "      unawaited(_startup());\n"
          "      _focusPollTimer = Timer.periodic(const Duration(seconds: 20), (_) {\n"
          "        unawaited(_maybeShowLatestPrayer());\n"
          "      });\n"
          "    });", "shell startup")
methods = """
  Future<void> _startup() async {
    await _requestFirstRunPermissions();
    await _topUpAdhanSchedule();
    await _armSilenceWindows();
    await _consumePendingPrayerPayload();
    await _maybeShowLatestPrayer();
  }

  Future<void> _requestFirstRunPermissions() async {
    if (ref.read(settingsProvider).onboardingSeen) return;
    try {
      await ref.read(locationActionProvider.notifier).detect();
    } catch (_) {}
    try {
      await ref.read(notificationServiceProvider).requestPermissions();
    } catch (_) {}
    try {
      await ref.read(settingsControllerProvider.notifier).mutate(
        (AppSettings current) => current.copyWith(onboardingSeen: true),
      );
    } catch (_) {}
  }

  Future<void> _consumePendingPrayerPayload() async {
    try {
      final String? payload =
          await _prayerFocusChannel.invokeMethod<String>('consumePending');
      if (payload != null) await _openPrayerFocusFromPayload(payload);
    } catch (_) {}
  }

  Future<void> _openPrayerFocusFromPayload(String payload) async {
    if (!mounted || _focusVisible || !ref.read(settingsProvider).prayerFocusEnabled) {
      return;
    }
    if (!payload.startsWith('prayer:')) return;
    final String rest = payload.substring('prayer:'.length);
    final int split = rest.indexOf(':');
    if (split <= 0) return;
    final String key = rest.substring(0, split);
    final DateTime? date = DateTime.tryParse(rest.substring(split + 1));
    if (date == null) return;

    PrayerName? prayer;
    for (final PrayerName candidate in PrayerName.obligatory) {
      if (candidate.key == key) {
        prayer = candidate;
        break;
      }
    }
    if (prayer == null) return;
    try {
      final day = await ref.read(prayerRepositoryProvider).day(date);
      final DateTime at = day.timeOf(prayer).add(
        Duration(minutes: resolveDstMinutes(ref.read(settingsProvider).dstMode)),
      );
      await _showPrayerFocus(prayer, at);
    } catch (_) {}
  }

  Future<void> _maybeShowLatestPrayer() async {
    if (!mounted || _focusVisible) return;
    final AppSettings settings = ref.read(settingsProvider);
    if (!settings.prayerFocusEnabled) return;
    final day = ref.read(dayPrayerTimesProvider(ref.read(todayProvider))).valueOrNull;
    if (day == null) return;
    final DateTime now = DateTime.now();
    final int shift = resolveDstMinutes(settings.dstMode);
    ({PrayerName prayer, DateTime at})? candidate;

    for (final PrayerName prayer in PrayerName.obligatory) {
      final DateTime at = day.timeOf(prayer).add(Duration(minutes: shift));
      if (at.isAfter(now) || now.difference(at) > const Duration(hours: 3)) {
        continue;
      }
      if (await _confirmationStore.isConfirmed(prayer.key, at)) continue;
      if (candidate == null || at.isAfter(candidate.at)) {
        candidate = (prayer: prayer, at: at);
      }
    }
    if (candidate != null) await _showPrayerFocus(candidate.prayer, candidate.at);
  }

  Future<void> _showPrayerFocus(PrayerName prayer, DateTime at) async {
    if (!mounted || _focusVisible || !ref.read(settingsProvider).prayerFocusEnabled) {
      return;
    }
    if (await _confirmationStore.isConfirmed(prayer.key, at)) return;
    _focusVisible = true;
    final int delay = ref.read(settingsProvider).prayerFocusDelayMinutes;
    try {
      await Navigator.of(context, rootNavigator: true).push<void>(
        MaterialPageRoute<void>(
          fullscreenDialog: true,
          builder: (BuildContext _) => PrayerCommitmentScreen(
            prayer: prayer,
            prayerAt: at,
            delayMinutes: delay,
            onConfirm: (String status) async {
              await _confirmationStore.confirm(prayer.key, at, status);
              try {
                await _prayerFocusChannel.invokeMethod<void>('complete');
              } catch (_) {}
            },
          ),
        ),
      );
    } finally {
      _focusVisible = false;
    }
  }

"""
s = once(s, "  /// Auto-silent is armed from here, not only from the settings screen: alarms do\n",
          methods + "  /// Auto-silent is armed from here, not only from the settings screen: alarms do\n",
          "shell focus methods")
s = once(s,
          "      await repository.ensureNotificationChannels();\n"
          "      await repository.refreshLockScreenCard();\n\n"
          "      if (!settings.isAdhanEnabled) return;",
          "      await repository.ensureNotificationChannels();\n"
          "      await repository.refreshLockScreenCard();\n"
          "      final notificationService = ref.read(notificationServiceProvider);\n"
          "      if (settings.salawatReminderEnabled) {\n"
          "        await notificationService.topUpSalawatReminders();\n"
          "      } else {\n"
          "        await notificationService.cancelSalawatReminders();\n"
          "      }\n\n"
          "      if (!settings.isAdhanEnabled) return;",
          "shell salawat topup")
s = once(s,
          "  void dispose() {\n    WidgetsBinding.instance.removeObserver(this);\n    super.dispose();\n  }",
          "  void dispose() {\n"
          "    _focusPollTimer?.cancel();\n"
          "    _prayerFocusChannel.setMethodCallHandler(null);\n"
          "    WidgetsBinding.instance.removeObserver(this);\n"
          "    super.dispose();\n"
          "  }", "shell disposal")
s = once(s,
          "      unawaited(\n"
          "        ref.read(prayerRepositoryProvider).refreshLockScreenCard(),\n"
          "      );",
          "      unawaited(\n"
          "        ref.read(prayerRepositoryProvider).refreshLockScreenCard(),\n"
          "      );\n"
          "      unawaited(_consumePendingPrayerPayload());\n"
          "      unawaited(_maybeShowLatestPrayer());",
          "shell resume focus")
write(p, s)

# Preserve the new salawat notifications when the prayer plan is rebuilt.
p = "lib/core/services/notification_service.dart"
s = read(p)
anchor = "    await _plugin.cancelAll();\n"
replacement = (
    "    final List<PendingNotificationRequest> pendingBefore = await _pendingOrEmpty();\n"
    "    for (final PendingNotificationRequest request in pendingBefore) {\n"
    "      final bool isSalawat = request.id > _salawatReminderBaseId &&\n"
    "          request.id <= _salawatReminderBaseId + _salawatAndroidSlots;\n"
    "      if (!isSalawat) await _plugin.cancel(request.id);\n"
    "    }\n"
)
s = once(s, anchor, replacement, "preserve salawat on prayer replan")
anchor = "    // One channel per alert mode. A channel's sound and vibration are baked in at\n"
s = once(s, anchor,
    "    await android.createNotificationChannel(\n"
    "      const AndroidNotificationChannel(\n"
    "        'muslim.salawat.48h',\n"
    "        'الصلاة على النبي ﷺ',\n"
    "        description: 'تذكير هادئ كل 48 ساعة',\n"
    "        importance: Importance.defaultImportance,\n"
    "        playSound: false,\n"
    "        enableVibration: false,\n"
    "      ),\n"
    "    );\n" + anchor,
    "salawat channel")
anchor = "  Future<void> cancelAdhan() async {\n"
methods = """  static const int _salawatReminderBaseId = 970000;
  static const int _salawatAndroidSlots = 15;
  static const int _salawatIosSlots = 4;

  Future<int> pendingSalawatReminderCount() async {
    await init();
    final List<PendingNotificationRequest> pending = await _pendingOrEmpty();
    return pending.where((PendingNotificationRequest request) =>
        request.id > _salawatReminderBaseId &&
        request.id <= _salawatReminderBaseId + _salawatAndroidSlots).length;
  }

  /// A rolling horizon: 30 days on Android, eight days on iOS (which limits
  /// an app to 64 pending notifications). Opening the app tops up the horizon.
  Future<int> topUpSalawatReminders() async {
    await init();
    final int existing = await pendingSalawatReminderCount();
    if (existing >= 3) return existing;
    await cancelSalawatReminders();
    final int slots = Platform.isIOS ? _salawatIosSlots : _salawatAndroidSlots;
    final DateTime now = DateTime.now();
    for (int index = 1; index <= slots; index++) {
      final DateTime at = now.add(Duration(hours: 48 * index));
      try {
        await _plugin.zonedSchedule(
          _salawatReminderBaseId + index,
          'صلِّ على النبي ﷺ',
          'اللهم صل وسلم على نبينا محمد ﷺ',
          tz.TZDateTime.from(at, tz.local),
          const NotificationDetails(
            android: AndroidNotificationDetails(
              'muslim.salawat.48h',
              'الصلاة على النبي ﷺ',
              channelDescription: 'تذكير هادئ كل 48 ساعة',
              importance: Importance.defaultImportance,
              priority: Priority.defaultPriority,
              playSound: false,
              enableVibration: false,
              category: AndroidNotificationCategory.reminder,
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
          payload: 'salawat:48h',
        );
      } catch (error) {
        _lastError = '$error';
        if (kDebugMode) debugPrint('salawat schedule failed: $error');
      }
    }
    return pendingSalawatReminderCount();
  }

  Future<void> cancelSalawatReminders() async {
    await init();
    final List<PendingNotificationRequest> pending = await _pendingOrEmpty();
    for (final PendingNotificationRequest request in pending) {
      if (request.id > _salawatReminderBaseId &&
          request.id <= _salawatReminderBaseId + _salawatAndroidSlots) {
        await _plugin.cancel(request.id);
      }
    }
  }

"""
s = once(s, anchor, methods + anchor, "salawat scheduler methods")
s = once(s,
    "          'countdown': item.countdownTo?.millisecondsSinceEpoch ?? 0,\n",
    "          'countdown': item.countdownTo?.millisecondsSinceEpoch ?? 0,\n"
    "          'payload': item.payload ?? '',\n",
    "native payload argument")
write(p, s)

# A second native alarm at the selected delay re-opens the same screen if
# the app was backgrounded, closed by Android, or the phone rebooted.
p = "lib/features/prayer_engine/domain/entities/scheduled_adhan.dart"
s = read(p)
s = once(s,
    "  /// Pre-adhan reminder for the same slot.\n",
    "  /// Follow-up at the end of the prayer-focus delay.\n"
    "  static int prayerFollowUp(int prayerIndex, int dayOffset) =>\n"
    "      _base + 25000 + dayOffset * _daySpan + prayerIndex;\n\n"
    "  /// Pre-adhan reminder for the same slot.\n",
    "prayer follow-up id")
write(p, s)

p = "lib/features/prayer_engine/domain/usecases/schedule_monthly_prayers.dart"
s = read(p)
adhan_block = """        items.add(ScheduledAdhan(
          id: NotificationIds.adhan(prayer.notificationIndex, offset),
          at: at,
          title: text.title,
          body: text.body,
          payload: 'prayer:${prayer.key}:${date.toIso8601String()}',
          // Per prayer: quiet, a buzz, or a buzz with the tone.
          alertMode: settings.adhanPreferences.alertModeFor(prayer.key),
        ));
"""
follow_up = adhan_block + """
        if (settings.prayerFocusEnabled) {
          final int delay = settings.prayerFocusDelayMinutes.clamp(5, 60);
          items.add(ScheduledAdhan(
            id: NotificationIds.prayerFollowUp(prayer.notificationIndex, offset),
            at: at.add(Duration(minutes: delay)),
            title: text.title,
            body: text.body,
            payload: 'prayer-followup:' + prayer.key + ':' + date.toIso8601String(),
            isReminder: false,
            playsSound: false,
            alertMode: AdhanAlertMode.quiet,
          ));
        }
"""
s = once(s, adhan_block, follow_up, "schedule prayer follow-up")
write(p, s)

# The follow-up gets a silent, high-importance notification channel and uses the
# native AlarmManager path on Android.
p = "lib/core/services/notification_service.dart"
s = read(p)
s = once(s,
    "  static const int _salawatReminderBaseId = 970000;\n",
    "  static const String kPrayerFocusChannelId = 'muslim.prayer-focus';\n"
    "  static const int _salawatReminderBaseId = 970000;\n",
    "prayer focus channel id")
s = once(s,
    "    // One channel per alert mode. A channel's sound and vibration are baked in at\n",
    "    await android.createNotificationChannel(\n"
    "      const AndroidNotificationChannel(\n"
    "        kPrayerFocusChannelId,\n"
    "        'تأكيد الصلاة',\n"
    "        description: 'شاشة متابعة الصلاة بعد الأذان',\n"
    "        importance: Importance.max,\n"
    "        playSound: false,\n"
    "        enableVibration: false,\n"
    "      ),\n"
    "    );\n"
    "    // One channel per alert mode. A channel's sound and vibration are baked in at\n",
    "prayer focus channel")
s = once(s,
    "      final bool reminderAudible = item.playsSound && preAdhanSound.audible;\n"
    "      // The chosen clip *is* the channel id: a channel's sound is frozen when it\n"
    "      // is created, so picking a different clip must mean a different channel.\n"
    "      final String channel = item.isReminder\n"
    "          ? preAdhanSound.reminderChannelId()\n"
    "          : switch (item.alertMode) {\n"
    "              AdhanAlertMode.tone => adhanSound.adhanChannelId(),\n"
    "              AdhanAlertMode.vibrate => AdhanSound.vibrateChannelId,\n"
    "              AdhanAlertMode.quiet => AdhanSound.quietChannelId,\n"
    "            };\n"
    "      final bool sounds = item.isReminder\n"
    "          ? reminderAudible\n"
    "          : (adhanSound.audible && item.alertMode == AdhanAlertMode.tone);\n"
    "      final bool buzzes = item.alertMode != AdhanAlertMode.quiet;\n",
    "      final bool reminderAudible = item.playsSound && preAdhanSound.audible;\n"
    "      final bool prayerFollowUp = item.payload?.startsWith('prayer-followup:') ?? false;\n"
    "      final String channel = prayerFollowUp\n"
    "          ? kPrayerFocusChannelId\n"
    "          : item.isReminder\n"
    "              ? preAdhanSound.reminderChannelId()\n"
    "              : switch (item.alertMode) {\n"
    "                  AdhanAlertMode.tone => adhanSound.adhanChannelId(),\n"
    "                  AdhanAlertMode.vibrate => AdhanSound.vibrateChannelId,\n"
    "                  AdhanAlertMode.quiet => AdhanSound.quietChannelId,\n"
    "                };\n"
    "      final bool sounds = prayerFollowUp\n"
    "          ? false\n"
    "          : item.isReminder\n"
    "              ? reminderAudible\n"
    "              : (adhanSound.audible && item.alertMode == AdhanAlertMode.tone);\n"
    "      final bool buzzes = !prayerFollowUp && item.alertMode != AdhanAlertMode.quiet;\n",
    "follow-up silent alarm mode")
s = once(s,
    "      if (Platform.isAndroid && !item.isReminder) {\n",
    "      if (Platform.isAndroid && (!item.isReminder || prayerFollowUp)) {\n",
    "native prayer follow-up branch")
write(p, s)

# Attach the prayer payload to Android alarms, and open the Flutter activity full-screen
# when Android permits alarm apps to do so.
p = "android/app/src/main/kotlin/com/saip/awan/AdhanAlarm.kt"
s = read(p)
s = once(s,
    '.put("channel", raw["channel"] as? String ?: AdhanNotification.FALLBACK_CHANNEL)',
    '.put("channel", raw["channel"] as? String ?: AdhanNotification.FALLBACK_CHANNEL)\n'
    '                .put("payload", raw["payload"] as? String ?: "")',
    "alarm payload persistence")
s = once(s,
    '            putExtra("channel", entry.optString("channel"))',
    '            putExtra("channel", entry.optString("channel"))\n'
    '            putExtra("payload", entry.optString("payload"))',
    "alarm pending payload")
s = once(s,
    '        val countdown = intent.getLongExtra("countdown", 0L)\n'
    '        AdhanNotification.post(context, title, body, channel, countdown)',
    '        val countdown = intent.getLongExtra("countdown", 0L)\n'
    '        val payload = intent.getStringExtra("payload") ?: ""\n'
    '        AdhanNotification.post(context, title, body, channel, countdown, payload)',
    "alarm receiver payload")
s = once(s,
    '        countdownTo: Long = 0L\n'
    '    ) {',
    '        countdownTo: Long = 0L,\n'
    '        payload: String = ""\n'
    '    ) {',
    "notification payload signature")
s = once(s,
    '            Intent(context, MainActivity::class.java).apply {\n'
    '                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP\n'
    '            },',
    '            Intent(context, MainActivity::class.java).apply {\n'
    '                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP\n'
    '                putExtra("prayerPayload", payload)\n'
    '            },',
    "full screen activity intent")
s = once(s,
    '            .setAutoCancel(true)\n'
    '            .setContentIntent(open)\n'
    '            .setTimeoutAfter(TIMEOUT_MS)',
    '            .setAutoCancel(!payload.startsWith("prayer:"))\n'
    '            .setOngoing(payload.startsWith("prayer:"))\n'
    '            .setContentIntent(open)\n'
    '            .apply {\n'
    '                if (payload.startsWith("prayer:")) setFullScreenIntent(open, true)\n'
    '            }\n'
    '            .setTimeoutAfter(TIMEOUT_MS)',
    "notification full screen intent")
write(p, s)

# Native channel to hand a full-screen intent to Flutter and offer Android screen pinning.
p = "android/app/src/main/kotlin/com/saip/awan/MainActivity.kt"
s = read(p)
s = once(s,
    '    private var semanticEncoder: SemanticEncoder? = null\n',
    '    private var semanticEncoder: SemanticEncoder? = null\n'
    '    private var prayerFocusChannel: MethodChannel? = null\n'
    '    private var pendingPrayerPayload: String? = null\n',
    "native focus bridge fields")
insert = """
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        capturePrayerPayload(intent)
    }

    private fun capturePrayerPayload(source: Intent?) {
        val payload = source?.getStringExtra("prayerPayload") ?: return
        if (payload.isBlank()) return
        pendingPrayerPayload = payload
        prayerFocusChannel?.invokeMethod("openPrayerFocus", payload)
    }

"""
s = once(s,
    '    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {\n',
    insert + '    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {\n',
    "native new-intent handler")
setup = """
        prayerFocusChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "muslim/prayer_focus"
        ).apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "consumePending" -> {
                        val payload = pendingPrayerPayload
                        pendingPrayerPayload = null
                        result.success(payload)
                    }
                    "startPin" -> {
                        try {
                            runOnUiThread { startLockTask() }
                            result.success(true)
                        } catch (_: Exception) {
                            result.success(false)
                        }
                    }
                    "stopPin" -> {
                        try { runOnUiThread { stopLockTask() } } catch (_: Exception) {}
                        result.success(null)
                    }
                    "complete" -> {
                        try {
                            (getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager)
                                .cancel(AdhanNotification.ID)
                        } catch (_: Exception) {}
                        try { runOnUiThread { stopLockTask() } } catch (_: Exception) {}
                        result.success(null)
                    }
                    "fullScreenAllowed" -> {
                        val allowed = if (Build.VERSION.SDK_INT >= 34) {
                            (getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager)
                                .canUseFullScreenIntent()
                        } else true
                        result.success(allowed)
                    }
                    "openFullScreenSettings" -> {
                        if (Build.VERSION.SDK_INT >= 34) {
                            try {
                                startActivity(
                                    Intent(Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT).apply {
                                        data = android.net.Uri.parse("package:$packageName")
                                    }
                                )
                                result.success(true)
                            } catch (_: Exception) {
                                result.success(false)
                            }
                        } else result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
        }
        capturePrayerPayload(intent)

"""
s = once(s, "        super.configureFlutterEngine(flutterEngine)\n",
          "        super.configureFlutterEngine(flutterEngine)\n\n" + setup,
          "native prayer focus channel")
write(p, s)

# Two-colour, no-lettering icon and matching about/splash mark.
def draw_mark(path, size=1024, transparent=False):
    bg = (0, 0, 0, 0) if transparent else (247, 243, 233, 255)
    green = (12, 105, 80, 255)
    im = Image.new("RGBA", (size, size), bg)
    d = ImageDraw.Draw(im)
    w = max(24, int(size * 0.055))
    d.arc((size*.14, size*.07, size*.86, size*.76), 180, 360, fill=green, width=w)
    d.line((size*.14, size*.41, size*.14, size*.87), fill=green, width=w)
    d.line((size*.86, size*.41, size*.86, size*.87), fill=green, width=w)
    d.line((size*.14, size*.87, size*.86, size*.87), fill=green, width=w)
    r, cx, cy = size*.14, size*.50, size*.34
    d.ellipse((cx-r, cy-r, cx+r, cy+r), fill=green)
    d.ellipse((cx-r*.12, cy-r*1.14, cx+r*1.55, cy+r*.50), fill=bg)
    d.polygon([
        (size*.23, size*.60), (size*.43, size*.63), (size*.50, size*.72),
        (size*.50, size*.83), (size*.34, size*.76), (size*.20, size*.73)
    ], fill=green)
    d.polygon([
        (size*.77, size*.60), (size*.57, size*.63), (size*.50, size*.72),
        (size*.50, size*.83), (size*.66, size*.76), (size*.80, size*.73)
    ], fill=green)
    d.line((size*.50, size*.72, size*.50, size*.84), fill=green, width=max(8, size//95))
    d.line((size*.25, size*.69, size*.43, size*.73), fill=bg, width=max(4, size//160))
    d.line((size*.75, size*.69, size*.57, size*.73), fill=bg, width=max(4, size//160))
    d.line((size*.34, size*.83, size*.66, size*.83), fill=green, width=max(10, size//70))
    path.parent.mkdir(parents=True, exist_ok=True)
    im.save(path)

draw_mark(ROOT / "img/icon_legacy.png", 1024, False)
draw_mark(ROOT / "img/adaptive_foreground.png", 1024, True)
draw_mark(ROOT / "img/logo_mark.png", 1024, True)
draw_mark(ROOT / "assets/images/muslim_mark.png", 512, False)
# Cancel the matching delayed alarm as soon as the user confirms the prayer.
p = "android/app/src/main/kotlin/com/saip/awan/AdhanAlarm.kt"
s = read(p)
cancel_method = """
    fun cancelFollowUpForPrayer(context: Context, adhanPayload: String) {
        val parts = adhanPayload.split(":")
        if (parts.size < 2) return
        val datePrefix = parts[2].take(10)
        val prefix = "prayer-followup:" + parts[1] + ":" + datePrefix
        val manager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val plan = readPlan(context)
        val kept = JSONArray()
        for (i in 0 until plan.length()) {
            val entry = plan.optJSONObject(i) ?: continue
            if (entry.optString("payload").startsWith(prefix)) {
                manager.cancel(pendingIntent(context, entry.optInt("id", 0), entry))
            } else {
                kept.put(entry)
            }
        }
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .edit()
            .putString(KEY_PLAN, kept.toString())
            .apply()
    }

"""
s = once(s,
    "    /**\n     * Alarms do not survive a reboot.",
    cancel_method + "    /**\n     * Alarms do not survive a reboot.",
    "cancel follow-up alarm method")
s = once(s,
    '                    "countdown" to entry.optLong("countdown"),\n',
    '                    "countdown" to entry.optLong("countdown"),\n'
    '                    "payload" to entry.optString("payload"),\n',
    "rearm follow-up payload")
s = s.replace('.setAutoCancel(!payload.startsWith("prayer:"))',
    '.setAutoCancel(!(payload.startsWith("prayer:") || payload.startsWith("prayer-followup:")))')
s = s.replace('.setOngoing(payload.startsWith("prayer:"))',
    '.setOngoing(payload.startsWith("prayer:") || payload.startsWith("prayer-followup:"))')
s = s.replace('if (payload.startsWith("prayer:")) setFullScreenIntent(open, true)',
    'if (payload.startsWith("prayer:") || payload.startsWith("prayer-followup:")) setFullScreenIntent(open, true)')
write(p, s)

# Route both native alarm payload shapes to the same confirmation screen.
p = "lib/features/shell/presentation/app_shell.dart"
s = read(p)
s = once(s,
    "    if (!payload.startsWith('prayer:')) return;\n"
    "    final String rest = payload.substring('prayer:'.length);\n",
    "    final String prefix = payload.startsWith('prayer-followup:')\n"
    "        ? 'prayer-followup:'\n"
    "        : 'prayer:';\n"
    "    if (!payload.startsWith(prefix)) return;\n"
    "    final String rest = payload.substring(prefix.length);\n",
    "route delayed prayer payload")
s = once(s,
    "              try {\n"
    "                await _prayerFocusChannel.invokeMethod<void>('complete');\n"
    "              } catch (_) {}\n",
    "              try {\n"
    "                await _prayerFocusChannel.invokeMethod<void>('complete', <String, Object?>{\n"
    "                  'payload': 'prayer:' + prayer.key + ':' + at.toIso8601String(),\n"
    "                });\n"
    "              } catch (_) {}\n",
    "cancel delayed alarm on response")
# Ask for Android's protected permissions only after explaining the reason; both may be skipped.
s = once(s,
    "    try {\n"
    "      await ref.read(notificationServiceProvider).requestPermissions();\n"
    "    } catch (_) {}\n"
    "    try {\n"
    "      await ref.read(settingsControllerProvider.notifier).mutate(\n",
    "    try {\n"
    "      await ref.read(notificationServiceProvider).requestPermissions();\n"
    "    } catch (_) {}\n"
    "    try {\n"
    "      final bool allowed = await _prayerFocusChannel.invokeMethod<bool>('fullScreenAllowed') ?? true;\n"
    "      if (!allowed && mounted) {\n"
    "        final bool? open = await showDialog<bool>(\n"
    "          context: context,\n"
    "          builder: (BuildContext dialogContext) => AlertDialog(\n"
    "            title: Text(context.l10n.fullScreenPermission),\n"
    "            content: Text(context.l10n.fullScreenPermissionDesc),\n"
    "            actions: <Widget>[\n"
    "              TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(context.l10n.cancel)),\n"
    "              FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(context.l10n.openSettings)),\n"
    "            ],\n"
    "          ),\n"
    "        );\n"
    "        if (open == true) await _prayerFocusChannel.invokeMethod<void>('openFullScreenSettings');\n"
    "      }\n"
    "    } catch (_) {}\n"
    "    try {\n"
    "      final audio = ref.read(audioManagerServiceProvider);\n"
    "      if (!await audio.hasPolicyAccess() && mounted) {\n"
    "        final bool? open = await showDialog<bool>(\n"
    "          context: context,\n"
    "          builder: (BuildContext dialogContext) => AlertDialog(\n"
    "            title: Text(context.l10n.autoSilent),\n"
    "            content: Text(context.l10n.silentNeedsPolicy),\n"
    "            actions: <Widget>[\n"
    "              TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(context.l10n.cancel)),\n"
    "              FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(context.l10n.openSettings)),\n"
    "            ],\n"
    "          ),\n"
    "        );\n"
    "        if (open == true) await audio.openPolicySettings();\n"
    "      }\n"
    "    } catch (_) {}\n"
    "    try {\n"
    "      await ref.read(settingsControllerProvider.notifier).mutate(\n",
    "first-run permission explanations")
write(p, s)

# The app shell performs the native completion call with the matching prayer key.
# Keep the screen-side cleanup limited to the wakelock and pinning APIs.
p = "lib/features/prayer_engine/presentation/screens/prayer_commitment_screen.dart"
s = read(p)
s = s.replace(
    "      try {\n"
    "        await _focus.invokeMethod<void>('complete');\n"
    "      } catch (_) {}\n",
    ""
)
write(p, s)

# Cancel only this prayer's queued follow-up when the shell reports a response.
p = "android/app/src/main/kotlin/com/saip/awan/MainActivity.kt"
s = read(p)
s = once(s,
    '                    "complete" -> {\n'
    '                        try {\n'
    '                            (getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager)\n',
    '                    "complete" -> {\n'
    '                        val prayerPayload = call.argument<String>("payload") ?: ""\n'
    '                        if (prayerPayload.startsWith("prayer:")) {\n'
    '                            AdhanAlarm.cancelFollowUpForPrayer(applicationContext, prayerPayload)\n'
    '                        }\n'
    '                        try {\n'
    '                            (getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager)\n',
    "native clear follow-up on completion")
write(p, s)

# Keep scheduling tests explicit about the new second event while preserving the
# original invariant: five actual prayer alarms per day, plus five follow-ups.
p = "test/schedule_monthly_prayers_test.dart"
s = read(p)
s = s.replace(
    "expect(armed, 150, reason: '5 prayers × 30 days');",
    "expect(armed, 300, reason: '5 adhans + 5 focus follow-ups × 30 days');",
)
s = s.replace("expect(scheduler.items.length, 150);", "expect(scheduler.items.length, 300);")
s = s.replace(
    "expect(scheduler.items.map((ScheduledAdhan i) => i.id).toSet().length, 150);",
    "expect(scheduler.items.map((ScheduledAdhan i) => i.id).toSet().length, 300);",
)
s = s.replace(
    "      for (final ScheduledAdhan item in scheduler.items) {\n"
    "        perDay.update(_day(item.at), (int v) => v + 1, ifAbsent: () => 1);\n"
    "      }",
    "      for (final ScheduledAdhan item in scheduler.items.where(\n"
    "        (ScheduledAdhan item) => !(item.payload?.startsWith('prayer-followup:') ?? false),\n"
    "      )) {\n"
    "        perDay.update(_day(item.at), (int v) => v + 1, ifAbsent: () => 1);\n"
    "      }",
)
s = s.replace(
    "        150 + fridays,",
    "        300 + fridays,",
)
s = s.replace(
    "expect(armed, 120, reason: '4 prayers × 30 days');",
    "expect(armed, 240, reason: '4 adhans + 4 focus follow-ups × 30 days');",
)
write(p, s)

print("Muslim app refresh applied.")
