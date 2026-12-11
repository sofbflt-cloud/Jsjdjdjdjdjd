import 'package:flutter/material.dart';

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
    MapEntry('التقويم الذكي', 'عند منح إذن التقويم، يقرأ التطبيق عناوين وأوقات وأوصاف الأحداث في الفترة التي يعرضها لاكتشاف التعارضات. ويمكنه إضافة أو تحديث كتل الصلاة التي ينشئها المستخدم في التقويم. لا يحتاج حساب مواقيت الصلاة الأساسي إلى إذن التقويم. تتم القراءة والكتابة عبر موفر تقويم Android، وقد يزامن مزود حسابك هذه الأحداث وفق إعداداته. يمكنك رفض الإذن والاستمرار باستخدام بقية التطبيق.'),
    MapEntry('2. التخزين على الجهاز', 'تُحفظ إعدادات التطبيق، واختيارات التنبيهات، وعدّادات السبحة، وحالات تأكيد الصلاة في مساحة التخزين المحلية للتطبيق. قد تُحفظ بعض المواد التي تختار تنزيلها أو فتحها مؤقتاً لتسهيل الاستخدام دون اتصال.'),
    MapEntry('3. الموقع والصلاحيات', 'يطلب التطبيق الموقع عند استخدام الوظائف التي تحتاجه. يمكن إدخال المدينة يدوياً، ولا يطلب إصدار التوزيع العام إذن الموقع في الخلفية. لا يطلب إصدار التوزيع العام صلاحية الظهور فوق التطبيقات أو استثناء تحسين البطارية. تخضع الإشعارات والتنبيهات الدقيقة للأذونات والإعدادات التي يتحكم بها المستخدم في Android.'),
    MapEntry('4. الإشعارات', 'تُجدول مواقيت الأذان والتذكيرات على الجهاز. يتلقى نظام التشغيل أوقات التنبيه ومحتواه لعرض الإشعارات. يمكنك تعطيل الإشعارات أو تغيير أنواعها من إعدادات التطبيق والنظام.'),
    MapEntry('5. الاتصال والخدمات الخارجية', 'قد يتصل التطبيق بالإنترنت عند اختيار البحث عن المساجد أو فتح روابط خارجية أو استخدام خدمة اختيارية تعتمد على الشبكة. عند تفعيل مساعد ذكاء اصطناعي وربطه بخدمة خارجية، تُرسل الرسالة التي تختار إرسالها إلى الخدمة لمعالجتها، وتخضع حينها لسياسة مزود الخدمة. لا ترسل معلومات حساسة في المحادثات.'),
    MapEntry('6. مشاركة البيانات', 'لا يبيع التطبيق بياناتك. لا يرسل التطبيق موقعك إلى خدمة اختيارية إلا عندما تستخدم الوظيفة التي تحتاج تلك الخدمة. قد تعالج الخدمات الخارجية البيانات وفق سياساتها الخاصة، وهي مستقلة عن هذه السياسة.'),
    MapEntry('7. الاحتفاظ والحذف', 'يمكن حذف البيانات المحلية بإزالة التطبيق وبياناته من الجهاز. أما البيانات التي ترسلها إلى خدمة خارجية فتخضع لسياسة الاحتفاظ والحذف لدى تلك الخدمة.'),
    MapEntry('8. الأمان', 'حافظ على تحديث نظام التشغيل ولا تشارك معلومات شخصية أو حساسة داخل الخدمات الخارجية.'),
    MapEntry('9. التواصل', 'للاستفسارات المتعلقة بالخصوصية: تيليجرام @mouhamed_ma. للتواصل: Telegram @mouhamed_ma.'),
  ];
  static const List<MapEntry<String, String>> _privacyEn = <MapEntry<String, String>>[
    MapEntry('1. Data used by the app', 'The app uses location when permission is granted to calculate prayer times and direction. Location may also be used for optional mosque-related or mosque-proximity silence features. Basic prayer-time calculation does not require an account.'),
    MapEntry('Smart calendar', 'When you grant calendar permission, the app reads event titles, times and descriptions in the displayed date range to detect conflicts. It can add or update prayer blocks created by the user. Basic prayer-time calculation does not need calendar access. Reading and writing use the Android Calendar provider; your connected calendar account may sync entries according to its settings. You can decline permission and continue using the rest of the app.'),
    MapEntry('2. Local storage', 'App preferences, alert choices, tasbih counters and prayer confirmations are stored in the app local storage. Some content you choose to download or open may be cached for offline use.'),
    MapEntry('3. Location and permissions', 'Location is requested for features that need it. The public distribution build does not request background location. The public distribution build does not request display-over-other-apps or battery-exemption access. Notifications and exact alarms remain subject to Android permissions and user-controlled system settings.'),
    MapEntry('4. Notifications', 'Prayer alerts and reminders are scheduled on the device. The operating system receives the scheduled time and notification content to display the alert. You can disable or change notifications in app and system settings.'),
    MapEntry('5. Network and third-party services', 'The app may connect to the internet when you search for mosques, open external links or use an optional network service. If an AI assistant is enabled and connected to an external provider, messages you choose to submit are sent to that provider for processing and are subject to its privacy policy. Do not submit sensitive information.'),
    MapEntry('6. Sharing', 'The app does not sell your data. Location is sent to an optional service only when you use a feature that needs that service. Third-party services process data under their own policies.'),
    MapEntry('7. Retention and deletion', 'Local app data can be removed by uninstalling the app and its data. Data sent to an external service is subject to that service retention and deletion rules.'),
    MapEntry('8. Security', 'Keep your operating system up to date and do not submit sensitive personal information to external services.'),
    MapEntry('9. Contact', 'Privacy questions: Telegram @mouhamed_ma. Contact: Telegram @mouhamed_ma.'),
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
    MapEntry('9. التواصل', 'للدعم والملاحظات: تيليجرام @mouhamed_ma. للتواصل: Telegram @mouhamed_ma.'),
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
    MapEntry('9. Contact', 'Support: Telegram @mouhamed_ma. Contact: Telegram @mouhamed_ma.'),
  ];
}
