import 'dart:io';

import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import 'package:awan/features/prayer_engine/domain/entities/adhan_sound.dart';
import 'package:awan/features/prayer_engine/domain/entities/scheduled_adhan.dart';

/// Everything that talks to `flutter_local_notifications`.
///
/// **Zero tracking, zero network.** This class only ever hands a finished list
/// of instants to the operating system's own scheduler; it opens no socket, reads
/// no analytics, and starts no background service. Nothing here runs at prayer
/// time — the OS wakes, shows the notification, and goes back to sleep.
///
/// Design notes:
/// * **Timezone-aware scheduling** — `zonedSchedule` needs a real IANA zone, so
///   the zone id is read from the platform channel (Android
///   `TimeZone.getDefault().id`) and only then handed to `timezone`. A UTC
///   default would silently shift every adhan by the device's offset.
/// * **Exact alarms** — `AndroidScheduleMode.exactAllowWhileIdle` is requested
///   (a delayed adhan is a wrong adhan) and the user is sent to the system screen
///   that grants it if the OEM blocks it.
/// * **Battery** — the adhan channel is `Importance.max` / `Priority.max` with
///   the *alarm* audio usage, so it sounds like an alarm rather than a message,
///   even when the app is closed.
class NotificationService {
  static const MethodChannel _prayerFocusChannel =
      MethodChannel('muslim/prayer_focus');

  NotificationService({FlutterLocalNotificationsPlugin? plugin})
      : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  static const MethodChannel _platform = MethodChannel('awan/location');

  /// The prayer card: posted and dismissed natively (see `MainActivity`).
  static const MethodChannel _cardChannel = MethodChannel('awan/clock');

  final FlutterLocalNotificationsPlugin _plugin;
  bool _initialized = false;
  Future<void>? _initializing;
  String? _lastError;

  /// Non-null when the last platform call failed — surfaced in settings so a
  /// silent failure ("no adhan today") can never go unnoticed.
  String? get lastError => _lastError;

  Future<void> init({void Function(String payload)? onTap}) {
    if (_initialized) return Future<void>.value();
    final Future<void>? current = _initializing;
    if (current != null) return current;

    final Future<void> initialization = _initialize(onTap: onTap);
    _initializing = initialization;
    return initialization.whenComplete(() {
      if (identical(_initializing, initialization)) {
        _initializing = null;
      }
    });
  }

  Future<void> _initialize({void Function(String payload)? onTap}) async {
    try {
      await _initTimeZone();

      const AndroidInitializationSettings android =
          AndroidInitializationSettings('@mipmap/ic_launcher');
      const DarwinInitializationSettings darwin = DarwinInitializationSettings(
        requestAlertPermission: false,
        requestSoundPermission: false,
        requestBadgePermission: false,
      );

      await _plugin.initialize(
        settings: const InitializationSettings(android: android, iOS: darwin),
        onDidReceiveNotificationResponse: (NotificationResponse response) {
          final String? payload = response.payload;
          if (payload != null) onTap?.call(payload);
        },
      );
      _initialized = true;
      _lastError = null;
    } catch (error, stackTrace) {
      _lastError = 'notification_initialization:$error';
      debugPrint('NotificationService.init failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      rethrow;
    }
  }

  /// Reads the actual Android permission state after returning from system
  /// settings. Missing platform support is reported as denied, never assumed
  /// granted, so onboarding cannot accidentally pass on an unknown state.
  Future<Map<String, bool>> readAndroidPermissionStatus() async {
    if (!Platform.isAndroid) {
      return const <String, bool>{
        'notifications': true,
        'exactAlarm': true,
        'fullScreen': true,
        'batteryExempt': true,
      };
    }
    try {
      final Map<String, bool>? status =
          await _prayerFocusChannel.invokeMapMethod<String, bool>(
        'permissionStatus',
      );
      return <String, bool>{
        'notifications': status?['notifications'] ?? false,
        'exactAlarm': status?['exactAlarm'] ?? false,
        'fullScreen': status?['fullScreen'] ?? false,
        'batteryExempt': status?['batteryExempt'] ?? false,
      };
    } catch (error) {
      _lastError = 'permission_status:$error';
      if (kDebugMode) {
        debugPrint('Could not read Android permission state: $error');
      }
      return const <String, bool>{
        'notifications': false,
        'exactAlarm': false,
        'fullScreen': false,
        'batteryExempt': false,
      };
    }
  }

  /// Reports the independent alarm-stream volume and the device's current
  /// Do Not Disturb policy. A silent ringer is not the alarm stream.
  Future<Map<String, Object?>> readAdhanAudioStatus() async {
    if (!Platform.isAndroid) {
      return <String, Object?>{
        'alarmVolume': 1,
        'alarmMaxVolume': 1,
        'ringerMode': 0,
        'dndActive': false,
        'dndAllowsAlarms': true,
      };
    }
    try {
      final Map<String, Object?>? status =
          await _prayerFocusChannel.invokeMapMethod<String, Object?>(
        'adhanAudioStatus',
      );
      return <String, Object?>{
        'alarmVolume': (status?['alarmVolume'] as num?)?.toInt() ?? 0,
        'alarmMaxVolume': (status?['alarmMaxVolume'] as num?)?.toInt() ?? 0,
        'ringerMode': (status?['ringerMode'] as num?)?.toInt() ?? -1,
        'dndFilter': (status?['dndFilter'] as num?)?.toInt() ?? -1,
        'dndActive': status?['dndActive'] == true,
        'dndAllowsAlarms': status?['dndAllowsAlarms'] == true,
      };
    } on PlatformException catch (error) {
      _lastError = 'adhan_audio_status:${error.code}';
    } on MissingPluginException {
      _lastError = 'adhan_audio_status:missing_plugin';
    } catch (error) {
      _lastError = 'adhan_audio_status:$error';
    }
    return <String, Object?>{
      'alarmVolume': 0,
      'alarmMaxVolume': 0,
      'ringerMode': -1,
      'dndFilter': -1,
      'dndActive': true,
      'dndAllowsAlarms': false,
    };
  }

  Future<bool> openAdhanSoundSettings() async {
    if (!Platform.isAndroid) return true;
    try {
      return await _prayerFocusChannel.invokeMethod<bool>(
            'openAdhanSoundSettings',
          ) ??
          false;
    } catch (error) {
      _lastError = 'open_adhan_sound_settings:$error';
      return false;
    }
  }

  Future<bool> openAdhanDndSettings() async {
    if (!Platform.isAndroid) return true;
    try {
      return await _prayerFocusChannel.invokeMethod<bool>(
            'openAdhanDndSettings',
          ) ??
          false;
    } catch (error) {
      _lastError = 'open_adhan_dnd_settings:$error';
      return false;
    }
  }

  static const int fatherReminderNotificationId = 972001;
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
id: fatherReminderNotificationId + index - 1,
title: 'دعاء لوالد مطوّر رفيقك',
body: 'اللهم اغفر لوالد مطوّر رفيقك وارحمه، وعافه واعف عنه، وأكرم نزله ووسّع مدخله.',
scheduledDate: at,
notificationDetails: const NotificationDetails(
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
payload: 'father:mercy'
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
id: _salawatReminderBaseId + index,
title: 'الصلاة على النبي ﷺ',
body: 'اللهم صلِّ وسلم وبارك على نبينا محمد ﷺ.',
scheduledDate: at,
notificationDetails: const NotificationDetails(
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
payload: 'salawat:12h'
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
      if (father || salawat) await _plugin.cancel(
id: request.id
);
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
        await _plugin.cancel(
id: request.id
);
      }
    }
  }

  Future<void> _initTimeZone() async {
    tz_data.initializeTimeZones();
    String? id;
    if (Platform.isAndroid) {
      try {
        id = await _platform.invokeMethod<String>('timeZoneId');
      } on PlatformException {
        id = null;
      } on MissingPluginException {
        id = null;
      }
    }
    id ??= DateTime.now().timeZoneName;
    try {
      tz.setLocalLocation(tz.getLocation(id));
    } catch (_) {
      // Unknown abbreviation: keep UTC rather than shifting every alarm by the
      // device offset — the prayer times themselves are computed locally and
      // remain correct.
      _lastError = 'timezone_unknown:$id';
    }
  }

  /// Android 13+ (`POST_NOTIFICATIONS`) and iOS both require an explicit ask.
  /// Exact-alarm access is requested too: without it the adhan still fires, but
  /// the system may delay it.
  Future<bool> requestPermissions() async {
    await init();
    if (Platform.isAndroid) {
      try {
        final AndroidFlutterLocalNotificationsPlugin? android =
            _plugin.resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin>();
        if (android == null) {
          _lastError = 'android_notification_plugin_unavailable';
          return false;
        }
        // Older Android releases do not expose the runtime notification
        // permission; a null result there means no prompt is required.
        final bool? runtimePermission =
            await android.requestNotificationsPermission();
        // Android 8–12 has no POST_NOTIFICATIONS runtime prompt, but users can
        // still disable every app notification in system settings. Always read
        // the OS state after the request instead of treating a null prompt result
        // as proof that notifications are enabled.
        final Map<String, bool> osStatus = await readAndroidPermissionStatus();
        final bool granted =
            (runtimePermission ?? true) && (osStatus['notifications'] ?? false);
        if (!granted) {
          _lastError = 'notifications_permission_denied';
          return false;
        }
        // Do not open Android's exact-alarm special-access screen during
        // onboarding. The adhan and community reminders retain their safe
        // inexactAllowWhileIdle delivery path without this permission.
        return true;
      } catch (error) {
        _lastError = 'notification_permission:$error';
        if (kDebugMode) {
          debugPrint('Notification permission request failed: $error');
        }
        return false;
      }
    }
    final IOSFlutterLocalNotificationsPlugin? ios =
        _plugin.resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin>();
    try {
      final bool granted =
          await ios?.requestPermissions(alert: true, sound: true) ?? false;
      if (!granted) _lastError = 'ios_notifications_permission_denied';
      return granted;
    } catch (error) {
      _lastError = 'ios_notification_permission:$error';
      return false;
    }
  }

  /// Requests the two Android capabilities required for reliable prayer alarms.
  ///
  /// Exact alarms keep the adhan close to its calculated prayer time in Doze.
  /// Full-screen intent lets Android wake the lock screen for a genuine adhan.
  /// Both are special app-access settings on newer Android versions and must
  /// be initiated by a visible user action.
  Future<({bool exactAlarm, bool fullScreen})>
      requestAdhanBackgroundAccess() async {
    await init();
    if (!Platform.isAndroid) {
      return (exactAlarm: true, fullScreen: true);
    }

    final AndroidFlutterLocalNotificationsPlugin? android =
        _plugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    if (android == null) {
      _lastError = 'android_notification_plugin_unavailable';
      return (exactAlarm: false, fullScreen: false);
    }

    bool exactAlarm = false;
    bool fullScreen = false;
    try {
      exactAlarm = await android.requestExactAlarmsPermission() ?? false;
    } catch (error) {
      _lastError = 'exact_alarm_permission:$error';
      if (kDebugMode) {
        debugPrint('Exact-alarm permission request failed: $error');
      }
    }

    // Request this separately even when exact-alarm access was declined: a
    // visible heads-up alert is still useful, and each permission is independent.
    try {
      fullScreen =
          await android.requestFullScreenIntentPermission() ?? false;
    } catch (error) {
      _lastError = 'full_screen_intent_permission:$error';
      if (kDebugMode) {
        debugPrint('Full-screen intent permission request failed: $error');
      }
    }

    return (exactAlarm: exactAlarm, fullScreen: fullScreen);
  }

  /// True when Android already exempts this app from battery optimization.
  /// The exemption is optional and is never requested without a user action.
  Future<bool> batteryOptimizationExempt() async {
    if (!Platform.isAndroid) return true;
    try {
      return await _prayerFocusChannel.invokeMethod<bool>(
            'batteryOptimizationExempt',
          ) ??
          false;
    } catch (error) {
      _lastError = 'battery_optimization_status:$error';
      return false;
    }
  }

  /// Opens Android's user-managed battery optimization allow-list.
  Future<bool> openBatteryOptimizationSettings() async {
    if (!Platform.isAndroid) return true;
    try {
      return await _prayerFocusChannel.invokeMethod<bool>(
            'openBatteryOptimizationSettings',
          ) ??
          false;
    } catch (error) {
      _lastError = 'battery_optimization_settings:$error';
      return false;
    }
  }

  /// Creates/updates the three channels. On Android 8+ the channel — not the
  /// per-notification details — owns the importance, so this must run before
  /// anything is scheduled.
  Future<void> ensureChannels({
    required String adhanName,
    required String adhanDescription,
    required String reminderName,
    required String fridayName,
    String lockScreenName = 'مواقيت الصلاة',
    AdhanSound adhanSound = AdhanSound.adhanOne,
  }) async {
    await init();
    if (!Platform.isAndroid) return;
    final AndroidFlutterLocalNotificationsPlugin? android =
        _plugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    if (android == null) return;

    await android.createNotificationChannel(
      AndroidNotificationChannel(
        kAdhanChannelId,
        adhanName,
        description: adhanDescription,
        importance: Importance.max,
        playSound: adhanSound.audible,
        // The phone's own **alarm** tone, not its notification blip. A channel's
        // sound is frozen at creation and later edits are ignored, so the adhan
        // channel is versioned (`…v2`): on a device where an older build created
        // it silent, the same id would stay silent forever and «مفيش تنبيه صوتي»
        // would look like a code bug that no edit can fix.
        sound: const UriAndroidNotificationSound(
          'content://settings/system/alarm_alert',
        ),
        enableVibration: true,
        audioAttributesUsage: AudioAttributesUsage.alarm,
      ),
    );
    // Two reminder channels, not one with a mutable flag: Android bakes a
    // channel's sound in at creation and ignores later edits, so the only honest
    // way to let the reader switch the chime on and off is two channels — the
    // silent one and the one with the sound — and pick per notification.
    await android.createNotificationChannel(
      AndroidNotificationChannel(
        kReminderChannelId,
        reminderName,
        description: adhanDescription,
        importance: Importance.high,
        playSound: false,
      ),
    );
    await android.createNotificationChannel(
      AndroidNotificationChannel(
        kReminderSoundChannelId,
        reminderName,
        description: adhanDescription,
        importance: Importance.high,
        playSound: true,
        sound: const UriAndroidNotificationSound(
          'content://settings/system/alarm_alert',
        ),
        enableVibration: false,
        audioAttributesUsage: AudioAttributesUsage.alarm,
      ),
    );
    // The all-day lock-screen card. Silent by design: it lives on the lock
    // screen from Fajr to Isha and must never make a sound of its own — the
    // adhan, twenty minutes later or at the hour, is what rings.
    await android.createNotificationChannel(
      AndroidNotificationChannel(
        kLockScreenChannelId,
        lockScreenName,
        description: adhanDescription,
        importance: Importance.low,
        playSound: false,
        enableVibration: false,
        showBadge: false,
        audioAttributesUsage: AudioAttributesUsage.notification,
      ),
    );
    await android.createNotificationChannel(
      const AndroidNotificationChannel(
        'muslim.salawat.48h',
        'الصلاة على النبي ﷺ',
        description: 'تذكير هادئ كل 48 ساعة',
        importance: Importance.defaultImportance,
        playSound: false,
        enableVibration: false,
      ),
    );
    await android.createNotificationChannel(
      const AndroidNotificationChannel(
        kPrayerFocusChannelId,
        'تأكيد الصلاة',
        description: 'شاشة متابعة الصلاة بعد الأذان',
        importance: Importance.max,
        playSound: false,
        enableVibration: false,
      ),
    );
    // One channel per alert mode. A channel's sound and vibration are baked in at
    // creation and later edits are ignored, so «إشعار» / «اهتزاز» / «اهتزاز ونغمة»
    // cannot be a flag on a single adhan channel — they are three channels, and
    // each notification picks the one it was planned with.
    await android.createNotificationChannel(
      AndroidNotificationChannel(
        kAdhanVibrateChannelId,
        adhanName,
        description: adhanDescription,
        importance: Importance.high,
        playSound: false,
        enableVibration: true,
        audioAttributesUsage: AudioAttributesUsage.notification,
      ),
    );
    await android.createNotificationChannel(
      AndroidNotificationChannel(
        kAdhanQuietChannelId,
        adhanName,
        description: adhanDescription,
        importance: Importance.high,
        playSound: false,
        enableVibration: false,
        audioAttributesUsage: AudioAttributesUsage.alarm,
      ),
    );
    await android.createNotificationChannel(
      AndroidNotificationChannel(
        kFridayChannelId,
        fridayName,
        description: adhanDescription,
        importance: Importance.max,
        playSound: adhanSound.audible,
      ),
    );
    // One channel per bundled clip, for the adhan and for the reminder before it.
    // A channel's sound cannot be changed after it exists, so the clip *is* the
    // channel: choosing «أذان الصلاة» posts on `awan.adhan.s-adhan`, and choosing
    // it back later is the same channel with the same sound. The clips live in
    // `android/app/src/main/res/raw`, because the sound of a notification is
    // played by the system, which cannot read a Flutter asset.
    await android.createNotificationChannel(
      AndroidNotificationChannel(
        kEidChannelId,
        'تكبيرات العيد',
        description: adhanDescription,
        importance: Importance.max,
        playSound: true,
        sound: const RawResourceAndroidNotificationSound('takbirat'),
        enableVibration: true,
        audioAttributesUsage: AudioAttributesUsage.alarm,
      ),
    );
    for (final AdhanSound sound in AdhanSound.bundled) {
      final String? raw = sound.rawResource;
      if (raw == null) continue;
      await android.createNotificationChannel(
        AndroidNotificationChannel(
          sound.adhanChannelId(),
          adhanName,
          description: adhanDescription,
          importance: Importance.max,
          playSound: true,
          sound: RawResourceAndroidNotificationSound(raw),
          enableVibration: true,
          audioAttributesUsage: AudioAttributesUsage.alarm,
        ),
      );
      await android.createNotificationChannel(
        AndroidNotificationChannel(
          sound.reminderChannelId(),
          reminderName,
          description: adhanDescription,
          importance: Importance.high,
          playSound: true,
          sound: RawResourceAndroidNotificationSound(raw),
          enableVibration: false,
          audioAttributesUsage: AudioAttributesUsage.alarm,
        ),
      );
    }
  }

  /// Replaces the whole pending set in one shot and returns how many were armed.
  /// Adhan alarms are posted natively on Android so that every prayer shares a
  /// single notification id — a new adhan replaces the previous one instead of
  /// stacking for days in the shade. Reminders and iOS stay on the plugin.
  static const MethodChannel _adhanAlarms =
      MethodChannel('com.awan.app/adhan_alarms');

  Future<int> replaceSchedule(
    List<ScheduledAdhan> items, {
    bool playSound = true,
    bool vibrate = true,
    AdhanSound adhanSound = AdhanSound.adhanOne,
    AdhanSound preAdhanSound = AdhanSound.silent,
    String? channelName,
    List<EidMoment> eidMoments = const <EidMoment>[],
  }) async {
    await init();
    final List<PendingNotificationRequest> pendingBefore = await _pendingOrEmpty();
    for (final PendingNotificationRequest request in pendingBefore) {
      final bool isSalawat = request.id > _salawatReminderBaseId &&
          request.id <= _salawatReminderBaseId + _salawatReminderSlots;
      final bool isFatherReminder =
          request.id >= fatherReminderNotificationId &&
          request.id < fatherReminderNotificationId + _fatherReminderSlots;
      if (!isSalawat && !isFatherReminder) {
        await _plugin.cancel(
id: request.id
);
      }
    }
    int armed = 0;
    final DateTime now = DateTime.now();

    // A month of prayers is more than iOS will hold: it keeps at most 64
    // pending notifications per app and silently drops the rest, which would
    // arm the first days and lose the tail with no error anywhere. So iOS gets
    // the nearest 60 and the app re-plans on every open. Android has no such
    // cap and keeps the whole month.
    final List<ScheduledAdhan> planned = items
        .where((ScheduledAdhan item) => item.at.isAfter(now))
        .toList()
      ..sort((ScheduledAdhan a, ScheduledAdhan b) => a.at.compareTo(b.at));
    final List<ScheduledAdhan> horizon =
        Platform.isIOS ? planned.take(60).toList() : planned;

    final List<Map<String, Object?>> nativeAdhans = <Map<String, Object?>>[];

    for (final ScheduledAdhan item in horizon) {
      // A reminder is audible only when the reader asked for it *and* this item
      // was planned with sound; the adhan keeps its own choice.
      final bool reminderAudible = item.playsSound && preAdhanSound.audible;
      final bool prayerFollowUp = item.payload?.startsWith('prayer-followup:') ?? false;
      final String channel = prayerFollowUp
          ? kPrayerFocusChannelId
          : item.isReminder
              ? preAdhanSound.reminderChannelId()
              : switch (item.alertMode) {
                  AdhanAlertMode.tone => adhanSound.adhanChannelId(),
                  AdhanAlertMode.vibrate => AdhanSound.vibrateChannelId,
                  AdhanAlertMode.quiet => AdhanSound.quietChannelId,
                };
      final bool sounds = prayerFollowUp
          ? false
          : item.isReminder
              ? reminderAudible
              : (adhanSound.audible && item.alertMode == AdhanAlertMode.tone);
      final bool buzzes = !prayerFollowUp && item.alertMode != AdhanAlertMode.quiet;

      // Android: hand the alarm to the native scheduler, which posts under one
      // fixed id. Everything below is the plugin path, still used on iOS and
      // for the pre-adhan reminder.
      if (Platform.isAndroid && (!item.isReminder || prayerFollowUp)) {
        nativeAdhans.add(<String, Object?>{
          'id': item.id,
          'at': item.at.millisecondsSinceEpoch,
          'title': item.title,
          'body': item.body,
          'channel': channel,
          'countdown': item.countdownTo?.millisecondsSinceEpoch ?? 0,
          'timeZoneId': item.timeZoneId ?? '',
          'payload': item.payload ?? '',
        });
        armed++;
        continue;
      }

      try {
        await _plugin.zonedSchedule(
id: item.id,
title: item.title,
body: item.body,
scheduledDate: tz.TZDateTime.from(item.at, tz.local),
notificationDetails: NotificationDetails(
            android: AndroidNotificationDetails(
              channel,
              channelName ?? 'Adhan',
              channelDescription: 'Prayer time notifications',
              importance: item.isReminder
                  ? Importance.high
                  : (item.alertMode == AdhanAlertMode.quiet
                      ? Importance.defaultImportance
                      : Importance.max),
              priority: item.isReminder
                  ? Priority.high
                  : (item.alertMode == AdhanAlertMode.quiet
                      ? Priority.defaultPriority
                      : Priority.max),
              category: AndroidNotificationCategory.alarm,
              playSound: sounds,
              // Tapping it goes away by itself: a heads-up that lingers is a
              // heads-up that gets swiped instead of read.
              autoCancel: true,
              ongoing: false,
              enableVibration: buzzes && vibrate,
              audioAttributesUsage: AudioAttributesUsage.alarm,
              fullScreenIntent: false,
              // The hourglass keeps ticking where the phone is actually looked at:
              // a countdown to the adhan, drawn by the system on the lock screen,
              // which keeps running after the screen goes off because the OS owns
              // it — no wake-up, no timer of ours, nothing to drain.
              when: item.countdownTo?.millisecondsSinceEpoch,
              // A prayer alert that is still sitting on the lock screen a
              // quarter of an hour later has stopped being a reminder and become
              // litter. `setTimeoutAfter` is enforced by the notification
              // service itself, so it clears even if the app never runs again —
              // the same trick the architecture note asks for the iqama
              // countdown, applied to the alert we actually schedule.
              timeoutAfter: item.countdownTo == null
                  ? null
                  : const Duration(minutes: 15).inMilliseconds,
              usesChronometer: item.countdownTo != null,
              chronometerCountDown: item.countdownTo != null,
              visibility: item.isReminder
                  ? NotificationVisibility.public
                  : NotificationVisibility.private,
              styleInformation:
                  BigTextStyleInformation(item.body, htmlFormatBigText: false),
            ),
            iOS: DarwinNotificationDetails(
              presentAlert: true,
              presentSound: sounds,
              // iOS cannot point at an Android `res/raw` file; it plays a file
              // bundled with the app. Null keeps the system tone.
              sound: sounds
                  ? (item.isReminder ? preAdhanSound : adhanSound)
                      .darwinSoundName
                  : null,
              interruptionLevel: item.isReminder
                  ? InterruptionLevel.active
                  : InterruptionLevel.timeSensitive,
            ),
          ),
// Reminders must remain deliverable when Android exact-alarm
          // access is denied. Native prayer alarms keep their own fallback.
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
// Required on 17.x (iOS < 15 wall-clock semantics); harmless on newer
          // releases because it is interpreted as the absolute instant, which is
          // exactly what a prayer time is.
          payload: item.payload
);
        armed++;
      } catch (error) {
        _lastError = '$error';
        if (kDebugMode) {
          debugPrint('zonedSchedule failed for id ${item.id}: $error');
        }
      }
    }
    // The native method returns the number of prayer alarms AlarmManager
    // actually accepted. Keep Eid events out of the adhan count.
    final int expectedNativePrayerCount = nativeAdhans.where(
      (Map<String, Object?> item) {
        final String payload = item['payload'] as String? ?? '';
        return payload.startsWith('prayer:') ||
            payload.startsWith('prayer-followup:');
      },
    ).length;

    // The Eid takbir rides the same native plan (one notification id, one
    // cancellation sweep) but its own channel, because its clip is not an adhan.
    if (Platform.isAndroid) {
      for (int i = 0; i < eidMoments.length; i++) {
        final EidMoment moment = eidMoments[i];
        if (!moment.at.isAfter(now)) continue;
        nativeAdhans.add(<String, Object?>{
          'id': 900001 + i,
          'at': moment.at.millisecondsSinceEpoch,
          'title': moment.title,
          'body': moment.body,
          'channel': kEidChannelId,
        });
      }
    }
    if (Platform.isAndroid && nativeAdhans.isNotEmpty) {
      try {
        final int? nativeScheduled = await _adhanAlarms.invokeMethod<int>(
          'schedule',
          <String, Object?>{'items': nativeAdhans},
        );
        if (nativeScheduled != null) {
          armed += nativeScheduled - expectedNativePrayerCount;
          if (nativeScheduled < expectedNativePrayerCount) {
            _lastError =
                'android_adhan_schedule_partial:$nativeScheduled/$expectedNativePrayerCount';
          }
        } else {
          armed -= expectedNativePrayerCount;
          _lastError = 'android_adhan_schedule_returned_no_count';
        }
      } catch (error) {
        armed -= expectedNativePrayerCount;
        _lastError = '$error';
        if (kDebugMode) debugPrint('Native adhan scheduling failed: $error');
      }
    }
    return armed;
  }

  static const String kPrayerFocusChannelId = 'muslim.prayer-focus';
  Future<void> cancelAdhan() async {
    await init();
    final List<PendingNotificationRequest> pending = await _pendingOrEmpty();
    for (final PendingNotificationRequest request in pending) {
      // Silence windows belong to the audio manager, not to the adhan set.
      if (NotificationIds.isAdhanId(request.id)) {
        await _plugin.cancel(
id: request.id
);
      }
    }
    if (Platform.isAndroid) {
      try {
        await _adhanAlarms.invokeMethod<void>('cancelAll');
      } catch (_) {
        // The native side is absent on a platform without it; nothing to undo.
      }
    }
  }

  /// Puts the *next* prayer on the lock screen as one silent, ongoing card with
  /// the system's own ticking chronometer — clock, hourglass and the time left,
  /// all day, with nothing of ours awake.
  ///
  /// The card is a single fixed id, so each call replaces the previous one
  /// instead of stacking. [target] is the adhan instant the system counts down
  /// to; once it arrives the chronometer sits at zero until the next refresh.
  /// [enabled] false removes the card outright.
  Future<bool> showNextPrayerCard({
    required bool enabled,
    required String title,
    required String body,
    required DateTime? target,
    DateTime? since,
    bool countUp = false,
    DateTime? switchAt,
    String? afterTitle,
    String? afterBody,
    DateTime? afterWhen,
  }) async {
    await init();
    if (!Platform.isAndroid && !Platform.isIOS) return false;
    if (!enabled || target == null) {
      await cancelNextPrayerCard();
      return false;
    }
    // Android: posted natively, because the card must be *dismissed* by a tap
    // rather than opening the app, and the system chronometer has to run in both
    // directions — down to the adhan, up from it in the twenty minutes after.
    if (Platform.isAndroid) {
      try {
        await _cardChannel.invokeMethod<void>('postCard', <String, Object?>{
          'title': title,
          'body': body,
          'when': (since ?? target).millisecondsSinceEpoch,
          'countUp': countUp,
          // A count-up is only meaningful for the twenty minutes after the
          // adhan; the native side re-posts this text at [switchAt] by alarm.
          if (switchAt != null)
            'switchAt': switchAt.millisecondsSinceEpoch,
          if (afterTitle != null) 'afterTitle': afterTitle,
          if (afterBody != null) 'afterBody': afterBody,
          if (afterWhen != null)
            'afterWhen': afterWhen.millisecondsSinceEpoch,
        });
        return true;
      } catch (error) {
        _lastError = '$error';
        if (kDebugMode) debugPrint('postCard failed: $error');
        return false;
      }
    }
    try {
      await _plugin.show(
id: NotificationIds.lockScreenCard,
title: title,
body: body,
notificationDetails: const NotificationDetails(
          iOS: DarwinNotificationDetails(
            presentAlert: false,
            presentSound: false,
          ),
        ),
payload: 'lockscreen:next'
);
      return true;
    } catch (error) {
      _lastError = '$error';
      if (kDebugMode) debugPrint('showNextPrayerCard failed: $error');
      return false;
    }
  }

  Future<void> cancelNextPrayerCard() async {
    await init();
    try {
      if (Platform.isAndroid) {
        await _cardChannel.invokeMethod<void>('cancelCard');
      } else {
        await _plugin.cancel(
id: NotificationIds.lockScreenCard
);
      }
    } catch (error) {
      _lastError = '$error';
    }
  }

  /// How many adhan notifications the OS currently holds — the settings screen
  /// shows it, so "no adhan today" can never be a silent failure.
  Future<int> pendingCount() async {
    await init();
    if (Platform.isAndroid) {
      // The adhan plan lives in AlarmManager now, not in the plugin's store, so
      // asking the plugin alone would always answer zero.
      try {
        final int? armed = await _adhanAlarms.invokeMethod<int>('count');
        if (armed != null) return armed;
      } catch (_) {
        // Fall through to the plugin's own count.
      }
    }
    final List<PendingNotificationRequest> pending = await _pendingOrEmpty();
    return pending
        .where((PendingNotificationRequest r) => NotificationIds.isAdhanId(r.id))
        .length;
  }

  /// Reads the native AlarmManager plan instead of trusting a stale Dart-side
  /// approximation of the number of registered alarms.
  Future<Map<String, Object?>> readAdhanScheduleDiagnostics() async {
    if (!Platform.isAndroid) {
      return <String, Object?>{
        'pending': await pendingCount(),
        'exactAllowed': true,
        'exactArmed': 0,
        'fallbackArmed': 0,
        'scheduledAt': 0,
      };
    }
    try {
      final Map<String, Object?>? diagnostics =
          await _adhanAlarms.invokeMapMethod<String, Object?>('diagnostics');
      return <String, Object?>{
        'pending': (diagnostics?['pending'] as num?)?.toInt() ?? 0,
        'exactAllowed': diagnostics?['exactAllowed'] == true,
        'exactArmed': (diagnostics?['exactArmed'] as num?)?.toInt() ?? 0,
        'fallbackArmed': (diagnostics?['fallbackArmed'] as num?)?.toInt() ?? 0,
        'scheduledAt': (diagnostics?['scheduledAt'] as num?)?.toInt() ?? 0,
      };
    } catch (error) {
      _lastError = 'adhan_schedule_diagnostics:$error';
      return <String, Object?>{
        'pending': 0,
        'exactAllowed': false,
        'exactArmed': 0,
        'fallbackArmed': 0,
        'scheduledAt': 0,
        'error': error.toString(),
      };
    }
  }

  /// The plugin's cache load can fail on the platform side (it is a known
  /// release-build fragility in flutter_local_notifications + Gson). Reporting
  /// adhan state is not worth crashing a settings screen over, so a failure
  /// here reads as "nothing pending" and is recorded in [_lastError].
  Future<List<PendingNotificationRequest>> _pendingOrEmpty() async {
    try {
      return await _plugin.pendingNotificationRequests();
    } catch (error) {
      _lastError = '$error';
      if (kDebugMode) {
        debugPrint('pendingNotificationRequests failed: $error');
      }
      return const <PendingNotificationRequest>[];
    }
  }

  // The `-v2` suffix is load-bearing, not cosmetic: Android freezes a channel's
  // sound at creation. A device that first created `awan.adhan` without a sound
  // keeps it silent for the life of the install, so fixing the sound means a new
  // channel id — the old one is simply abandoned.
  /// The Eid takbir channel: `takbirat.mp3`, created once at init.
  static const String kEidChannelId = 'awan.eid.takbirat';

  static const String kAdhanChannelId = AdhanSound.systemAdhanChannelId;
  static const String kAdhanVibrateChannelId = AdhanSound.vibrateChannelId;
  static const String kAdhanQuietChannelId = AdhanSound.quietChannelId;
  static const String kReminderChannelId = AdhanSound.silentReminderChannelId;
  static const String kLockScreenChannelId = 'awan.lockscreen-v2';
  static const String kReminderSoundChannelId =
      AdhanSound.systemReminderChannelId;
  static const String kFridayChannelId = 'awan.friday';
}
