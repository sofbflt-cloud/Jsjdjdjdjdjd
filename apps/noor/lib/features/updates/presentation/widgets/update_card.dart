import 'package:flutter/material.dart';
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
