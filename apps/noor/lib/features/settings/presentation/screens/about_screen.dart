import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:awan/core/constants/app_constants.dart';
import 'package:awan/core/l10n/l10n.dart';
import 'package:awan/features/settings/presentation/screens/legal_document_screen.dart';
import 'package:awan/features/updates/presentation/widgets/update_card.dart';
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
                Image.asset('assets/images/rafiqak_logo.png', width: 112, height: 112, fit: BoxFit.contain),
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
          const UpdateCard(),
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
          const SizedBox(height: 14),
          Card(
            clipBehavior: Clip.antiAlias,
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Directionality(
                textDirection: TextDirection.rtl,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Icon(Icons.code, color: Theme.of(context).colorScheme.primary),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            '</> المطور والحقوق',
                            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'الصانع منتظر يوسف علي بثواب والدي نسألكم الدعاء وقراءة الفاتحة لروح والدي',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(height: 1.8),
                    ),
                    const SizedBox(height: 14),
                    const Divider(),
                    const SizedBox(height: 8),
                    Text(
                      'جميع البيانات والتعديلات محفوظة تلقائياً داخل جهازك بدون الحاجة لنسخة احتياطية، ولكن إذا مسحت التطبيق أو مسحت بياناته قد تنحذف محفوظاتك؛ أما عند التحديث فوق نفس الإصدار وبنفس التوقيع فتبقى بياناتك كما هي بإذن الله.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(height: 1.8),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 28),
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: <Widget>[
                ListTile(
                  leading: const Icon(Icons.support_agent_outlined),
                  title: Text(
                    Localizations.localeOf(context).languageCode == 'ar'
                        ? 'الدعم والتواصل'
                        : 'Support and contact',
                  ),
                  subtitle: const Text('Telegram: @mouhamed_ma',
                      textDirection: TextDirection.ltr),
                  trailing: const Icon(Icons.open_in_new),
                  onTap: () => launchUrl(
                    Uri.parse('https://t.me/mouhamed_ma'),
                    mode: LaunchMode.externalApplication,
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.code_rounded),
                  title: Text(
                    Localizations.localeOf(context).languageCode == 'ar'
                        ? 'المطوّر الرئيسي للتطبيق'
                        : 'Lead application developer',
                  ),
                  subtitle: const Text('MOUHAMED MA · @mouhamed_ma',
                      textDirection: TextDirection.ltr),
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
