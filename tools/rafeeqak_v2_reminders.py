#!/usr/bin/env python3
"""First-run notification permissions and scheduled community reminders."""
from __future__ import annotations
import sys
from pathlib import Path

ROOT = Path(sys.argv[1] if len(sys.argv) > 1 else "apps/noor")

def read(relative: str) -> str:
    path = ROOT / relative
    if not path.is_file():
        raise SystemExit("Required source file missing: " + str(path))
    return path.read_text(encoding="utf-8")

def write(relative: str, value: str) -> None:
    path = ROOT / relative
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(value, encoding="utf-8")

def replace_once(source: str, old: str, new: str, label: str) -> str:
    count = source.count(old)
    if count != 1:
        raise SystemExit(f"{label}: expected one match, found {count}")
    return source.replace(old, new, 1)

path = "lib/core/services/notification_service.dart"
service = read(path)
if "package:shared_preferences/shared_preferences.dart" not in service:
    service = replace_once(
        service,
        "import 'dart:io';",
        "import 'dart:io';\n\nimport 'package:shared_preferences/shared_preferences.dart';",
        "SharedPreferences import",
    )
old_init = """      _initialized = true;
      try {
        await _scheduleFatherReminder();
      } catch (error) {
        _lastError = '$error';
        if (kDebugMode) debugPrint('Father reminder schedule failed: $error');
      }"""
service = replace_once(service, old_init, "      _initialized = true;", "remove init-time reminder side effect")

start = service.find("  static const int fatherReminderNotificationId = 972001;")
end = service.find("  /// ", start)
# Find the timezone helper after the old reminder block, not a comment inside it.
end = service.find("  Future<void> _initTimeZone()", start)
if start < 0 or end < 0:
    raise SystemExit("Could not locate old father reminder implementation")

community_block = r'''  static const int fatherReminderNotificationId = 972001;
  static const int _fatherReminderSlots = 15;
  static const String fatherReminderChannelId = 'rafeeqak.father-reminder.v2';
  static const String _communityRemindersEnabledKey =
      'rafeeqak.community_reminders_enabled.v1';
  static const int _salawatReminderBaseId = 970000;
  static const int _salawatReminderSlots = 30;
  static const String _salawatChannelId = 'muslim.salawat.12h.v2';

  /// Called only after the user grants notification permission.
  Future<int> enableCommunityReminders() async {
    await init();
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_communityRemindersEnabledKey, true);
    return topUpCommunityReminders(force: true);
  }

  /// Migrate users from the previous release's salawat toggle. This enables
  /// the new preference only once; later launches preserve the current cadence.
  Future<int> ensureCommunityRemindersEnabled() async {
    await init();
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_communityRemindersEnabledKey) != true) {
      await prefs.setBool(_communityRemindersEnabledKey, true);
      return topUpCommunityReminders(force: true);
    }
    return topUpCommunityReminders();
  }

  /// OS-owned rolling schedules continue while the application is closed.
  /// Reopening the app does not reset the cadence while several alerts remain.
  Future<int> topUpCommunityReminders({bool force = false}) async {
    await init();
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_communityRemindersEnabledKey) != true) return 0;

    final List<PendingNotificationRequest> pending = await _pendingOrEmpty();
    final int fatherCount = pending.where((PendingNotificationRequest request) =>
        request.id >= fatherReminderNotificationId &&
        request.id < fatherReminderNotificationId + _fatherReminderSlots).length;
    final int salawatCount = pending.where((PendingNotificationRequest request) =>
        request.id > _salawatReminderBaseId &&
        request.id <= _salawatReminderBaseId + _salawatReminderSlots).length;
    if (!force && fatherCount >= 3 && salawatCount >= 3) {
      return fatherCount + salawatCount;
    }

    await _cancelCommunityReminderIds(pending);
    if (Platform.isAndroid) {
      final AndroidFlutterLocalNotificationsPlugin? android =
          _plugin.resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
      await android?.createNotificationChannel(
        const AndroidNotificationChannel(
          fatherReminderChannelId,
          'دعاء لوالد مطوّر رفيقك',
          description: 'تذكير كل 24 ساعة بالدعاء له بالرحمة والمغفرة',
          importance: Importance.defaultImportance,
          playSound: false,
          enableVibration: false,
        ),
      );
      await android?.createNotificationChannel(
        const AndroidNotificationChannel(
          _salawatChannelId,
          'الصلاة على النبي ﷺ',
          description: 'تذكير هادئ كل 12 ساعة بالصلاة على النبي',
          importance: Importance.defaultImportance,
          playSound: false,
          enableVibration: false,
        ),
      );
    }

    final tz.TZDateTime now = tz.TZDateTime.now(tz.local);
    int scheduled = 0;
    final int fatherSlots = Platform.isIOS ? 15 : _fatherReminderSlots;
    final int salawatSlots = _salawatReminderSlots;

    for (int index = 1; index <= fatherSlots; index++) {
      final tz.TZDateTime at = now.add(Duration(hours: 24 * index));
      try {
        await _plugin.zonedSchedule(
          fatherReminderNotificationId + index - 1,
          'دعاء لوالد مطوّر رفيقك',
          'اللهم اغفر لوالد مطوّر رفيقك وارحمه، وعافه واعف عنه، وأكرم نزله ووسّع مدخله.',
          at,
          const NotificationDetails(
            android: AndroidNotificationDetails(
              fatherReminderChannelId,
              'دعاء لوالد مطوّر رفيقك',
              channelDescription: 'تذكير كل 24 ساعة بالدعاء له بالرحمة والمغفرة',
              importance: Importance.defaultImportance,
              priority: Priority.defaultPriority,
              playSound: false,
              enableVibration: false,
              category: AndroidNotificationCategory.reminder,
              visibility: NotificationVisibility.private,
            ),
            iOS: DarwinNotificationDetails(
              presentAlert: true,
              presentSound: false,
              presentBadge: false,
              interruptionLevel: InterruptionLevel.passive,
            ),
          ),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
          payload: 'father:mercy',
        );
        scheduled++;
      } catch (error) {
        _lastError = '$error';
        if (kDebugMode) debugPrint('Father reminder schedule failed: $error');
      }
    }

    for (int index = 1; index <= salawatSlots; index++) {
      final tz.TZDateTime at = now.add(Duration(hours: 12 * index));
      try {
        await _plugin.zonedSchedule(
          _salawatReminderBaseId + index,
          'الصلاة على النبي ﷺ',
          'اللهم صلِّ وسلم وبارك على نبينا محمد ﷺ.',
          at,
          const NotificationDetails(
            android: AndroidNotificationDetails(
              _salawatChannelId,
              'الصلاة على النبي ﷺ',
              channelDescription: 'تذكير هادئ كل 12 ساعة بالصلاة على النبي',
              importance: Importance.defaultImportance,
              priority: Priority.defaultPriority,
              playSound: false,
              enableVibration: false,
              category: AndroidNotificationCategory.reminder,
            ),
            iOS: DarwinNotificationDetails(
              presentAlert: true,
              presentSound: false,
              presentBadge: false,
              interruptionLevel: InterruptionLevel.passive,
            ),
          ),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
          payload: 'salawat:12h',
        );
        scheduled++;
      } catch (error) {
        _lastError = '$error';
        if (kDebugMode) debugPrint('Salawat reminder schedule failed: $error');
      }
    }
    return scheduled;
  }

  Future<void> _cancelCommunityReminderIds(
    List<PendingNotificationRequest> pending,
  ) async {
    for (final PendingNotificationRequest request in pending) {
      final bool father = request.id >= fatherReminderNotificationId &&
          request.id < fatherReminderNotificationId + _fatherReminderSlots;
      final bool salawat = request.id > _salawatReminderBaseId &&
          request.id <= _salawatReminderBaseId + _salawatReminderSlots;
      if (father || salawat) await _plugin.cancel(request.id);
    }
  }

  Future<void> cancelCommunityReminders() async {
    await init();
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_communityRemindersEnabledKey, false);
    await _cancelCommunityReminderIds(await _pendingOrEmpty());
  }

  Future<int> pendingSalawatReminderCount() async {
    await init();
    final List<PendingNotificationRequest> pending = await _pendingOrEmpty();
    return pending.where((PendingNotificationRequest request) =>
        request.id > _salawatReminderBaseId &&
        request.id <= _salawatReminderBaseId + _salawatReminderSlots).length;
  }

  Future<int> topUpSalawatReminders() => topUpCommunityReminders();

  Future<void> cancelSalawatReminders() async {
    await init();
    final List<PendingNotificationRequest> pending = await _pendingOrEmpty();
    for (final PendingNotificationRequest request in pending) {
      if (request.id > _salawatReminderBaseId &&
          request.id <= _salawatReminderBaseId + _salawatReminderSlots) {
        await _plugin.cancel(request.id);
      }
    }
  }

'''
community_block = community_block.replace(chr(92) + chr(36) + "{", chr(36) + "{")
service = service[:start] + community_block + service[end:]

# Remove the superseded 48-hour scheduler that an earlier release patch added.
focus = service.find("  static const String kPrayerFocusChannelId = 'muslim.prayer-focus';")
dup = service.find("  static const int _salawatReminderBaseId = 970000;", focus)
end_dup = service.find("  Future<void> cancelAdhan() async {", dup)
if focus < 0 or dup < 0 or end_dup < 0:
    raise SystemExit("Could not find duplicate 48-hour scheduler")
service = service[:dup] + service[end_dup:]

old_preserve = """      final bool isSalawat = request.id > _salawatReminderBaseId &&
          request.id <= _salawatReminderBaseId + _salawatAndroidSlots;
      final bool isFatherReminder =
          request.id == fatherReminderNotificationId;"""
new_preserve = """      final bool isSalawat = request.id > _salawatReminderBaseId &&
          request.id <= _salawatReminderBaseId + _salawatReminderSlots;
      final bool isFatherReminder =
          request.id >= fatherReminderNotificationId &&
          request.id < fatherReminderNotificationId + _fatherReminderSlots;"""
service = replace_once(service, old_preserve, new_preserve,
                       "preserve both reminder id ranges")
service = replace_once(
    service,
    """        try {
          final bool? exactGranted =
              await android.requestExactAlarmsPermission();
          if (exactGranted == false) {
            _lastError = 'exact_alarm_not_granted_using_inexact_fallback';
          }
        } catch (error) {
          _lastError = 'exact_alarm_permission:$error';
        }
""",
    """        // Do not open Android's exact-alarm special-access screen during
        // onboarding. The adhan and community reminders retain their safe
        // inexactAllowWhileIdle delivery path without this permission.
""",
    "defer exact-alarm special access until explicitly needed",
)
write(path, service)

shell_path = "lib/features/shell/presentation/app_shell.dart"
shell = read(shell_path)
shell = replace_once(
    shell,
    """  Future<void> _startup() async {
    await _requestFirstRunPermissions();
    await _topUpAdhanSchedule();""",
    """  Future<void> _startup() async {
    await _requestFirstRunPermissions();
    try {
      await ref.read(notificationServiceProvider).topUpCommunityReminders();
    } catch (_) {}
    await _topUpAdhanSchedule();""",
    "top up community reminders on app open",
)
start = shell.find("  Future<void> _requestFirstRunPermissions() async {")
end = shell.find("\n  Future<void> _consumePendingPrayerPayload()", start)
if start < 0 or end < 0:
    raise SystemExit("Could not locate first-run permission flow")
shell = shell[:start] + """  Future<void> _requestFirstRunPermissions() async {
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
""" + shell[end:]
# Keep the legacy setting as one master switch for both reminder streams.
shell = replace_once(
    shell,
    """      final notificationService = ref.read(notificationServiceProvider);
      if (settings.salawatReminderEnabled) {
        await notificationService.topUpSalawatReminders();
      } else {
        await notificationService.cancelSalawatReminders();
      }
""",
    """      final notificationService = ref.read(notificationServiceProvider);
      if (settings.salawatReminderEnabled) {
        await notificationService.ensureCommunityRemindersEnabled();
      } else {
        await notificationService.cancelCommunityReminders();
      }
""",
    "use one master switch for both community reminders",
)
write(shell_path, shell)

# Let the reader enable or disable reminders later, even after declining on
# first launch. Ask for permission only in response to that explicit action.
settings_path = "lib/features/settings/presentation/screens/settings_screen.dart"
settings_screen = read(settings_path)
settings_screen = replace_once(
    settings_screen,
    """              SwitchListTile(
                secondary: const Icon(Icons.notifications_active_outlined),
                title: Text(l10n.adhanNotifications),
                subtitle: Text(l10n.notificationsEnabled),
                value: settings.isAdhanEnabled,
                onChanged: (bool value) =>
                    _setAdhanEnabled(context, ref, value),
              ),""",
    """              SwitchListTile(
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
              ),""",
    "community reminder master switch",
)
write(settings_path, settings_screen)

print("Applied opt-in father/salawat reminder schedules, simplified first launch and settings control.")
