#!/usr/bin/env python3
"""Public-distribution hardening and reader/adhan UX pass."""
from __future__ import annotations
import os, re, sys
from pathlib import Path

ROOT = Path(sys.argv[1] if len(sys.argv) > 1 else "apps/noor")

def read(path: str) -> str:
    return (ROOT / path).read_text(encoding="utf-8-sig")

def write(path: str, content: str) -> None:
    target = ROOT / path
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_text(content, encoding="utf-8")

def once(source: str, old: str, new: str, label: str) -> str:
    count = source.count(old)
    if count != 1:
        raise RuntimeError(f"{label}: expected one match, found {count}")
    return source.replace(old, new, 1)

# Monotonic build number with a semantic version bump.
run_no = re.sub(r"\D", "", os.environ.get("GITHUB_RUN_NUMBER", "")) or "1"
pubspec = read("pubspec.yaml")
pubspec, count = re.subn(
    r"(?m)^version:\s*1\.\d+\.\d+\+\d+\s*$",
    f"version: 1.1.0+{run_no}",
    pubspec,
    count=1,
)
if count != 1:
    raise RuntimeError("Could not set pubspec version 1.1.0+CI")
write("pubspec.yaml", pubspec)
constants = read("lib/core/constants/app_constants.dart")
constants, count = re.subn(
    r"static const String appVersion = '[^']+';",
    "static const String appVersion = '1.1.0';",
    constants,
    count=1,
)
if count == 1:
    write("lib/core/constants/app_constants.dart", constants)

# Adhan test controls: screen preview plus playback of the chosen sound.
adhan_path = "lib/features/settings/presentation/screens/adhan_alerts_screen.dart"
adhan = read(adhan_path)
adhan = once(
    adhan,
    """          _SoundPicker(
            title: l10n.adhanSoundTitle,""",
    """          _AdhanTestCard(sound: settings.adhanSound),
          SizedBox(height: 14.h),
          _SoundPicker(
            title: l10n.adhanSoundTitle,""",
    "insert adhan test card",
)
old_permissions_ui = """          OutlinedButton.icon(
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
"""
adhan = adhan.replace(old_permissions_ui, "")
helper_start = adhan.find("  static const MethodChannel _focusChannel")
helper_end = adhan.find("  Future<void> _setAdhanSound", helper_start)
if helper_start >= 0 and helper_end > helper_start:
    adhan = adhan[:helper_start] + adhan[helper_end:]
adhan = adhan.replace("import 'package:flutter/services.dart';\n", "")
adhan += r'''

class _AdhanTestCard extends ConsumerStatefulWidget {
  const _AdhanTestCard({required this.sound});
  final AdhanSound sound;

  @override
  ConsumerState<_AdhanTestCard> createState() => _AdhanTestCardState();
}

class _AdhanTestCardState extends ConsumerState<_AdhanTestCard> {
  bool _playing = false;

  @override
  void dispose() {
    if (_playing) ref.read(soundPreviewServiceProvider).stop();
    super.dispose();
  }

  Future<void> _playSound() async {
    final SoundPreviewService service = ref.read(soundPreviewServiceProvider);
    try {
      if (_playing) {
        await service.stop();
        if (mounted) setState(() => _playing = false);
      } else {
        await service.play(widget.sound);
        if (mounted) setState(() => _playing = true);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _playing = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذّر تشغيل معاينة الأذان.')),
        );
      }
    }
  }

  void _showScreenPreview() {
    final bool ar = Localizations.localeOf(context).languageCode == 'ar';
    final String time = TimeOfDay.now().format(context);
    showDialog<void>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF10251F),
        title: Text(
          ar ? 'معاينة شاشة الأذان' : 'Adhan screen preview',
          style: const TextStyle(color: Colors.white),
          textAlign: TextAlign.center,
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Icon(Icons.mosque_outlined, size: 58, color: Color(0xFFD8B66A)),
            const SizedBox(height: 14),
            Text(
              ar ? 'حان الآن وقت صلاة العصر' : 'It is time for Asr prayer',
              style: const TextStyle(
                color: Color(0xFFD8B66A),
                fontSize: 23,
                fontWeight: FontWeight.w800,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 10),
            Text(
              time,
              textDirection: TextDirection.ltr,
              style: const TextStyle(color: Colors.white, fontSize: 32),
            ),
            const SizedBox(height: 12),
            Text(
              ar
                  ? 'حيّ على الصلاة، حيّ على الفلاح'
                  : 'Come to prayer. Come to success.',
              style: const TextStyle(color: Color(0xFFE7E0CF), height: 1.7),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 10),
            Text(
              ar
                  ? 'هذه معاينة شكلية ولا تضبط منبهاً حقيقياً.'
                  : 'Visual preview only; no alarm is scheduled.',
              style: const TextStyle(color: Color(0xFFB5C4BA), fontSize: 11),
              textAlign: TextAlign.center,
            ),
          ],
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () async {
              await ref.read(soundPreviewServiceProvider).stop();
            },
            child: Text(ar ? 'إيقاف الصوت' : 'Stop sound'),
          ),
          FilledButton.icon(
            onPressed: () async {
              await ref.read(soundPreviewServiceProvider).play(widget.sound);
            },
            icon: const Icon(Icons.volume_up),
            label: Text(ar ? 'تشغيل الأذان' : 'Play adhan'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool ar = Localizations.localeOf(context).languageCode == 'ar';
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                const Icon(Icons.campaign_outlined),
                const SizedBox(width: 9),
                Text(
                  ar ? 'اختبار الأذان' : 'Adhan test',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              ar
                  ? 'عاين شاشة الأذان واستمع إلى الصوت المختار قبل حفظ الإعدادات.'
                  : 'Preview the adhan screen and listen to the selected sound.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                FilledButton.icon(
                  onPressed: _showScreenPreview,
                  icon: const Icon(Icons.phone_android),
                  label: Text(ar ? 'اختبار شاشة الأذان' : 'Test adhan screen'),
                ),
                OutlinedButton.icon(
                  onPressed: _playSound,
                  icon: Icon(_playing ? Icons.stop : Icons.volume_up),
                  label: Text(
                    _playing
                        ? (ar ? 'إيقاف الصوت' : 'Stop sound')
                        : (ar ? 'اختبار صوت الأذان' : 'Test adhan sound'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              ar
                  ? 'المعاينة لا تختبر إذن ملء الشاشة في Android ولا تنشئ تنبيهاً مجدولاً.'
                  : 'This does not test Android full-screen access or schedule an alert.',
              style: Theme.of(context).textTheme.labelSmall,
            ),
          ],
        ),
      ),
    );
  }
}
'''
write(adhan_path, adhan)

# Quran: persistent progress and page/surah navigation controls.
quran_path = "lib/features/quran_tafseer/presentation/screens/quran_reader_screen.dart"
quran = read(quran_path)
body_old = """      body: _mode == QuranReaderMode.pages
          ? _buildPagesMode(
              text, index, appearance, marker, numbering, similarIds)
          : _buildSurahMode(
              text, index, appearance, marker, numbering, similarIds),"""
body_new = """      body: Column(
        children: <Widget>[
          Builder(
            builder: (BuildContext context) {
              final AyahRef? ref = _mode == QuranReaderMode.pages
                  ? index.firstRefOfPage(_currentPage)
                  : AyahRef(_currentSurah, _currentAyah);
              final int surahId = ref?.surah ?? _currentSurah;
              final Surah surah = text.surah(surahId);
              final double progress = _mode == QuranReaderMode.pages
                  ? (_currentPage / index.pageCount).clamp(0.0, 1.0).toDouble()
                  : (_currentAyah / surah.ayahCount).clamp(0.0, 1.0).toDouble();
              final String line = _mode == QuranReaderMode.pages
                  ? l10n.page + ' ' + arabicDigits(_currentPage) + ' / ' +
                      arabicDigits(index.pageCount)
                  : l10n.ayahWord + ' ' + arabicDigits(_currentAyah) + ' / ' +
                      arabicDigits(surah.ayahCount);
              return Container(
                margin: const EdgeInsets.fromLTRB(12, 8, 12, 2),
                padding: const EdgeInsets.fromLTRB(12, 7, 12, 9),
                decoration: BoxDecoration(
                  color: appearance.palette.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: appearance.palette.divider),
                ),
                child: Column(
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Icon(Icons.menu_book_rounded, color: appearance.palette.accent),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                surah.nameAr,
                                style: TextStyle(
                                  fontFamily: appearance.font.family,
                                  fontFamilyFallback: kQuranFallback,
                                  color: appearance.palette.text,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                line,
                                style: TextStyle(
                                  color: appearance.palette.dim,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          tooltip: Localizations.localeOf(context).languageCode == 'ar'
                              ? 'السابق'
                              : 'Previous',
                          onPressed: () {
                            if (_mode == QuranReaderMode.pages) {
                              if (_currentPage > 1) {
                                _pageController?.previousPage(
                                  duration: const Duration(milliseconds: 200),
                                  curve: Curves.easeOut,
                                );
                              }
                            } else if (_currentSurah > 1) {
                              _scrollController?.jumpTo(0);
                              setState(() {
                                _currentSurah--;
                                _currentAyah = 1;
                              });
                            }
                          },
                          icon: Icon(Icons.chevron_left, color: appearance.palette.accent),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          tooltip: Localizations.localeOf(context).languageCode == 'ar'
                              ? 'التالي'
                              : 'Next',
                          onPressed: () {
                            if (_mode == QuranReaderMode.pages) {
                              if (_currentPage < index.pageCount) {
                                _pageController?.nextPage(
                                  duration: const Duration(milliseconds: 200),
                                  curve: Curves.easeOut,
                                );
                              }
                            } else if (_currentSurah < 114) {
                              _scrollController?.jumpTo(0);
                              setState(() {
                                _currentSurah++;
                                _currentAyah = 1;
                              });
                            }
                          },
                          icon: Icon(Icons.chevron_right, color: appearance.palette.accent),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(
                        value: progress,
                        minHeight: 4,
                        color: appearance.palette.accent,
                        backgroundColor: appearance.palette.divider,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
          Expanded(
            child: _mode == QuranReaderMode.pages
                ? _buildPagesMode(
                    text, index, appearance, marker, numbering, similarIds)
                : _buildSurahMode(
                    text, index, appearance, marker, numbering, similarIds),
          ),
        ],
      ),"""
quran = once(quran, body_old, body_new, "add Quran progress/navigation bar")
quran = once(
    quran,
    """                color: palette.surface,
                border: Border.all(color: palette.divider, width: 1.2),
                borderRadius: BorderRadius.circular(22),""",
    """                color: palette.surface,
                border: Border.all(color: palette.accent.withOpacity(0.40), width: 1.5),
                borderRadius: BorderRadius.circular(24),""",
    "refine Quran Mushaf frame",
)
quran = once(
    quran,
    """                      _PageHeading(
                        appearance: appearance,
                        surahName: refs.isEmpty ? '' : text.surah(refs.first.surah).nameAr,
                        juz: refs.isEmpty ? 1 : (index.positionOf(refs.first.surah, refs.first.ayah)?.juz ?? 1),
                        page: page,
                        pageLabel: l10n.page,
                        juzLabel: l10n.juz,
                      ),
                      if (refs.isNotEmpty""",
    """                      _PageHeading(
                        appearance: appearance,
                        surahName: refs.isEmpty ? '' : text.surah(refs.first.surah).nameAr,
                        juz: refs.isEmpty ? 1 : (index.positionOf(refs.first.surah, refs.first.ayah)?.juz ?? 1),
                        page: page,
                        pageLabel: l10n.page,
                        juzLabel: l10n.juz,
                      ),
                      const SizedBox(height: 10),
                      Center(
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: <Widget>[
                            Container(width: 34, height: 1, color: palette.divider),
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 9),
                              child: Icon(Icons.auto_awesome, size: 15, color: palette.accent),
                            ),
                            Container(width: 34, height: 1, color: palette.divider),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      if (refs.isNotEmpty""",
    "add Quran page ornament",
)
write(quran_path, quran)

# Never leave an empty hole when this offline tafsir edition has no entry for
# the selected verse. A clear, localized empty state is better than a blank row.
tafsir_path = "lib/features/quran_tafseer/presentation/widgets/tafsir_sheet.dart"
tafsir = read(tafsir_path)
tafsir = once(
    tafsir,
    """                Text(
                  value.textFor(aref.surah, aref.ayah) ?? '',
                  textDirection: TextDirection.rtl,
                  textAlign: TextAlign.justify,
                  style: TextStyle(
                    fontSize: appearance.tafsirSize,
                    height: 1.85,
                    color: palette.text,
                  ),
                ),""",
    """                Builder(
                  builder: (BuildContext context) {
                    final String commentary =
                        value.textFor(aref.surah, aref.ayah)?.trim() ?? '';
                    if (commentary.isEmpty) {
                      final bool isArabic =
                          Localizations.localeOf(context).languageCode == 'ar';
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Text(
                          isArabic
                              ? 'لا يتوفر تفسير لهذه الآية ضمن النسخة المحمّلة.'
                              : 'No tafsir is available for this verse in the downloaded edition.',
                          textDirection:
                              isArabic ? TextDirection.rtl : TextDirection.ltr,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: appearance.tafsirSize * 0.88,
                            height: 1.7,
                            color: palette.dim,
                          ),
                        ),
                      );
                    }
                    return Text(
                      commentary,
                      textDirection: TextDirection.rtl,
                      textAlign: TextAlign.justify,
                      style: TextStyle(
                        fontSize: appearance.tafsirSize,
                        height: 1.85,
                        color: palette.text,
                      ),
                    );
                  },
                ),""",
    "show a localized offline empty state for missing tafsir",
)
write(tafsir_path, tafsir)

# Optional Google Play upload key. Private material is supplied at build time;
# the keystore is never committed to the repository.
gradle_path = "android/app/build.gradle"
gradle = read(gradle_path)
gradle = once(
    gradle,
    "    buildTypes {",
    """    signingConfigs {
        // Stable cached sideload key: never depend on an ephemeral runner debug key.
        if (System.getenv("ANDROID_UPLOAD_KEYSTORE_PATH")) {
            release {
                storeFile file(System.getenv("ANDROID_UPLOAD_KEYSTORE_PATH"))
                storePassword System.getenv("ANDROID_UPLOAD_KEYSTORE_PASSWORD")
                keyAlias System.getenv("ANDROID_UPLOAD_KEY_ALIAS")
                keyPassword System.getenv("ANDROID_UPLOAD_KEY_PASSWORD")
                enableV1Signing = true
                enableV2Signing = true
            }
        } else {
            sideload {
                storeFile file(System.getenv("ANDROID_SIDELOAD_KEYSTORE_PATH"))
                storePassword System.getenv("ANDROID_SIDELOAD_KEYSTORE_PASSWORD")
                keyAlias System.getenv("ANDROID_SIDELOAD_KEY_ALIAS")
                keyPassword System.getenv("ANDROID_SIDELOAD_KEY_PASSWORD")
                enableV1Signing = true
                enableV2Signing = true
            }
        }
    }

    buildTypes {""",
    "add optional Play signing config",
)
gradle = once(
    gradle,
    "            signingConfig = signingConfigs.debug",
    """            signingConfig = System.getenv("ANDROID_UPLOAD_KEYSTORE_PATH")
                ? signingConfigs.release
                : signingConfigs.sideload""",
    "choose Play or CI sideload signing",
)
write(gradle_path, gradle)

# Android 16 / API 36 is required for new Google Play apps and updates
# from 31 August 2026. Keep compile and target SDK levels aligned.
gradle = once(gradle, "    compileSdk = 35", "    compileSdk = 36", "set compileSdk 36")
gradle = once(
    gradle,
    "        targetSdk = flutter.targetSdkVersion",
    "        targetSdk = 36",
    "set targetSdk 36",
)
write(gradle_path, gradle)

# Public Play profile: remove permissions not essential to core usage.
manifest_path = "android/app/src/main/AndroidManifest.xml"
manifest = read(manifest_path)
for permission in (
    "android.permission.REQUEST_INSTALL_PACKAGES",
    "android.permission.USE_EXACT_ALARM",
    "android.permission.ACCESS_BACKGROUND_LOCATION",
    "android.permission.REQUEST_IGNORE_BATTERY_OPTIMIZATIONS",
    "android.permission.SYSTEM_ALERT_WINDOW",
):
    manifest = re.sub(
        rf'(?m)^\s*<uses-permission android:name="{re.escape(permission)}"\s*/>\s*\n?',
        "",
        manifest,
    )
write(manifest_path, manifest)

# Store build updates are informational; APK self-install is not exposed.
write(
    "lib/features/updates/presentation/widgets/update_card.dart",
    r'''import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

class UpdateCard extends StatelessWidget {
  const UpdateCard({super.key});

  static final Uri _releaseUri = Uri.parse(
    'https://github.com/sofbflt-cloud/Jsjdjdjdjdjd/releases/latest',
  );

  Future<void> _openReleases(BuildContext context) async {
    final bool opened = await launchUrl(
      _releaseUri,
      mode: LaunchMode.externalApplication,
    );
    if (!opened && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open the release page.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool ar = Localizations.localeOf(context).languageCode == 'ar';
    return Card(
      child: ListTile(
        leading: const Icon(Icons.system_update_alt),
        title: Text(ar ? 'تحديثات التطبيق' : 'App updates'),
        subtitle: Text(
          ar
              ? 'اعرف آخر إصدار من صفحة الإصدارات الرسمية. لا يثبّت التطبيق ملفات APK بنفسه.'
              : 'See the official release page. The app does not install APK files itself.',
        ),
        trailing: const Icon(Icons.open_in_new),
        onTap: () => _openReleases(context),
      ),
    );
  }
}
''',
)

# Remove the incomplete email-like handle from About; retain Telegram.
about_path = "lib/features/settings/presentation/screens/about_screen.dart"
about = read(about_path).replace("import 'package:flutter/services.dart';\n", "")
copy_start = about.find("  Future<void> _copyEmailHandle(BuildContext context) async {")
if copy_start >= 0:
    copy_end = about.find("\n  }\n", copy_start)
    if copy_end < 0:
        raise RuntimeError("About screen email handler terminator not found")
    about = about[:copy_start] + about[copy_end + 5:]
old_contact = """                ListTile(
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
                ),"""
new_contact = """                ListTile(
                  leading: const Icon(Icons.support_agent_outlined),
                  title: Text(
                    Localizations.localeOf(context).languageCode == 'ar'
                        ? 'الدعم والتواصل'
                        : 'Support and contact',
                  ),
                  subtitle: const Text('@mouhamed_ma', textDirection: TextDirection.ltr),
                  trailing: const Icon(Icons.open_in_new),
                  onTap: () => launchUrl(
                    Uri.parse('https://t.me/mouhamed_ma'),
                    mode: LaunchMode.externalApplication,
                  ),
                ),"""
about = once(about, old_contact, new_contact, "replace incomplete About contact")
write(about_path, about)

# Update mobile privacy wording in English and Arabic. The root PRIVACY.md and
# docs/privacy/index.html carry the full public policy.
legal_path = "lib/features/settings/presentation/screens/legal_document_screen.dart"
legal = read(legal_path)
legal = legal.replace(
    'صلاحية الموقع في الخلفية لا تُستخدم إلا عند تفعيل ميزة الصمت المرتبطة بالموقع.',
    'يمكن إدخال المدينة يدوياً، ولا يطلب إصدار التوزيع العام إذن الموقع في الخلفية.',
).replace(
    'Background location is used only when the mosque-proximity silence feature is enabled.',
    'The public distribution build does not request background location.',
).replace(
    'معرّف البريد المقدم للمطوّر هو mouhamed.support، ولم يُحدّد نطاق البريد بعد.',
    'للتواصل: Telegram @mouhamed_ma.',
).replace(
    'The developer supplied the email handle mouhamed.support without an email domain.',
    'Contact: Telegram @mouhamed_ma.',
).replace(
    'معرّف البريد المقدم هو mouhamed.support، ويحتاج إلى نطاق بريد كامل قبل استخدامه كعنوان مراسلة.',
    'للتواصل: Telegram @mouhamed_ma.',
).replace(
    'The supplied email handle is mouhamed.support; a complete email domain is still required.',
    'Contact: Telegram @mouhamed_ma.',
)
write(legal_path, legal)

# Standalone policy/terms files for the repository.
write("PRIVACY.md", """# سياسة الخصوصية — م | مسلم

**آخر تحديث: 11 ديسمبر 2026**

م | مسلم تطبيق مستقل لمواقيت الصلاة والقرآن والأذكار. لا يتطلب إنشاء حساب لوظائفه الأساسية.

## الموقع الجغرافي
يستخدم التطبيق الموقع عند اختيار تحديد الموقع لحساب مواقيت الصلاة والقبلة. يمكن إدخال المدينة أو الإحداثيات يدوياً. قد تتصل ميزات البحث الاختيارية عن المساجد بخدمات خرائط أو بحث خارجية عند استخدامها.

## الصوت والميكروفون
تعمل ميزة التحقق من التلاوة بعد أن يبدأها المستخدم. تتم معالجة الصوت الحي على الجهاز ولا تنشئ الميزة ملف تسجيل ولا ترفع التلاوة وفق تصميمها الحالي. يمكن رفض إذن الميكروفون وعدم استخدام الميزة.

## التخزين والإشعارات
تُحفظ الإعدادات وعلامة القراءة وعدّادات التسبيح محلياً. تُجدول تنبيهات الصلاة محلياً على الجهاز بواسطة Android. حذف التطبيق وبياناته يزيل البيانات المحلية.

## الشبكة والخدمات الخارجية
قد يستخدم التطبيق الشبكة عند البحث عن المساجد أو فتح روابط خارجية أو تنزيل مواد يختارها المستخدم. قد تستقبل الخدمات الخارجية عنوان IP ومعلومات الطلب الاعتيادية، وتخضع المعالجة لسياساتها الخاصة.

## الحسابات والبيانات
لا يتطلب التطبيق حساباً أو كلمة مرور ولا يطلب بيانات دفع. لا توجد في النسخة الحالية ميزة حساب شخصي أو مزامنة حسابات بين الأجهزة. لا نبيع البيانات الشخصية. يجب الإفصاح عن أي SDK أو خدمة خارجية جديدة في هذه السياسة وقسم أمان البيانات قبل نشر إصدار يتضمنها.

## الاحتفاظ والحذف
تبقى البيانات المحلية حتى حذفها أو حذف التطبيق وبياناته. أما سجلات الاتصال لدى الخدمات الخارجية فتخضع لسياسات تلك الجهات.

## التواصل
للاستفسارات وطلبات الخصوصية: [Telegram @mouhamed_ma](https://t.me/mouhamed_ma).

قبل النشر التجاري، أضف بيانات جهة النشر القانونية ووسيلة تواصل دائمة وصالحة إلى صفحة المتجر وهذه السياسة.
""")
write("TERMS.md", """# شروط الاستخدام — م | مسلم

**آخر تحديث: 11 ديسمبر 2026**

1. باستخدام التطبيق فإنك توافق على هذه الشروط.
2. مواقيت الصلاة تقديرية وتعتمد على الموقع وطريقة الحساب وإعدادات التوقيت؛ راجع المسجد أو الجهة المحلية المعتمدة.
3. المصحف والأذكار والأحاديث أدوات للقراءة والتذكّر وليست فتوى أو بديلاً عن أهل العلم.
4. وصول الإشعارات يعتمد على أذونات Android وإعدادات الطاقة والشركة المصنّعة، ولا يمكن ضمان توقيت مطلق.
5. احترام تراخيص النصوص والتلاوات والترجمات والكتب والخدمات الخارجية مسؤولية أساسية عند الاستخدام أو إعادة التوزيع.
6. الروابط والخدمات الخارجية تخضع لشروط مقدميها.
7. يُقدّم التطبيق كما هو، وقد تتغير وظائفه بسبب تحديثات النظام والخدمات الخارجية.
8. للدعم: [Telegram @mouhamed_ma](https://t.me/mouhamed_ma).
""")

# Publishable HTML policy pages. Repository Pages must be enabled in Settings.
write("docs/privacy/index.html", """<!doctype html><html lang="ar" dir="rtl"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>سياسة الخصوصية | م | مسلم</title><style>
body{margin:0;background:#faf9f5;color:#21322a;font:17px/1.9 system-ui,sans-serif}main{max-width:850px;margin:40px auto;padding:28px;background:#fff;border:1px solid #e4e8e2;border-radius:22px}h1{color:#17664e}h2{margin-top:28px;font-size:1.15rem}a{color:#17664e}.en{direction:ltr;text-align:left;border-top:1px solid #e4e8e2;margin-top:38px;padding-top:20px}
</style></head><body><main><h1>سياسة الخصوصية — م | مسلم</h1><p>آخر تحديث: 11 ديسمبر 2026</p>
<p>م | مسلم تطبيق مستقل لمواقيت الصلاة والقرآن والأذكار. لا يتطلب حساباً لوظائفه الأساسية.</p>
<h2>الموقع الجغرافي</h2><p>يستخدم التطبيق الموقع عند اختيار تحديد الموقع لحساب مواقيت الصلاة والقبلة. يمكن إدخال المدينة أو الإحداثيات يدوياً. قد تتصل ميزات البحث الاختيارية عن المساجد بخدمات خارجية عند استخدامها.</p>
<h2>الصوت والميكروفون</h2><p>ميزة التحقق من التلاوة تعمل بعد أن يبدأها المستخدم. تتم معالجة الصوت الحي على الجهاز ولا تنشئ الميزة ملف تسجيل ولا ترفع التلاوة وفق تصميمها الحالي.</p>
<h2>التخزين والإشعارات</h2><p>تُحفظ الإعدادات وعلامة القراءة وعدّادات التسبيح محلياً. تُجدول تنبيهات الصلاة على الجهاز بواسطة Android. حذف التطبيق وبياناته يزيل البيانات المحلية.</p>
<h2>الشبكة والخدمات الخارجية</h2><p>قد يستخدم التطبيق الشبكة عند البحث عن المساجد أو فتح روابط خارجية أو تنزيل مواد تختارها. قد تستقبل الخدمات الخارجية عنوان IP ومعلومات الطلب الاعتيادية، وتخضع المعالجة لسياساتها.</p>
<h2>الحسابات والبيانات</h2><p>لا يتطلب التطبيق حساباً أو كلمة مرور ولا يطلب بيانات دفع. لا توجد ميزة حساب شخصي أو مزامنة حسابات في الإصدار الحالي. لا نبيع البيانات الشخصية. يجب الإفصاح عن أي SDK أو خدمة مستقبلية في هذه السياسة وفي قسم أمان البيانات.</p>
<h2>التواصل</h2><p>للاستفسارات: <a href="https://t.me/mouhamed_ma">Telegram @mouhamed_ma</a>. يجب إضافة بيانات جهة النشر القانونية ووسيلة تواصل دائمة قبل النشر التجاري.</p>
<section class="en" lang="en"><h1>Privacy policy — M | Muslim</h1><p>Last updated: 11 December 2026</p>
<p>M | Muslim is an independent prayer-time, Qur’an and remembrance app. No account is required for core features.</p>
<h2>Location</h2><p>When automatic location is selected, the app uses device location to calculate prayer times and Qibla direction. A city or coordinates can be entered manually. Optional mosque-search features may connect to external providers when used.</p>
<h2>Microphone</h2><p>The recitation-check feature starts only after the user initiates it. Live audio is processed on-device; the current design does not create a recording or upload the recitation.</p>
<h2>Local data and network</h2><p>Settings, reading position and tasbih counters are stored locally. Prayer alerts are scheduled on-device. External services may receive an IP address and standard request metadata when used. Their policies apply.</p>
<h2>Accounts and contact</h2><p>The current release does not require accounts or payment details. We do not sell personal data. New SDKs or services must be disclosed before release. Contact: <a href="https://t.me/mouhamed_ma">Telegram @mouhamed_ma</a>. Add publisher legal identity and durable contact details before publication.</p></section></main></body></html>""")
write("docs/terms/index.html", """<!doctype html><html lang="ar" dir="rtl"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>شروط الاستخدام | م | مسلم</title><style>body{margin:0;background:#faf9f5;color:#21322a;font:17px/1.9 system-ui,sans-serif}main{max-width:850px;margin:40px auto;padding:28px;background:#fff;border:1px solid #e4e8e2;border-radius:22px}h1,a{color:#17664e}</style></head><body><main><h1>شروط الاستخدام — م | مسلم</h1><p>آخر تحديث: 11 ديسمبر 2026</p><ol><li>باستخدام التطبيق فإنك توافق على هذه الشروط.</li><li>مواقيت الصلاة تقديرية وتعتمد على الموقع وطريقة الحساب؛ راجع المسجد أو الجهة المحلية المعتمدة.</li><li>المصحف والأذكار والأحاديث أدوات للقراءة والتذكّر وليست فتوى أو بديلاً عن أهل العلم.</li><li>وصول الإشعارات يعتمد على أذونات Android وإعدادات الطاقة والشركة المصنّعة.</li><li>احترم تراخيص النصوص والتلاوات والترجمات والكتب والخدمات الخارجية.</li><li>الروابط والخدمات الخارجية تخضع لشروط مقدميها.</li><li>يُقدّم التطبيق كما هو وقد تتغير وظائفه بسبب تحديثات النظام والخدمات الخارجية.</li></ol><p>الدعم: <a href="https://t.me/mouhamed_ma">Telegram @mouhamed_ma</a>.</p></main></body></html>""")


# Prominent disclosure before Android calendar permission is requested.
calendar_screen_path = "lib/features/smart_calendar/presentation/screens/smart_calendar_screen.dart"
calendar_screen = read(calendar_screen_path)
permission_start = calendar_screen.index("class _PermissionCardState")
permission_end = calendar_screen.index("class _ConfigCard", permission_start)
permission_widget = calendar_screen[permission_start:permission_end]
permission_widget = once(
    permission_widget,
    """            const SizedBox(height: 12),
            FilledButton.tonal(""",
    """            const SizedBox(height: 10),
            Text(
              Localizations.localeOf(context).languageCode == 'ar'
                  ? 'عند السماح، يقرأ التطبيق عناوين وأوقات وأوصاف أحداث التقويم في الفترة المعروضة لاكتشاف التعارضات. ويمكنه إضافة أو تحديث كتل الصلاة التي تنشئها هنا. لا يحتاج التطبيق إلى التقويم لمواقيت الصلاة الأساسية. يستخدم التطبيق تقويم Android، وقد يزامن حساب التقويم المرتبط الأحداث وفق إعداداته. يمكنك رفض الإذن ومواصلة استخدام بقية التطبيق.'
                  : 'When allowed, the app reads calendar event titles, times and descriptions in the displayed range to detect conflicts. It can add or update prayer blocks you create here. Calendar access is not needed for basic prayer times. Android Calendar or your linked calendar account may sync these entries according to its own settings. You may decline and keep using the rest of the app.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                height: 1.55,
              ),
            ),
            const SizedBox(height: 12),
            FilledButton.tonal(""",
    "add prominent smart-calendar permission disclosure",
)
calendar_screen = (
    calendar_screen[:permission_start]
    + permission_widget
    + calendar_screen[permission_end:]
)
write(calendar_screen_path, calendar_screen)

# Include calendar access in the in-app privacy document (Arabic and English).
legal_path = "lib/features/settings/presentation/screens/legal_document_screen.dart"
legal = read(legal_path)
arabic_first = "    MapEntry('1. البيانات التي يستخدمها التطبيق', 'يستخدم التطبيق بيانات الموقع عند منح الإذن لحساب مواقيت الصلاة وتحديد الاتجاه، وقد يستخدم الموقع عند تفعيل ميزات مرتبطة بالمساجد أو الصمت قرب المسجد. لا يحتاج حساب مواقيت الصلاة الأساسي إلى إنشاء حساب مستخدم.'),"
arabic_calendar = "    MapEntry('التقويم الذكي', 'عند منح إذن التقويم، يقرأ التطبيق عناوين وأوقات وأوصاف الأحداث في الفترة التي يعرضها لاكتشاف التعارضات. ويمكنه إضافة أو تحديث كتل الصلاة التي ينشئها المستخدم في التقويم. لا يحتاج حساب مواقيت الصلاة الأساسي إلى إذن التقويم. تتم القراءة والكتابة عبر موفر تقويم Android، وقد يزامن مزود حسابك هذه الأحداث وفق إعداداته. يمكنك رفض الإذن والاستمرار باستخدام بقية التطبيق.'),"
legal = once(legal, arabic_first, arabic_first + "\n" + arabic_calendar, "add Arabic in-app calendar privacy disclosure")
english_first = "    MapEntry('1. Data used by the app', 'The app uses location when permission is granted to calculate prayer times and direction. Location may also be used for optional mosque-related or mosque-proximity silence features. Basic prayer-time calculation does not require an account.'),"
english_calendar = "    MapEntry('Smart calendar', 'When you grant calendar permission, the app reads event titles, times and descriptions in the displayed date range to detect conflicts. It can add or update prayer blocks created by the user. Basic prayer-time calculation does not need calendar access. Reading and writing use the Android Calendar provider; your connected calendar account may sync entries according to its settings. You can decline permission and continue using the rest of the app.'),"
legal = once(legal, english_first, english_first + "\n" + english_calendar, "add English in-app calendar privacy disclosure")

legal = legal.replace(
    "صلاحيات الإشعارات والظهور فوق التطبيقات وعدم تحسين البطارية اختيارية ويقرر المستخدم منحها من إعدادات Android.",
    "لا يطلب إصدار التوزيع العام صلاحية الظهور فوق التطبيقات أو استثناء تحسين البطارية. تخضع الإشعارات والتنبيهات الدقيقة للأذونات والإعدادات التي يتحكم بها المستخدم في Android.",
)
legal = legal.replace(
    "Notifications, display-over-other-apps and battery settings are optional and remain under user control.",
    "The public distribution build does not request display-over-other-apps or battery-exemption access. Notifications and exact alarms remain subject to Android permissions and user-controlled system settings.",
)
write(legal_path, legal)

# Update the standalone policy packaged with the app.
privacy_markdown = read("PRIVACY.md")
privacy_markdown = once(
    privacy_markdown,
    "## الصوت والميكروفون",
    """## التقويم الذكي
عند منح إذن التقويم، يقرأ التطبيق عناوين وأوقات وأوصاف أحداث التقويم في الفترة المعروضة لاكتشاف التعارضات. ويمكنه إضافة أو تحديث كتل الصلاة التي ينشئها المستخدم في التقويم. لا يحتاج حساب مواقيت الصلاة الأساسي إلى إذن التقويم. تتم المعالجة عبر موفر تقويم Android؛ وقد يزامن مزود حسابك الأحداث وفق إعداداته. يمكنك رفض الإذن والاستمرار باستخدام بقية التطبيق.

## الصوت والميكروفون""",
    "add calendar disclosure to packaged Markdown policy",
)
write("PRIVACY.md", privacy_markdown)

# Update the bilingual HTML policy shipped in the app.
nested_privacy_html = read("docs/privacy/index.html")
nested_privacy_html = once(
    nested_privacy_html,
    "<h2>الصوت والميكروفون</h2>",
    """<h2>التقويم الذكي</h2><p>عند منح إذن التقويم، يقرأ التطبيق عناوين وأوقات وأوصاف الأحداث في الفترة المعروضة لاكتشاف التعارضات. ويمكنه إضافة أو تحديث كتل الصلاة التي ينشئها المستخدم. لا يحتاج حساب مواقيت الصلاة الأساسي إلى إذن التقويم. تتم المعالجة عبر موفر تقويم Android، وقد يزامن مزود حسابك الأحداث وفق إعداداته. يمكنك رفض الإذن والاستمرار باستخدام بقية التطبيق.</p>
<h2>الصوت والميكروفون</h2>""",
    "add Arabic calendar section to packaged HTML policy",
)
nested_privacy_html = once(
    nested_privacy_html,
    "<h2>Microphone</h2>",
    """<h2>Smart calendar</h2><p>When calendar permission is granted, the app reads event titles, times and descriptions in the displayed date range to detect conflicts. It can add or update prayer blocks created by the user. Basic prayer-time calculation does not require calendar access. Access uses the Android Calendar provider; your connected calendar account may sync entries according to its settings. You may decline permission and continue using the rest of the app.</p>
<h2>Microphone</h2>""",
    "add English calendar section to packaged HTML policy",
)
write("docs/privacy/index.html", nested_privacy_html)

print("Applied public-distribution hardening, adhan test UI, Quran redesign and policy pages.")
