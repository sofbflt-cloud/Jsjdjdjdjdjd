#!/usr/bin/env python3
"""Second-stage Muslim UX additions: tasbih, legal documents and Android permissions."""
from __future__ import annotations
import json, re, sys
from pathlib import Path

ROOT = Path(sys.argv[1] if len(sys.argv) > 1 else "apps/noor")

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

for rel, locale in [("lib/l10n/app_ar.arb", "ar"), ("lib/l10n/app_en.arb", "en")]:
    p = ROOT / rel
    data = json.loads(p.read_text(encoding="utf-8-sig"))
    if locale == "ar":
        data.update({
            "privacyPolicy": "سياسة الخصوصية", "termsOfService": "شروط الاستخدام",
            "developerEmail": "معرّف البريد",
            "overlayPermission": "الظهور فوق التطبيقات",
            "overlayPermissionHint": "إتاحة عرض تنبيه الصلاة فوق التطبيقات الأخرى بعد موافقتك.",
            "batteryExemption": "استثناء تحسين البطارية",
            "batteryExemptionHint": "افتح إعدادات تحسين البطارية واختر م | مسلم للسماح بالتنبيهات المجدولة. قد يزيد ذلك استهلاك البطارية.",
            "permissionEnabled": "الإذن مفعّل", "permissionNotEnabled": "الإذن غير مفعّل",
            "tasbihSubhan": "سبحان الله", "tasbihHamd": "الحمد لله",
            "tasbihTahlil": "لا إله إلا الله", "tasbihTakbir": "الله أكبر",
            "tasbihTapHint": "انقر في أي مكان للتسبيح",
            "tasbihTargetLabel": "الهدف", "tasbihCompletedRounds": "الدورات المكتملة",
        })
    else:
        data.update({
            "privacyPolicy": "Privacy policy", "termsOfService": "Terms of service",
            "developerEmail": "Email handle",
            "overlayPermission": "Display over other apps",
            "overlayPermissionHint": "Allow prayer reminders to appear over other apps after you grant permission.",
            "batteryExemption": "Battery optimization exemption",
            "batteryExemptionHint": "Open battery settings and select Muslim to allow scheduled alerts. This may increase battery use.",
            "permissionEnabled": "Permission enabled", "permissionNotEnabled": "Permission not enabled",
            "tasbihSubhan": "Subhan Allah", "tasbihHamd": "Alhamdulillah",
            "tasbihTahlil": "La ilaha illa Allah", "tasbihTakbir": "Allahu Akbar",
            "tasbihTapHint": "Tap anywhere to count",
            "tasbihTargetLabel": "Target", "tasbihCompletedRounds": "Completed rounds",
        })
    p.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

write("lib/features/tasbih/presentation/screens/tasbih_screen.dart", """import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:awan/core/l10n/l10n.dart';
import 'package:awan/l10n/app_localizations.dart';

class TasbihScreen extends StatefulWidget {
  const TasbihScreen({super.key});

  @override
  State<TasbihScreen> createState() => _TasbihScreenState();
}

class _TasbihScreenState extends State<TasbihScreen> {
  static const List<int> _targets = <int>[33, 33, 34, 33];
  static const List<String> _countKeys = <String>[
    'muslim.tasbih.subhan', 'muslim.tasbih.hamd',
    'muslim.tasbih.tahlil', 'muslim.tasbih.takbir',
  ];
  static const List<String> _roundKeys = <String>[
    'muslim.tasbih.rounds.subhan', 'muslim.tasbih.rounds.hamd',
    'muslim.tasbih.rounds.tahlil', 'muslim.tasbih.rounds.takbir',
  ];

  final List<int> _counts = <int>[0, 0, 0, 0];
  final List<int> _rounds = <int>[0, 0, 0, 0];
  int _selected = 0;
  bool _loaded = false;

  List<String> _labels(AppLocalizations l10n) => <String>[
        l10n.tasbihSubhan, l10n.tasbihHamd,
        l10n.tasbihTahlil, l10n.tasbihTakbir,
      ];

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      for (int i = 0; i < 4; i++) {
        _counts[i] = (prefs.getInt(_countKeys[i]) ?? 0).clamp(0, _targets[i] - 1).toInt();
        _rounds[i] = prefs.getInt(_roundKeys[i]) ?? 0;
      }
      _selected = (prefs.getInt('muslim.tasbih.selected') ?? 0).clamp(0, 3).toInt();
      _loaded = true;
    });
  }

  Future<void> _save() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    for (int i = 0; i < 4; i++) {
      await prefs.setInt(_countKeys[i], _counts[i]);
      await prefs.setInt(_roundKeys[i], _rounds[i]);
    }
    await prefs.setInt('muslim.tasbih.selected', _selected);
  }

  Future<void> _increment() async {
    if (!_loaded) return;
    HapticFeedback.selectionClick();
    setState(() {
      if (_counts[_selected] + 1 >= _targets[_selected]) {
        _counts[_selected] = 0;
        _rounds[_selected]++;
        HapticFeedback.mediumImpact();
      } else {
        _counts[_selected]++;
      }
    });
    await _save();
  }

  Future<void> _select(int index) async {
    setState(() => _selected = index);
    await _save();
  }

  Future<void> _resetSelected() async {
    setState(() {
      _counts[_selected] = 0;
      _rounds[_selected] = 0;
    });
    HapticFeedback.mediumImpact();
    await _save();
  }

  Future<void> _resetAll() async {
    setState(() {
      for (int i = 0; i < 4; i++) {
        _counts[i] = 0;
        _rounds[i] = 0;
      }
    });
    await _save();
  }

  String _arabicNumber(int value) {
    const String western = '0123456789';
    const String arabic = '٠١٢٣٤٥٦٧٨٩';
    return value.toString().split('').map((String c) {
      final int i = western.indexOf(c);
      return i < 0 ? c : arabic[i];
    }).join();
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final ThemeData theme = Theme.of(context);
    const Color green = Color(0xFF0C7257);
    const Color paper = Color(0xFFF7F5EF);
    final List<String> labels = _labels(l10n);
    final int target = _targets[_selected];
    final int totalRounds = _rounds.fold<int>(0, (int a, int b) => a + b);

    return Scaffold(
      backgroundColor: theme.brightness == Brightness.dark
          ? theme.scaffoldBackgroundColor : paper,
      appBar: AppBar(
        title: Text(l10n.tasbih),
        actions: <Widget>[
          PopupMenuButton<String>(
            tooltip: l10n.tasbihReset,
            onSelected: (String value) => value == 'all' ? _resetAll() : _resetSelected(),
            itemBuilder: (BuildContext context) => <PopupMenuEntry<String>>[
              PopupMenuItem<String>(value: 'selected', child: Text(l10n.tasbihReset)),
              const PopupMenuItem<String>(value: 'all', child: Text('تصفير الكل')),
            ],
            icon: const Icon(Icons.restart_alt),
          ),
        ],
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final double scale = (constraints.maxWidth / 390).clamp(0.78, 1.25).toDouble();
            return Column(
              children: <Widget>[
                SizedBox(
                  height: 96 * scale,
                  child: ListView.separated(
                    reverse: true,
                    padding: EdgeInsets.symmetric(horizontal: 14 * scale, vertical: 8),
                    scrollDirection: Axis.horizontal,
                    itemCount: 4,
                    separatorBuilder: (_, __) => SizedBox(width: 8 * scale),
                    itemBuilder: (BuildContext context, int index) {
                      final bool active = _selected == index;
                      return GestureDetector(
                        onTap: () => _select(index),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          width: 116 * scale,
                          padding: EdgeInsets.symmetric(horizontal: 8 * scale, vertical: 10),
                          decoration: BoxDecoration(
                            color: active ? green : theme.colorScheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(20 * scale),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: <Widget>[
                              Text(labels[index], maxLines: 2, textAlign: TextAlign.center,
                                style: TextStyle(color: active ? Colors.white : theme.colorScheme.onSurface,
                                  fontSize: 13 * scale, fontWeight: FontWeight.w900)),
                              const SizedBox(height: 6),
                              Text(_arabicNumber(_targets[index]) + ' مرة',
                                style: TextStyle(color: active ? Colors.white70 : theme.colorScheme.onSurfaceVariant,
                                  fontSize: 11 * scale, fontWeight: FontWeight.w700)),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _increment,
                    child: Column(
                      children: <Widget>[
                        const Spacer(flex: 2),
                        Container(
                          margin: EdgeInsets.symmetric(horizontal: 18 * scale),
                          width: double.infinity,
                          constraints: BoxConstraints(minHeight: 132 * scale),
                          padding: EdgeInsets.symmetric(horizontal: 18 * scale, vertical: 28 * scale),
                          decoration: BoxDecoration(
                            color: theme.brightness == Brightness.dark ? theme.colorScheme.surface : const Color(0xFFF8F7F2),
                            border: Border.all(color: green.withOpacity(0.22), width: 1.3),
                            borderRadius: BorderRadius.circular(28 * scale),
                          ),
                          alignment: Alignment.center,
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 180),
                            child: Text(labels[_selected], key: ValueKey<int>(_selected),
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 29 * scale, height: 1.5,
                                fontWeight: FontWeight.w900, color: theme.colorScheme.onSurface)),
                          ),
                        ),
                        SizedBox(height: 24 * scale),
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 120),
                          child: Text(_arabicNumber(_counts[_selected]),
                            key: ValueKey<String>(_selected.toString() + ':' + _counts[_selected].toString()),
                            style: TextStyle(fontSize: 88 * scale, height: 1, color: green,
                              fontWeight: FontWeight.w900,
                              fontFeatures: const <FontFeature>[FontFeature.tabularFigures()])),
                        ),
                        SizedBox(height: 10 * scale),
                        Text(l10n.tasbihTargetLabel + ': ' + _arabicNumber(target),
                          style: TextStyle(fontSize: 18 * scale,
                            color: theme.colorScheme.onSurfaceVariant, fontWeight: FontWeight.w800)),
                        SizedBox(height: 10 * scale),
                        Text(l10n.tasbihTapHint,
                          style: TextStyle(fontSize: 15 * scale, color: green, fontWeight: FontWeight.w800)),
                        const Spacer(flex: 2),
                        SizedBox(
                          height: 172 * scale,
                          width: double.infinity,
                          child: CustomPaint(painter: _TasbihBeadsPainter(
                            color: green, progress: target == 0 ? 0 : _counts[_selected] / target)),
                        ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(18 * scale, 0, 18 * scale, 16 * scale),
                  child: Row(
                    children: <Widget>[
                      Expanded(child: _TasbihStat(label: l10n.tasbihCount,
                        value: _arabicNumber(_rounds[_selected] * target + _counts[_selected]))),
                      SizedBox(width: 10 * scale),
                      Expanded(child: _TasbihStat(label: l10n.tasbihCompletedRounds,
                        value: _arabicNumber(totalRounds))),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _TasbihStat extends StatelessWidget {
  const _TasbihStat({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(borderRadius: BorderRadius.circular(15),
      color: Theme.of(context).colorScheme.surfaceContainerHighest),
    child: Row(children: <Widget>[
      Expanded(child: Text(label, style: Theme.of(context).textTheme.labelMedium)),
      Text(value, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900)),
    ]),
  );
}

class _TasbihBeadsPainter extends CustomPainter {
  const _TasbihBeadsPainter({required this.color, required this.progress});
  final Color color;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final double unit = size.width / 10;
    final double radius = (unit * 0.43).clamp(15.0, 34.0).toDouble();
    final double centreY = size.height * 0.43;
    final Paint stringPaint = Paint()..color = color.withOpacity(0.42)
      ..strokeWidth = 3..style = PaintingStyle.stroke;
    final Path stringPath = Path()
      ..moveTo(0, size.height * 0.20)
      ..cubicTo(size.width * 0.24, size.height * 0.95,
          size.width * 0.76, size.height * 0.95, size.width, size.height * 0.20);
    canvas.drawPath(stringPath, stringPaint);

    for (int i = 0; i < 9; i++) {
      final double x = unit * (i + 0.55);
      final double normal = (i - 4).abs() / 4;
      final double y = centreY + normal * size.height * 0.20;
      final Offset centre = Offset(x, y);
      final Rect rect = Rect.fromCircle(center: centre, radius: radius);
      final bool completed = i < (progress * 9).floor();
      final Paint bead = Paint()..shader = RadialGradient(
        center: const Alignment(-0.35, -0.42), radius: 1.15,
        colors: <Color>[
          Color.lerp(color, Colors.white, completed ? 0.72 : 0.62)!,
          Color.lerp(color, Colors.white, 0.12)!, color,
          Color.lerp(color, Colors.black, 0.45)!,
        ],
        stops: const <double>[0, 0.23, 0.65, 1],
      ).createShader(rect);
      canvas.drawCircle(centre, radius, bead);
      canvas.drawCircle(centre, radius, Paint()..color = Colors.white.withOpacity(0.28)
        ..style = PaintingStyle.stroke..strokeWidth = 1.6);
      canvas.drawCircle(Offset(x - radius * 0.30, y - radius * 0.34),
        radius * 0.23, Paint()..color = Colors.white.withOpacity(0.78));
    }
  }

  @override
  bool shouldRepaint(covariant _TasbihBeadsPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.progress != progress;
}
""")

write("lib/features/settings/presentation/screens/legal_document_screen.dart", """import 'package:flutter/material.dart';

enum LegalDocumentKind { privacy, terms }

class LegalDocumentScreen extends StatelessWidget {
  const LegalDocumentScreen({super.key, required this.kind});
  final LegalDocumentKind kind;

  @override
  Widget build(BuildContext context) {
    final bool isArabic = Localizations.localeOf(context).languageCode == 'ar';
    final bool privacy = kind == LegalDocumentKind.privacy;
    final String title = isArabic
        ? (privacy ? 'سياسة الخصوصية' : 'شروط الاستخدام')
        : (privacy ? 'Privacy policy' : 'Terms of service');
    final List<MapEntry<String, String>> sections = privacy
        ? (isArabic ? _privacyAr : _privacyEn)
        : (isArabic ? _termsAr : _termsEn);

    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 32),
        children: <Widget>[
          Text(isArabic ? 'آخر تحديث: 11 ديسمبر 2026' : 'Last updated: 11 December 2026',
            style: Theme.of(context).textTheme.labelMedium),
          const SizedBox(height: 12),
          for (final MapEntry<String, String> section in sections)
            Card(
              margin: const EdgeInsets.only(bottom: 12),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
                  Text(section.key, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900)),
                  const SizedBox(height: 8),
                  SelectableText(section.value,
                    textAlign: isArabic ? TextAlign.right : TextAlign.left,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(height: 1.7)),
                ]),
              ),
            ),
        ],
      ),
    );
  }

  static const List<MapEntry<String, String>> _privacyAr = <MapEntry<String, String>>[
    MapEntry('1. البيانات التي يستخدمها التطبيق', 'يستخدم التطبيق بيانات الموقع عند منح الإذن لحساب مواقيت الصلاة وتحديد الاتجاه، وقد يستخدم الموقع عند تفعيل ميزات مرتبطة بالمساجد أو الصمت قرب المسجد. لا يحتاج حساب مواقيت الصلاة الأساسي إلى إنشاء حساب مستخدم.'),
    MapEntry('2. التخزين على الجهاز', 'تُحفظ إعدادات التطبيق، واختيارات التنبيهات، وعدّادات السبحة، وحالات تأكيد الصلاة في مساحة التخزين المحلية للتطبيق. قد تُحفظ بعض المواد التي تختار تنزيلها أو فتحها مؤقتاً لتسهيل الاستخدام دون اتصال.'),
    MapEntry('3. الموقع والصلاحيات', 'يطلب التطبيق الموقع عند استخدام الوظائف التي تحتاجه. صلاحية الموقع في الخلفية لا تُستخدم إلا عند تفعيل ميزة الصمت المرتبطة بالموقع. صلاحيات الإشعارات والظهور فوق التطبيقات وعدم تحسين البطارية اختيارية ويقرر المستخدم منحها من إعدادات Android.'),
    MapEntry('4. الإشعارات', 'تُجدول مواقيت الأذان والتذكيرات على الجهاز. يتلقى نظام التشغيل أوقات التنبيه ومحتواه لعرض الإشعارات. يمكنك تعطيل الإشعارات أو تغيير أنواعها من إعدادات التطبيق والنظام.'),
    MapEntry('5. الاتصال والخدمات الخارجية', 'قد يتصل التطبيق بالإنترنت عند اختيار البحث عن المساجد أو فتح روابط خارجية أو استخدام خدمة اختيارية تعتمد على الشبكة. عند تفعيل مساعد ذكاء اصطناعي وربطه بخدمة خارجية، تُرسل الرسالة التي تختار إرسالها إلى الخدمة لمعالجتها، وتخضع حينها لسياسة مزود الخدمة. لا ترسل معلومات حساسة في المحادثات.'),
    MapEntry('6. مشاركة البيانات', 'لا يبيع التطبيق بياناتك. لا يرسل التطبيق موقعك إلى خدمة اختيارية إلا عندما تستخدم الوظيفة التي تحتاج تلك الخدمة. قد تعالج الخدمات الخارجية البيانات وفق سياساتها الخاصة، وهي مستقلة عن هذه السياسة.'),
    MapEntry('7. الاحتفاظ والحذف', 'يمكن حذف البيانات المحلية بإزالة التطبيق وبياناته من الجهاز. أما البيانات التي ترسلها إلى خدمة خارجية فتخضع لسياسة الاحتفاظ والحذف لدى تلك الخدمة.'),
    MapEntry('8. الأمان', 'حافظ على تحديث نظام التشغيل ولا تشارك معلومات شخصية أو حساسة داخل الخدمات الخارجية.'),
    MapEntry('9. التواصل', 'للاستفسارات المتعلقة بالخصوصية: تيليجرام @mouhamed_ma. معرّف البريد المقدم للمطوّر هو mouhamed.support، ولم يُحدّد نطاق البريد بعد.'),
  ];
  static const List<MapEntry<String, String>> _privacyEn = <MapEntry<String, String>>[
    MapEntry('1. Data used by the app', 'The app uses location when permission is granted to calculate prayer times and direction. Location may also be used for optional mosque-related or mosque-proximity silence features. Basic prayer-time calculation does not require an account.'),
    MapEntry('2. Local storage', 'App preferences, alert choices, tasbih counters and prayer confirmations are stored in the app local storage. Some content you choose to download or open may be cached for offline use.'),
    MapEntry('3. Location and permissions', 'Location is requested for features that need it. Background location is used only when the mosque-proximity silence feature is enabled. Notifications, display-over-other-apps and battery settings are optional and remain under user control.'),
    MapEntry('4. Notifications', 'Prayer alerts and reminders are scheduled on the device. The operating system receives the scheduled time and notification content to display the alert. You can disable or change notifications in app and system settings.'),
    MapEntry('5. Network and third-party services', 'The app may connect to the internet when you search for mosques, open external links or use an optional network service. If an AI assistant is enabled and connected to an external provider, messages you choose to submit are sent to that provider for processing and are subject to its privacy policy. Do not submit sensitive information.'),
    MapEntry('6. Sharing', 'The app does not sell your data. Location is sent to an optional service only when you use a feature that needs that service. Third-party services process data under their own policies.'),
    MapEntry('7. Retention and deletion', 'Local app data can be removed by uninstalling the app and its data. Data sent to an external service is subject to that service retention and deletion rules.'),
    MapEntry('8. Security', 'Keep your operating system up to date and do not submit sensitive personal information to external services.'),
    MapEntry('9. Contact', 'Privacy questions: Telegram @mouhamed_ma. The developer supplied the email handle mouhamed.support without an email domain.'),
  ];
  static const List<MapEntry<String, String>> _termsAr = <MapEntry<String, String>>[
    MapEntry('1. قبول الشروط', 'باستخدامك تطبيق م | مسلم فإنك توافق على هذه الشروط. إذا لم توافق عليها، فتوقف عن استخدام التطبيق.'),
    MapEntry('2. مواقيت الصلاة', 'المواقيت المحسوبة تقديرية وتعتمد على الموقع وطريقة الحساب وإعدادات التوقيت. قد تختلف عن تقويم المسجد أو الجهة الرسمية في منطقتك؛ راجع المصدر المحلي المعتمد، خصوصاً للفجر والمغرب.'),
    MapEntry('3. المحتوى الديني', 'المصحف والأذكار والأحاديث والمعلومات المعروضة أدوات مساعدة للقراءة والتذكّر. لا يمثل التطبيق جهة إفتاء، ولا تُعد مخرجات أي مساعد آلي فتوى شرعية أو بديلاً عن أهل العلم. تحقّق من النصوص والأحكام من مصادر موثوقة.'),
    MapEntry('4. التنبيهات والصلاحيات', 'تعمل التنبيهات بحسب إعدادات الجهاز وإذن الإشعارات والقيود التي يفرضها النظام والشركة المصنّعة. لا يضمن التطبيق ظهور كل تنبيه في اللحظة المحددة إذا منع النظام عمله أو عطّل المستخدم الإذن.'),
    MapEntry('5. الاستخدام المقبول', 'تتعهد باستخدام التطبيق استخداماً مشروعاً، وعدم محاولة تعطيل أمن الجهاز أو إساءة استخدام الروابط والخدمات الخارجية أو تحميل محتوى لا تملك حق استخدامه.'),
    MapEntry('6. حقوق المحتوى', 'قد تتبع التلاوات والترجمات والكتب والخدمات الخارجية شروط تراخيص وحقوق مستقلة. يجب احترام شروط أصحاب الحقوق وعدم إعادة نشر المحتوى بما يخالفها.'),
    MapEntry('7. الخدمات الخارجية', 'قد يحتوي التطبيق على روابط أو خدمات من أطراف أخرى. استخدامك لها يخضع لشروط وسياسات تلك الأطراف، ولا يتحكم المطوّر في توافرها أو تغيّرها.'),
    MapEntry('8. التحديثات والمسؤولية', 'يُقدّم التطبيق كما هو، وقد تتغير بعض الوظائف أو تتوقف بسبب تحديثات النظام أو الخدمات الخارجية. استخدمه كأداة مساعدة ولا تعتمد عليه وحده في المسائل التي تتطلب تحققاً شرعياً أو محلياً.'),
    MapEntry('9. التواصل', 'للدعم والملاحظات: تيليجرام @mouhamed_ma. معرّف البريد المقدم هو mouhamed.support، ويحتاج إلى نطاق بريد كامل قبل استخدامه كعنوان مراسلة.'),
  ];
  static const List<MapEntry<String, String>> _termsEn = <MapEntry<String, String>>[
    MapEntry('1. Acceptance', 'By using Muslim, you agree to these terms. Stop using the app if you do not agree.'),
    MapEntry('2. Prayer times', 'Calculated times are estimates based on your location, calculation method and time settings. They may differ from a local mosque or official timetable. Verify locally, especially for Fajr and Maghrib.'),
    MapEntry('3. Religious content', 'Qur’an, adhkar, hadith and other material are tools for reading and remembrance. The app is not a fatwa authority. AI-generated output is not a religious ruling and is not a substitute for qualified scholars or trusted sources.'),
    MapEntry('4. Alerts and permissions', 'Alerts depend on device settings, notification permission, operating-system restrictions and manufacturer-specific power management. Delivery at an exact moment cannot be guaranteed when the system blocks an alert or permission is disabled.'),
    MapEntry('5. Acceptable use', 'Use the app lawfully. Do not interfere with device security, misuse external services or redistribute material without the required rights.'),
    MapEntry('6. Content rights', 'Recitations, translations, books and third-party services may be governed by separate licences and rights. Respect the terms of the relevant rights holders.'),
    MapEntry('7. External services', 'The app may link to third-party services. Their own terms and privacy policies apply, and the developer does not control their availability or changes.'),
    MapEntry('8. Updates and liability', 'The app is provided as is. Features may change or become unavailable due to operating-system or third-party changes. Treat the app as an aid, not as the sole authority for religious or local decisions.'),
    MapEntry('9. Contact', 'Support: Telegram @mouhamed_ma. The supplied email handle is mouhamed.support; a complete email domain is still required.'),
  ];
}
""")

write("lib/features/settings/presentation/screens/about_screen.dart", """import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:awan/core/constants/app_constants.dart';
import 'package:awan/core/l10n/l10n.dart';
import 'package:awan/features/settings/presentation/screens/legal_document_screen.dart';
import 'package:awan/l10n/app_localizations.dart';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  Future<void> _copyEmailHandle(BuildContext context) async {
    await Clipboard.setData(const ClipboardData(text: 'mouhamed.support'));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تم نسخ معرّف البريد: mouhamed.support')),
    );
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
                  leading: const Icon(Icons.offline_bolt_outlined),
                  title: Text(l10n.offline),
                  subtitle: Text(l10n.cachedResults),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Card(
            child: Column(
              children: <Widget>[
                ListTile(
                  leading: const Icon(Icons.privacy_tip_outlined),
                  title: Text(l10n.privacyPolicy),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const LegalDocumentScreen(kind: LegalDocumentKind.privacy),
                    ),
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.description_outlined),
                  title: Text(l10n.termsOfService),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const LegalDocumentScreen(kind: LegalDocumentKind.terms),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Card(
            child: Column(
              children: <Widget>[
                ListTile(
                  leading: const Icon(Icons.send_outlined),
                  title: const Text('محمد'),
                  subtitle: const Text('@mouhamed_ma', textDirection: TextDirection.ltr),
                  trailing: const Icon(Icons.open_in_new),
                  onTap: () => launchUrl(
                    Uri.parse('https://t.me/mouhamed_ma'),
                    mode: LaunchMode.externalApplication,
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.mail_outline),
                  title: Text(l10n.developerEmail),
                  subtitle: const Text('mouhamed.support', textDirection: TextDirection.ltr),
                  trailing: const Icon(Icons.copy_outlined),
                  onTap: () => _copyEmailHandle(context),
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

write("PRIVACY.md", """# سياسة الخصوصية — م | مسلم

آخر تحديث: 11 ديسمبر 2026.

- يستخدم التطبيق بيانات الموقع عند منح الإذن لحساب مواقيت الصلاة والاتجاه، وقد يستخدمه عند تفعيل ميزة الصمت المرتبطة بقرب المسجد.
- تُحفظ إعدادات التطبيق واختيارات التنبيه وعدّادات السبحة وحالات تأكيد الصلاة محلياً على الجهاز.
- تُجدول مواقيت الأذان والتذكيرات محلياً من خلال نظام التشغيل.
- قد يتصل التطبيق بالشبكة عند اختيار البحث عن المساجد أو فتح خدمة خارجية. وإذا فعّل المستخدم مساعداً ذكياً مربوطاً بمزود خارجي، ترسل الرسالة التي يختار إرسالها إلى ذلك المزود وتخضع لسياساته.
- لا يبيع التطبيق بيانات المستخدم. تخضع أي معالجة يجريها مزود خارجي لسياسة ذلك المزود.
- يمكن إزالة البيانات المحلية بحذف التطبيق وبياناته. أما البيانات المرسلة إلى الخدمات الخارجية فتخضع لقواعد تلك الخدمات.
- الصلاحيات الحساسة اختيارية وتظل موافقة المستخدم مطلوبة.

للاستفسارات: Telegram @mouhamed_ma. معرّف البريد المقدم mouhamed.support يحتاج نطاقاً كاملاً قبل أن يصبح عنوان مراسلة صالحاً.
""")
write("TERMS.md", """# شروط الاستخدام — م | مسلم

آخر تحديث: 11 ديسمبر 2026.

1. استخدامك للتطبيق يعني موافقتك على هذه الشروط.
2. مواقيت الصلاة تقديرية وتعتمد على الموقع وطريقة الحساب والإعدادات؛ راجع تقويم المسجد أو الجهة الرسمية محلياً.
3. المحتوى الديني أداة للقراءة والتذكّر وليس فتوى. مخرجات الذكاء الاصطناعي ليست حكماً شرعياً ولا تغني عن أهل العلم.
4. التنبيهات تعتمد على أذونات الجهاز وسياسات توفير الطاقة والشركة المصنّعة؛ لا يضمن التطبيق وصول كل تنبيه بالثانية.
5. احترم تراخيص وحقوق التلاوات والترجمات والكتب والخدمات الخارجية.
6. الخدمات الخارجية تخضع لشروط وسياسات مقدميها.
7. يُقدّم التطبيق كما هو، وقد تتغير وظائفه نتيجة تغييرات Android أو مزودي الخدمات.

الدعم: Telegram @mouhamed_ma.
""")

p = "android/app/src/main/AndroidManifest.xml"
s = read(p)

def ensure_permission(permission: str, comment: str = "") -> None:
    global s
    if permission in s:
        return
    marker = '    <uses-permission android:name="android.permission.POST_NOTIFICATIONS" />'
    if marker in s:
        addition = marker + "\n"
        if comment:
            addition += "    <!-- " + comment + " -->\n"
        addition += '    <uses-permission android:name="' + permission + '" />'
        s = s.replace(marker, addition, 1)
    else:
        pos = s.find("<application")
        if pos < 0:
            raise RuntimeError("Android manifest application node not found")
        line = '    <uses-permission android:name="' + permission + '" />\n'
        s = s[:pos] + line + s[pos:]

ensure_permission(
    "android.permission.USE_FULL_SCREEN_INTENT",
    "Full-screen adhan notifications require this user-visible capability on Android 14+.",
)
ensure_permission(
    "android.permission.SYSTEM_ALERT_WINDOW",
    "Optional overlay permission; Android asks the user separately.",
)
ensure_permission(
    "android.permission.REQUEST_IGNORE_BATTERY_OPTIMIZATIONS",
    "Optional battery exemption requested only after the user's explicit action.",
)

s = re.sub(r'android:label="[^"]+"', 'android:label="م | مسلم"', s, count=1)
if 'android:showWhenLocked="true"' not in s:
    s = s.replace(
        'android:name=".MainActivity"',
        'android:name=".MainActivity"\n'
        '            android:showWhenLocked="true"\n'
        '            android:turnScreenOn="true"',
        1,
    )
write(p, s)

p = "ios/Runner/Info.plist"
s = read(p)
s = re.sub(r'(<key>CFBundleDisplayName</key>\s*<string>)[^<]*(</string>)',
           r'\1م | مسلم\2', s, count=1)
write(p, s)

p = "android/app/src/main/kotlin/com/saip/awan/MainActivity.kt"
s = read(p)
start = s.find('                    "openFullScreenSettings" -> {')
if start < 0:
    raise RuntimeError("full-screen settings bridge not found")
else_at = s.find('                    else -> result.notImplemented()', start)
if else_at < 0:
    raise RuntimeError("prayer-focus channel end not found")
branches = """                    "overlayAllowed" -> {
                        result.success(Build.VERSION.SDK_INT < 23 || Settings.canDrawOverlays(this@MainActivity.applicationContext))
                    }
                    "openOverlaySettings" -> {
                        try {
                            startActivity(
                                Intent(
                                    Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                                    android.net.Uri.parse("package:$packageName")
                                )
                            )
                            result.success(true)
                        } catch (_: Exception) {
                            result.success(false)
                        }
                    }
                    "batteryOptimizationExempt" -> {
                        val exempt = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                            (getSystemService(Context.POWER_SERVICE) as android.os.PowerManager)
                                .isIgnoringBatteryOptimizations(packageName)
                        } else true
                        result.success(exempt)
                    }
                    "openBatteryOptimizationSettings" -> {
                        try {
                            // Open Android's general allow-list UI; do not send a direct exemption request.
                            startActivity(
                                Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS).apply {
                                    data = android.net.Uri.parse("package:$packageName")
                                }
                            )
                            result.success(true)
                        } catch (_: Exception) {
                            result.success(false)
                        }
                    }
"""
s = s[:else_at] + branches + s[else_at:]
write(p, s)

p = "lib/features/settings/presentation/screens/adhan_alerts_screen.dart"
s = read(p)
anchor = """          OutlinedButton.icon(
            onPressed: () => _requestFullScreenAccess(context),
            icon: const Icon(Icons.open_in_new),
            label: Text(l10n.fullScreenPermission),
          ),
          const SizedBox(height: 12),
"""
replacement = """          OutlinedButton.icon(
            onPressed: () => _requestFullScreenAccess(context),
            icon: const Icon(Icons.open_in_new),
            label: Text(l10n.fullScreenPermission),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => _openOverlayPermission(context),
            icon: const Icon(Icons.picture_in_picture_alt_outlined),
            label: Text(l10n.overlayPermission),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(l10n.overlayPermissionHint, style: Theme.of(context).textTheme.bodySmall),
          ),
          OutlinedButton.icon(
            onPressed: () => _openBatterySettings(context),
            icon: const Icon(Icons.battery_saver_outlined),
            label: Text(l10n.batteryExemption),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(l10n.batteryExemptionHint, style: Theme.of(context).textTheme.bodySmall),
          ),
          const SizedBox(height: 12),
"""
s = once(s, anchor, replacement, "permission settings controls")
helper_anchor = "  Future<void> _requestFullScreenAccess(BuildContext context) async {\n"
helpers = """  Future<void> _openOverlayPermission(BuildContext context) async {
    try {
      final bool allowed = await _focusChannel.invokeMethod<bool>('overlayAllowed') ?? false;
      if (allowed) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(context.l10n.permissionEnabled)),
          );
        }
        return;
      }
      await _focusChannel.invokeMethod<void>('openOverlaySettings');
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.permissionNotEnabled)),
        );
      }
    }
  }

  Future<void> _openBatterySettings(BuildContext context) async {
    try {
      final bool exempt =
          await _focusChannel.invokeMethod<bool>('batteryOptimizationExempt') ?? false;
      if (exempt) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(context.l10n.permissionEnabled)),
          );
        }
        return;
      }
      await _focusChannel.invokeMethod<void>('openBatteryOptimizationSettings');
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.permissionNotEnabled)),
        );
      }
    }
  }

"""
s = once(s, helper_anchor, helpers + helper_anchor, "permission bridge helpers")
write(p, s)

# Ask for special Android permissions once on first launch, after explaining why.
p = "lib/features/shell/presentation/app_shell.dart"
s = read(p)
# Use the existing localized DND label; Awan has no autoSilent getter.
s = s.replace("context.l10n.autoSilent", "context.l10n.silentMode")
anchor = "      await ref.read(notificationServiceProvider).requestPermissions();\n    } catch (_) {}\n"
permission_prompts = """      try {
        final bool overlayAllowed =
            await _prayerFocusChannel.invokeMethod<bool>('overlayAllowed') ?? false;
        if (!overlayAllowed && mounted) {
          final bool? open = await showDialog<bool>(
            context: context,
            builder: (BuildContext dialogContext) => AlertDialog(
              title: Text(context.l10n.overlayPermission),
              content: Text(context.l10n.overlayPermissionHint),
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
            await _prayerFocusChannel.invokeMethod<void>('openOverlaySettings');
          }
        }
      } catch (_) {}
      try {
        final bool batteryExempt =
            await _prayerFocusChannel.invokeMethod<bool>('batteryOptimizationExempt') ?? false;
        if (!batteryExempt && mounted) {
          final bool? open = await showDialog<bool>(
            context: context,
            builder: (BuildContext dialogContext) => AlertDialog(
              title: Text(context.l10n.batteryExemption),
              content: Text(context.l10n.batteryExemptionHint),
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
            await _prayerFocusChannel.invokeMethod<void>('openBatteryOptimizationSettings');
          }
        }
      } catch (_) {}
"""
s = once(s, anchor, anchor + permission_prompts, "first-run optional overlay and battery prompts")
write(p, s)

# Follow-up reminders add one extra quiet alarm for each prayer in the eight-day horizon.
test_path = ROOT / "test/pre_prayer_reminder_test.dart"
if test_path.exists():
    test_text = test_path.read_text(encoding="utf-8-sig")
    if "expect(off.length, 40);" in test_text:
        test_text = test_text.replace(
            "expect(off.length, 40);",
            "expect(off.length, 80, reason: '40 adhans plus 40 prayer-focus follow-ups');",
            1,
        )
    test_path.write_text(test_text, encoding="utf-8")

assert 'USE_FULL_SCREEN_INTENT' in read("android/app/src/main/AndroidManifest.xml")
assert 'android:showWhenLocked="true"' in read("android/app/src/main/AndroidManifest.xml")
assert 'SYSTEM_ALERT_WINDOW' in read("android/app/src/main/AndroidManifest.xml")
assert 'ACTION_MANAGE_OVERLAY_PERMISSION' in read("android/app/src/main/kotlin/com/saip/awan/MainActivity.kt")
assert 'ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS' in read("android/app/src/main/kotlin/com/saip/awan/MainActivity.kt")
assert 'class _TasbihBeadsPainter' in read("lib/features/tasbih/presentation/screens/tasbih_screen.dart")
assert (ROOT / "lib/features/settings/presentation/screens/legal_document_screen.dart").exists()
print("Muslim extras applied.")
