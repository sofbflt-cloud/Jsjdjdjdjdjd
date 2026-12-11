import 'package:flutter/material.dart';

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
