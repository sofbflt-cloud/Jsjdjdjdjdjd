import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:awan/core/constants/app_constants.dart';
import 'package:awan/core/providers/core_providers.dart';
import 'package:awan/core/settings/app_settings.dart';
import 'package:awan/core/settings/settings_controller.dart';
import 'package:awan/features/prayer_engine/domain/entities/prayer_entities.dart';
import 'package:awan/features/prayer_engine/domain/repositories/prayer_repository.dart';
import 'package:awan/features/prayer_engine/presentation/providers/prayer_providers.dart';
import 'package:awan/features/settings/presentation/screens/adhan_alerts_screen.dart';
import 'package:awan/l10n/app_localizations.dart';

/// Full-screen first-run checklist for the five obligatory prayer alerts.
///
/// Existing installations migrate as already completed; new installations see
/// this only after the first language choice and can revisit the same controls
/// from Settings at any time.
class FirstRunAdhanSetupScreen extends ConsumerStatefulWidget {
  const FirstRunAdhanSetupScreen({super.key});

  @override
  ConsumerState<FirstRunAdhanSetupScreen> createState() =>
      _FirstRunAdhanSetupScreenState();
}

class _FirstRunAdhanSetupScreenState
    extends ConsumerState<FirstRunAdhanSetupScreen> {
  static const MethodChannel _permissionsChannel = MethodChannel('awan/permissions');
  late bool _notificationsEnabled;
  late Map<String, bool> _enabledPrayers;
  bool _saving = false;
  bool _canPop = false;
  String? _permissionMessage;

  @override
  void initState() {
    super.initState();
    final AppSettings settings = ref.read(settingsProvider);
    _notificationsEnabled = settings.notificationsEnabled;
    _enabledPrayers = <String, bool>{
      for (final PrayerName prayer in PrayerName.obligatory)
        prayer.key: settings.isPrayerEnabled(prayer.key),
    };
  }

  bool get _isArabic =>
      Localizations.localeOf(context).languageCode == 'ar';

  String _label(String ar, String en) => _isArabic ? ar : en;

  String _prayerName(AppLocalizations l10n, PrayerName prayer) =>
      switch (prayer) {
        PrayerName.sunrise => l10n.sunrise,
        PrayerName.fajr => l10n.fajr,
        PrayerName.dhuhr => l10n.dhuhr,
        PrayerName.asr => l10n.asr,
        PrayerName.maghrib => l10n.maghrib,
        PrayerName.isha => l10n.isha,
      };

  IconData _prayerIcon(PrayerName prayer) => switch (prayer) {
        PrayerName.fajr => Icons.wb_twilight_rounded,
        PrayerName.dhuhr => Icons.wb_sunny_outlined,
        PrayerName.asr => Icons.cloud_outlined,
        PrayerName.maghrib => Icons.wb_twilight_outlined,
        PrayerName.isha => Icons.nights_stay_outlined,
        PrayerName.sunrise => Icons.wb_sunny_outlined,
      };

  Future<void> _openDetailedSettings([PrayerName? prayer]) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AdhanAlertsScreen(initialPrayerKey: prayer?.key),
      ),
    );
    if (!mounted) return;
    final AppSettings saved = ref.read(settingsProvider);
    setState(() {
      _notificationsEnabled = saved.notificationsEnabled;
      _enabledPrayers = <String, bool>{
        for (final PrayerName prayer in PrayerName.obligatory)
          prayer.key: saved.isPrayerEnabled(prayer.key),
      };
    });
  }

  Future<void> _completeSetup() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _permissionMessage = null;
    });

    final SettingsController controller =
        ref.read(settingsControllerProvider.notifier);
    final PrayerRepository repository = ref.read(prayerRepositoryProvider);
    final bool hasSelectedPrayer = _enabledPrayers.values.any((bool value) => value);

    try {
      await controller.setEnabledPrayers(_enabledPrayers);

      if (_notificationsEnabled && hasSelectedPrayer) {
        // First-run permissions are managed in the full-screen checklist.
        // Never stack another small Android permission dialog over this setup.
        final bool notificationsAllowed =
            await _permissionsChannel.invokeMethod<bool>('notificationsAllowed') ?? false;
        if (!notificationsAllowed) {
          await controller.setNotificationsEnabled(false);
          await repository.cancelNotifications();
          try {
            await _permissionsChannel.invokeMethod<void>('openNotificationSettings');
          } catch (_) {}
          if (!mounted) return;
          setState(() {
            _notificationsEnabled = false;
            _saving = false;
            _permissionMessage = _label(
              'فعّل إشعارات التطبيق من إعدادات Android ثم ارجع واضغط متابعة.',
              'Enable app notifications in Android settings, return here, and continue.',
            );
          });
          return;
        }

        final bool exactAlarmsAllowed =
            await ref.read(audioManagerServiceProvider).hasExactAlarmAccess();
        if (!exactAlarmsAllowed) {
          try {
            await _permissionsChannel.invokeMethod<void>('openExactAlarmSettings');
          } catch (_) {}
          if (!mounted) return;
          setState(() {
            _saving = false;
            _permissionMessage = _label(
              'اسمح بالمنبّهات الدقيقة من إعدادات Android ثم ارجع واضغط متابعة.',
              'Allow exact alarms in Android settings, return here, and continue.',
            );
          });
          return;
        }

        await controller.setNotificationsEnabled(true);
        await repository.scheduleNotifications(
          days: AppConstants.notificationDaysAhead,
        );
      } else {
        await controller.setNotificationsEnabled(false);
        await repository.cancelNotifications();
      }

      await controller.setAdhanSetupSeen(true);
      if (!mounted) return;
      setState(() => _canPop = true);
      Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _permissionMessage = _label(
          'تعذّر حفظ إعدادات الأذان. حاول مرة أخرى.',
          'Could not save adhan settings. Please try again.',
        );
      });
    }
  }

  Future<void> _skipSetup() async {
    if (_saving) return;
    setState(() => _saving = true);
    final SettingsController controller =
        ref.read(settingsControllerProvider.notifier);
    await controller.setNotificationsEnabled(false);
    await ref.read(prayerRepositoryProvider).cancelNotifications();
    await controller.setAdhanSetupSeen(true);
    if (!mounted) return;
    setState(() => _canPop = true);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final int enabledCount =
        _enabledPrayers.values.where((bool value) => value).length;

    return PopScope(
      canPop: _canPop,
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: Text(_label('إعداد أذان الصلوات', 'Prayer adhan setup')),
          actions: <Widget>[
            TextButton(
              onPressed: _saving ? null : _skipSetup,
              child: Text(_label('ليس الآن', 'Not now')),
            ),
          ],
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
            children: <Widget>[
              Card(
                color: scheme.primaryContainer,
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Icon(
                        Icons.notifications_active_outlined,
                        size: 34,
                        color: scheme.onPrimaryContainer,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        _label(
                          'اختر الأذانات التي تريد سماعها',
                          'Choose which prayer adhans you want to hear',
                        ),
                        style: theme.textTheme.titleLarge?.copyWith(
                          color: scheme.onPrimaryContainer,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _label(
                          'هذه الصفحة تظهر مرة واحدة عند بداية استخدام التطبيق. يمكنك تشغيل أو إيقاف كل صلاة، وتخصيص طريقة التنبيه والصوت من إعدادات الأذان.',
                          'This full-screen setup appears on your first use. Enable each prayer separately, then customize its alert mode and adhan sound in Adhan settings.',
                        ),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.onPrimaryContainer,
                          height: 1.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Card(
                child: SwitchListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                  secondary: Icon(
                    Icons.notifications_active,
                    color: scheme.primary,
                  ),
                  title: Text(
                    _label('تفعيل إشعارات الأذان', 'Enable adhan notifications'),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    _label(
                      'المفتاح الرئيسي لجميع الصلوات',
                      'Master switch for all prayer alerts',
                    ),
                  ),
                  value: _notificationsEnabled,
                  onChanged: _saving
                      ? null
                      : (bool value) =>
                          setState(() => _notificationsEnabled = value),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      _label('الصلوات', 'Prayers'),
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                  Text(
                    _label('$enabledCount من 5 مفعّلة', '$enabledCount of 5 enabled'),
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: scheme.primary,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              for (final PrayerName prayer in PrayerName.obligatory)
                Card(
                  margin: const EdgeInsets.only(bottom: 9),
                  child: ListTile(
                    minVerticalPadding: 14,
                    leading: CircleAvatar(
                      backgroundColor: scheme.secondaryContainer,
                      foregroundColor: scheme.onSecondaryContainer,
                      child: Icon(_prayerIcon(prayer)),
                    ),
                    title: Text(
                      _prayerName(l10n, prayer),
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    subtitle: Text(
                      _enabledPrayers[prayer.key] == true
                          ? _label('تنبيه الأذان مفعّل', 'Adhan alert enabled')
                          : _label('التنبيه متوقف', 'Alert is off'),
                    ),
                    trailing: Switch(
                      value: _enabledPrayers[prayer.key] ?? true,
                      onChanged: _saving
                          ? null
                          : (bool value) => setState(
                                () => _enabledPrayers[prayer.key] = value,
                              ),
                    ),
                    onTap: _saving ? null : () => _openDetailedSettings(prayer),
                  ),
                ),
              const SizedBox(height: 6),
              OutlinedButton.icon(
                onPressed: _saving ? null : _openDetailedSettings,
                icon: const Icon(Icons.tune_rounded),
                label: Text(
                  _label(
                    'إعدادات الأذان والأصوات لكل صلاة',
                    'Adhan settings and sounds for each prayer',
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(54),
                ),
              ),
              if (_permissionMessage != null) ...<Widget>[
                const SizedBox(height: 12),
                Text(
                  _permissionMessage!,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.error,
                    height: 1.4,
                  ),
                ),
              ],
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: _saving ? null : _completeSetup,
                icon: _saving
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.check_circle_outline),
                label: Text(
                  _label('حفظ ومتابعة', 'Save and continue'),
                ),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(58),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
