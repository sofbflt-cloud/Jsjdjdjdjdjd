import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:awan/core/constants/app_constants.dart';
import 'package:awan/core/l10n/l10n.dart';
import 'package:awan/core/providers/core_providers.dart';
import 'package:awan/core/settings/app_settings.dart';
import 'package:awan/core/utils/clock_shift.dart';
import 'package:awan/features/prayer_engine/domain/entities/prayer_entities.dart';
import 'package:awan/features/prayer_engine/presentation/screens/prayer_commitment_screen.dart';
import 'package:awan/features/prayer_engine/presentation/services/prayer_confirmation_store.dart';
import 'package:awan/core/theme/app_settings_provider.dart';
import 'package:awan/features/prayer_engine/domain/repositories/prayer_repository.dart';
import 'package:awan/features/prayer_engine/presentation/providers/prayer_providers.dart';
import 'package:awan/features/prayer_engine/presentation/screens/dashboard_screen.dart';
import 'package:awan/features/quran_tafseer/presentation/screens/quran_pdf_reader_screen.dart';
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
  static const String _warshPromptSeenKey = 'warsh_mushaf_first_launch_prompt_seen_v1';
  static const int _warshMushafExpectedBytes = 153106439;
  final PrayerConfirmationStore _confirmationStore = const PrayerConfirmationStore();
  Timer? _focusPollTimer;
  bool _focusVisible = false;
  bool _startupReady = false;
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
      unawaited(_startup());
      _focusPollTimer = Timer.periodic(const Duration(seconds: 20), (_) {
        unawaited(_maybeShowLatestPrayer());
      });
    });
  }


  Future<void> _startup() async {
    await _requestFirstRunPermissions();
    await _maybePromptForWarshMushaf();
    try {
      await ref.read(notificationServiceProvider).topUpCommunityReminders();
    } catch (_) {}
    await _topUpAdhanSchedule();
    await _armSilenceWindows();
    _startupReady = true;
    final String? deferredPayload = _deferredPrayerPayload;
    _deferredPrayerPayload = null;
    if (deferredPayload != null) {
      await _openPrayerFocusFromPayload(deferredPayload);
    }
    await _consumePendingPrayerPayload();
    await _maybeShowLatestPrayer();
  }


  Future<void> _maybePromptForWarshMushaf() async {
    final preferences = ref.read(sharedPreferencesProvider);
    if (preferences.getBool(_warshPromptSeenKey) == true) return;

    // A previously downloaded copy should not trigger the first-launch prompt
    // again, including after an app update or a restored app-data backup.
    try {
      final Directory supportDirectory = await getApplicationSupportDirectory();
      final File savedMushaf = File(
        supportDirectory.path + '/quran/warsh_madinah.pdf',
      );
      if (await savedMushaf.exists() &&
          await savedMushaf.length() == _warshMushafExpectedBytes) {
        await preferences.setBool(_warshPromptSeenKey, true);
        return;
      }
    } catch (_) {
      // The reader performs its own storage check and offers a retry.
    }

    if (!mounted) return;
    final bool arabic = ref.read(settingsProvider).localeCode == 'ar';
    final bool? download = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: Text(
          arabic ? 'تنزيل المصحف الكامل' : 'Download the complete Mushaf',
        ),
        content: Text(
          arabic
              ? 'هل تريد تنزيل مصحف المدينة النبوية برواية ورش عن نافع؟ سيُحفظ داخل التطبيق ويعمل دون إنترنت بعد اكتمال التنزيل.'
              : 'Download the complete Madinah Mushaf in the Warsh narration? It will be saved inside the app and available offline after the download finishes.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(arabic ? 'لاحقًا' : 'Later'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            icon: const Icon(Icons.download_rounded),
            label: Text(arabic ? 'تنزيل الآن' : 'Download now'),
          ),
        ],
      ),
    );

    if (!mounted || download == null) return;
    await preferences.setBool(_warshPromptSeenKey, true);
    if (download) {
      await Navigator.of(context, rootNavigator: true).push<void>(
        MaterialPageRoute<void>(
          builder: (BuildContext _) => const QuranPdfReaderScreen(),
        ),
      );
    }
  }

  Future<void> _requestFirstRunPermissions() async {
    final AppSettings initialSettings = ref.read(settingsProvider);
    final bool firstRun = !initialSettings.onboardingSeen;

    // Refresh automatic location on first run, then only when access already
    // exists. A declined location permission must not trigger a prompt loop.
    if (initialSettings.locationMode == 'auto') {
      try {
        final service = ref.read(locationServiceProvider);
        final bool canRefresh = firstRun ||
            (await service.hasPermission() && await service.isServiceEnabled());
        if (canRefresh) {
          await ref.read(locationActionProvider.notifier).detect();
        }
      } catch (_) {}
    }
    if (!firstRun) return;

    // Notifications are the only essential first-run prompt. Overlay, full
    // screen, DND and battery access are requested later by their own features.
    bool notificationsGranted = false;
    try {
      notificationsGranted =
          await ref.read(notificationServiceProvider).requestPermissions();
    } catch (_) {}

    if (notificationsGranted) {
      try {
        await ref.read(notificationServiceProvider).enableCommunityReminders();
      } catch (_) {}
    } else {
      // Keep the settings switch truthful; the user can enable it later.
      try {
        await ref.read(settingsControllerProvider.notifier).mutate(
          (AppSettings current) =>
              current.copyWith(salawatReminderEnabled: false),
        );
      } catch (_) {}
    }

    try {
      await ref.read(settingsControllerProvider.notifier).mutate(
        (AppSettings current) => current.copyWith(onboardingSeen: true),
      );
    } catch (_) {}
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
    if (_focusVisible || !ref.read(settingsProvider).prayerFocusEnabled) return;
    final String prefix = payload.startsWith('prayer-followup:')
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
      await _showPrayerFocus(prayer, at);
    } catch (_) {}
  }

  Future<void> _maybeShowLatestPrayer() async {
    if (!mounted || _focusVisible || !_startupReady) return;
    final AppSettings settings = ref.read(settingsProvider);
    if (!settings.prayerFocusEnabled) return;
    final day = ref.read(dayPrayerTimesProvider(ref.read(todayProvider))).valueOrNull;
    if (day == null) return;
    final DateTime now = DateTime.now();
    final int shift = resolveDstMinutes(settings.dstMode);
    ({PrayerName prayer, DateTime at})? candidate;

    for (final PrayerName prayer in PrayerName.obligatory) {
      final DateTime at = day.timeOf(prayer).add(Duration(minutes: shift));
      if (at.isAfter(now) || now.difference(at) > const Duration(hours: 3)) {
        continue;
      }
      if (await _confirmationStore.isConfirmed(prayer.key, at)) continue;
      if (candidate == null || at.isAfter(candidate.at)) {
        candidate = (prayer: prayer, at: at);
      }
    }
    if (candidate != null) await _showPrayerFocus(candidate.prayer, candidate.at);
  }

  Future<void> _showPrayerFocus(PrayerName prayer, DateTime at) async {
    if (!mounted || _focusVisible || !ref.read(settingsProvider).prayerFocusEnabled) {
      return;
    }
    if (await _confirmationStore.isConfirmed(prayer.key, at)) return;
    _focusVisible = true;
    final int delay = ref.read(settingsProvider).prayerFocusDelayMinutes;
    try {
      await Navigator.of(context, rootNavigator: true).push<void>(
        MaterialPageRoute<void>(
          fullscreenDialog: true,
          builder: (BuildContext _) => PrayerCommitmentScreen(
            prayer: prayer,
            prayerAt: at,
            delayMinutes: delay,
            onConfirm: (String status) async {
              await _confirmationStore.confirm(prayer.key, at, status);
              try {
                await _prayerFocusChannel.invokeMethod<void>('complete', <String, Object?>{
                  'payload': 'prayer:' + prayer.key + ':' + at.toIso8601String(),
                });
              } catch (_) {}
            },
          ),
        ),
      );
    } finally {
      _focusVisible = false;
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
  Future<void> _topUpAdhanSchedule() async {
    try {
      final AppSettings settings = ref.read(settingsProvider);

      // Two things must happen on **every** launch, whether or not the month is
      // already armed:
      //
      // * the channels — Android freezes a channel's sound at creation, so a
      //   build that changes the adhan tone or the lock-screen card only takes
      //   effect once the new channel id is actually created;
      // * the all-day lock-screen card — otherwise it stays pointing at a prayer
      //   that has already passed.
      //
      // Both are one binder call each. They used to sit behind the runway check
      // below, which meant a phone that had been scheduled once never created the
      // new channels at all: the fix would have been invisible on exactly the
      // device it was written for.
      final PrayerRepository repository = ref.read(prayerRepositoryProvider);
      await repository.ensureNotificationChannels();
      await repository.refreshLockScreenCard();
      final notificationService = ref.read(notificationServiceProvider);
      if (settings.salawatReminderEnabled) {
        await notificationService.ensureCommunityRemindersEnabled();
      } else {
        await notificationService.cancelCommunityReminders();
      }

      if (!settings.isAdhanEnabled) return;

      // Rebuild the OS-owned plan on every launch. Pending alarms may still be
      // numerous while referring to an old city or an old clock/timezone.
      await repository.scheduleNotifications(
        days: AppConstants.notificationDaysAhead,
      );

      // The settings screen may already have read the (then empty) count: refresh
      // it so the number it shows is the number that was just armed.
      if (mounted) ref.invalidate(pendingAdhanCountProvider);
    } catch (_) {
      // A scheduling failure must never break the dashboard; the settings screen
      // surfaces the count and offers a manual re-arm.
    }
  }

  @override
  void dispose() {
    _focusPollTimer?.cancel();
    _prayerFocusChannel.setMethodCallHandler(null);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final bool active = state == AppLifecycleState.resumed;
    ref.read(nextPrayerProvider.notifier).setActive(active);
    if (active) {
      // Times may have elapsed while the app slept.
      ref.read(nextPrayerProvider.notifier).refresh();
      // ...and so has the prayer the lock-screen card is counting down to.
      unawaited(
        ref.read(prayerRepositoryProvider).refreshLockScreenCard(),
      );
      unawaited(_consumePendingPrayerPayload());
      unawaited(_maybeShowLatestPrayer());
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
      bottomNavigationBar: NavigationBar(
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
