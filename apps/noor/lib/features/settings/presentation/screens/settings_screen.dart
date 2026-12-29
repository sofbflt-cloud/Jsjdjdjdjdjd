import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:awan/core/constants/app_constants.dart';
import 'package:awan/core/error/failures.dart';
import 'package:awan/core/l10n/l10n.dart';
import 'package:awan/core/providers/core_providers.dart';
import 'package:awan/core/services/audio_manager_service.dart';
import 'package:awan/core/services/location/app_location.dart';
import 'package:awan/core/services/location/cities.dart';
import 'package:awan/core/services/location/location_service.dart';
import 'package:awan/core/settings/app_settings.dart';
import 'package:awan/core/settings/settings_controller.dart';
import 'package:awan/core/theme/app_settings_provider.dart';
import 'package:awan/core/utils/clock_shift.dart';
import 'package:awan/core/utils/date_x.dart';
import 'package:awan/features/prayer_engine/domain/repositories/prayer_repository.dart';
import 'package:awan/features/prayer_engine/domain/entities/prayer_entities.dart';
import 'package:awan/features/prayer_engine/presentation/screens/monthly_timetable_screen.dart';
import 'package:awan/features/mosque_radar/presentation/screens/radar_screen.dart';
import 'package:awan/features/quran_tafseer/presentation/screens/quran_home_screen.dart';
import 'package:awan/features/shamila_library/presentation/screens/library_home_screen.dart';
import 'package:awan/features/prayer_engine/presentation/providers/prayer_providers.dart';
import 'package:awan/features/settings/presentation/screens/about_screen.dart';
import 'package:awan/features/settings/presentation/screens/adhan_alerts_screen.dart';
import 'package:awan/features/settings/presentation/screens/prayer_time_adjustments_screen.dart';
import 'package:awan/l10n/app_localizations.dart';

/// Settings — the display half (Step 2).
///
/// Everything that changes how the app *looks* or *reads* lives here: theme,
/// elderly mode, text size, interface language, the hijri offset and the
/// location the engine calculates from. Prayer-parameter and notification
/// tuning arrive with their own steps; this screen already reflects every one
/// of them from the same settings blob, so nothing has to be rebuilt later.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = context.l10n;
    final AppUiSettings ui = ref.watch(appSettingsProvider);
    final AppSettings settings = ref.watch(settingsProvider);
    final LocationUiState locationState = ref.watch(locationActionProvider);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.settings)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: <Widget>[
          _Section(
            title: l10n.display,
            children: <Widget>[
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l10n.theme),
                subtitle: Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: SegmentedButton<ThemeMode>(
                    segments: <ButtonSegment<ThemeMode>>[
                      ButtonSegment<ThemeMode>(
                        value: ThemeMode.light,
                        label: Text(l10n.themeLight),
                        icon: const Icon(Icons.light_mode_outlined),
                      ),
                      ButtonSegment<ThemeMode>(
                        value: ThemeMode.dark,
                        label: Text(l10n.themeDark),
                        icon: const Icon(Icons.dark_mode_outlined),
                      ),
                      ButtonSegment<ThemeMode>(
                        value: ThemeMode.system,
                        label: Text(l10n.themeSystem),
                        icon: const Icon(Icons.brightness_auto_outlined),
                      ),
                    ],
                    selected: <ThemeMode>{ui.themeMode},
                    showSelectedIcon: false,
                    onSelectionChanged: (Set<ThemeMode> selection) => ref
                        .read(appSettingsProvider.notifier)
                        .setThemeMode(selection.first),
                  ),
                ),
              ),
              const Divider(height: 22),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                secondary: const Icon(Icons.remove_red_eye_outlined),
                title: Text(l10n.elderlyMode),
                subtitle: Text(l10n.elderlyModeDesc),
                value: ui.isElderlyMode,
                onChanged: (bool value) => ref
                    .read(appSettingsProvider.notifier)
                    .setElderlyMode(value),
              ),
              const Divider(height: 22),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l10n.textScale),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      '${(ui.textScale * 100).round()}%',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Slider(
                      value: settings.textScale.clamp(0.85, 1.6),
                      min: 0.85,
                      max: 1.6,
                      divisions: 15,
                      label: '${(settings.textScale * 100).round()}%',
                      onChanged: (double value) => ref
                          .read(settingsControllerProvider.notifier)
                          .setTextScale(value),
                    ),
                  ],
                ),
              ),
              const Divider(height: 22),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l10n.hijriOffset),
                subtitle: Text(
                  settings.hijriOffsetDays == 0
                      ? '0'
                      : '${settings.hijriOffsetDays > 0 ? '+' : ''}'
                          '${settings.hijriOffsetDays}',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    IconButton(
                      onPressed: () => ref
                          .read(settingsControllerProvider.notifier)
                          .setHijriOffset(settings.hijriOffsetDays - 1),
                      icon: const Icon(Icons.remove_circle_outline),
                    ),
                    IconButton(
                      onPressed: () => ref
                          .read(settingsControllerProvider.notifier)
                          .setHijriOffset(settings.hijriOffsetDays + 1),
                      icon: const Icon(Icons.add_circle_outline),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _Section(
            title: l10n.language,
            children: <Widget>[
              SegmentedButton<String>(
                segments: <ButtonSegment<String>>[
                  ButtonSegment<String>(value: 'ar', label: Text(l10n.arabic)),
                  ButtonSegment<String>(value: 'en', label: Text(l10n.english)),
                ],
                selected: <String>{ui.localeCode},
                showSelectedIcon: false,
                onSelectionChanged: (Set<String> selection) => ref
                    .read(settingsControllerProvider.notifier)
                    .setLocale(selection.first),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _Section(
            title: l10n.location,
            children: <Widget>[
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.place_outlined),
                title: Text(
                  ui.isArabic
                      ? (settings.cityAr.isEmpty
                          ? settings.cityEn
                          : settings.cityAr)
                      : (settings.cityEn.isEmpty
                          ? settings.cityAr
                          : settings.cityEn),
                ),
                subtitle: Text(
                  '${settings.latitude.toStringAsFixed(4)}, '
                  '${settings.longitude.toStringAsFixed(4)} · '
                  '${settings.locationMode == 'auto' ? l10n.locationAuto : l10n.locationManual}',
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: <Widget>[
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: locationState.busy
                          ? null
                          : () => _detect(context, ref),
                      icon: locationState.busy
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.my_location),
                      label: Text(l10n.detectLocation),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _pickCity(context, ref),
                      icon: const Icon(Icons.list_alt_outlined),
                      label: Text(l10n.cityName),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          _Section(
            title: l10n.timeSection,
            children: <Widget>[
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.public_outlined),
                title: Text(ui.isArabic ? 'مصدر مواقيت الصلاة' : 'Prayer time source'),
                subtitle: Text(
                  settings.prayerTimesSource == 'authority'
                      ? (ui.isArabic
                          ? 'جدول Iqamah: جدول الجهة الوطنية عند توفره، وإلا طريقة الحساب المعتادة للبلد؛ ويُحفظ للعمل دون إنترنت'
                          : 'Iqamah data: national timetable when published, otherwise the country\'s usual calculation method; cached for offline use')
                      : (ui.isArabic
                          ? 'حساب محلي يعمل دون إنترنت'
                          : 'On-device calculation, works offline'),
                ),
                trailing: DropdownButton<String>(
                  value: settings.prayerTimesSource,
                  underline: const SizedBox.shrink(),
                  items: <DropdownMenuItem<String>>[
                    DropdownMenuItem<String>(
                      value: 'authority',
                      child: Text(ui.isArabic ? 'حسب البلد' : 'Country method'),
                    ),
                    DropdownMenuItem<String>(
                      value: 'calculated',
                      child: Text(ui.isArabic ? 'محلي' : 'Calculated'),
                    ),
                  ],
                  onChanged: (String? source) async {
                    if (source == null || source == settings.prayerTimesSource) return;
                    await ref.read(settingsControllerProvider.notifier).mutate(
                      (AppSettings current) => current.copyWith(prayerTimesSource: source),
                    );
                    if (context.mounted) await _reschedule(context, ref);
                  },
                ),
              ),
              if (settings.prayerTimesSource == 'authority')
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Padding(
                    padding: const EdgeInsetsDirectional.only(start: 16, top: 2),
                    child: TextButton(
                      style: TextButton.styleFrom(
                        foregroundColor: Theme.of(context).colorScheme.outline,
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 0),
                        minimumSize: const Size(0, 24),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: () => launchUrl(
                        Uri.parse('https://iqamah.org/guide/'),
                        mode: LaunchMode.externalApplication,
                      ),
                      child: Text(
                        'Prayer times by Iqamah',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(fontSize: 10),
                      ),
                    ),
                  ),
                ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.calculate_outlined),
                title: Text(ui.isArabic ? 'طريقة حساب المواقيت' : 'Prayer calculation method'),
                subtitle: Text(_prayerMethodLabel(PrayerMethod.fromKey(settings.calcMethod), ui.isArabic)),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _pickPrayerMethod(context, ref),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.balance_outlined),
                title: Text(ui.isArabic ? 'مذهب حساب العصر' : 'Asr juristic school'),
                subtitle: Text(_asrMadhabLabel(AsrMadhab.fromKey(settings.madhab), ui.isArabic)),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _pickAsrMadhab(context, ref),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.public_outlined),
                title: Text(ui.isArabic ? 'قاعدة العروض العليا' : 'High-latitude rule'),
                subtitle: Text(_highLatitudeLabel(HighLatitude.fromKey(settings.highLatitudeRule), ui.isArabic)),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _pickHighLatitudeRule(context, ref),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.schedule_outlined),
                title: Text(l10n.daylightSaving),
                subtitle: Text(
                  '${_dstModeLabel(l10n, settings.dstMode)} · '
                  '${_dstDeviceLine(l10n)}',
                ),
                trailing: Icon(
                  Directionality.of(context) == TextDirection.rtl
                      ? Icons.chevron_left
                      : Icons.chevron_right,
                ),
                onTap: () => _pickDstMode(context, ref),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.tune),
                title: Text(
                  Localizations.localeOf(context).languageCode == 'ar'
                      ? 'ضبط أوقات الصلاة'
                      : 'Prayer time adjustments',
                ),
                subtitle: Text(
                  Localizations.localeOf(context).languageCode == 'ar'
                      ? 'تقديم أو تأخير كل صلاة بالدقائق'
                      : 'Advance or delay each prayer in minutes',
                ),
                trailing: Icon(
                  Directionality.of(context) == TextDirection.rtl
                      ? Icons.chevron_left
                      : Icons.chevron_right,
                ),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const PrayerTimeAdjustmentsScreen(),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _Section(
            title: l10n.notifications,
            children: <Widget>[
              SwitchListTile(
                secondary: const Icon(Icons.notifications_active_outlined),
                title: Text(l10n.adhanNotifications),
                subtitle: Text(l10n.notificationsEnabled),
                value: settings.isAdhanEnabled,
                onChanged: (bool value) =>
                    _setAdhanEnabled(context, ref, value),
              ),
              SwitchListTile(
                secondary: const Icon(Icons.volunteer_activism_outlined),
                title: Text(Localizations.localeOf(context).languageCode == 'ar'
                    ? 'تذكيرات الدعاء والصلاة على النبي'
                    : 'Du’a and salawat reminders'),
                subtitle: Text(Localizations.localeOf(context).languageCode == 'ar'
                    ? 'دعاء لوالد المطوّر كل 24 ساعة، والصلاة على النبي كل 12 ساعة'
                    : 'Prayer for the developer’s father every 24h and salawat every 12h'),
                value: settings.salawatReminderEnabled,
                onChanged: (bool value) async {
                  final service = ref.read(notificationServiceProvider);
                  if (value) {
                    final bool granted = await service.requestPermissions();
                    if (!granted) {
                      if (context.mounted) {
                        _toast(context, l10n.notificationsDenied);
                      }
                      return;
                    }
                    await service.enableCommunityReminders();
                  } else {
                    await service.cancelCommunityReminders();
                  }
                  await ref.read(settingsControllerProvider.notifier).mutate(
                    (AppSettings current) =>
                        current.copyWith(salawatReminderEnabled: value),
                  );
                },
              ),
              SwitchListTile(
                secondary: const Icon(Icons.volume_off_outlined),
                title: Text(l10n.silentMode),
                subtitle: Text(l10n.silentModeDesc),
                value: settings.isAutoSilentEnabled,
                onChanged: (bool value) =>
                    _setAutoSilent(context, ref, value),
              ),
              // Jumu'ah has its own hour: the khutbah starts at the adhan, so
              // the silence is counted from it rather than from a typed clock.
              if (settings.isAutoSilentEnabled)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.mosque_outlined),
                  title: Text(l10n.jumuahSilentTitle),
                  subtitle: Text(l10n.jumuahSilentHint),
                  trailing: DropdownButton<int>(
                    value: settings.jumuahSilentMinutes,
                    underline: const SizedBox.shrink(),
                    items: const <int>[0, 30, 45, 60, 90]
                        .map(
                          (int minutes) => DropdownMenuItem<int>(
                            value: minutes,
                            child: Text(minutes == 0 ? '—' : '$minutes'),
                          ),
                        )
                        .toList(),
                    onChanged: (int? value) =>
                        _setJumuahSilent(context, ref, value ?? 0),
                  ),
                ),
              // The per-adhan detail lives one tap away: five prayers × (how it
              // alerts you + when it goes quiet) does not belong in a column of
              // switches.
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.tune),
                title: Text(l10n.adhanAlertPerPrayer),
                subtitle: Text(l10n.adhanAlertHint),
                trailing: const Icon(Icons.chevron_left),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const AdhanAlertsScreen(),
                  ),
                ),
              ),
              // The hourglass: one switch for both the system notification and
              // the floating card, so the two can never disagree.
              SwitchListTile(
                secondary: const Icon(Icons.hourglass_bottom_outlined),
                title: Text(l10n.prePrayerReminder),
                subtitle: Text(l10n.prePrayerHint),
                value: settings.preAdhanEnabled,
                onChanged: (bool value) =>
                    ref.read(settingsControllerProvider.notifier)
                        .setPreAdhanEnabled(value),
              ),
              if (settings.preAdhanEnabled) ...<Widget>[
                ListTile(
                  contentPadding: const EdgeInsetsDirectional.only(
                      start: 16, end: 16),
                  title: Text(l10n.prePrayerLead),
                  subtitle: Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Wrap(
                      spacing: 8,
                      children: <Widget>[
                        for (final int minutes in AppConstants.preAdhanChoices)
                          ChoiceChip(
                            label: Text('$minutes'),
                            selected: settings.preAdhanMinutes == minutes,
                            onSelected: (bool _) => ref
                                .read(settingsControllerProvider.notifier)
                                .setPreAdhanMinutes(minutes),
                          ),
                      ],
                    ),
                  ),
                ),
                // The clip itself is chosen on «التنبيهات», beside the adhan's
                // own: two sounds, one screen, auditionable in place. This row
                // only says where, so the two cannot drift apart.
                ListTile(
                  contentPadding:
                      const EdgeInsetsDirectional.only(start: 40, end: 16),
                  leading: Icon(
                    settings.preAdhanSound.audible
                        ? Icons.volume_up_outlined
                        : Icons.volume_off_outlined,
                  ),
                  title: Text(l10n.prePrayerSound),
                  subtitle: Text(l10n.prePrayerSoundHint),
                  trailing: const Icon(Icons.chevron_left),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (BuildContext _) => const AdhanAlertsScreen(),
                    ),
                  ),
                ),
              ],
              ListTile(
                leading: const Icon(Icons.alarm_on_outlined),
                title: Text(l10n.adhanNotifications),
                subtitle: Text(
                  ref.watch(pendingAdhanCountProvider).maybeWhen(
                        data: (int count) =>
                            '${l10n.scheduledCount(count)} · ${l10n.offline}',
                        orElse: () => l10n.offline,
                      ),
                ),
                trailing: TextButton(
                  onPressed: () => _reschedule(context, ref),
                  child: Text(l10n.refresh),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _Section(
            title: l10n.moreFeatures,
            children: <Widget>[
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.menu_book_outlined),
                title: Text(l10n.quran),
                subtitle: Text('${l10n.surahIndex} · ${l10n.tafsir}'),
                trailing: Icon(
                  Directionality.of(context) == TextDirection.rtl
                      ? Icons.chevron_left
                      : Icons.chevron_right,
                ),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const QuranHomeScreen()),
                ),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.local_library_outlined),
                title: Text(l10n.libraryTitle),
                subtitle: Text(l10n.librarySubtitle),
                trailing: Icon(
                  Directionality.of(context) == TextDirection.rtl
                      ? Icons.chevron_left
                      : Icons.chevron_right,
                ),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const LibraryHomeScreen(),
                  ),
                ),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.place_outlined),
                title: Text(l10n.mosqueRadar),
                subtitle: Text(l10n.nearbyMosques),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (BuildContext _) => const RadarScreen(),
                  ),
                ),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.calendar_month_outlined),
                title: Text(l10n.monthlyTimetable),
                subtitle: Text(l10n.monthlyTimetableSubtitle),
                trailing: Icon(
                  Directionality.of(context) == TextDirection.rtl
                      ? Icons.chevron_left
                      : Icons.chevron_right,
                ),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (BuildContext _) => const MonthlyTimetableScreen(),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ListTile(
            leading: const Icon(Icons.info_outline),
            title: Text(l10n.about),
            subtitle: Text(l10n.aboutDesc),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (BuildContext _) => const AboutScreen()),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _detect(BuildContext context, WidgetRef ref) async {
    await ref.read(locationActionProvider.notifier).detect();
    if (!context.mounted) return;
    final LocationUiState state = ref.read(locationActionProvider);
    final Failure? failure = state.failure;
    if (failure != null) {
      final AppLocalizations l10n = context.l10n;
      final String message = failure is PermissionFailure
          ? l10n.locationDenied
          : l10n.locationUnavailable;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
          action: SnackBarAction(
            label: l10n.openSettings,
            onPressed: () =>
                ref.read(locationServiceProvider).openLocationSettings(),
          ),
        ),
      );
      return;
    }
    await _reschedule(context, ref);
  }

  Future<void> _pickCity(BuildContext context, WidgetRef ref) async {
    final AppLocalizations l10n = context.l10n;
    final LocationService locationService = ref.read(locationServiceProvider);
    final Object? selected = await showModalBottomSheet<Object>(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext sheetContext) => _CityPicker(
        l10n: l10n,
        locationService: locationService,
      ),
    );
    if (selected == null) return;

    if (selected is CityPreset) {
      await ref.read(locationActionProvider.notifier).chooseCity(
            AppLocation(
              latitude: selected.latitude,
              longitude: selected.longitude,
              cityAr: selected.nameAr,
              cityEn: selected.nameEn,
              timeZoneId: selected.timeZoneId,
            ),
            method: selected.method,
          );
    } else if (selected is AppLocation) {
      // A searched city must carry the timezone of its own coordinates. Never
      // substitute the phone's timezone for a remote city (it shifts every alarm).
      final String? zone = selected.timeZoneId ??
          await locationService.timeZoneForCoordinates(
            selected.latitude,
            selected.longitude,
          );
      if (zone == null || zone.isEmpty) {
        if (context.mounted) {
          _toast(context, l10n.locationUnavailable);
        }
        return;
      }
      await ref.read(locationActionProvider.notifier).chooseCity(
            selected.copyWith(timeZoneId: zone),
          );
    } else {
      return;
    }
    if (!context.mounted) return;
    await _reschedule(context, ref);
  }

  /// Summer/winter time. Shown as a sheet with the device's own behaviour spelled
  /// out, because that is the only fact that tells the user whether to touch it.
  Future<void> _pickDstMode(BuildContext context, WidgetRef ref) async {
    final AppLocalizations l10n = context.l10n;
    final String current = ref.read(settingsProvider).dstMode;
    final String? picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (BuildContext sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                l10n.daylightSaving,
                style: Theme.of(sheetContext).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              Text(
                l10n.dstNote,
                style: Theme.of(sheetContext).textTheme.bodySmall,
              ),
              const SizedBox(height: 8),
              for (final _DstChoice choice in _dstChoices(l10n))
                RadioListTile<String>(
                  value: choice.mode,
                  groupValue: current,
                  title: Text(choice.title),
                  subtitle: Text(choice.subtitle),
                  onChanged: (String? value) => Navigator.of(sheetContext).pop(value),
                ),
            ],
          ),
        ),
      ),
    );
    if (picked == null || picked == current) return;
    await ref.read(settingsControllerProvider.notifier).setDstMode(picked);
    // Times are cached astronomically; only the shift changed, but the month table
    // and the armed alarms both have to be rebuilt.
    ref.invalidate(monthPrayerTimesProvider);
    if (!context.mounted) return;
    await _reschedule(context, ref);
  }
}

/// One entry of the summer/winter-time picker.
class _DstChoice {
  const _DstChoice(this.mode, this.title, this.subtitle);

  final String mode;
  final String title;
  final String subtitle;
}

List<_DstChoice> _dstChoices(AppLocalizations l10n) => <_DstChoice>[
      _DstChoice(kDstModeAuto, l10n.dstAuto, l10n.dstAutoDesc),
      _DstChoice(kDstModePlusOne, l10n.dstPlusOne, l10n.dstPlusOneDesc),
      _DstChoice(kDstModeMinusOne, l10n.dstMinusOne, l10n.dstMinusOneDesc),
    ];

String _dstModeLabel(AppLocalizations l10n, String mode) {
  switch (mode) {
    case kDstModePlusOne:
      return l10n.dstPlusOne;
    case kDstModeMinusOne:
      return l10n.dstMinusOne;
    default:
      return l10n.dstAuto;
  }
}

/// What the device is doing right now — the fact that decides whether the user
/// needs this setting at all.
String _dstDeviceLine(AppLocalizations l10n) {
  final String offset = formatUtcOffset(deviceUtcOffsetMinutes());
  if (!deviceObservesDst()) return '${l10n.dstDeviceFixed} · $offset';
  return '${deviceIsOnSummerTime() ? l10n.dstDeviceOnSummer : l10n.dstDeviceStandard}'
      ' · $offset';
}

String _prayerMethodLabel(PrayerMethod method, bool arabic) {
  final String name = switch (method) {
    PrayerMethod.muslimWorldLeague => 'Muslim World League',
    PrayerMethod.egyptian => 'Egyptian General Authority of Survey',
    PrayerMethod.ummAlQura => 'Umm Al-Qura',
    PrayerMethod.karachi => 'University of Islamic Sciences, Karachi',
    PrayerMethod.northAmerica => 'ISNA / North America',
    PrayerMethod.kuwait => 'Kuwait',
    PrayerMethod.qatar => 'Qatar',
    PrayerMethod.dubai => 'Dubai',
    PrayerMethod.turkiye => 'Türkiye Diyanet',
    PrayerMethod.singapore => 'Singapore',
    PrayerMethod.tehran => 'Tehran',
    PrayerMethod.jordan => 'Jordan',
    PrayerMethod.tunisia => 'Tunisia',
    PrayerMethod.algerian => 'Algerian method',
    PrayerMethod.morocco => 'Morocco method',
    PrayerMethod.france => 'France method',
    PrayerMethod.indonesian => 'Indonesia Kemenag method',
    PrayerMethod.moonsightingCommittee => 'Moonsighting Committee',
    PrayerMethod.gulfRegion => 'Gulf Region',
    PrayerMethod.other => 'Other',
  };
  if (!arabic) return name;
  return switch (method) {
    PrayerMethod.muslimWorldLeague => 'رابطة العالم الإسلامي',
    PrayerMethod.egyptian => 'الهيئة المصرية العامة للمساحة',
    PrayerMethod.ummAlQura => 'أم القرى',
    PrayerMethod.karachi => 'جامعة العلوم الإسلامية – كراتشي',
    PrayerMethod.northAmerica => 'ISNA – أمريكا الشمالية',
    PrayerMethod.kuwait => 'الكويت',
    PrayerMethod.qatar => 'قطر',
    PrayerMethod.dubai => 'دبي',
    PrayerMethod.turkiye => 'ديانت – تركيا',
    PrayerMethod.singapore => 'سنغافورة',
    PrayerMethod.tehran => 'طهران',
    PrayerMethod.jordan => 'الأردن',
    PrayerMethod.tunisia => 'تونس',
    PrayerMethod.algerian => 'الطريقة الجزائرية',
    PrayerMethod.morocco => 'الطريقة المغربية',
    PrayerMethod.france => 'طريقة فرنسا',
    PrayerMethod.indonesian => 'طريقة وزارة الشؤون الدينية – إندونيسيا',
    PrayerMethod.moonsightingCommittee => 'لجنة تحري الهلال',
    PrayerMethod.gulfRegion => 'منطقة الخليج',
    PrayerMethod.other => 'أخرى',
  };
}

String _asrMadhabLabel(AsrMadhab madhab, bool arabic) =>
    madhab == AsrMadhab.hanafi
        ? (arabic ? 'حنفي' : 'Hanafi')
        : (arabic ? 'شافعي / مالكي / حنبلي' : 'Shafi‘i / Maliki / Hanbali');

String _highLatitudeLabel(HighLatitude rule, bool arabic) => switch (rule) {
      HighLatitude.middleOfTheNight => arabic ? 'منتصف الليل' : 'Middle of the night',
      HighLatitude.seventhOfTheNight => arabic ? 'سبع الليل' : 'Seventh of the night',
      HighLatitude.twilightAngle => arabic ? 'زاوية الشفق' : 'Twilight angle',
    };

Future<T?> _choosePrayerSetting<T>({
  required BuildContext context,
  required String title,
  required T current,
  required List<T> values,
  required String Function(T value) label,
}) => showModalBottomSheet<T>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (BuildContext sheetContext) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
              child: Text(title, style: Theme.of(sheetContext).textTheme.titleLarge),
            ),
            for (final T value in values)
              RadioListTile<T>(
                value: value,
                groupValue: current,
                title: Text(label(value)),
                onChanged: (T? selected) => Navigator.of(sheetContext).pop(selected),
              ),
          ],
        ),
      ),
    );

Future<void> _pickPrayerMethod(BuildContext context, WidgetRef ref) async {
  final bool arabic = ref.read(settingsProvider).isArabic;
  final PrayerMethod current = PrayerMethod.fromKey(ref.read(settingsProvider).calcMethod);
  final PrayerMethod? picked = await _choosePrayerSetting<PrayerMethod>(
    context: context,
    title: arabic ? 'طريقة حساب أوقات الصلاة' : 'Prayer calculation method',
    current: current,
    values: PrayerMethod.values,
    label: (PrayerMethod value) => _prayerMethodLabel(value, arabic),
  );
  if (picked == null || picked == current) return;
  await ref.read(settingsControllerProvider.notifier).setCalculationMethod(picked.key);
  if (context.mounted) await _reschedule(context, ref);
}

Future<void> _pickAsrMadhab(BuildContext context, WidgetRef ref) async {
  final bool arabic = ref.read(settingsProvider).isArabic;
  final AsrMadhab current = AsrMadhab.fromKey(ref.read(settingsProvider).madhab);
  final AsrMadhab? picked = await _choosePrayerSetting<AsrMadhab>(
    context: context,
    title: arabic ? 'مذهب حساب العصر' : 'Asr juristic school',
    current: current,
    values: AsrMadhab.values,
    label: (AsrMadhab value) => _asrMadhabLabel(value, arabic),
  );
  if (picked == null || picked == current) return;
  await ref.read(settingsControllerProvider.notifier).setMadhab(picked.key);
  if (context.mounted) await _reschedule(context, ref);
}

Future<void> _pickHighLatitudeRule(BuildContext context, WidgetRef ref) async {
  final bool arabic = ref.read(settingsProvider).isArabic;
  final HighLatitude current = HighLatitude.fromKey(ref.read(settingsProvider).highLatitudeRule);
  final HighLatitude? picked = await _choosePrayerSetting<HighLatitude>(
    context: context,
    title: arabic ? 'قاعدة العروض العليا' : 'High-latitude rule',
    current: current,
    values: HighLatitude.values,
    label: (HighLatitude value) => _highLatitudeLabel(value, arabic),
  );
  if (picked == null || picked == current) return;
  await ref.read(settingsControllerProvider.notifier).setHighLatitudeRule(picked.key);
  if (context.mounted) await _reschedule(context, ref);
}
class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                title,
                style: Theme.of(context)
                    .textTheme
                    .titleLarge
                    ?.copyWith(color: Theme.of(context).colorScheme.primary),
              ),
              const SizedBox(height: 10),
              ...children,
            ],
          ),
        ),
      );
}

// ------------------------------------------------------- notification actions
//
// The switches *are* the scheduler: there is no separate "save" step and no
// background job, because the whole month is handed to the OS in one call.

/// Arms the adhan for the next month, or cancels every pending one.
Future<void> _setAdhanEnabled(
  BuildContext context,
  WidgetRef ref,
  bool value,
) async {
  final AppLocalizations l10n = context.l10n;
  final SettingsController controller =
      ref.read(settingsControllerProvider.notifier);
  final PrayerRepository repository = ref.read(prayerRepositoryProvider);

  if (value) {
    final bool granted =
        await ref.read(notificationServiceProvider).requestPermissions();
    if (!granted) {
      // Leave the switch off: without permission nothing would ever be heard,
      // and a switch that lies is worse than one that refuses.
      if (context.mounted) _toast(context, l10n.notificationsDenied);
      return;
    }
  }

  await controller.setNotificationsEnabled(value);

  if (!value) {
    await repository.cancelNotifications();
    ref.invalidate(pendingAdhanCountProvider);
    if (context.mounted) _toast(context, l10n.adhanCancelled);
    return;
  }

  final int armed = await repository.scheduleNotifications(
    days: AppConstants.notificationDaysAhead,
  );
  ref.invalidate(pendingAdhanCountProvider);
  if (context.mounted) _toast(context, l10n.adhanScheduled(armed));
}

/// Arms the mute/unmute windows around each prayer (Android only).
/// Arms the Jumu'ah window and keeps it in step with the plan.
Future<void> _setJumuahSilent(
  BuildContext context,
  WidgetRef ref,
  int minutes,
) async {
  await ref
      .read(settingsControllerProvider.notifier)
      .setJumuahSilentMinutes(minutes);
  final PrayerRepository repository = ref.read(prayerRepositoryProvider);
  await repository.scheduleSilence(days: AppConstants.notificationDaysAhead);
}

Future<void> _setAutoSilent(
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
    // Do-Not-Disturb access can only be granted by the user, so ask for it and
    // say why; if it stays refused, the switch stays off.
    if (context.mounted) _toast(context, l10n.silentNeedsPolicy);
    await audio.openPolicySettings();
    if (!context.mounted || !await audio.hasPolicyAccess()) return;
  }

  await controller.setSilentMode(value);

  if (!value) {
    await audio.cancelWindows();
    await audio.releaseRinger();
    return;
  }

  final int windows = await repository.scheduleSilence(
    days: AppConstants.notificationDaysAhead,
  );
  if (context.mounted) _toast(context, l10n.silentScheduled(windows));
}

/// Re-arms both schedules — needed after the location, method or madhab change,
/// because every future instant is now a different instant.
Future<void> _reschedule(BuildContext context, WidgetRef ref) async {
  final AppLocalizations l10n = context.l10n;
  final AppSettings settings = ref.read(settingsProvider);
  final PrayerRepository repository = ref.read(prayerRepositoryProvider);

  ref.invalidate(dayPrayerTimesProvider(ref.read(todayProvider)));
  ref.invalidate(monthPrayerTimesProvider);
  ref.invalidate(nextPrayerProvider);

  final int armed = settings.isAdhanEnabled
      ? await repository.scheduleNotifications(
          days: AppConstants.notificationDaysAhead,
        )
      : 0;
  if (settings.isAutoSilentEnabled) {
    await repository.scheduleSilence(days: AppConstants.notificationDaysAhead);
  }
  ref.invalidate(pendingAdhanCountProvider);
  if (context.mounted) _toast(context, l10n.adhanScheduled(armed));
}

void _toast(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(message)));
}

class _CityPicker extends StatefulWidget {
  const _CityPicker({
    required this.l10n,
    required this.locationService,
  });

  final AppLocalizations l10n;
  final LocationService locationService;

  @override
  State<_CityPicker> createState() => _CityPickerState();
}

class _CityPickerState extends State<_CityPicker> {
  String _query = '';
  Timer? _debounce;
  bool _searching = false;
  int _searchSerial = 0;
  String? _searchError;
  List<AppLocation> _worldResults = const <AppLocation>[];

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  void _onQueryChanged(String value) {
    _debounce?.cancel();
    _searchSerial++;
    setState(() {
      _query = value;
      _searchError = null;
    });
    final String query = value.trim();
    if (query.length < 3) {
      setState(() {
        _worldResults = const <AppLocation>[];
        _searching = false;
      });
      return;
    }

    // Nominatim's public service is rate-limited. Debounce to at most one
    // request per pause in typing; local presets remain available offline.
    final int serial = _searchSerial;
    _debounce = Timer(const Duration(milliseconds: 1100), () async {
      if (!mounted || serial != _searchSerial) return;
      setState(() => _searching = true);
      try {
        final List<AppLocation> results =
            await widget.locationService.searchCities(
          query,
          languageCode: Localizations.localeOf(context).languageCode,
        );
        if (!mounted || serial != _searchSerial) return;
        setState(() {
          _worldResults = results;
          _searchError = results.isEmpty ? widget.l10n.noResults : null;
        });
      } catch (_) {
        if (!mounted || serial != _searchSerial) return;
        setState(() {
          _worldResults = const <AppLocation>[];
          _searchError = widget.l10n.locationUnavailable;
        });
      } finally {
        if (mounted && serial == _searchSerial) {
          setState(() => _searching = false);
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final String q = _query.trim();
    final List<CityPreset> matches = q.isEmpty
        ? kCityPresets
        : kCityPresets
            .where((CityPreset c) =>
                c.nameAr.contains(q) ||
                c.nameEn.toLowerCase().contains(q.toLowerCase()) ||
                c.countryAr.contains(q) ||
                c.countryEn.toLowerCase().contains(q.toLowerCase()))
            .toList();

    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.8,
      child: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: TextField(
              autofocus: true,
              onChanged: _onQueryChanged,
              decoration: InputDecoration(
                hintText: widget.l10n.searchHint,
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searching
                    ? const Padding(
                        padding: EdgeInsets.all(14),
                        child: SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      )
                    : null,
              ),
            ),
          ),
          const Padding(
            padding: EdgeInsetsDirectional.only(start: 16, end: 16, bottom: 6),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                '© OpenStreetMap contributors',
                style: TextStyle(fontSize: 11),
              ),
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView(
              children: <Widget>[
                for (final CityPreset city in matches)
                  ListTile(
                    leading: const Icon(Icons.location_city_outlined),
                    title: Text(city.nameAr),
                    subtitle: Text('${city.nameEn} · ${city.countryAr}'),
                    onTap: () => Navigator.of(context).pop(city),
                  ),
                if (_worldResults.isNotEmpty)
                  const Padding(
                    padding: EdgeInsetsDirectional.fromSTEB(16, 12, 16, 4),
                    child: Text('Other cities and places'),
                  ),
                for (final AppLocation location in _worldResults)
                  ListTile(
                    leading: const Icon(Icons.public_outlined),
                    title: Text(location.cityAr ?? location.cityEn ?? ''),
                    subtitle: Text(
                      '${location.countryCode?.toUpperCase() ?? ''} · '
                      '${location.latitude.toStringAsFixed(4)}, '
                      '${location.longitude.toStringAsFixed(4)}',
                    ),
                    onTap: () => Navigator.of(context).pop(location),
                  ),
                if (_searchError != null && matches.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text(
                      _searchError!,
                      textAlign: TextAlign.center,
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

/// Kept for the step that adds a "reset everything" action; the date helper is
/// used by the same screen's footer.
String settingsFooterSubtitle(DateTime now, String localeCode) =>
    '${gregorianLabel(now, localeCode)} · '
    '${hijriLabel(now, localeCode: localeCode)}';
