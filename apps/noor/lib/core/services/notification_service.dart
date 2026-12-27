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
  NotificationService({FlutterLocalNotificationsPlugin? plugin})
      : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  static const MethodChannel _platform = MethodChannel('awan/location');

  /// The prayer card: posted and dismissed natively (see `MainActivity`).
  static const MethodChannel _cardChannel = MethodChannel('awan/clock');

  final FlutterLocalNotificationsPlugin _plugin;
  bool _initialized = false;
  String? _lastError;

  /// Non-null when the last platform call failed — surfaced in settings so a
  /// silent failure ("no adhan today") can never go unnoticed.
  String? get lastError => _lastError;

  Future<void> init({void Function(String payload)? onTap}) async {
    if (_initialized) return;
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
        const InitializationSettings(android: android, iOS: darwin),
        onDidReceiveNotificationResponse: (NotificationResponse response) {
          final String? payload = response.payload;
          if (payload != null) onTap?.call(payload);
        },
      );
      _initialized = true;
    } catch (error) {
      _lastError = '$error';
      if (kDebugMode) debugPrint('NotificationService.init failed: $error');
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

  /// Called only after the first-run notification permission has been granted.
  /// The first message is deliberately delayed by the requested interval.
  Future<int> enableCommunityReminders() async {
    await init();
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_communityRemindersEnabledKey, true);
    return topUpCommunityReminders(force: true);
  }

  /// A rolling horizon keeps the reminders queued by Android/iOS even while the
  /// application is closed. Replenish only when the horizon is nearly empty, so
  /// opening the app repeatedly does not postpone the next notification.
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
    final int slots = Platform.isIOS ? 15 : _salawatReminderSlots;
    final int fatherSlots = Platform.isIOS ? 15 : _fatherReminderSlots;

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

    for (int index = 1; index <= slots; index++) {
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

  /// Backward-compatible entry point used by earlier release patches.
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

  /// `zonedSchedule` is meaningless without a real local zone.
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
        final bool granted =
            await android.requestNotificationsPermission() ?? true;
        if (!granted) {
          _lastError = 'notifications_permission_denied';
          return false;
        }
        try {
          final bool? exactGranted =
              await android.requestExactAlarmsPermission();
          if (exactGranted == false) {
            _lastError = 'exact_alarm_not_granted_using_inexact_fallback';
          }
        } catch (error) {
          _lastError = 'exact_alarm_permission:$error';
        }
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
        importance: Importance.defaultImportance,
        playSound: false,
        enableVibration: false,
        audioAttributesUsage: AudioAttributesUsage.notification,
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
        await _plugin.cancel(request.id);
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
          'payload': item.payload ?? '',
        });
        armed++;
        continue;
      }

      try {
        await _plugin.zonedSchedule(
          item.id,
          item.title,
          item.body,
          tz.TZDateTime.from(item.at, tz.local),
          NotificationDetails(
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
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
          payload: item.payload,
        );
        armed++;
      } catch (error) {
        _lastError = '$error';
        if (kDebugMode) {
          debugPrint('zonedSchedule failed for id ${item.id}: $error');
        }
      }
    }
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
        await _adhanAlarms.invokeMethod<int>(
          'schedule',
          <String, Object?>{'items': nativeAdhans},
        );
      } catch (error) {
        _lastError = '$error';
      }
    }
    return armed;
  }

  static const String kPrayerFocusChannelId = 'muslim.prayer-focus';
}
