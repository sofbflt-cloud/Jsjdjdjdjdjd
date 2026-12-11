#!/usr/bin/env python3
"""Second-pass product additions for م | مسلم."""
from __future__ import annotations
import json, re, sys
from pathlib import Path

ROOT = Path(sys.argv[1] if len(sys.argv) > 1 else "apps/noor")

def read(rel):
    return (ROOT / rel).read_text(encoding="utf-8-sig")

def write(rel, text):
    p = ROOT / rel
    p.parent.mkdir(parents=True, exist_ok=True)
    p.write_text(text, encoding="utf-8")

def once(text, old, new, label):
    n = text.count(old)
    if n != 1:
        raise RuntimeError("%s: expected exactly one anchor; found %d" % (label, n))
    return text.replace(old, new, 1)

# Android special permissions.
p = "android/app/src/main/AndroidManifest.xml"
s = read(p)
permissions = [
    '    <uses-permission android:name="android.permission.USE_FULL_SCREEN_INTENT" />',
    '    <uses-permission android:name="android.permission.SYSTEM_ALERT_WINDOW" />',
    '    <uses-permission android:name="android.permission.REQUEST_IGNORE_BATTERY_OPTIMIZATIONS" />',
]
for permission in permissions:
    if permission not in s:
        s = once(s, '    <uses-permission android:name="android.permission.POST_NOTIFICATIONS" />',
                 '    <uses-permission android:name="android.permission.POST_NOTIFICATIONS" />\n' + permission,
                 "Android special permission insertion")
s = re.sub(r'android:label="[^"]+"', 'android:label="م | مسلم"', s, count=1)
write(p, s)

p = "ios/Runner/Info.plist"
s = read(p)
s = re.sub(r'(<key>CFBundleDisplayName</key>\s*<string>)[^<]*(</string>)',
           r'\1م | مسلم\2', s, count=1)
write(p, s)

# Localized labels.
def update_arb(rel, locale):
    p = ROOT / rel
    data = json.loads(p.read_text(encoding="utf-8-sig"))
    if locale == "ar":
        data.update({
            "privacyPolicy": "سياسة الخصوصية",
            "termsOfService": "شروط الخدمة",
            "devicePermissions": "أذونات الجهاز",
            "displayOverApps": "السماح بالظهور فوق التطبيقات",
            "displayOverAppsDesc": "إذن Android اختياري لعرض تنبيه الصلاة العائم فوق التطبيقات الأخرى.",
            "batteryOptimization": "استثناء تحسين البطارية",
            "batteryOptimizationDesc": "قد يقلل تأخر التنبيهات المجدولة في بعض الأجهزة. قد يزيد استهلاك البطارية ويمكنك الرفض.",
            "permissionGranted": "ممنوح",
            "permissionNotGranted": "غير ممنوح",
            "openPermissionSettings": "فتح إعدادات الإذن",
            "copyEmail": "نسخ البريد",
            "contactTelegram": "التواصل عبر Telegram",
            "tasbihSubhan": "سبحان الله",
            "tasbihHamd": "الحمد لله",
            "tasbihTahlil": "لا إله إلا الله",
            "tasbihTakbir": "الله أكبر",
        })
    else:
        data.update({
            "privacyPolicy": "Privacy policy",
            "termsOfService": "Terms of service",
            "devicePermissions": "Device permissions",
            "displayOverApps": "Allow display over other apps",
            "displayOverAppsDesc": "Optional Android permission for a floating prayer alert above other apps.",
            "batteryOptimization": "Battery optimization exemption",
            "batteryOptimizationDesc": "May reduce delays for scheduled alerts on some devices. It may increase battery use and can be declined.",
            "permissionGranted": "Granted",
            "permissionNotGranted": "Not granted",
            "openPermissionSettings": "Open permission settings",
            "copyEmail": "Copy email",
            "contactTelegram": "Contact via Telegram",
            "tasbihSubhan": "Subhan Allah",
            "tasbihHamd": "Alhamdulillah",
            "tasbihTahlil": "La ilaha illa Allah",
            "tasbihTakbir": "Allahu Akbar",
        })
    p.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

update_arb("lib/l10n/app_ar.arb", "ar")
update_arb("lib/l10n/app_en.arb", "en")

# Native Android bridge for Android 6+ overlay and battery-exemption settings.
p = "android/app/src/main/kotlin/com/saip/awan/MainActivity.kt"
s = read(p)
if "import android.os.PowerManager" not in s:
    s = once(s, "import android.os.Looper\n", "import android.os.Looper\nimport android.os.PowerManager\n", "PowerManager import")
anchor = '                    "fullScreenAllowed" -> {\n'
new = """                    "canDrawOverlays" -> result.success(
                        Build.VERSION.SDK_INT < Build.VERSION_CODES.M || Settings.canDrawOverlays(this)
                    )
                    "openOverlaySettings" -> {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                            try {
                                startActivity(
                                    Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION).apply {
                                        data = android.net.Uri.parse("package:$packageName")
                                    }
                                )
                                result.success(true)
                            } catch (_: Exception) {
                                result.success(false)
                            }
                        } else result.success(true)
                    }
                    "isIgnoringBatteryOptimizations" -> {
                        val allowed = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                            (getSystemService(Context.POWER_SERVICE) as PowerManager)
                                .isIgnoringBatteryOptimizations(packageName)
                        } else true
                        result.success(allowed)
                    }
                    "requestIgnoreBatteryOptimizations" -> {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                            try {
                                startActivity(
                                    Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS).apply {
                                        data = android.net.Uri.parse("package:$packageName")
                                    }
                                )
                                result.success(true)
                            } catch (_: Exception) {
                                result.success(false)
                            }
                        } else result.success(true)
                    }
"""
s = once(s, anchor, new + anchor, "overlay and battery bridge methods")
write(p, s)

# In-app dashboard for reviewing Android permission controls.
write("lib/features/settings/presentation/screens/android_access_screen.dart", """import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:awan/core/l10n/l10n.dart';
import 'package:awan/core/providers/core_providers.dart';
import 'package:awan/l10n/app_localizations.dart';

class AndroidAccessScreen extends ConsumerStatefulWidget {
  const AndroidAccessScreen({super.key});

  @override
  ConsumerState<AndroidAccessScreen> createState() => _AndroidAccessScreenState();
}

class _AndroidAccessScreenState extends ConsumerState<AndroidAccessScreen> {
  static const MethodChannel _channel = MethodChannel('muslim/prayer_focus');
  bool _fullScreen = false;
  bool _overlay = false;
  bool _battery = false;
  bool _dnd = false;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    setState(() => _loading = true);
    try {
      _fullScreen = await _channel.invokeMethod<bool>('fullScreenAllowed') ?? true;
      _overlay = await _channel.invokeMethod<bool>('canDrawOverlays') ?? false;
      _battery = await _channel.invokeMethod<bool>('isIgnoringBatteryOptimizations') ?? false;
      _dnd = await ref.read(audioManagerServiceProvider).hasPolicyAccess();
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _open(String method) async {
    try {
      await _channel.invokeMethod<void>(method);
    } catch (_) {}
    await Future<void>.delayed(const Duration(milliseconds: 500));
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final bool ar = Localizations.localeOf(context).languageCode == 'ar';
    if (Theme.of(context).platform == TargetPlatform.iOS) {
      return Scaffold(
        appBar: AppBar(title: Text(l10n.devicePermissions)),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(ar ? 'هذه الأذونات خاصة بنظام Android.' : 'These permissions are specific to Android.'),
          ),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.devicePermissions),
        actions: <Widget>[
          IconButton(onPressed: _refresh, icon: const Icon(Icons.refresh)),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: <Widget>[
                _PermissionTile(
                  icon: Icons.notifications_active_outlined,
                  title: l10n.fullScreenPermission,
                  description: l10n.fullScreenPermissionDesc,
                  granted: _fullScreen,
                  status: _status(l10n, _fullScreen),
                  action: l10n.openPermissionSettings,
                  onTap: () => _open('openFullScreenSettings'),
                ),
                const SizedBox(height: 12),
                _PermissionTile(
                  icon: Icons.layers_outlined,
                  title: l10n.displayOverApps,
                  description: l10n.displayOverAppsDesc,
                  granted: _overlay,
                  status: _status(l10n, _overlay),
                  action: l10n.openPermissionSettings,
                  onTap: () => _open('openOverlaySettings'),
                ),
                const SizedBox(height: 12),
                _PermissionTile(
                  icon: Icons.battery_saver_outlined,
                  title: l10n.batteryOptimization,
                  description: l10n.batteryOptimizationDesc,
                  granted: _battery,
                  status: _status(l10n, _battery),
                  action: l10n.openPermissionSettings,
                  onTap: () => _open('requestIgnoreBatteryOptimizations'),
                ),
                const SizedBox(height: 12),
                _PermissionTile(
                  icon: Icons.do_not_disturb_on_outlined,
                  title: l10n.autoSilent,
                  description: l10n.silentNeedsPolicy,
                  granted: _dnd,
                  status: _status(l10n, _dnd),
                  action: l10n.openPermissionSettings,
                  onTap: () async {
                    try {
                      await ref.read(audioManagerServiceProvider).openPolicySettings();
                    } catch (_) {}
                    await _refresh();
                  },
                ),
              ],
            ),
    );
  }

  String _status(AppLocalizations l10n, bool granted) =>
      granted ? l10n.permissionGranted : l10n.permissionNotGranted;
}

class _PermissionTile extends StatelessWidget {
  const _PermissionTile({
    required this.icon,
    required this.title,
    required this.description,
    required this.granted,
    required this.status,
    required this.action,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String description;
  final bool granted;
  final String status;
  final String action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(icon, color: colors.primary),
                const SizedBox(width: 10),
                Expanded(child: Text(title, style: Theme.of(context).textTheme.titleMedium)),
                Icon(
                  granted ? Icons.check_circle : Icons.info_outline,
                  color: granted ? colors.primary : colors.outline,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(description),
            const SizedBox(height: 8),
            Text(status, style: TextStyle(
              color: granted ? colors.primary : colors.error,
              fontWeight: FontWeight.w700,
            )),
            const SizedBox(height: 6),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton.icon(
                onPressed: onTap,
                icon: const Icon(Icons.open_in_new),
                label: Text(action),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
""")

# AppShell: add permission page and explain optional special access requests once.
p = "lib/features/shell/presentation/app_shell.dart"
s = read(p)
if "android_access_screen.dart" not in s:
    s = once(s,
        "import 'package:awan/features/settings/presentation/screens/about_screen.dart';\n",
        "import 'package:awan/features/settings/presentation/screens/about_screen.dart';\n"
        "import 'package:awan/features/settings/presentation/screens/android_access_screen.dart';\n",
        "Android access screen import")
anchor = "    try {\n      final audio = ref.read(audioManagerServiceProvider);\n"
permission_prompts = """    await _askOptionalAccess(
      checkMethod: 'canDrawOverlays',
      openMethod: 'openOverlaySettings',
      title: context.l10n.displayOverApps,
      message: context.l10n.displayOverAppsDesc,
    );
    await _askOptionalAccess(
      checkMethod: 'isIgnoringBatteryOptimizations',
      openMethod: 'requestIgnoreBatteryOptimizations',
      title: context.l10n.batteryOptimization,
      message: context.l10n.batteryOptimizationDesc,
    );
"""
s = once(s, anchor, permission_prompts + anchor, "first-run special permissions")
helper = """
  Future<void> _askOptionalAccess({
    required String checkMethod,
    required String openMethod,
    required String title,
    required String message,
  }) async {
    try {
      final bool allowed = await _prayerFocusChannel.invokeMethod<bool>(checkMethod) ?? false;
      if (allowed || !mounted) return;
      final bool? open = await showDialog<bool>(
        context: context,
        builder: (BuildContext dialogContext) => AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(context.l10n.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(context.l10n.openSettings),
            ),
          ],
        ),
      );
      if (open == true) {
        await _prayerFocusChannel.invokeMethod<void>(openMethod);
      }
    } catch (_) {}
  }

"""
s = once(s, "  Future<void> _consumePendingPrayerPayload() async {\n",
          helper + "  Future<void> _consumePendingPrayerPayload() async {\n",
          "optional access helper")
drawer_anchor = """            ListTile(
              leading: const Icon(Icons.info_outline),
              title: Text(l10n.about),
              onTap: () => onPush(const AboutScreen()),
            ),
"""
new_drawer = """            ListTile(
              leading: const Icon(Icons.security_outlined),
              title: Text(l10n.devicePermissions),
              onTap: () => onPush(const AndroidAccessScreen()),
            ),
""" + drawer_anchor
s = once(s, drawer_anchor, new_drawer, "drawer permissions entry")
write(p, s)

# Tasbih screen based on the uploaded reference: four phrases, independent saved counters and glossy beads.
write("lib/features/tasbih/presentation/screens/tasbih_screen.dart", """import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:awan/core/l10n/l10n.dart';
import 'package:awan/l10n/app_localizations.dart';

class _Dhikr {
  const _Dhikr(this.id, this.arabic, this.english, this.target);
  final String id;
  final String arabic;
  final String english;
  final int target;
}

class TasbihScreen extends StatefulWidget {
  const TasbihScreen({super.key});

  @override
  State<TasbihScreen> createState() => _TasbihScreenState();
}

class _TasbihScreenState extends State<TasbihScreen> {
  static const List<_Dhikr> _items = <_Dhikr>[
    _Dhikr('subhan', 'سُبْحَانَ اللَّهِ', 'Subhan Allah', 33),
    _Dhikr('hamd', 'الْحَمْدُ لِلَّهِ', 'Alhamdulillah', 33),
    _Dhikr('tahlil', 'لَا إِلَٰهَ إِلَّا اللَّهُ', 'La ilaha illa Allah', 34),
    _Dhikr('takbir', 'اللَّهُ أَكْبَرُ', 'Allahu Akbar', 33),
  ];

  static const Color _green = Color(0xFF0C6A50);
  static const Color _deepGreen = Color(0xFF07503D);
  static const Color _paper = Color(0xFFF7F4EC);
  static const Color _ink = Color(0xFF23322B);

  SharedPreferences? _prefs;
  int _selected = 0;
  int _count = 0;
  int _rounds = 0;
  bool _ready = false;

  _Dhikr get _active => _items[_selected];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final int selected = prefs.getInt('muslim.tasbih.selected') ?? 0;
    if (!mounted) return;
    final int safeSelected = selected.clamp(0, _items.length - 1);
    final _Dhikr item = _items[safeSelected];
    setState(() {
      _prefs = prefs;
      _selected = safeSelected;
      _count = prefs.getInt('muslim.tasbih.' + item.id + '.count') ?? 0;
      _rounds = prefs.getInt('muslim.tasbih.' + item.id + '.rounds') ?? 0;
      _ready = true;
    });
  }

  Future<void> _select(int index) async {
    if (index == _selected) return;
    HapticFeedback.selectionClick();
    final SharedPreferences? prefs = _prefs;
    final _Dhikr item = _items[index];
    setState(() {
      _selected = index;
      _count = prefs?.getInt('muslim.tasbih.' + item.id + '.count') ?? 0;
      _rounds = prefs?.getInt('muslim.tasbih.' + item.id + '.rounds') ?? 0;
    });
    await prefs?.setInt('muslim.tasbih.selected', index);
  }

  Future<void> _tap() async {
    if (!_ready) return;
    HapticFeedback.selectionClick();
    final int next = _count + 1;
    final bool completed = next >= _active.target;
    setState(() {
      _count = completed ? 0 : next;
      if (completed) _rounds++;
    });
    final SharedPreferences? prefs = _prefs;
    if (prefs != null) {
      await prefs.setInt('muslim.tasbih.' + _active.id + '.count', _count);
      await prefs.setInt('muslim.tasbih.' + _active.id + '.rounds', _rounds);
    }
    if (completed) {
      HapticFeedback.mediumImpact();
      if (mounted) {
        final bool ar = Localizations.localeOf(context).languageCode == 'ar';
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(
            content: Text(ar
                ? 'اكتملت ' + _active.target.toString() + ' تسبيحة، أحسن الله إليك.'
                : _active.target.toString() + ' repetitions completed. Well done.'),
            duration: const Duration(milliseconds: 1400),
            behavior: SnackBarBehavior.floating,
          ));
      }
    }
  }

  Future<void> _reset() async {
    HapticFeedback.lightImpact();
    setState(() {
      _count = 0;
      _rounds = 0;
    });
    await _prefs?.setInt('muslim.tasbih.' + _active.id + '.count', 0);
    await _prefs?.setInt('muslim.tasbih.' + _active.id + '.rounds', 0);
  }

  String _label(AppLocalizations l10n, int index) => switch (index) {
    0 => l10n.tasbihSubhan,
    1 => l10n.tasbihHamd,
    2 => l10n.tasbihTahlil,
    _ => l10n.tasbihTakbir,
  };

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final bool ar = Localizations.localeOf(context).languageCode == 'ar';
    final double progress = _active.target == 0 ? 0 : _count / _active.target;
    return Scaffold(
      backgroundColor: _paper,
      appBar: AppBar(
        backgroundColor: _paper,
        surfaceTintColor: Colors.transparent,
        title: Text(l10n.tasbih, style: const TextStyle(fontWeight: FontWeight.w900, color: _ink)),
        actions: <Widget>[
          IconButton(
            tooltip: l10n.tasbihReset,
            onPressed: _ready ? _reset : null,
            icon: const Icon(Icons.refresh_rounded, color: _deepGreen),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: !_ready
            ? const Center(child: CircularProgressIndicator(color: _green))
            : LayoutBuilder(
                builder: (BuildContext context, BoxConstraints constraints) {
                  final double horizontal = constraints.maxWidth < 360 ? 14 : 22;
                  return SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(horizontal, 8, horizontal, 18),
                    child: Column(
                      children: <Widget>[
                        SizedBox(
                          height: 106,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            reverse: ar,
                            itemCount: _items.length,
                            separatorBuilder: (_, __) => const SizedBox(width: 10),
                            itemBuilder: (BuildContext context, int index) {
                              final bool selected = _selected == index;
                              final double width =
                                  ((constraints.maxWidth - horizontal * 2 - 30) / 4).clamp(118.0, 150.0);
                              return InkWell(
                                borderRadius: BorderRadius.circular(22),
                                onTap: () => _select(index),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 180),
                                  width: width,
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 15),
                                  decoration: BoxDecoration(
                                    color: selected ? _green : const Color(0xFFF0EEE7),
                                    borderRadius: BorderRadius.circular(21),
                                    border: Border.all(color: selected ? _green : const Color(0xFFE7E5DC)),
                                    boxShadow: selected
                                        ? <BoxShadow>[
                                            BoxShadow(
                                              color: _green.withOpacity(0.14),
                                              blurRadius: 12,
                                              offset: const Offset(0, 5),
                                            ),
                                          ]
                                        : const <BoxShadow>[],
                                  ),
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: <Widget>[
                                      Text(
                                        _label(l10n, index),
                                        textAlign: TextAlign.center,
                                        maxLines: 2,
                                        style: TextStyle(
                                          color: selected ? Colors.white : _ink,
                                          fontSize: 14,
                                          fontWeight: FontWeight.w900,
                                        ),
                                      ),
                                      const SizedBox(height: 9),
                                      Text(
                                        ar ? _items[index].target.toString() + ' مرة' : _items[index].target.toString() + ' times',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          color: selected ? Colors.white70 : Colors.black45,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                        const SizedBox(height: 42),
                        GestureDetector(
                          onTap: _tap,
                          child: Container(
                            width: double.infinity,
                            constraints: const BoxConstraints(minHeight: 166),
                            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 28),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF9F8F3),
                              borderRadius: BorderRadius.circular(34),
                              border: Border.all(color: const Color(0xFFD8E0D9), width: 1.5),
                              boxShadow: <BoxShadow>[
                                BoxShadow(
                                  color: _deepGreen.withOpacity(0.035),
                                  blurRadius: 15,
                                  offset: const Offset(0, 5),
                                ),
                              ],
                            ),
                            child: Center(
                              child: AnimatedSwitcher(
                                duration: const Duration(milliseconds: 150),
                                child: Text(
                                  _active.arabic,
                                  key: ValueKey<String>(_active.id),
                                  textAlign: TextAlign.center,
                                  textDirection: TextDirection.rtl,
                                  style: const TextStyle(
                                    color: _ink,
                                    fontSize: 33,
                                    height: 1.55,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 35),
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 120),
                          child: Text(
                            '$_count',
                            key: ValueKey<int>(_count),
                            style: const TextStyle(
                              color: _green,
                              fontSize: 104,
                              height: 1,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                        const SizedBox(height: 18),
                        Text(
                          ar ? 'الهدف: ' + _active.target.toString() : 'Target: ' + _active.target.toString(),
                          style: const TextStyle(color: Colors.black54, fontSize: 18, fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          ar ? 'الجولات المكتملة: ' + _rounds.toString() : 'Completed rounds: ' + _rounds.toString(),
                          style: const TextStyle(color: Colors.black45, fontSize: 14, fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          ar ? 'انقر في أي مكان على السبحة للتسبيح' : 'Tap the beads or the phrase to count',
                          style: const TextStyle(color: _green, fontSize: 15, fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 16),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(20),
                          child: LinearProgressIndicator(
                            value: progress,
                            minHeight: 5,
                            backgroundColor: _green.withOpacity(0.10),
                            color: _green,
                          ),
                        ),
                        const SizedBox(height: 54),
                        Semantics(
                          button: true,
                          label: ar ? 'اضغط للتسبيح' : 'Tap to count',
                          child: GestureDetector(
                            onTap: _tap,
                            child: SizedBox(
                              width: double.infinity,
                              height: 150,
                              child: CustomPaint(painter: _TasbihBeadsPainter(progress: progress)),
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        OutlinedButton.icon(
                          onPressed: _reset,
                          icon: const Icon(Icons.restart_alt),
                          label: Text(l10n.tasbihReset),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: _green,
                            side: const BorderSide(color: _green),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
      ),
    );
  }
}

class _TasbihBeadsPainter extends CustomPainter {
  const _TasbihBeadsPainter({required this.progress});
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    const int count = 9;
    final double radius = (size.width / 15).clamp(16.0, 30.0);
    final double span = size.width - radius * 2;
    final Paint thread = Paint()
      ..color = const Color(0xFF1A745D).withOpacity(0.45)
      ..strokeWidth = 4
      ..style = PaintingStyle.stroke;
    final List<Offset> centers = <Offset>[];
    for (int i = 0; i < count; i++) {
      final double t = i / (count - 1);
      final double x = radius + span * t;
      final double y = size.height * 0.25 + (1 - (4 * t * (1 - t))) * size.height * 0.47;
      centers.add(Offset(x, y));
    }
    final Path path = Path()..moveTo(centers.first.dx, centers.first.dy);
    for (int i = 1; i < centers.length; i++) {
      path.lineTo(centers[i].dx, centers[i].dy);
    }
    canvas.drawPath(path, thread);

    final int active = (progress * count).ceil();
    for (int i = 0; i < centers.length; i++) {
      final Offset c = centers[i];
      final double r = radius * (i == 4 ? 1.08 : 0.94);
      final Rect bounds = Rect.fromCircle(center: c, radius: r);
      final Paint bead = Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.38, -0.52),
          radius: 1.18,
          colors: i < active
              ? const <Color>[
                  Color(0xFFD6EEE2), Color(0xFF278F70),
                  Color(0xFF0C6A50), Color(0xFF064331),
                ]
              : const <Color>[
                  Color(0xFFE8E8DF), Color(0xFF9FB6AA), Color(0xFF6F8F82),
                ],
          stops: i < active
              ? const <double>[0, 0.19, 0.65, 1]
              : const <double>[0, 0.55, 1],
        ).createShader(bounds);
      canvas.drawCircle(c, r, bead);
      canvas.drawCircle(
        c,
        r,
        Paint()
          ..color = const Color(0xFF064331).withOpacity(0.33)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
      canvas.drawCircle(
        Offset(c.dx - r * 0.38, c.dy - r * 0.42),
        r * 0.17,
        Paint()..color = Colors.white.withOpacity(0.78),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _TasbihBeadsPainter oldDelegate) =>
      oldDelegate.progress != progress;
}
""")

# Legal screen readable offline from inside the app. Terms/Privacy use independent starting tabs.
write("lib/features/settings/presentation/screens/legal_documents_screen.dart", """import 'package:flutter/material.dart';

import 'package:awan/core/l10n/l10n.dart';
import 'package:awan/l10n/app_localizations.dart';

class LegalDocumentsScreen extends StatelessWidget {
  const LegalDocumentsScreen({super.key, this.initialTab = 0});
  final int initialTab;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final bool ar = Localizations.localeOf(context).languageCode == 'ar';
    return DefaultTabController(
      length: 2,
      initialIndex: initialTab.clamp(0, 1),
      child: Scaffold(
        appBar: AppBar(
          title: Text(ar ? 'المعلومات القانونية' : 'Legal information'),
          bottom: TabBar(
            tabs: <Widget>[
              Tab(text: l10n.privacyPolicy),
              Tab(text: l10n.termsOfService),
            ],
          ),
        ),
        body: TabBarView(
          children: <Widget>[
            _LegalText(isArabic: ar, sections: ar ? _privacyAr : _privacyEn),
            _LegalText(isArabic: ar, sections: ar ? _termsAr : _termsEn),
          ],
        ),
      ),
    );
  }
}

class _LegalSection {
  const _LegalSection(this.title, this.body);
  final String title;
  final String body;
}

class _LegalText extends StatelessWidget {
  const _LegalText({required this.isArabic, required this.sections});
  final bool isArabic;
  final List<_LegalSection> sections;

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 36),
        children: <Widget>[
          Text(
            isArabic ? 'م | مسلم — الإصدار 1.0.0' : 'Muslim — Version 1.0.0',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: Theme.of(context).colorScheme.primary,
                  fontWeight: FontWeight.w800,
                ),
          ),
          const SizedBox(height: 8),
          Text(
            isArabic ? 'آخر تحديث: 11 ديسمبر 2026' : 'Last updated: 11 December 2026',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 18),
          for (final _LegalSection section in sections) ...<Widget>[
            Text(section.title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900)),
            const SizedBox(height: 7),
            Text(
              section.body,
              textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr,
              textAlign: TextAlign.start,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(height: 1.75),
            ),
            const SizedBox(height: 18),
          ],
        ],
      );
}

const List<_LegalSection> _privacyAr = <_LegalSection>[
  _LegalSection('1. نطاق السياسة', 'توضح هذه السياسة أنواع البيانات التي قد يستخدمها تطبيق م | مسلم عند تفعيل ميزاته. يعمل التطبيق دون اشتراط إنشاء حساب. تختلف البيانات المطلوبة بحسب الميزة التي تختار استخدامها والأذونات التي تمنحها من نظام Android أو iOS.'),
  _LegalSection('2. الموقع الجغرافي', 'قد يطلب التطبيق إذن الموقع التقريبي أو الدقيق لحساب مواقيت الصلاة وتحديد القبلة، ولعرض الخدمات القريبة عند استخدام ميزات البحث الجغرافي. يمكنك رفض الإذن واختيار المدينة يدوياً متى كانت هذه الإمكانية متاحة. لا تمنح إذن الموقع في الخلفية إلا عند تفعيل ميزة تعتمد عليه وبعد قراءة وصف الإذن.'),
  _LegalSection('3. الإشعارات والأذونات الخاصة', 'يستخدم إذن الإشعارات لجدولة الأذان والتذكيرات التي تفعلها. وقد يطلب Android إذن التنبيه بملء الشاشة أو الظهور فوق التطبيقات أو استثناء تحسين البطارية أو الوصول إلى عدم الإزعاج. هذه أذونات نظام خاصة، ويجب أن تختار منحها بنفسك من شاشة Android. يمكنك رفضها، وقد لا تعمل بعض التنبيهات بالطريقة نفسها عند الرفض.'),
  _LegalSection('4. الميكروفون', 'لا يُستخدم الميكروفون إلا عند تشغيل ميزة التحقق أو التدريب الصوتي التي تتطلبه. أوقف الميزة أو اسحب إذن الميكروفون من إعدادات الجهاز متى شئت. لا يبدأ تشغيل الميكروفون لمجرد فتح الشاشة الرئيسية.'),
  _LegalSection('5. التخزين المحلي', 'تُحفظ تفضيلات العرض واللغة وبعض تقدم القراءة وعدّادات السبحة على الجهاز لتستمر بعد إغلاق التطبيق. يؤدي حذف بيانات التطبيق أو إلغاء تثبيته إلى حذف البيانات المحلية التي يحتفظ بها النظام.'),
  _LegalSection('6. الاتصالات والخدمات الخارجية', 'قد تتصل الميزات التي تختارها بالإنترنت، مثل البحث عن المساجد أو جلب بعض المحتويات والخدمات الاختيارية. عند استخدام خدمة خارجية، قد تُعالج البيانات اللازمة لطلبك وفق سياسة الجهة المقدمة لتلك الخدمة. لا تُدخل معلومات شخصية حساسة في أي حقل بحث أو محادثة.'),
  _LegalSection('7. الاحتفاظ والتحكم', 'يمكنك إدارة الأذونات من إعدادات الجهاز، وإيقاف الإشعارات والميزات الاختيارية من داخل التطبيق. لا يطلب التطبيق بيانات دفع لتشغيل الوظائف الأساسية.'),
  _LegalSection('8. التواصل', 'للاستفسارات المتعلقة بالخصوصية، تواصل مع المطوّر عبر Telegram: @mouhamed_ma. عنوان البريد المعروض في التطبيق هو mouhamed.support كما زُوّدنا به، ويحتاج إلى نطاق بريد كامل قبل استخدامه للإرسال.'),
];

const List<_LegalSection> _privacyEn = <_LegalSection>[
  _LegalSection('1. Scope', 'This policy describes the data the Muslim app may use when you enable its features. The app does not require account creation. Data and permissions depend on the features you choose and the permissions granted in Android or iOS.'),
  _LegalSection('2. Location', 'Approximate or precise location may be requested to calculate prayer times and Qibla direction, and to show nearby services when you use location-based discovery. You may deny location access and manually choose a city where available. Do not grant background location unless you enable a feature that needs it and have read its explanation.'),
  _LegalSection('3. Notifications and special access', 'Notifications are used for adhan and reminders you enable. Android may also ask for full-screen alerts, display-over-other-apps, battery-optimization exemption, or Do Not Disturb access. These are special system permissions that you must grant yourself. You may decline them; some alerts may then behave differently.'),
  _LegalSection('4. Microphone', 'The microphone is used only when you start a recitation or voice-training feature that needs it. You can stop that feature or revoke microphone access in system settings at any time. The microphone is not started merely by opening the home screen.'),
  _LegalSection('5. Local storage', 'Display and language preferences, selected reading progress and tasbeeh counters are stored locally so they can survive app restarts. Clearing app data or uninstalling the app removes local data kept by the operating system.'),
  _LegalSection('6. Network and third-party services', 'Features you choose may connect to the internet, such as mosque discovery or optional content and services. When you use a third-party service, the information needed for that request may be processed under that provider’s policy. Do not enter sensitive personal information into search or chat fields.'),
  _LegalSection('7. Retention and control', 'You can manage permissions in device settings and disable notifications or optional features in the app. Core features do not require payment information.'),
  _LegalSection('8. Contact', 'For privacy questions, contact the developer on Telegram: @mouhamed_ma. The email label supplied to us is mouhamed.support; a complete mail domain is needed before it can be used as a sending address.'),
];

const List<_LegalSection> _termsAr = <_LegalSection>[
  _LegalSection('1. قبول الشروط', 'باستخدام تطبيق م | مسلم فإنك توافق على هذه الشروط. إذا لم توافق عليها، فتوقف عن استخدام الميزات التي لا ترغب بها ويمكنك إزالة التطبيق من جهازك.'),
  _LegalSection('2. طبيعة المحتوى', 'يوفر التطبيق أدوات مساعدة للعبادة والقراءة والتذكير، ولا يُعد جهة إفتاء أو بديلاً عن أهل العلم. النصوص والمعلومات الدينية تُعرض لأغراض القراءة والتذكير؛ ارجع إلى المصادر المعتمدة عند وجود مسألة شرعية تحتاج إلى حكم أو تحقيق.'),
  _LegalSection('3. مواقيت الصلاة', 'تعتمد المواقيت على الموقع وطريقة الحساب والإعدادات المختارة وقد تختلف بين الجهات والمناطق. راجع تقويم المسجد أو الجهة الرسمية في منطقتك، ولا تعتمد على التطبيق وحده عند وجود اختلاف مؤثر.'),
  _LegalSection('4. التنبيهات وشاشة الصلاة', 'تعتمد التنبيهات على إعدادات الجهاز والأذونات وحالة توفير الطاقة واتصال النظام. شاشة تأكيد الصلاة ميزة تذكير وليست قفلاً أمنياً أو وسيلة تمنع الخروج من الهاتف بصورة مضمونة. يستطيع المستخدم دائماً استخدام أزرار الطوارئ أو أدوات النظام.'),
  _LegalSection('5. الاستخدام المقبول', 'تتعهد بعدم إساءة استخدام التطبيق أو محاولة تعطيل خدماته أو استخدام المحتوى بما يخالف القوانين أو حقوق أصحاب المحتوى.'),
  _LegalSection('6. المحتوى والحقوق', 'تعود حقوق النصوص والترجمات والتلاوات والكتب والمواد المدمجة إلى أصحابها أو تراخيصها. لا يعني إتاحة التطبيق امتلاكك لحقوق إعادة نشر تلك المواد تجارياً. تحقق من ترخيص كل مادة قبل إعادة توزيعها.'),
  _LegalSection('7. توفر الخدمة والتحديثات', 'قد تتغير الميزات أو تتوقف بعض الخدمات الخارجية أو تتأثر بتحديثات Android وiOS. لا نضمن توفر جميع الميزات على كل جهاز أو إصدار نظام.'),
  _LegalSection('8. حدود المسؤولية', 'استخدم التطبيق كأداة مساعدة وتحقق من المعلومات الحساسة بنفسك. لا يتحمل المطوّر مسؤولية اختلاف المواقيت الناتج عن إعداد خاطئ للموقع أو طريقة الحساب أو قيود الجهاز على التنبيهات.'),
  _LegalSection('9. التواصل', 'للاستفسار أو الإبلاغ عن مشكلة، تواصل مع المطوّر عبر Telegram: @mouhamed_ma.'),
];

const List<_LegalSection> _termsEn = <_LegalSection>[
  _LegalSection('1. Acceptance', 'By using Muslim, you agree to these terms. If you do not agree, stop using the relevant features and remove the app from your device if needed.'),
  _LegalSection('2. Nature of the content', 'The app provides worship, reading and reminder tools. It is not a fatwa authority and does not replace qualified scholars. Religious material is provided for reading and reminders; consult trusted sources for matters requiring a ruling or verification.'),
  _LegalSection('3. Prayer times', 'Times depend on location, calculation method and selected settings, and may differ between authorities and regions. Check your local mosque or official timetable, especially when a discrepancy matters.'),
  _LegalSection('4. Alerts and prayer focus screen', 'Alerts depend on device settings, permissions, power management and operating-system behavior. The prayer confirmation screen is a reminder, not a security lock or a guaranteed way to prevent leaving the phone. Emergency controls and system functions remain available.'),
  _LegalSection('5. Acceptable use', 'Do not misuse the app, disrupt its services, or use content in ways that violate laws or content owners’ rights.'),
  _LegalSection('6. Content and rights', 'Rights to texts, translations, recitations, books and other materials remain with their owners or applicable licences. App access does not grant commercial redistribution rights. Check each item’s licence before redistribution.'),
  _LegalSection('7. Availability and updates', 'Features may change, third-party services may become unavailable, and Android or iOS updates may affect behavior. Availability on every device or OS version is not guaranteed.'),
  _LegalSection('8. Disclaimer', 'Use the app as an aid and independently verify important information. The developer is not responsible for time differences caused by incorrect location, calculation settings or device restrictions on alerts.'),
  _LegalSection('9. Contact', 'For questions or issue reports, contact the developer via Telegram: @mouhamed_ma.'),
];
""")

# About page: policies can be opened offline; email supplied without a domain is copied verbatim.
write("lib/features/settings/presentation/screens/about_screen.dart", """import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:awan/core/constants/app_constants.dart';
import 'package:awan/core/l10n/l10n.dart';
import 'package:awan/features/settings/presentation/screens/legal_documents_screen.dart';
import 'package:awan/l10n/app_localizations.dart';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  Future<void> _copyEmail(BuildContext context, AppLocalizations l10n) async {
    await Clipboard.setData(const ClipboardData(text: 'mouhamed.support'));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.copyEmail)),
      );
    }
  }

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
                  leading: const Icon(Icons.privacy_tip_outlined),
                  title: Text(l10n.privacyPolicy),
                  trailing: const Icon(Icons.chevron_left),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => const LegalDocumentsScreen(initialTab: 0)),
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.description_outlined),
                  title: Text(l10n.termsOfService),
                  trailing: const Icon(Icons.chevron_left),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => const LegalDocumentsScreen(initialTab: 1)),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Column(
              children: <Widget>[
                ListTile(
                  leading: const Icon(Icons.email_outlined),
                  title: Text(l10n.copyEmail),
                  subtitle: const Text('mouhamed.support', textDirection: TextDirection.ltr),
                  trailing: const Icon(Icons.copy_outlined),
                  onTap: () => _copyEmail(context, l10n),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.send_outlined),
                  title: Text(l10n.contactTelegram),
                  subtitle: const Text('@mouhamed_ma', textDirection: TextDirection.ltr),
                  trailing: const Icon(Icons.open_in_new),
                  onTap: () => launchUrl(
                    Uri.parse('https://t.me/mouhamed_ma'),
                    mode: LaunchMode.externalApplication,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

const String appVersion = AppConstants.appVersion;
""")

print("Muslim second-pass features applied.")
