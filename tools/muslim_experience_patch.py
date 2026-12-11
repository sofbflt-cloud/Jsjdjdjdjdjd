#!/usr/bin/env python3
from __future__ import annotations
import re, sys
from pathlib import Path

ROOT=Path(sys.argv[1] if len(sys.argv)>1 else "apps/noor")
def read(p): return (ROOT/p).read_text(encoding="utf-8-sig")
def write(p,s):
    q=ROOT/p
    q.parent.mkdir(parents=True,exist_ok=True)
    q.write_text(s,encoding="utf-8")
def once(s,a,b,label):
    n=s.count(a)
    if n!=1: raise RuntimeError(f"{label}: expected one anchor, found {n}")
    return s.replace(a,b,1)

# Android app identity and special permissions. Permissions remain opt-in in system settings.
p="android/app/src/main/AndroidManifest.xml"
s=read(p)
a='    <uses-permission android:name="android.permission.POST_NOTIFICATIONS" />'
s=once(s,a,a+'\n    <uses-permission android:name="android.permission.USE_FULL_SCREEN_INTENT" />'
       '\n    <uses-permission android:name="android.permission.SYSTEM_ALERT_WINDOW" />'
       '\n    <uses-permission android:name="android.permission.REQUEST_IGNORE_BATTERY_OPTIMIZATIONS" />',
       "Android special permissions")
s=re.sub(r'android:label="[^"]+"','android:label="م | مسلم"',s,count=1)
a='            android:name=".MainActivity"\n'
s=once(s,a,a+'            android:showWhenLocked="true"\n            android:turnScreenOn="true"\n',"activity lock-screen flags")
write(p,s)

# Kotlin bridge for overlay, battery and DND settings.
p="android/app/src/main/kotlin/com/saip/awan/MainActivity.kt"
s=read(p)
if "import android.os.PowerManager" not in s:
    s=once(s,"import android.os.Looper\n","import android.os.Looper\nimport android.os.PowerManager\n","PowerManager import")
a='                    "fullScreenAllowed" -> {'
block="""                    "overlayPermissionGranted" -> {
                        result.success(Build.VERSION.SDK_INT < Build.VERSION_CODES.M ||
                            Settings.canDrawOverlays(this))
                    }
                    "requestOverlayPermission" -> {
                        try {
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M &&
                                !Settings.canDrawOverlays(this)) {
                                startActivity(Intent(
                                    Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                                    android.net.Uri.parse("package:$packageName")
                                ))
                            }
                            result.success(true)
                        } catch (_: Exception) { result.success(false) }
                    }
                    "batteryOptimizationExempt" -> {
                        val power = getSystemService(Context.POWER_SERVICE) as PowerManager
                        result.success(Build.VERSION.SDK_INT < Build.VERSION_CODES.M ||
                            power.isIgnoringBatteryOptimizations(packageName))
                    }
                    "requestBatteryOptimizationExemption" -> {
                        try {
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                                val power = getSystemService(Context.POWER_SERVICE) as PowerManager
                                if (!power.isIgnoringBatteryOptimizations(packageName)) {
                                    startActivity(Intent(
                                        Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
                                        android.net.Uri.parse("package:$packageName")
                                    ))
                                }
                            }
                            result.success(true)
                        } catch (_: Exception) { result.success(false) }
                    }
                    "dndAccessGranted" -> {
                        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                        result.success(Build.VERSION.SDK_INT < 23 ||
                            manager.isNotificationPolicyAccessGranted)
                    }
                    "requestDndAccess" -> {
                        try {
                            startActivity(Intent(Settings.ACTION_NOTIFICATION_POLICY_ACCESS_SETTINGS))
                            result.success(true)
                        } catch (_: Exception) { result.success(false) }
                    }
"""
s=once(s,a,block+a,"Android special permission channel")
write(p,s)

# Notification settings expose the special permissions with clear reasons.
p="lib/features/settings/presentation/screens/adhan_alerts_screen.dart"
s=read(p)
if "static const MethodChannel _specialAccess" not in s:
    a="class AdhanAlertsScreen extends ConsumerWidget {\n"
    b="""class AdhanAlertsScreen extends ConsumerWidget {
  static const MethodChannel _specialAccess = MethodChannel('muslim/prayer_focus');

  Future<void> _openSpecialAccess(BuildContext context, String method) async {
    try {
      await _specialAccess.invokeMethod<bool>(method);
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر فتح إعداد النظام على هذا الجهاز.')),
        );
      }
    }
  }
"""
    s=once(s,a,b,"special permission UI helper")
a="""          OutlinedButton.icon(
            onPressed: () => _requestFullScreenAccess(context),
            icon: const Icon(Icons.open_in_new),
            label: Text(l10n.fullScreenPermission),
          ),
          const SizedBox(height: 12),
"""
b=a+"""          Card(
            margin: EdgeInsets.zero,
            child: Column(
              children: <Widget>[
                ListTile(
                  leading: const Icon(Icons.layers_outlined),
                  title: const Text('الظهور فوق التطبيقات'),
                  subtitle: const Text('إذن اختياري لنوافذ التطبيق العائمة. تنبيه الأذان بملء الشاشة لا يعتمد عليه.'),
                  trailing: TextButton(
                    onPressed: () => _openSpecialAccess(context, 'requestOverlayPermission'),
                    child: const Text('فتح الإعداد'),
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.battery_saver_outlined),
                  title: const Text('استثناء تحسين البطارية'),
                  subtitle: const Text('اختياري لتحسين موثوقية التنبيهات على بعض الأجهزة. سيطلب Android موافقتك، وقد تتطلب Google Play مبرراً لهذه الصلاحية.'),
                  trailing: TextButton(
                    onPressed: () => _openSpecialAccess(context, 'requestBatteryOptimizationExemption'),
                    child: const Text('طلب الاستثناء'),
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.do_not_disturb_on_outlined),
                  title: const Text('السماح بإدارة عدم الإزعاج'),
                  subtitle: const Text('مطلوب فقط عند تشغيل الكتم التلقائي حول الصلاة.'),
                  trailing: TextButton(
                    onPressed: () => _openSpecialAccess(context, 'requestDndAccess'),
                    child: const Text('فتح الإعداد'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
"""
s=once(s,a,b,"special permission cards")
write(p,s)

# Tasbih screen inspired by the submitted visual: 4 adhkar tabs, separate counters,
# saved state, target completion feedback and tactile bead strand.
write("lib/features/tasbih/presentation/screens/tasbih_screen.dart", """import 'dart:math' as math;
import 'dart:ui' show FontFeature;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

class TasbihScreen extends StatefulWidget {
  const TasbihScreen({super.key});
  @override
  State<TasbihScreen> createState() => _TasbihScreenState();
}

class _Dhikr {
  const _Dhikr(this.ar, this.en, this.goal);
  final String ar;
  final String en;
  final int goal;
}

class _TasbihScreenState extends State<TasbihScreen> {
  static const List<_Dhikr> _items = <_Dhikr>[
    _Dhikr('سُبْحَانَ اللَّه', 'Subhan Allah', 33),
    _Dhikr('الْحَمْدُ لِلَّه', 'Alhamdulillah', 33),
    _Dhikr('لَا إِلَٰهَ إِلَّا اللَّه', 'La ilaha illa Allah', 34),
    _Dhikr('اللَّهُ أَكْبَر', 'Allahu Akbar', 33),
  ];
  final List<int> _count = <int>[0, 0, 0, 0];
  final List<int> _rounds = <int>[0, 0, 0, 0];
  int _active = 0;
  bool _ready = false;

  int get _target => _items[_active].goal;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final SharedPreferences p = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      for (int i = 0; i < _items.length; i++) {
        _count[i] = p.getInt('muslim.tasbih.count.$i') ?? 0;
        _rounds[i] = p.getInt('muslim.tasbih.rounds.$i') ?? 0;
      }
      _active = (p.getInt('muslim.tasbih.active') ?? 0).clamp(0, _items.length - 1);
      _ready = true;
    });
  }

  Future<void> _save() async {
    final SharedPreferences p = await SharedPreferences.getInstance();
    await p.setInt('muslim.tasbih.active', _active);
    for (int i = 0; i < _items.length; i++) {
      await p.setInt('muslim.tasbih.count.$i', _count[i]);
      await p.setInt('muslim.tasbih.rounds.$i', _rounds[i]);
    }
  }

  Future<void> _tap() async {
    if (!_ready) return;
    HapticFeedback.selectionClick();
    setState(() {
      if (_count[_active] + 1 >= _target) {
        _count[_active] = 0;
        _rounds[_active]++;
        HapticFeedback.mediumImpact();
      } else {
        _count[_active]++;
      }
    });
    await _save();
  }

  Future<void> _choose(int index) async {
    setState(() => _active = index);
    await _save();
  }

  Future<void> _reset() async {
    setState(() {
      _count[_active] = 0;
      _rounds[_active] = 0;
    });
    HapticFeedback.heavyImpact();
    await _save();
  }

  @override
  Widget build(BuildContext context) {
    final bool ar = Localizations.localeOf(context).languageCode == 'ar';
    final Color green = Theme.of(context).colorScheme.primary;
    final Color muted = Theme.of(context).colorScheme.onSurface.withOpacity(0.56);
    final double width = MediaQuery.sizeOf(context).width;
    return Scaffold(
      appBar: AppBar(
        title: Text(ar ? 'السبحة' : 'Tasbih'),
        actions: <Widget>[
          IconButton(
            tooltip: ar ? 'تصفير الذكر الحالي' : 'Reset current dhikr',
            onPressed: _reset,
            icon: const Icon(Icons.restart_alt),
          ),
        ],
      ),
      body: SafeArea(
        child: !_ready
            ? const Center(child: CircularProgressIndicator())
            : Column(
                children: <Widget>[
                  SizedBox(
                    height: 116,
                    child: ListView.separated(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      scrollDirection: Axis.horizontal,
                      itemCount: _items.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 9),
                      itemBuilder: (BuildContext context, int index) {
                        final bool selected = index == _active;
                        final _Dhikr item = _items[index];
                        return SizedBox(
                          width: math.max(132.0, width * 0.205),
                          child: Material(
                            color: selected ? green : Theme.of(context).colorScheme.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(22),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(22),
                              onTap: () => _choose(index),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: <Widget>[
                                    Text(
                                      ar ? item.ar : item.en,
                                      textAlign: TextAlign.center,
                                      maxLines: 2,
                                      style: TextStyle(
                                        color: selected ? Colors.white : Theme.of(context).colorScheme.onSurface,
                                        fontWeight: FontWeight.w900,
                                        fontSize: 14,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      ar ? 'الهدف ${item.goal}' : 'Goal ${item.goal}',
                                      style: TextStyle(color: selected ? Colors.white70 : muted, fontWeight: FontWeight.w700, fontSize: 12),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: _tap,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: <Widget>[
                          Container(
                            margin: const EdgeInsets.symmetric(horizontal: 22),
                            width: double.infinity,
                            constraints: const BoxConstraints(minHeight: 150, maxHeight: 205),
                            decoration: BoxDecoration(
                              color: Theme.of(context).colorScheme.surfaceContainerLow,
                              borderRadius: BorderRadius.circular(30),
                              border: Border.all(color: green.withOpacity(0.22), width: 1.4),
                            ),
                            child: Center(
                              child: Padding(
                                padding: const EdgeInsets.all(18),
                                child: Text(
                                  _items[_active].ar,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: width < 380 ? 27 : 34,
                                    height: 1.45,
                                    fontWeight: FontWeight.w900,
                                    color: Theme.of(context).colorScheme.onSurface,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Column(
                            children: <Widget>[
                              Text(
                                '${_count[_active]}',
                                style: TextStyle(
                                  fontSize: width < 380 ? 76 : 92,
                                  height: 1,
                                  fontWeight: FontWeight.w900,
                                  color: green,
                                  fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
                                ),
                              ),
                              const SizedBox(height: 14),
                              Text(
                                ar ? 'الهدف: ${_target}' : 'Target: ${_target}',
                                style: TextStyle(color: muted, fontSize: 18, fontWeight: FontWeight.w800),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                ar ? 'الجولات المكتملة: ${_rounds[_active]}' : 'Completed rounds: ${_rounds[_active]}',
                                style: TextStyle(color: muted, fontSize: 13, fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(height: 10),
                              Text(
                                ar ? 'انقر في أي مكان للتسبيح' : 'Tap anywhere to count',
                                style: TextStyle(color: green, fontSize: 15, fontWeight: FontWeight.w800),
                              ),
                            ],
                          ),
                          SizedBox(
                            height: 120,
                            width: double.infinity,
                            child: CustomPaint(painter: _TasbihBeadsPainter(color: green)),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 0, 18, 14),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _reset,
                            icon: const Icon(Icons.restart_alt),
                            label: Text(ar ? 'تصفير' : 'Reset'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: _tap,
                            icon: const Icon(Icons.touch_app),
                            label: Text(ar ? 'سبّح' : 'Count'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _TasbihBeadsPainter extends CustomPainter {
  const _TasbihBeadsPainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final double bead = (size.width / 17).clamp(22.0, 35.0).toDouble();
    final double y0 = size.height * 0.50;
    for (int i = 0; i < 11; i++) {
      final double t = i / 10;
      final double x = bead + t * (size.width - 2 * bead);
      final double y = y0 + (1 - (t - 0.5).abs() * 2) * 29;
      final Rect bounds = Rect.fromCircle(center: Offset(x, y), radius: bead * 0.78);
      final Paint fill = Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.34, -0.42),
          radius: 0.95,
          colors: <Color>[
            color.withOpacity(0.20),
            color.withOpacity(0.84),
            Color.lerp(color, Colors.black, 0.36)!,
          ],
          stops: const <double>[0, 0.34, 1],
        ).createShader(bounds);
      canvas.drawCircle(Offset(x, y), bead * 0.78, fill);
      canvas.drawCircle(
        Offset(x, y),
        bead * 0.78,
        Paint()..style = PaintingStyle.stroke..strokeWidth = 1.2..color = Colors.white.withOpacity(0.45),
      );
      canvas.drawCircle(
        Offset(x - bead * 0.22, y - bead * 0.25),
        bead * 0.16,
        Paint()..color = Colors.white.withOpacity(0.78),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _TasbihBeadsPainter oldDelegate) => oldDelegate.color != color;
}
""")

# Legal content is readable offline inside the app.
write("lib/features/settings/presentation/screens/legal_document_screen.dart", """import 'package:flutter/material.dart';

enum LegalDocumentKind { privacy, terms }

class LegalDocumentScreen extends StatelessWidget {
  const LegalDocumentScreen({super.key, required this.kind});
  final LegalDocumentKind kind;

  static const List<(String, String)> _privacyAr = <(String, String)>[
    ('1. البيانات والموقع', 'قد يستخدم التطبيق موقعك بعد موافقتك لحساب مواقيت الصلاة واتجاه القبلة والخدمات القريبة. ويُستخدم الموقع في الخلفية فقط عند تشغيل ميزة اختيارية تعتمد على قربك من مسجد، إذا كانت متاحة ومفعّلة. يمكنك رفض الإذن واستخدام موقع يدوي أو افتراضي.'),
    ('2. ما يُحفظ على الجهاز', 'تُحفظ إعدادات اللغة والمظهر والسبحة وعلامات القراءة وحالات تأكيد الصلاة محلياً في بيانات التطبيق. قد تُحذف هذه البيانات عند مسح بيانات التطبيق أو إزالته.'),
    ('3. الأذان والإشعارات', 'تُجدول تنبيهات الأذان والتذكير بالصلاة على النبي عبر نظام الإشعارات في الجهاز. يعتمد وصولها على أذونات النظام وإعدادات الإشعارات والبطارية والشركة المصنّعة.'),
    ('4. الميكروفون', 'تطلب ميزة التحقق من التلاوة إذن الميكروفون عند استخدامها. يُعالج الصوت كتدفق مباشر أثناء الجلسة، ولا تحفظ هذه الميزة الصوت في ملف تسجيل داخل التطبيق.'),
    ('5. الإنترنت والخدمات الخارجية', 'تعمل وظائف كثيرة دون اتصال. عند استخدام البحث عن المساجد أو الخرائط أو المحتوى أو الخدمات المتصلة، تُرسل الطلبات اللازمة إلى مزود الخدمة المعني وتخضع معالجة الطلب لسياسة ذلك المزود.'),
    ('6. الأذونات', 'يمكنك تغيير أذونات الموقع والإشعارات والميكروفون والظهور فوق التطبيقات والبطارية من إعدادات Android. الأذونات الاختيارية ليست لازمة لقراءة القرآن أو استخدام السبحة.'),
    ('7. التواصل والتحديثات', 'لأسئلة الخصوصية تواصل عبر Telegram @mouhamed_ma. معرّف البريد المقدم هو mouhamed.support؛ يلزم نطاق بريد كامل لتفعيل الإرسال إليه. قد تتحدث هذه السياسة عند تغير وظائف التطبيق.'),
  ];

  static const List<(String, String)> _termsAr = <(String, String)>[
    ('1. قبول الشروط', 'باستخدام م | مسلم فإنك توافق على هذه الشروط. إذا لم توافق، فتوقف عن استخدام الوظائف ذات الصلة.'),
    ('2. مواقيت الصلاة', 'تُحسب المواقيت بناءً على الموقع وطريقة الحساب والمذهب والتعديلات المختارة. قد تختلف عن تقويم المسجد أو الجهة الرسمية؛ تحقق من التوقيت المحلي المعتمد، خصوصاً الفجر والمغرب.'),
    ('3. المحتوى الديني', 'القرآن والأذكار والأحاديث والمراجع متاحة للقراءة والتعلم. التطبيق ليس جهة إفتاء ولا بديلاً عن أهل العلم. تحقق من مصادر الحديث والتفسير، ولا تعتمد على إجابة آلية لإصدار حكم شرعي دون مراجعة مصدر موثوق.'),
    ('4. التنبيهات والأذونات', 'قد يؤخر Android الإشعارات أو يمنع فتح الشاشة بسبب إعدادات البطارية أو الشركة المصنعة. لا يضمن التطبيق وصول كل تنبيه في كل الظروف، ولا ينبغي أن يكون بديلاً عن تقويم المسجد أو التنبيه الشخصي.'),
    ('5. الاستخدام المقبول', 'تتعهد باستخدام التطبيق بشكل نظامي، وعدم محاولة تعطيل أمن الجهاز أو الوصول غير المصرح به إلى الخدمات أو إعادة توزيع محتوى محمي دون إذن.'),
    ('6. الخدمات والملكية', 'قد تعتمد بعض الميزات على خرائط أو مزودي محتوى خارجيين وتخضع لشروطهم. تبقى حقوق النصوص والصوتيات والخطوط والمكتبات الخارجية لأصحابها وتراخيصها.'),
    ('7. حدود المسؤولية', 'يُقدّم التطبيق كما هو. لا نضمن خلوه من الانقطاع أو اختلاف الحسابات أو أخطاء الأجهزة. تقع على المستخدم مسؤولية مراجعة إعدادات الموقع وطريقة الحساب والمصادر المحلية.'),
    ('8. التحديث والتواصل', 'قد تتغير هذه الشروط مع تطور التطبيق. للاستفسار تواصل عبر Telegram @mouhamed_ma. معرّف البريد المقدم mouhamed.support يحتاج نطاقاً كاملاً قبل استخدامه كبريد.'),
  ];

  static const List<(String, String)> _privacyEn = <(String, String)>[
    ('1. Location and data', 'With your permission, the app may use your location to calculate prayer times, show the Qibla direction and provide nearby services. Background location is only relevant to an optional mosque-aware silence feature when enabled.'),
    ('2. On-device storage', 'Preferences, tasbih counts, reading markers and prayer confirmations are stored locally in app data. Clearing app data or uninstalling the app may remove them.'),
    ('3. Notifications', 'Adhan alerts and salawat reminders are scheduled through the operating system. Delivery depends on permissions, notification settings, battery management and manufacturer restrictions.'),
    ('4. Microphone', 'The recitation checker uses the microphone while that feature is active. Audio is processed as a live stream and is not saved as a recording file by that feature.'),
    ('5. Online services', 'Many features work offline. Online mosque search, maps, content and update requests are sent to the relevant providers and may be governed by their privacy policies.'),
    ('6. Permissions and contact', 'You can change permissions in Android settings. Optional permissions are not required to read the Qur’an or use the tasbih. Privacy contact: Telegram @mouhamed_ma. The supplied email identifier mouhamed.support needs a full domain to be a usable email address.'),
  ];

  static const List<(String, String)> _termsEn = <(String, String)>[
    ('1. Acceptance', 'By using Muslim, you agree to these terms. If you do not agree, stop using the relevant features.'),
    ('2. Prayer times', 'Times are calculated using location, calculation method, madhhab and adjustments. They may differ from local mosque timetables. Verify local timings, especially Fajr and Maghrib.'),
    ('3. Religious content', 'The Qur’an, adhkar, hadith and references are provided for reading and learning. The app is not a fatwa authority and does not replace qualified scholars. Verify sources before relying on religious rulings or automated answers.'),
    ('4. Notifications', 'Android battery or manufacturer settings may delay notifications or prevent a screen from opening. Delivery is not guaranteed in all circumstances.'),
    ('5. Use and third parties', 'Use the app lawfully. Some features rely on third-party maps or content providers and are subject to their terms and licences. Third-party content remains the property of its respective owners.'),
    ('6. Disclaimer and contact', 'The app is provided as is. Prayer calculations and device behaviour may vary. Verify local settings and trusted timetables. Contact Telegram @mouhamed_ma. The supplied email identifier mouhamed.support needs a full domain.'),
  ];

  @override
  Widget build(BuildContext context) {
    final bool ar = Localizations.localeOf(context).languageCode == 'ar';
    final bool privacy = kind == LegalDocumentKind.privacy;
    final List<(String, String)> sections = ar
        ? (privacy ? _privacyAr : _termsAr)
        : (privacy ? _privacyEn : _termsEn);
    return Scaffold(
      appBar: AppBar(
        title: Text(ar
            ? (privacy ? 'سياسة الخصوصية' : 'شروط الاستخدام')
            : (privacy ? 'Privacy policy' : 'Terms of service')),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 36),
        children: <Widget>[
          Text(ar ? 'م | مسلم — الإصدار 1.0.0' : 'Muslim — Version 1.0.0',
              style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: 6),
          Text(ar ? 'آخر مراجعة: 11 ديسمبر 2026' : 'Last reviewed: 11 December 2026',
              style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 18),
          for (final section in sections)
            Padding(
              padding: const EdgeInsets.only(bottom: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text(section.$1, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900)),
                  const SizedBox(height: 8),
                  SelectableText(section.$2, style: Theme.of(context).textTheme.bodyMedium?.copyWith(height: 1.7)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
""")

# About screen offers the two legal documents and developer contact.
write("lib/features/settings/presentation/screens/about_screen.dart", """import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:awan/core/constants/app_constants.dart';
import 'package:awan/core/l10n/l10n.dart';
import 'package:awan/features/settings/presentation/screens/legal_document_screen.dart';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  static const String _telegram = '@mouhamed_ma';
  static const String _emailId = 'mouhamed.support';

  Future<void> _copy(BuildContext context, String value) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم النسخ')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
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
                    child: Text(AppConstants.appVersion),
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.privacy_tip_outlined),
                  title: const Text('سياسة الخصوصية'),
                  trailing: const Icon(Icons.chevron_left),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => const LegalDocumentScreen(kind: LegalDocumentKind.privacy),
                  )),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.description_outlined),
                  title: const Text('شروط الاستخدام'),
                  trailing: const Icon(Icons.chevron_left),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => const LegalDocumentScreen(kind: LegalDocumentKind.terms),
                  )),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Column(
              children: <Widget>[
                ListTile(
                  leading: const Icon(Icons.send_outlined),
                  title: const Text('التواصل عبر Telegram'),
                  subtitle: const Text(_telegram, textDirection: TextDirection.ltr),
                  trailing: const Icon(Icons.open_in_new),
                  onTap: () => launchUrl(Uri.parse('https://t.me/mouhamed_ma'),
                      mode: LaunchMode.externalApplication),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.email_outlined),
                  title: const Text('البريد الإلكتروني'),
                  subtitle: const Text(_emailId, textDirection: TextDirection.ltr),
                  trailing: IconButton(
                    tooltip: 'نسخ',
                    onPressed: () => _copy(context, _emailId),
                    icon: const Icon(Icons.copy),
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 0, 16, 14),
                  child: Text(
                    'معرّف البريد كما زُوّد به. يلزم إكمال نطاق البريد لتفعيل الإرسال.',
                    textAlign: TextAlign.start,
                    style: TextStyle(fontSize: 12, color: Colors.black54),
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
""")

# Ask for the two user-requested special Android permissions during first-run onboarding.
# Both checks are read-only; opening a system permission screen only happens after
# the user explicitly confirms the explanatory dialog.
p = "lib/features/shell/presentation/app_shell.dart"
shell = read(p)
helper = """  Future<void> _offerOptionalAndroidAccess({
    required String checkMethod,
    required String requestMethod,
    required String titleAr,
    required String detailAr,
    required String titleEn,
    required String detailEn,
  }) async {
    try {
      final bool granted =
          await _prayerFocusChannel.invokeMethod<bool>(checkMethod) ?? false;
      if (granted || !mounted) return;
      final bool ar = Localizations.localeOf(context).languageCode == 'ar';
      final bool? open = await showDialog<bool>(
        context: context,
        builder: (BuildContext dialogContext) => AlertDialog(
          title: Text(ar ? titleAr : titleEn),
          content: Text(ar ? detailAr : detailEn),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(ar ? 'لاحقاً' : 'Not now'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(ar ? 'فتح إعدادات النظام' : 'Open system settings'),
            ),
          ],
        ),
      );
      if (open == true) {
        await _prayerFocusChannel.invokeMethod<void>(requestMethod);
      }
    } catch (_) {
      // Permission pages differ by Android vendor; settings buttons remain available.
    }
  }

"""
if "Future<void> _offerOptionalAndroidAccess" not in shell:
    anchor = "  Future<void> _requestFirstRunPermissions() async {\n"
    shell = once(shell, anchor, helper + anchor, "first-run optional permission helper")

callAnchor = """    try {
      final audio = ref.read(audioManagerServiceProvider);
"""
callBlock = """    await _offerOptionalAndroidAccess(
      checkMethod: 'overlayPermissionGranted',
      requestMethod: 'requestOverlayPermission',
      titleAr: 'الظهور فوق التطبيقات',
      detailAr: 'إذن اختياري لإظهار عناصر م | مسلم العائمة فوق التطبيقات الأخرى. لا يمنح التطبيق صلاحية تجاوز قفل الجهاز، ويمكنك رفضه ومتابعة استخدام القرآن والسبحة.',
      titleEn: 'Display over other apps',
      detailEn: 'Optional access for Muslim floating elements above other apps. You can decline and continue using the Qur’an and tasbih.',
    );
    await _offerOptionalAndroidAccess(
      checkMethod: 'batteryOptimizationExempt',
      requestMethod: 'requestBatteryOptimizationExemption',
      titleAr: 'استثناء تحسين البطارية',
      detailAr: 'يساعد هذا الإذن بعض أجهزة Android على تقليل تأخير الأذان والتذكيرات. سيطلب النظام موافقتك صراحةً، ويمكنك اختيار «لاحقاً».',
      titleEn: 'Battery optimisation exemption',
      detailEn: 'This can reduce adhan and reminder delays on some Android devices. Android asks you to approve it, and you can choose Not now.',
    );
    try {
      final audio = ref.read(audioManagerServiceProvider);
"""
if not callAnchor in shell:
    raise RuntimeError("Could not find first-run audio permission anchor")
shell = once(shell, callAnchor, callBlock, "first-run permission prompts")
write(p, shell)

# The 8-day planner now intentionally has 40 regular adhans plus 40 prayer-focus
# follow-ups. The pre-adhan switch controls only the separate 'reminder:' items.
p = "test/pre_prayer_reminder_test.dart"
test = read(p)
test = once(
    test,
    "      expect(off.length, 40);",
    "      expect(off.length, 80, reason: '40 adhans + 40 prayer-focus follow-ups');",
    "eight-day planner count",
)
test = once(
    test,
    "      expect(off.where((ScheduledAdhan i) => i.isReminder), isEmpty);",
    "      expect(\n"
    "        off.where((ScheduledAdhan i) => i.payload?.startsWith('reminder:') ?? false),\n"
    "        isEmpty,\n"
    "        reason: 'the pre-adhan switch is off; focus follow-ups are separate',\n"
    "      );",
    "pre-adhan disabled assertion",
)
write(p, test)

print("Muslim experience features applied.")
