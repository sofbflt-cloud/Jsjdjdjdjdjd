import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:awan/core/l10n/language_catalog.dart';
import 'package:awan/core/providers/core_providers.dart';
import 'package:awan/core/settings/settings_controller.dart';
import 'package:awan/features/settings/presentation/screens/first_run_adhan_setup_screen.dart';

/// Presents language selection only for a new installation. Existing users
/// whose settings already contain a locale retain it during this upgrade.
class FirstRunLanguageGate extends ConsumerWidget {
  const FirstRunLanguageGate({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    if (!settings.languageSelected) {
      return LanguageSelectionScreen(
        onSelected: (String code) async {
          final SettingsController controller =
              ref.read(settingsControllerProvider.notifier);
          await controller.setLocale(code);
          await controller.setLanguageSelected(true);
        },
      );
    }
    if (!settings.adhanSetupSeen) return const FirstRunAdhanSetupScreen();
    return child;

    return LanguageSelectionScreen(
      onSelected: (String code) async {
        final SettingsController controller =
            ref.read(settingsControllerProvider.notifier);
        await controller.setLocale(code);
        await controller.setLanguageSelected(true);
      },
    );
  }
}

class LanguageSelectionScreen extends StatefulWidget {
  const LanguageSelectionScreen({
    super.key,
    required this.onSelected,
  });

  final Future<void> Function(String code) onSelected;

  @override
  State<LanguageSelectionScreen> createState() =>
      _LanguageSelectionScreenState();
}

class _LanguageSelectionScreenState extends State<LanguageSelectionScreen> {
  bool _saving = false;

  Future<void> _choose(String code) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await widget.onSelected(code);
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذّر حفظ اللغة. حاول مرة أخرى.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(22, 30, 22, 32),
              children: <Widget>[
                CircleAvatar(
                  radius: 36,
                  backgroundColor: scheme.primaryContainer,
                  foregroundColor: scheme.onPrimaryContainer,
                  child: const Icon(Icons.translate_rounded, size: 34),
                ),
                const SizedBox(height: 22),
                Text(
                  'مرحباً بك',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'اختر لغة التطبيق  ·  Choose your language',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                Text(
                  'يمكنك تغيير اللغة لاحقاً من الإعدادات.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 24),
                for (final AppLanguage language in kAppLanguages)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: OutlinedButton(
                      onPressed: _saving ? null : () => _choose(language.code),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(62),
                        alignment: AlignmentDirectional.centerStart,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 12,
                        ),
                        side: BorderSide(color: scheme.outlineVariant),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      child: Row(
                        children: <Widget>[
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  language.nativeName,
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  language.englishName,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            language.isRtl
                                ? Icons.format_textdirection_r_to_l
                                : Icons.format_textdirection_l_to_r,
                          ),
                        ],
                      ),
                    ),
                  ),
                if (_saving)
                  const Center(
                    child: Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: CircularProgressIndicator(),
                    ),
                  ),
                const SizedBox(height: 12),
                Text(
                  'تتوفر العربية والإنجليزية في بقية واجهات التطبيق حالياً؛ '
                  'وتظهر الواجهات غير المترجمة باللغة الإنجليزية. '
                  'أقسام الصلاة والوضوء والصيام مترجمة إلى اللغات المعروضة.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
