import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import 'package:awan/core/constants/app_constants.dart';
import 'package:awan/core/l10n/l10n.dart';
import 'package:awan/core/providers/core_providers.dart';
import 'package:awan/core/services/audio_manager_service.dart';
import 'package:awan/core/services/notification_service.dart';
import 'package:awan/core/services/sound_preview_service.dart';
import 'package:awan/core/settings/adhan_preferences.dart';
import 'package:awan/core/settings/app_settings.dart';
import 'package:awan/features/prayer_engine/domain/entities/adhan_sound.dart';
import 'package:awan/features/prayer_engine/domain/entities/prayer_entities.dart';
import 'package:awan/features/prayer_engine/domain/entities/scheduled_adhan.dart';
import 'package:awan/core/settings/settings_controller.dart';
import 'package:awan/features/prayer_engine/domain/repositories/prayer_repository.dart';
import 'package:awan/features/prayer_engine/presentation/providers/prayer_providers.dart';
import 'package:awan/l10n/app_localizations.dart';

// Taps made while an earlier re-arm is running are coalesced into one final
// pass. This avoids cancelling and recreating a month of alarms concurrently.
Future<void>? _adhanRearmInFlight;
bool _adhanRearmRequested = false;

/// «التنبيهات» — one adhan at a time.
///
/// Five prayers are not one setting: Fajr at 4am and Asr at 4pm are different
/// events in a household. Each row chooses how its adhan announces itself, and
/// when the ringer goes quiet around it. Everything here re-arms the schedule on
/// save, so a change is real rather than a stored wish.
class AdhanAlertsScreen extends ConsumerWidget {
  const AdhanAlertsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = context.l10n;
    final AppSettings settings = ref.watch(settingsProvider);
    final AdhanPreferences prefs = settings.adhanPreferences;

    return Scaffold(
      appBar: AppBar(title: Text(l10n.notifications)),
      body: ListView(
        padding: EdgeInsets.fromLTRB(16.w, 12.h, 16.w, 28.h),
        children: <Widget>[
          Text(
            l10n.adhanAlertHint,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          if (Theme.of(context).platform == TargetPlatform.android) ...<Widget>[
            SizedBox(height: 12.h),
            Card(
              child: Padding(
                padding: EdgeInsets.all(14.w),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Icon(Icons.alarm_on, color: Theme.of(context).colorScheme.primary),
                        SizedBox(width: 8.w),
                        Expanded(
                          child: Text(
                            settings.isArabic
                                ? 'تفعيل الأذان عند إغلاق التطبيق'
                                : 'Enable adhan while the app is closed',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: 6.h),
                    Text(
                      settings.isArabic
                          ? 'امنح التطبيق صلاحية المنبّهات الدقيقة وملء الشاشة حتى يعمل الأذان في موعده ويوقظ شاشة القفل.'
                          : 'Allow exact alarms and full-screen alerts so the adhan can ring on time and wake the lock screen.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    SizedBox(height: 10.h),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: () => _enableBackgroundAdhan(context, ref),
                        icon: const Icon(Icons.notifications_active_outlined),
                        label: Text(
                          settings.isArabic
                              ? 'تفعيل صلاحيات الأذان'
                              : 'Enable adhan permissions',
                        ),
                      ),
                    ),
                    SizedBox(height: 8.h),
                    Text(
                      settings.isArabic
                          ? 'بعض الهواتف تقيّد التنبيهات في الخلفية. يمكنك مراجعة قائمة استثناءات توفير البطارية يدوياً.'
                          : 'Some phones restrict background alerts. You can review the battery-optimization allow-list manually.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    SizedBox(height: 6.h),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final NotificationService service =
                              ref.read(notificationServiceProvider);
                          final bool exempt =
                              await service.batteryOptimizationExempt();
                          if (!context.mounted) return;
                          if (exempt) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(settings.isArabic
                                    ? 'التطبيق مستثنى بالفعل من تحسين البطارية.'
                                    : 'The app is already exempt from battery optimization.'),
                              ),
                            );
                            return;
                          }
                          final bool opened =
                              await service.openBatteryOptimizationSettings();
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(opened
                                  ? (settings.isArabic
                                      ? 'اختر رفيقك من قائمة التطبيقات واسمح بالتشغيل دون قيود.'
                                      : 'Select Rafeeqak in the list and allow unrestricted background activity.')
                                  : (settings.isArabic
                                      ? 'تعذر فتح إعدادات توفير البطارية على هذا الجهاز.'
                                      : 'Could not open battery optimization settings on this device.')),
                            ),
                          );
                        },
                        icon: const Icon(Icons.battery_saver_outlined),
                        label: Text(settings.isArabic
                            ? 'إعدادات توفير البطارية'
                            : 'Battery optimization settings'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          FutureBuilder<Map<String, Object?>>(
            future: ref
                .read(notificationServiceProvider)
                .readAdhanAudioStatus(),
            builder: (BuildContext context,
                AsyncSnapshot<Map<String, Object?>> snapshot) {
              final Map<String, Object?>? status = snapshot.data;
              final int volume =
                  (status?['alarmVolume'] as num?)?.toInt() ?? 0;
              final int maxVolume =
                  (status?['alarmMaxVolume'] as num?)?.toInt() ?? 0;
              final int ringerMode =
                  (status?['ringerMode'] as num?)?.toInt() ?? -1;
              final bool dndActive = status?['dndActive'] == true;
              final bool dndAllowsAlarms =
                  status?['dndAllowsAlarms'] == true;
              final bool volumeReady = maxVolume > 0 && volume > 0;
              final bool dndReady = !dndActive || dndAllowsAlarms;

              return Card(
                child: Padding(
                  padding: EdgeInsets.all(14.w),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Icon(
                            volumeReady
                                ? Icons.volume_up_rounded
                                : Icons.volume_off_rounded,
                            color: volumeReady
                                ? Theme.of(context).colorScheme.primary
                                : Theme.of(context).colorScheme.error,
                          ),
                          SizedBox(width: 8.w),
                          Expanded(
                            child: Text(
                              settings.isArabic
                                  ? 'فحص صوت الأذان'
                                  : 'Adhan audio check',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          ),
                          if (snapshot.connectionState ==
                              ConnectionState.waiting)
                            const SizedBox(
                              width: 17,
                              height: 17,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                        ],
                      ),
                      SizedBox(height: 8.h),
                      Text(
                        snapshot.hasError || status == null
                            ? (settings.isArabic
                                ? 'تعذّر قراءة إعدادات صوت الجهاز.'
                                : 'Could not read device audio settings.')
                            : (settings.isArabic
                                ? 'مستوى صوت المنبّه: $volume من $maxVolume'
                                : 'Alarm volume: $volume of $maxVolume'),
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: volumeReady
                                  ? null
                                  : Theme.of(context).colorScheme.error,
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                      if (ringerMode == 0)
                        Padding(
                          padding: EdgeInsets.only(top: 5.h),
                          child: Text(
                            settings.isArabic
                                ? 'الهاتف على الصامت. الأذان يستخدم قناة صوت المنبّه المنفصلة، ولا يعتمد على صوت الرنين.'
                                : 'The ringer is silent. Adhan uses the separate alarm audio stream, not the ringtone stream.',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                      if (dndActive)
                        Padding(
                          padding: EdgeInsets.only(top: 6.h),
                          child: Text(
                            dndAllowsAlarms
                                ? (settings.isArabic
                                    ? 'عدم الإزعاج مفعّل، وإعدادات الجهاز تسمح بصوت المنبّهات.'
                                    : 'Do Not Disturb is active and allows alarm sounds.')
                                : (settings.isArabic
                                    ? 'تنبيه: عدم الإزعاج يمنع صوت المنبّهات. اسمح بالمنبّهات في إعدادات عدم الإزعاج.'
                                    : 'Warning: Do Not Disturb blocks alarms. Allow alarms in Do Not Disturb settings.'),
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                  color: dndReady
                                      ? null
                                      : Theme.of(context).colorScheme.error,
                                ),
                          ),
                        ),
                      SizedBox(height: 10.h),
                      Wrap(
                        spacing: 8.w,
                        runSpacing: 8.h,
                        children: <Widget>[
                          OutlinedButton.icon(
                            onPressed: () async {
                              final bool opened = await ref
                                  .read(notificationServiceProvider)
                                  .openAdhanSoundSettings();
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(settings.isArabic
                                      ? (opened
                                          ? 'ارفع مستوى صوت المنبّه، وليس صوت الرنين فقط.'
                                          : 'تعذّر فتح إعدادات الصوت.')
                                      : (opened
                                          ? 'Raise alarm volume, not only ringtone volume.'
                                          : 'Could not open sound settings.')),
                                ),
                              );
                            },
                            icon: const Icon(Icons.tune_rounded),
                            label: Text(settings.isArabic
                                ? 'صوت المنبّه'
                                : 'Alarm volume'),
                          ),
                          if (dndActive && !dndAllowsAlarms)
                            OutlinedButton.icon(
                              onPressed: () async {
                                final bool opened = await ref
                                    .read(notificationServiceProvider)
                                    .openAdhanDndSettings();
                                if (!context.mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(settings.isArabic
                                        ? (opened
                                            ? 'فعّل السماح بالمنبّهات داخل وضع عدم الإزعاج.'
                                            : 'تعذّر فتح إعدادات عدم الإزعاج.')
                                        : (opened
                                            ? 'Allow alarms while Do Not Disturb is active.'
                                            : 'Could not open Do Not Disturb settings.')),
                                  ),
                                );
                              },
                              icon: const Icon(Icons.do_not_disturb_on_outlined),
                              label: Text(settings.isArabic
                                  ? 'عدم الإزعاج'
                                  : 'Do Not Disturb'),
                            ),
                        ],
                      ),
                      SizedBox(height: 4.h),
                      Text(
                        settings.isArabic
                            ? 'لن يرفع التطبيق مستوى صوت الجهاز دون إذنك؛ يجب أن يكون صوت المنبّه أعلى من الصفر.'
                            : 'The app will not change your device volume without permission; alarm volume must be above zero.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
          FutureBuilder<Map<String, Object?>>(
            future: ref.watch(adhanScheduleDiagnosticsProvider.future),
            builder: (BuildContext context,
                AsyncSnapshot<Map<String, Object?>> snapshot) {
              final Map<String, Object?>? data = snapshot.data;
              final bool exactAllowed = data?['exactAllowed'] == true;
              final int pending = (data?['pending'] as num?)?.toInt() ?? 0;
              final int exactArmed =
                  (data?['exactArmed'] as num?)?.toInt() ?? 0;
              final int fallbackArmed =
                  (data?['fallbackArmed'] as num?)?.toInt() ?? 0;
              final Color statusColor = exactAllowed
                  ? Theme.of(context).colorScheme.primary
                  : Theme.of(context).colorScheme.error;
              return Card(
                child: Padding(
                  padding: EdgeInsets.all(14.w),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Icon(Icons.schedule_rounded, color: statusColor),
                          SizedBox(width: 8.w),
                          Expanded(
                            child: Text(
                              settings.isArabic
                                  ? 'حالة جدولة الأذان في النظام'
                                  : 'System adhan schedule status',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          ),
                          if (snapshot.connectionState ==
                              ConnectionState.waiting)
                            const SizedBox(
                              width: 17,
                              height: 17,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                        ],
                      ),
                      SizedBox(height: 8.h),
                      Text(
                        snapshot.hasError || data == null
                            ? (settings.isArabic
                                ? 'تعذّر قراءة حالة المنبّهات من Android.'
                                : 'Could not read the Android alarm schedule.')
                            : (settings.isArabic
                                ? (exactAllowed
                                    ? 'إذن المنبّهات الدقيقة مفعّل.'
                                    : 'إذن المنبّهات الدقيقة غير مفعّل؛ قد تتأخر التنبيهات.')
                                : (exactAllowed
                                    ? 'Exact-alarm access is enabled.'
                                    : 'Exact-alarm access is disabled; delivery may be delayed.')),
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: statusColor,
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                      if (data != null) ...<Widget>[
                        SizedBox(height: 5.h),
                        Text(
                          settings.isArabic
                              ? 'المواعيد المعلّقة: $pending · الدقيقة: $exactArmed · الاحتياطية: $fallbackArmed'
                              : 'Pending: $pending · Exact: $exactArmed · Fallback: $fallbackArmed',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        if (fallbackArmed > 0)
                          Padding(
                            padding: EdgeInsets.only(top: 5.h),
                            child: Text(
                              settings.isArabic
                                  ? 'بعض المواعيد تعمل بجدولة احتياطية غير دقيقة. فعّل الإذن ثم أعد الجدولة.'
                                  : 'Some alarms use an inexact fallback. Grant exact-alarm access and re-arm the schedule.',
                              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: Theme.of(context).colorScheme.error,
                                  ),
                            ),
                          ),
                      ],
                    ],
                  ),
                ),
              );
            },
          ),
          SizedBox(height: 10.h),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: settings.prayerFocusEnabled,
            title: Text(l10n.prayerFocus),
            subtitle: Text(l10n.prayerFocusHint),
            onChanged: (bool value) async {
              await ref.read(settingsControllerProvider.notifier).setPrayerFocusEnabled(value);
            },
          ),
          if (settings.prayerFocusEnabled)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.prayerFocusDelay),
              trailing: DropdownButton<int>(
                value: settings.prayerFocusDelayMinutes,
                items: <int>[5, 10, 15, 20, 30, 60].map(
                  (int minutes) => DropdownMenuItem<int>(
                    value: minutes,
                    child: Text('$minutes'),
                  ),
                ).toList(),
                onChanged: (int? value) async {
                  if (value != null) {
                    await ref.read(settingsControllerProvider.notifier)
                        .setPrayerFocusDelayMinutes(value);
                  }
                },
              ),
            ),
          const Divider(height: 20),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: settings.salawatReminderEnabled,
            title: Text(l10n.salawatReminder),
            subtitle: Text(l10n.salawatReminderDesc),
            onChanged: (bool value) async {
              await ref.read(settingsControllerProvider.notifier)
                  .setSalawatReminderEnabled(value);
              final service = ref.read(notificationServiceProvider);
              if (value) {
                await service.topUpSalawatReminders();
              } else {
                await service.cancelSalawatReminders();
              }
            },
          ),
          const SizedBox(height: 8),
          const SizedBox(height: 12),
          for (final PrayerName prayer in PrayerName.obligatory)
            _PrayerAlertCard(
              prayer: prayer,
              title: _prayerName(l10n, prayer),
              mode: prefs.alertModeFor(prayer.key),
              silentEnabled: settings.silentModeEnabled,
              startMinutes: prefs.silentStartFor(prayer.key),
              durationMinutes: prefs.silentDurationFor(prayer.key),
              onMode: (AdhanAlertMode mode) =>
                  _setMode(context, ref, prayer, mode),
              onWindow: (int? start, int? minutes) =>
                  _setWindow(context, ref, prayer, start, minutes),
              onSilentMaster: (bool value) => _setSilentMaster(context, ref, value),
            ),
          SizedBox(height: 14.h),
          _AdhanTestCard(sound: settings.adhanSound),
          SizedBox(height: 14.h),
          _SoundPicker(
            title: l10n.adhanSoundTitle,
            hint: l10n.adhanSoundHint,
            selected: settings.adhanSound,
            choices: const <AdhanSound>[AdhanSound.adhanOne, AdhanSound.adhanTwo],
            onSelected: (AdhanSound sound) => _setAdhanSound(context, ref, sound),
          ),
          SizedBox(height: 14.h),
          _SoundPicker(
            title: l10n.preAdhanSoundTitle,
            hint: l10n.preAdhanSoundHint,
            selected: settings.preAdhanSound,
            choices: const <AdhanSound>[
              AdhanSound.silent,
              AdhanSound.tanbihOne,
              AdhanSound.tanbihTwo,
              AdhanSound.tanbihThree,
            ],
            onSelected: (AdhanSound sound) =>
                _setPreAdhanSound(context, ref, sound),
          ),
          SizedBox(height: 14.h),

        ],
      ),
    );
  }

  Future<void> _enableBackgroundAdhan(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final bool arabic = ref.read(settingsProvider).isArabic;
    final NotificationService service = ref.read(notificationServiceProvider);

    final bool notificationsGranted = await service.requestPermissions();
    if (!context.mounted) return;
    if (!notificationsGranted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            arabic
                ? 'يلزم السماح بإشعارات التطبيق أولاً من إعدادات النظام.'
                : 'Allow app notifications first in Android settings.',
          ),
        ),
      );
      return;
    }

    final ({bool exactAlarm, bool fullScreen}) access =
        await service.requestAdhanBackgroundAccess();
    if (!context.mounted) return;

    // Recreate the OS-owned alarms after the special-access screens return.
    // This upgrades any previous inexact alarms to exact alarms immediately.
    await _rearm(ref);
    ref.invalidate(adhanScheduleDiagnosticsProvider);
    if (!context.mounted) return;

    final bool complete = access.exactAlarm && access.fullScreen;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          complete
              ? (arabic
                  ? 'تم تفعيل صلاحيات الأذان وإعادة جدولة المواقيت.'
                  : 'Adhan permissions enabled and prayer alarms rescheduled.')
              : (arabic
                  ? 'بعض الصلاحيات لم تُمنح. افتح إعدادات التطبيق وفعّل المنبّهات الدقيقة وملء الشاشة.'
                  : 'Some access is still disabled. Enable exact alarms and full-screen alerts in app settings.'),
        ),
      ),
    );
  }

  Future<void> _setAdhanSound(
    BuildContext context,
    WidgetRef ref,
    AdhanSound sound,
  ) async {
    await ref.read(settingsControllerProvider.notifier).setAdhanSound(sound);
    await _rearm(ref);
  }

  Future<void> _setPreAdhanSound(
    BuildContext context,
    WidgetRef ref,
    AdhanSound sound,
  ) async {
    await ref.read(settingsControllerProvider.notifier).setPreAdhanSound(sound);
    await _rearm(ref);
  }

  /// The card is posted, not scheduled, so the new state is applied by the
  /// re-plan that follows — which is also what re-reads the setting.
  String _prayerName(AppLocalizations l10n, PrayerName prayer) =>
      switch (prayer) {
        PrayerName.sunrise => l10n.sunrise,
        PrayerName.fajr => l10n.fajr,
        PrayerName.dhuhr => l10n.dhuhr,
        PrayerName.asr => l10n.asr,
        PrayerName.maghrib => l10n.maghrib,
        PrayerName.isha => l10n.isha,
      };

  /// Saves the mode *and* re-arms: the channels a notification uses are chosen
  /// when it is scheduled, so a fresh plan is what makes the choice take effect.
  Future<void> _setMode(
    BuildContext context,
    WidgetRef ref,
    PrayerName prayer,
    AdhanAlertMode mode,
  ) async {
    await ref
        .read(settingsControllerProvider.notifier)
        .setAdhanAlertMode(prayer.key, mode);
    await _rearm(ref);
  }

  Future<void> _setWindow(
    BuildContext context,
    WidgetRef ref,
    PrayerName prayer,
    int? start,
    int? minutes,
  ) async {
    await ref.read(settingsControllerProvider.notifier).setAdhanSilentWindow(
          prayer.key,
          startMinutes: start,
          minutes: minutes,
        );
    await _rearm(ref);
  }

  /// The master switch for auto-silent, with the one permission Android insists a
  /// human grants.
  Future<void> _setSilentMaster(
    BuildContext context,
    WidgetRef ref,
    bool value,
  ) async {
    final AppLocalizations l10n = context.l10n;
    final AudioManagerService audio = ref.read(audioManagerServiceProvider);
    final SettingsController controller =
        ref.read(settingsControllerProvider.notifier);
    final PrayerRepository repository = ref.read(prayerRepositoryProvider);

    if (value && !await audio.hasPolicyAccess()) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.silentNeedsPolicy)),
        );
      }
      await audio.openPolicySettings();
      if (!context.mounted || !await audio.hasPolicyAccess()) {
        return;
      }
    }

    await controller.setSilentMode(value);
    if (!value) {
      await audio.cancelWindows();
      // Windows that will never fire must not keep the phone silent.
      await audio.releaseRinger();
      return;
    }
    await repository.scheduleSilence(
      days: AppConstants.notificationDaysAhead,
    );
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.silentSaved)),
      );
    }
  }

  Future<void> _rearm(WidgetRef ref) async {
    final Future<void>? current = _adhanRearmInFlight;
    if (current != null) {
      _adhanRearmRequested = true;
      try {
        await current;
      } catch (_) {
        // The active pass logs its own error; this caller only requested that
        // the newest settings be picked up by the serialized pass.
      }
      return;
    }

    final Future<void> operation = () async {
      do {
        _adhanRearmRequested = false;
        final AppSettings settings = ref.read(settingsProvider);
        final PrayerRepository repository = ref.read(prayerRepositoryProvider);

        // A per-prayer sound preference only needs a new adhan plan when the
        // master adhan switch is enabled.
        if (settings.isAdhanEnabled) {
          await repository.scheduleNotifications(
            days: AppConstants.notificationDaysAhead,
          );
        }

        // Do not cancel or recreate hundreds of mute/unmute alarms while the
        // auto-silent feature is disabled.
        final AppSettings latest = ref.read(settingsProvider);
        if (latest.isAutoSilentEnabled) {
          await repository.scheduleSilence(
            days: AppConstants.notificationDaysAhead,
          );
        }
      } while (_adhanRearmRequested);
    }();

    _adhanRearmInFlight = operation;
    try {
      await operation;
    } catch (error, stackTrace) {
      debugPrint('Adhan settings re-arm failed safely: $error');
      debugPrintStack(stackTrace: stackTrace);
    } finally {
      if (identical(_adhanRearmInFlight, operation)) {
        _adhanRearmInFlight = null;
        _adhanRearmRequested = false;
      }
    }
  }
}

class _PrayerAlertCard extends StatelessWidget {
  const _PrayerAlertCard({
    required this.prayer,
    required this.title,
    required this.mode,
    required this.silentEnabled,
    required this.startMinutes,
    required this.durationMinutes,
    required this.onMode,
    required this.onWindow,
    required this.onSilentMaster,
  });

  final PrayerName prayer;
  final String title;
  final AdhanAlertMode mode;
  final bool silentEnabled;
  final int startMinutes;
  final int durationMinutes;
  final ValueChanged<AdhanAlertMode> onMode;
  final void Function(int? start, int? minutes) onWindow;
  final ValueChanged<bool> onSilentMaster;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final ThemeData theme = Theme.of(context);

    return Card(
      margin: EdgeInsets.only(bottom: 10.h),
      child: Padding(
        padding: EdgeInsets.fromLTRB(14.w, 12.h, 14.w, 12.h),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(Icons.access_time, size: 18.sp, color: theme.colorScheme.outline),
                SizedBox(width: 8.w),
                Text(
                  title,
                  style: theme.textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
              ],
            ),
            SizedBox(height: 10.h),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<AdhanAlertMode>(
                segments: <ButtonSegment<AdhanAlertMode>>[
                  ButtonSegment<AdhanAlertMode>(
                    value: AdhanAlertMode.quiet,
                    label: Text(l10n.adhanAlertQuiet),
                    icon: Icon(Icons.notifications_none, size: 18.sp),
                  ),
                  ButtonSegment<AdhanAlertMode>(
                    value: AdhanAlertMode.vibrate,
                    label: Text(l10n.adhanAlertVibrate),
                    icon: Icon(Icons.vibration, size: 18.sp),
                  ),
                  ButtonSegment<AdhanAlertMode>(
                    value: AdhanAlertMode.tone,
                    label: Text(l10n.adhanAlertTone),
                    icon: Icon(Icons.notifications_active, size: 18.sp),
                  ),
                ],
                selected: <AdhanAlertMode>{mode},
                showSelectedIcon: false,
                onSelectionChanged: (Set<AdhanAlertMode> value) =>
                    onMode(value.first),
              ),
            ),
            SizedBox(height: 6.h),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 4.w),
              child: Text(
                mode == AdhanAlertMode.tone
                    ? (Localizations.localeOf(context).languageCode == 'ar'
                        ? 'سيعمل صوت الأذان الكامل لهذا الوقت. تأكد من رفع مستوى صوت المنبّه.'
                        : 'The full adhan will play for this prayer. Keep alarm volume above zero.')
                    : (Localizations.localeOf(context).languageCode == 'ar'
                        ? (mode == AdhanAlertMode.vibrate
                            ? 'الوضع الحالي: اهتزاز فقط، بدون تشغيل صوت الأذان.'
                            : 'الوضع الحالي: تنبيه هادئ بدون صوت الأذان.')
                        : (mode == AdhanAlertMode.vibrate
                            ? 'Current mode: vibration only; the adhan audio will not play.'
                            : 'Current mode: quiet; the adhan audio will not play.')),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: mode == AdhanAlertMode.tone
                      ? theme.colorScheme.primary
                      : theme.colorScheme.outline,
                ),
              ),
            ),
            SizedBox(height: 6.h),
            if (!silentEnabled)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  onPressed: () => onSilentMaster(true),
                  icon: Icon(Icons.volume_off, size: 18.sp),
                  label: Text(l10n.silentMode),
                ),
              )
            else ...<Widget>[
              Divider(height: 18.h),
              Row(
                children: <Widget>[
                  Icon(Icons.volume_off, size: 18.sp, color: theme.colorScheme.outline),
                  SizedBox(width: 8.w),
                  Expanded(child: Text(l10n.silentStartsLabel, style: theme.textTheme.bodySmall)),
                  DropdownButton<int>(
                    value: startMinutes,
                    underline: const SizedBox.shrink(),
                    items: <DropdownMenuItem<int>>[
                      for (final int choice in AdhanPreferences.silentStartChoices)
                        DropdownMenuItem<int>(
                          value: choice,
                          child: Text(
                            choice == 0
                                ? l10n.silentStartsAtAdhan
                                : l10n.silentStartsAfter(choice),
                          ),
                        ),
                    ],
                    onChanged: (int? value) => onWindow(value, null),
                  ),
                ],
              ),
              Row(
                children: <Widget>[
                  SizedBox(width: 26.w),
                  Expanded(child: Text(l10n.silentLastsLabel, style: theme.textTheme.bodySmall)),
                  DropdownButton<int>(
                    value: durationMinutes,
                    underline: const SizedBox.shrink(),
                    items: <DropdownMenuItem<int>>[
                      for (final int choice in AdhanPreferences.silentMinutesChoices)
                        DropdownMenuItem<int>(
                          value: choice,
                          child: Text(l10n.silentLastsFor(choice)),
                        ),
                    ],
                    onChanged: (int? value) => onWindow(null, value),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// A row of choices for one alert's sound, each one auditionable in place.
///
/// Auditioning is the point: a clip can only be judged by hearing it, so every
/// option carries its own play button and the preview stops the moment another is
/// started, the sheet is closed, or the clip ends.
class _SoundPicker extends ConsumerStatefulWidget {
  const _SoundPicker({
    required this.title,
    required this.hint,
    required this.selected,
    required this.onSelected,
    required this.choices,
  });

  final String title;
  final String hint;
  final AdhanSound selected;
  final ValueChanged<AdhanSound> onSelected;
  final List<AdhanSound> choices;

  @override
  ConsumerState<_SoundPicker> createState() => _SoundPickerState();
}

class _SoundPickerState extends ConsumerState<_SoundPicker> {
  AdhanSound? _playing;

  @override
  void dispose() {
    if (_playing != null) {
      ref.read(soundPreviewServiceProvider).stop();
    }
    super.dispose();
  }

  Future<void> _toggle(AdhanSound sound) async {
    final SoundPreviewService service = ref.read(soundPreviewServiceProvider);
    if (_playing == sound) {
      await service.stop();
      if (mounted) setState(() => _playing = null);
      return;
    }
    setState(() => _playing = sound);
    await service.play(sound);
    // A round trip is enough to know the clip started; when it finishes on its
    // own the native side has already released the player, so the button simply
    // stops showing as active on the next rebuild.
  }

  String _label(AppLocalizations l10n, AdhanSound sound) => switch (sound) {
        AdhanSound.system => l10n.soundSystem,
        AdhanSound.silent => l10n.soundSilent,
        AdhanSound.adhanOne => l10n.soundAdhan1,
        AdhanSound.adhanTwo => l10n.soundAdhan2,
        AdhanSound.tanbihOne => l10n.soundTanbih1,
        AdhanSound.tanbihTwo => l10n.soundTanbih2,
        AdhanSound.tanbihThree => l10n.soundTanbih3,
      };

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: EdgeInsets.fromLTRB(12.w, 10.h, 12.w, 6.h),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(widget.title, style: Theme.of(context).textTheme.titleSmall),
            SizedBox(height: 2.h),
            Text(widget.hint, style: Theme.of(context).textTheme.bodySmall),
            SizedBox(height: 4.h),
            for (final AdhanSound sound in widget.choices)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Radio<AdhanSound>(
                  value: sound,
                  groupValue: widget.selected,
                  onChanged: (AdhanSound? value) {
                    if (value != null) widget.onSelected(value);
                  },
                ),
                title: Text(_label(l10n, sound)),
                trailing: sound == AdhanSound.silent
                    ? null
                    : IconButton(
                        tooltip: _playing == sound
                            ? l10n.soundStop
                            : l10n.soundPreview,
                        icon: Icon(
                          _playing == sound
                              ? Icons.stop_circle_outlined
                              : Icons.play_circle_outline,
                        ),
                        onPressed: () => _toggle(sound),
                      ),
                onTap: () => widget.onSelected(sound),
              ),
          ],
        ),
      ),
    );
  }
}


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
