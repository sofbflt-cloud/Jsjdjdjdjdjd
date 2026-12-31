import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:awan/core/constants/app_constants.dart';
import 'package:awan/core/l10n/l10n.dart';
import 'package:awan/core/providers/core_providers.dart';
import 'package:awan/core/settings/app_settings.dart';
import 'package:awan/core/utils/clock_shift.dart';
import 'package:awan/core/utils/prayer_time_zone.dart';
import 'package:awan/features/prayer_engine/domain/entities/prayer_entities.dart';
import 'package:awan/features/prayer_engine/presentation/screens/prayer_commitment_screen.dart';
import 'package:awan/features/prayer_engine/presentation/services/prayer_confirmation_store.dart';
import 'package:awan/core/theme/app_settings_provider.dart';
import 'package:awan/features/prayer_engine/domain/repositories/prayer_repository.dart';
import 'package:awan/features/prayer_engine/presentation/providers/prayer_providers.dart';
import 'package:awan/features/prayer_engine/presentation/screens/dashboard_screen.dart';
import 'package:awan/features/quran_audio/presentation/widgets/quran_mini_player_bar.dart';
import 'package:awan/features/prayer_engine/presentation/screens/monthly_timetable_screen.dart';
import 'package:awan/features/prayer_engine/presentation/screens/qibla_screen.dart';
import 'package:awan/features/settings/presentation/screens/about_screen.dart';
import 'package:awan/features/settings/presentation/screens/settings_screen.dart';
import 'package:awan/features/tasbih/presentation/screens/tasbih_screen.dart';
import 'package:awan/l10n/app_localizations.dart';

/// The app frame: three destinations plus a drawer for the secondary screens.
///
/// Two energy decisions live here:
///
/// * the countdown ticker is **paused** on `paused`/`inactive` and resumed on
///   `resumed`, so a backgrounded app holds no running `Timer`;
/// * the destinations live in an `IndexedStack`, so switching tabs neither
///   rebuilds nor refetches the other tabs.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell>
    with WidgetsBindingObserver {
  int _index = 0;

  /// Five prayers a day, so 25 pending notifications is a week of runway.
  static const MethodChannel _prayerFocusChannel = MethodChannel('muslim/prayer_focus');
  final PrayerConfirmationStore _confirmationStore = const PrayerConfirmationStore();
  Timer? _focusPollTimer;
  bool _focusVisible = false;
  bool _focusOpening = false;
  bool _focusCheckInProgress = false;
  bool _scheduleMaintenanceInProgress = false;
  bool _scheduleMaintenanceRequested = false;
  bool _startupReady = false;
  static const String _adhanScheduleSettingsKey =
      'rafeeqak.adhan_schedule_signature.v1';
  String? _deferredPrayerPayload;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _prayerFocusChannel.setMethodCallHandler((MethodCall call) async {
      if (call.method == 'openPrayerFocus' && call.arguments is String) {
        await _openPrayerFocusFromPayload(call.arguments as String);
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(nextPrayerProvider.notifier).setActive(true);
      _startFocusPolling();
      unawaited(_startup());
    });
  }

  void _startFocusPolling() {
    if (_focusPollTimer != null) return;
    _focusPollTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      unawaited(_maybeShowLatestPrayer());
    });
  }

  void _stopFocusPolling() {
    _focusPollTimer?.cancel();
    _focusPollTimer = null;
  }

  Future<void> _startup() async {
    await _topUpAdhanSchedule();
    await _armSilenceWindows();
    if (!mounted) return;
    _startupReady = true;
    final String? deferredPayload = _deferredPrayerPayload;
    _deferredPrayerPayload = null;
    if (deferredPayload != null) {
      await _openPrayerFocusFromPayload(deferredPayload);
    }
    await _consumePendingPrayerPayload();
    await _maybeShowLatestPrayer();
  }


  Future<void> _consumePendingPrayerPayload() async {
    try {
      final String? payload =
          await _prayerFocusChannel.invokeMethod<String>('consumePending');
      if (payload != null) await _openPrayerFocusFromPayload(payload);
    } catch (_) {}
  }

  Future<void> _openPrayerFocusFromPayload(String payload) async {
    if (!mounted) return;
    if (!_startupReady) {
      _deferredPrayerPayload = payload;
      return;
    }
    if (_focusVisible ||
        _focusOpening ||
        !ref.read(settingsProvider).prayerFocusEnabled) {
      return;
    }
    final bool isSnooze = payload.startsWith('prayer-snooze:');
    final String prefix = isSnooze
        ? 'prayer-snooze:'
        : payload.startsWith('prayer-followup:')
            ? 'prayer-followup:'
            : 'prayer:';
    if (!payload.startsWith(prefix)) return;
    final String rest = payload.substring(prefix.length);
    final int split = rest.indexOf(':');
    if (split <= 0) return;
    final String key = rest.substring(0, split);
    final DateTime? date = DateTime.tryParse(rest.substring(split + 1));
    if (date == null) return;

    PrayerName? prayer;
    for (final PrayerName candidate in PrayerName.obligatory) {
      if (candidate.key == key) {
        prayer = candidate;
        break;
      }
    }
    if (prayer == null) return;
    try {
      final day = await ref.read(prayerRepositoryProvider).day(date);
      final DateTime at = day.timeOf(prayer).add(
        Duration(minutes: resolveDstMinutes(ref.read(settingsProvider).dstMode)),
      );
      await _showPrayerFocus(prayer, at, allowSnoozed: isSnooze);
    } catch (_) {}
  }

  Future<void> _maybeShowLatestPrayer() async {
    if (!mounted || _focusVisible || _focusOpening ||
        !_startupReady || _focusCheckInProgress) return;
    _focusCheckInProgress = true;
    try {
      final AppSettings settings = ref.read(settingsProvider);
      if (!settings.prayerFocusEnabled) return;
      final day = ref.read(dayPrayerTimesProvider(ref.read(todayProvider))).valueOrNull;
      if (day == null) return;
      final DateTime now = PrayerTimeZone.now(settings.timeZoneId);
      final int shift = resolveDstMinutes(settings.dstMode);
      ({PrayerName prayer, DateTime at})? candidate;
      for (final PrayerName prayer in PrayerName.obligatory) {
        final DateTime at = day.timeOf(prayer).add(Duration(minutes: shift));
        if (at.isAfter(now) || now.difference(at) > const Duration(hours: 3)) continue;
        if (await _confirmationStore.isConfirmed(prayer.key, at)) continue;
        if (candidate == null || at.isAfter(candidate.at)) {
          candidate = (prayer: prayer, at: at);
        }
      }
      if (candidate != null) await _showPrayerFocus(candidate.prayer, candidate.at);
    } catch (error, stackTrace) {
      debugPrint('Prayer focus polling failed safely: $error');
      debugPrintStack(stackTrace: stackTrace);
    } finally {
      _focusCheckInProgress = false;
    }
  }

  Future<void> _showPrayerFocus(
    PrayerName prayer,
    DateTime at, {
    bool allowSnoozed = false,
  }) async {
    if (!mounted || _focusVisible || _focusOpening ||
        !ref.read(settingsProvider).prayerFocusEnabled) return;
    _focusOpening = true;
    try {
      if (!allowSnoozed &&
          await _confirmationStore.isConfirmed(prayer.key, at)) return;
      if (!mounted) return;
      _focusVisible = true;
      final int delay = ref.read(settingsProvider).prayerFocusDelayMinutes;
      final String prayerPayload =
          'prayer:' + prayer.key + ':' + at.toIso8601String();
      await Navigator.of(context, rootNavigator: true).push<void>(
        MaterialPageRoute<void>(
          fullscreenDialog: true,
          builder: (BuildContext _) => PrayerCommitmentScreen(
            prayer: prayer,
            prayerAt: at,
            delayMinutes: delay,
            onStopAdhan: () async {
              await _prayerFocusChannel.invokeMethod<void>('stopPlayback');
            },
            onSnooze: () async {
              try {
                final bool scheduled =
                    await _prayerFocusChannel.invokeMethod<bool>(
                          'snooze',
                          <String, Object?>{'payload': prayerPayload},
                        ) ??
                        false;
                if (scheduled) {
                  await _confirmationStore.confirm(prayer.key, at, 'snoozed');
                }
                return scheduled;
              } catch (_) {
                return false;
              }
            },
            onConfirm: (String status) async {
              await _confirmationStore.confirm(prayer.key, at, status);
              try {
                await _prayerFocusChannel.invokeMethod<void>(
                  'complete',
                  <String, Object?>{'payload': prayerPayload},
                );
              } catch (_) {}
            },
          ),
        ),
      );
    } catch (error, stackTrace) {
      debugPrint('Could not open prayer focus screen: $error');
      debugPrintStack(stackTrace: stackTrace);
    } finally {
      _focusVisible = false;
      _focusOpening = false;
    }
  }

  /// Auto-silent is armed from here, not only from the settings screen: alarms do
  /// not survive a reinstall or a reboot, and a reader who turns the switch on
  /// once should not have to remember to touch it again. Sixty-three days of
  /// windows are two binder calls — no wake-up, no timer, nothing left running.
  Future<void> _armSilenceWindows() async {
    try {
      final AppSettings settings = ref.read(settingsProvider);
      final PrayerRepository repository = ref.read(prayerRepositoryProvider);
      if (!settings.silentModeEnabled && settings.jumuahSilentMinutes == 0) {
        return;
      }
      await repository.scheduleSilence(days: AppConstants.notificationDaysAhead);
    } catch (_) {
      // Silence is an extra: it must never be the reason a launch fails.
    }
  }

  /// Keeps the operating system supplied with a month of adhan.
  ///
  /// The plan is handed over in one shot, but a user who does not open the app
  /// for a month would otherwise run out. So on every launch we merely *count*
  /// what is pending (one binder call, no network, no wake-up) and re-arm only
  /// when the runway drops below a week. That keeps the app self-healing without
  /// making launch cost anything measurable.
  String _buildAdhanScheduleSignature(AppSettings settings) {
    final List<MapEntry<String, int>> adjustments =
        settings.adjustments.entries.toList()
          ..sort((a, b) => a.key.compareTo(b.key));
    final String enabledPrayers = PrayerName.obligatory
        .map((PrayerName prayer) =>
            '${prayer.key}:${settings.isPrayerEnabled(prayer.key)}')
        .join(',');

    // UI-only preferences (theme, language, Quran font, etc.) must never
    // trigger a full month of alarm work when the app resumes.
    return <String>[
      settings.latitude.toStringAsFixed(6),
      settings.longitude.toStringAsFixed(6),
      settings.timeZoneId ?? 'device',
      settings.prayerTimesSource,
      settings.calcMethod,
      settings.madhab,
      settings.highLatitudeRule,
      settings.dstMode,
      adjustments.map((entry) => '${entry.key}:${entry.value}').join(','),
      enabledPrayers,
      settings.notificationsEnabled.toString(),
      settings.preAdhanEnabled.toString(),
      settings.preAdhanMinutes.toString(),
      settings.preAdhanSound.name,
      settings.adhanSound.name,
      settings.notificationVibration.toString(),
      settings.adhanPreferences.encode(),
      settings.prayerFocusEnabled.toString(),
      settings.prayerFocusDelayMinutes.toString(),
    ].join('|');
  }

  Future<void> _topUpAdhanSchedule() async {
    if (!mounted) return;
    if (_scheduleMaintenanceInProgress) {
      _scheduleMaintenanceRequested = true;
      return;
    }
    _scheduleMaintenanceInProgress = true;
    try {
      do {
        _scheduleMaintenanceRequested = false;
        final AppSettings settings = ref.read(settingsProvider);
        final PrayerRepository repository = ref.read(prayerRepositoryProvider);
        final notificationService = ref.read(notificationServiceProvider);
        final prefs = ref.read(sharedPreferencesProvider);
        await repository.ensureNotificationChannels();
        await repository.refreshLockScreenCard();

        final String scheduleSignature =
            _buildAdhanScheduleSignature(settings);
        final bool settingsChanged =
            prefs.getString(_adhanScheduleSettingsKey) != scheduleSignature;

        if (!settings.isAdhanEnabled) {
          if (settingsChanged) {
            await repository.cancelNotifications();
            await prefs.setString(_adhanScheduleSettingsKey, scheduleSignature);
          }
        } else {
          final int pending = await notificationService.pendingCount();
          final int enabledPrayerCount = PrayerName.obligatory
              .where((PrayerName prayer) => settings.isPrayerEnabled(prayer.key))
              .length;
          final int sevenDayRunway = enabledPrayerCount * 7;
          if (settingsChanged || pending < sevenDayRunway) {
            await repository.scheduleNotifications(
              days: AppConstants.notificationDaysAhead,
            );
            await prefs.setString(_adhanScheduleSettingsKey, scheduleSignature);
            if (mounted) ref.invalidate(pendingAdhanCountProvider);
          }
        }

          if (settings.salawatReminderEnabled) {
            await notificationService.ensureCommunityRemindersEnabled();
          } else {
            await notificationService.cancelCommunityReminders();
          }
      } while (_scheduleMaintenanceRequested && mounted);
    } catch (error, stackTrace) {
      debugPrint('Background notification maintenance failed: $error');
      debugPrintStack(stackTrace: stackTrace);
    } finally {
      _scheduleMaintenanceInProgress = false;
    }
  }

  @override
  void dispose() {
    _stopFocusPolling();
    _prayerFocusChannel.setMethodCallHandler(null);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final bool active = state == AppLifecycleState.resumed;
    ref.read(nextPrayerProvider.notifier).setActive(active);
    if (active) {
      _startFocusPolling();
      // A user may have changed notification / exact-alarm access in system
      // settings while the app was in the background. Rebuild the OS schedule
      // immediately on return so a restored permission takes effect.
      unawaited(_topUpAdhanSchedule());
      // Times may have elapsed while the app slept.
      ref.read(nextPrayerProvider.notifier).refresh();
      // ...and so has the prayer the lock-screen card is counting down to.
      unawaited(
        ref.read(prayerRepositoryProvider).refreshLockScreenCard(),
      );
      unawaited(_consumePendingPrayerPayload());
      unawaited(_maybeShowLatestPrayer());
    } else {
      _stopFocusPolling();
    }
  }

  void _go(int index) {
    setState(() => _index = index);
    Navigator.of(context).maybePop();
  }

  Future<void> _push(Widget screen) async {
    Navigator.of(context).pop();
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (BuildContext _) => screen),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AppSettings>(settingsProvider, (previous, next) {
      if (previous == null) return;
      // A location, calculation method, timezone, enabled-prayer or alert
      // preference change must replace the native month schedule immediately.
      // UI-only changes are filtered by the stable schedule signature.
      if (_buildAdhanScheduleSignature(previous) !=
          _buildAdhanScheduleSignature(next)) {
        unawaited(_topUpAdhanSchedule());
      }
    });
    final AppLocalizations l10n = context.l10n;
    final AppUiSettings ui = ref.watch(appSettingsProvider);

    return Scaffold(
      drawer: _AppDrawer(onTab: _go, onPush: _push),
      body: IndexedStack(
        index: _index,
        children: const <Widget>[
          DashboardScreen(),
          MonthlyTimetableScreen(embedded: true),
          SettingsScreen(),
        ],
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const QuranMiniPlayerBar(),
          NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: _go,
        // In elderly mode the labels would wrap to two lines at 150% text, so
        // only the selected destination keeps its label.
        labelBehavior: ui.isElderlyMode
            ? NavigationDestinationLabelBehavior.onlyShowSelected
            : NavigationDestinationLabelBehavior.alwaysShow,
        destinations: <Widget>[
          NavigationDestination(
            icon: const Icon(Icons.access_time_outlined),
            selectedIcon: const Icon(Icons.access_time_filled),
            label: l10n.prayerTimetable,
          ),
          NavigationDestination(
            icon: const Icon(Icons.calendar_month_outlined),
            selectedIcon: const Icon(Icons.calendar_month),
            label: l10n.monthlyTimetable,
          ),
          NavigationDestination(
            icon: const Icon(Icons.settings_outlined),
            selectedIcon: const Icon(Icons.settings),
            label: l10n.settings,
          ),
          ],
          ),
        ],
      ),
      // Elderly mode announces itself and is one tap away from being turned off
      // — a user must never feel trapped in a mode they cannot read.
      floatingActionButton: ui.isElderlyMode
          ? FloatingActionButton.extended(
              onPressed: () =>
                  ref.read(appSettingsProvider.notifier).setElderlyMode(false),
              icon: const Icon(Icons.close),
              label: Text(l10n.turnOffElderly),
            )
          : null,
    );
  }
}

class _AppDrawer extends ConsumerWidget {
  const _AppDrawer({required this.onTab, required this.onPush});

  final void Function(int) onTab;
  final Future<void> Function(Widget) onPush;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = context.l10n;
    final AppUiSettings ui = ref.watch(appSettingsProvider);
    final AppSettings settings = ref.watch(settingsProvider);
    final String city = ui.isArabic
        ? (settings.cityAr.isEmpty ? settings.cityEn : settings.cityAr)
        : (settings.cityEn.isEmpty ? settings.cityAr : settings.cityEn);

    return Drawer(
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(l10n.appFullName,
                      style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 6),
                  Row(
                    children: <Widget>[
                      Icon(Icons.place_outlined,
                          size: 16,
                          color: Theme.of(context).colorScheme.primary),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          city.isEmpty ? l10n.location : city,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.explore_outlined),
              title: Text(l10n.qibla),
              onTap: () => onPush(const QiblaScreen()),
            ),
            ListTile(
              leading: const Icon(Icons.touch_app_outlined),
              title: Text(l10n.tasbih),
              onTap: () => onPush(const TasbihScreen()),
            ),
            ListTile(
              leading: const Icon(Icons.calendar_month_outlined),
              title: Text(l10n.monthlyTimetable),
              onTap: () => onTab(1),
            ),
            const Divider(height: 1),
            SwitchListTile(
              secondary: const Icon(Icons.remove_red_eye_outlined),
              title: Text(l10n.elderlyMode),
              subtitle: Text(l10n.elderlyModeDesc),
              value: ui.isElderlyMode,
              onChanged: (bool value) =>
                  ref.read(appSettingsProvider.notifier).setElderlyMode(value),
            ),
            ListTile(
              leading: const Icon(Icons.brightness_6_outlined),
              title: Text(l10n.theme),
              subtitle: Text(switch (ui.themeMode) {
                ThemeMode.light => l10n.themeLight,
                ThemeMode.dark => l10n.themeDark,
                ThemeMode.system => l10n.themeSystem,
              }),
              onTap: () => ref.read(appSettingsProvider.notifier).toggleTheme(),
            ),
            ListTile(
              leading: const Icon(Icons.translate_outlined),
              title: Text(l10n.language),
              subtitle: Text(ui.isArabic ? l10n.arabic : l10n.english),
              onTap: () => ref.read(appSettingsProvider.notifier).toggleLocale(),
            ),
            const Spacer(),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.info_outline),
              title: Text(l10n.about),
              onTap: () => onPush(const AboutScreen()),
            ),
          ],
        ),
      ),
    );
  }
}
