import 'package:flutter/material.dart';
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
