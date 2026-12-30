package com.saip.awan

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import android.util.Log
import java.util.TimeZone
import org.json.JSONArray
import org.json.JSONObject

/**
 * Adhan alarms with **one** notification id.
 *
 * The plugin schedules each prayer as its own notification id, so the shade kept
 * every adhan of the last days: five a day, forever, because a notification only
 * leaves when it is tapped. The reader asked for the opposite — a new adhan
 * should take the place of the previous one.
 *
 * Android replaces a notification whose id is reused, so the fix is to post
 * every adhan under [AdhanNotification.ID]. The alarms themselves still need
 * distinct request codes (an AlarmManager PendingIntent is keyed by request
 * code), so the plan is scheduled natively here and the *notification* collapses
 * to one. A timeout clears even that one a while after the adhan, so a phone
 * left alone overnight does not wake up to yesterday's Fajr.
 */
object AdhanAlarm {

    const val ACTION = "com.saip.awan.ADHAN_ALARM"

    private const val PREFS = "awan_adhan_alarms"
    private const val KEY_PLAN = "plan"
    private const val TAG = "AwanAdhanAlarm"

    /** How many alarms are still ahead — the settings tile shows a real number. */
    fun pending(context: Context): Int {
        val stored = JSONArray(
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                .getString(KEY_PLAN, "[]") ?: "[]"
        )
        val now = System.currentTimeMillis()
        var live = 0
        for (i in 0 until stored.length()) {
            if (stored.optJSONObject(i)?.optLong("at", 0L) ?: 0L > now) live++
        }
        return live
    }

    fun schedule(context: Context, items: List<Map<String, Any?>>): Int {
        val manager =
            context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val stored = JSONArray()
        val now = System.currentTimeMillis()
        var armed = 0

        // A rebuilt plan may renumber the prayers; cancel what the previous
        // plan left armed so the phone cannot fire the same adhan twice.
        cancelArmed(context, manager)

        for (raw in items) {
            val id = (raw["id"] as? Number)?.toInt() ?: continue
            val at = (raw["at"] as? Number)?.toLong() ?: continue
            if (at <= now) continue

            val entry = JSONObject()
                .put("id", id)
                .put("at", at)
                .put("title", raw["title"] as? String ?: "")
                .put("body", raw["body"] as? String ?: "")
                .put("countdown", (raw["countdown"] as? Number)?.toLong() ?: 0L)
                .put("localOffset", TimeZone.getDefault().getOffset(at))
                .put("timeZoneId", raw["timeZoneId"] as? String ?: "")
                .put("channel", raw["channel"] as? String ?: AdhanNotification.FALLBACK_CHANNEL)
                .put("payload", raw["payload"] as? String ?: "")
            try {
                val payload = entry.optString("payload")
                val actualPrayerAlarm = payload.startsWith("prayer:")
                arm(
                    context,
                    manager,
                    at,
                    pendingIntent(context, id, entry),
                    id,
                    actualPrayerAlarm,
                )
                // Persist only alarms the OS actually accepted. Otherwise the
                // settings screen could report a full schedule even though a
                // rejected PendingIntent would never reach the receiver.
                stored.put(entry)
                val payload = entry.optString("payload")
                if (payload.startsWith("prayer:") ||
                    payload.startsWith("prayer-followup:")) {
                    armed++
                }
            } catch (error: Exception) {
                Log.w(TAG, "could not arm $id: $error")
            }
        }

        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .edit()
            .putString(KEY_PLAN, stored.toString())
            .apply()
        Log.i(TAG, "armed ${stored.length()} of ${items.size} requested adhan alarms")
        return armed
    }

    /** Cancels what this process scheduled; called whenever the plan is rebuilt. */
    fun cancelAll(context: Context) {
        val manager =
            context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val plan = readPlan(context)
        for (i in 0 until plan.length()) {
            val entry = plan.optJSONObject(i) ?: continue
            val id = entry.optInt("id", 0)
            manager.cancel(pendingIntent(context, id, entry))
        }
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .edit()
            .remove(KEY_PLAN)
            .apply()
    }


    fun cancelFollowUpForPrayer(context: Context, adhanPayload: String) {
        val parts = adhanPayload.split(":")
        if (parts.size < 3) return
        val datePrefix = parts[2].take(10)
        val prefix = "prayer-followup:" + parts[1] + ":" + datePrefix
        val manager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val plan = readPlan(context)
        val kept = JSONArray()
        for (i in 0 until plan.length()) {
            val entry = plan.optJSONObject(i) ?: continue
            if (entry.optString("payload").startsWith(prefix)) {
                manager.cancel(pendingIntent(context, entry.optInt("id", 0), entry))
            } else {
                kept.put(entry)
            }
        }
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .edit()
            .putString(KEY_PLAN, kept.toString())
            .apply()
    }

    /**
     * Alarms do not survive a reboot. The plan is kept as JSON, so the boot
     * receiver can arm the remaining prayers without the Flutter engine — the
     * same reason the silence windows are stored natively.
     */
    fun rearmAfterBoot(context: Context) {
        val plan = readPlan(context)
        if (plan.length() == 0) return
        val items = ArrayList<Map<String, Any?>>(plan.length())
        for (i in 0 until plan.length()) {
            val entry = plan.optJSONObject(i) ?: continue
            items.add(
                mapOf(
                    "id" to entry.optInt("id"),
                    "at" to entry.optLong("at"),
                    "title" to entry.optString("title"),
                    "body" to entry.optString("body"),
                    "channel" to entry.optString("channel"),
                    "countdown" to entry.optLong("countdown"),
                    "timeZoneId" to entry.optString("timeZoneId"),
                    "payload" to entry.optString("payload"),
                )
            )
        }
        schedule(context, items)
    }

    /**
     * Keep the same local prayer-clock time when the device timezone changes.
     * The offset for each planned occurrence is stored with the alarm. This
     * avoids replaying old UTC instants after travelling to another timezone.
     */
    fun rearmAfterTimeZoneChange(context: Context) {
        val plan = readPlan(context)
        if (plan.length() == 0) return
        val now = System.currentTimeMillis()
        val items = ArrayList<Map<String, Any?>>(plan.length())
        for (i in 0 until plan.length()) {
            val entry = plan.optJSONObject(i) ?: continue
            val previousAt = entry.optLong("at", 0L)
            if (previousAt <= now) continue
            val previousOffset = entry.optInt(
                "localOffset",
                TimeZone.getDefault().getOffset(previousAt),
            )
            val currentOffset = TimeZone.getDefault().getOffset(previousAt)
            val stableLocationZone = entry.optString("timeZoneId").isNotBlank()
            val adjustedAt = if (stableLocationZone) previousAt else
                previousAt + (currentOffset - previousOffset).toLong()
            if (adjustedAt <= now) continue
            items.add(
                mapOf(
                    "id" to entry.optInt("id"),
                    "at" to adjustedAt,
                    "title" to entry.optString("title"),
                    "body" to entry.optString("body"),
                    "channel" to entry.optString("channel"),
                    "countdown" to entry.optLong("countdown"),
                    "timeZoneId" to entry.optString("timeZoneId"),
                    "payload" to entry.optString("payload"),
                ),
            )
        }
        schedule(context, items)
    }

    private fun cancelArmed(context: Context, manager: AlarmManager) {
        val previous = readPlan(context)
        for (i in 0 until previous.length()) {
            val entry = previous.optJSONObject(i) ?: continue
            manager.cancel(pendingIntent(context, entry.optInt("id", 0), entry))
        }
    }

    private fun readPlan(context: Context): JSONArray {
        val raw = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .getString(KEY_PLAN, null) ?: return JSONArray()
        return try {
            JSONArray(raw)
        } catch (error: Exception) {
            JSONArray()
        }
    }

    /**
     * A real prayer adhan is an alarm-clock event, not an ordinary background
     * timer. AlarmClockInfo is surfaced by Android as the next alarm and is
     * explicitly permitted to start the playback foreground service at trigger
     * time. Follow-up reminders remain exact wakeup alarms.
     */
    private fun arm(
        context: Context,
        manager: AlarmManager,
        at: Long,
        pending: PendingIntent,
        id: Int,
        actualPrayerAlarm: Boolean,
    ) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S &&
            !manager.canScheduleExactAlarms()
        ) {
            Log.w(TAG, "exact-alarm access missing; using inexact fallback for id=$id")
            manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pending)
            return
        }

        try {
            if (actualPrayerAlarm) {
                val showIntent = PendingIntent.getActivity(
                    context,
                    500000 + id,
                    Intent(context, MainActivity::class.java).apply {
                        action = "com.saip.awan.SHOW_PRAYER_ALARM.$id"
                        flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
                    },
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
                )
                manager.setAlarmClock(
                    AlarmManager.AlarmClockInfo(at, showIntent),
                    pending,
                )
                Log.i(TAG, "armed prayer alarm-clock id=$id at=$at")
            } else {
                manager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pending)
                Log.i(TAG, "armed exact follow-up id=$id at=$at")
            }
        } catch (error: SecurityException) {
            Log.e(TAG, "exact alarm rejected for id=$id; using inexact fallback", error)
            manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pending)
        }
    }

    private fun pendingIntent(
        context: Context,
        id: Int,
        entry: JSONObject
    ): PendingIntent {
        val intent = Intent(context, AdhanAlarmReceiver::class.java).apply {
            action = ACTION
            putExtra("id", id)
            putExtra("title", entry.optString("title"))
            putExtra("body", entry.optString("body"))
            putExtra("countdown", entry.optLong("countdown"))
            putExtra("channel", entry.optString("channel"))
            putExtra("payload", entry.optString("payload"))
        }
        return PendingIntent.getBroadcast(
            context,
            id,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
    }
}

/** What runs at the prayer time: one notification, one id. */
class AdhanAlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val title = intent.getStringExtra("title") ?: return
        val body = intent.getStringExtra("body") ?: ""
        val channel = intent.getStringExtra("channel")
            ?: AdhanNotification.FALLBACK_CHANNEL
        val countdown = intent.getLongExtra("countdown", 0L)
        val payload = intent.getStringExtra("payload") ?: ""
        // Only the two complete adhan recordings use the media-playback
        // service. Short tanbih tones and the phone's system alarm sound remain
        // on their selected notification channels; quiet/vibrate never plays audio.
        val isFullAdhan = channel.contains("s-adhan1") || channel.contains("s-adhan2")
        if (payload.startsWith("prayer:") && isFullAdhan) {
            AdhanPlaybackService.start(context, title, body, channel, countdown, payload)
            return
        }
        AdhanNotification.post(context, title, body, channel, countdown, payload)
    }
}

/** Restores alarms after boot, package replacement and Android permission changes. */
class AdhanBootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            Intent.ACTION_TIMEZONE_CHANGED -> AdhanAlarm.rearmAfterTimeZoneChange(context)
            Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_MY_PACKAGE_REPLACED,
            Intent.ACTION_TIME_CHANGED,
            "android.app.action.SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED" -> {
                AdhanAlarm.rearmAfterBoot(context)
            }
            else -> return
        }
    }
}

object AdhanNotification {

    /**
     * The single id every adhan is posted under. Reusing it is what makes the
     * new adhan *replace* the previous one instead of stacking under it.
     */
    const val ID = 2

    const val FALLBACK_CHANNEL = "awan.adhan-fallback"

    /** An adhan that is still on the shade an hour later is litter, not a call. */
    private const val TIMEOUT_MS = 20 * 60 * 1000L

    private const val TAG = "AwanAdhan"

    fun post(
        context: Context,
        title: String,
        body: String,
        channelId: String,
        countdownTo: Long = 0L,
        payload: String = ""
    ) {
        val manager =
            context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val channel = ensureChannel(context, manager, channelId)

        val open = PendingIntent.getActivity(
            context,
            0,
            Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
                putExtra("prayerPayload", payload)
            },
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        // Only the actual adhan may wake the lock screen. Quiet-mode and
        // delayed prayer-focus notifications remain ordinary notifications.
        val isPrayerAdhan = payload.startsWith("prayer:") &&
            !channelId.contains(".quiet") &&
            !channelId.contains(".vibrate")
        val canUseFullScreen = Build.VERSION.SDK_INT < 34 ||
            manager.canUseFullScreenIntent()

        // Notification channels exist only on Android 8+. Keep the receiver
        // compatible with the app's minSdk (23) as well.
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(context, channel)
        } else {
            Notification.Builder(context)
        }

        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            // Android 6/7 have no notification channels. Apply the selected
            // adhan sound directly, or the device alarm sound for the system tone.
            val vibrateOnly = channelId.contains(".vibrate")
            val silent = channelId.contains(".quiet")
            if (!silent && !vibrateOnly) {
                val rawName = when {
                    channelId.contains("s-adhan2") -> "adhan_2"
                    channelId.contains("s-adhan1") -> "adhan_1"
                    else -> null
                }
                val rawId = rawName?.let {
                    context.resources.getIdentifier(it, "raw", context.packageName)
                } ?: 0
                val sound = if (rawId != 0) {
                    Uri.parse("android.resource://" + context.packageName + "/" + rawId)
                } else {
                    RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
                }
                builder.setSound(
                    sound,
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_ALARM)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                        .build()
                )
            }
            if (!silent && (isPrayerAdhan || vibrateOnly)) {
                builder.setVibrate(longArrayOf(0L, 300L, 250L, 300L))
            }
        }

        val notification = builder
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(Notification.BigTextStyle().bigText(body))
            .setCategory(Notification.CATEGORY_ALARM)
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .setAutoCancel(!(payload.startsWith("prayer:") || payload.startsWith("prayer-followup:")))
            .setOngoing(payload.startsWith("prayer:") || payload.startsWith("prayer-followup:"))
            .setContentIntent(open)
            .setFullScreenIntent(open, isPrayerAdhan && canUseFullScreen)
            .apply {
                if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
                    setPriority(Notification.PRIORITY_MAX)
                } else {
                    setTimeoutAfter(TIMEOUT_MS)
                }
                if (countdownTo > 0L) {
                    setWhen(countdownTo)
                    setShowWhen(true)
                    setUsesChronometer(true)
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                        setChronometerCountDown(true)
                    }
                }
            }
            .build()

        try {
            manager.notify(ID, notification)
        } catch (error: Exception) {
            Log.w(TAG, "notify failed: $error")
        }
    }

    /**
     * The plugin creates the adhan channels (a channel's sound is frozen at
     * creation, which is why the clip is part of its id). If the app has never
     * run since install there is nothing to post to, so a plain alarm-sound
     * channel is created once rather than losing the adhan silently.
     */
    private fun ensureChannel(
        context: Context,
        manager: NotificationManager,
        channelId: String
    ): String {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return channelId
        if (manager.getNotificationChannel(channelId) != null) return channelId

        // Normally Flutter creates these channels before planning alarms. This
        // native fallback recreates the requested clip if that call was delayed.
        val vibrationOnly = channelId.contains(".vibrate")
        val intentionallySilent = channelId.contains(".quiet") ||
            channelId == "muslim.prayer-focus"
        if (vibrationOnly || intentionallySilent) {
            val channel = NotificationChannel(
                channelId,
                "تنبيه الصلاة",
                if (vibrationOnly) NotificationManager.IMPORTANCE_HIGH
                else NotificationManager.IMPORTANCE_DEFAULT,
            ).apply {
                description = "تنبيه صلاة هادئ دون تشغيل ملف الأذان"
                setSound(null, null)
                enableVibration(vibrationOnly)
                if (vibrationOnly) vibrationPattern = longArrayOf(0L, 300L, 250L, 300L)
            }
            manager.createNotificationChannel(channel)
            return channelId
        }

        val rawName = when {
            channelId.contains("s-adhan2") -> "adhan_2"
            channelId.contains("s-tanbih1") -> "tanbih_1"
            channelId.contains("s-tanbih2") -> "tanbih_2"
            channelId.contains("s-tanbih3") -> "tanbih_3"
            channelId.contains("s-adhan1") -> "adhan_1"
            else -> null
        }
        if (rawName != null) {
            val rawId = context.resources.getIdentifier(rawName, "raw", context.packageName)
            if (rawId != 0) {
                val sound = Uri.parse("android.resource://" + context.packageName + "/" + rawId)
                val channel = NotificationChannel(
                    channelId,
                    "الأذان",
                    NotificationManager.IMPORTANCE_MAX
                ).apply {
                    description = "تنبيه وقت الصلاة"
                    enableVibration(true)
                    setSound(
                        sound,
                        AudioAttributes.Builder()
                            .setUsage(AudioAttributes.USAGE_ALARM)
                            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                            .build()
                    )
                }
                manager.createNotificationChannel(channel)
                return channelId
            }
        }

        if (manager.getNotificationChannel(FALLBACK_CHANNEL) == null) {
            val soundId = context.resources.getIdentifier(
                "adhan_1", "raw", context.packageName
            )
            if (soundId != 0) {
                val sound = Uri.parse("android.resource://" + context.packageName + "/" + soundId)
                val fallback = NotificationChannel(
                    FALLBACK_CHANNEL,
                    "الأذان",
                    NotificationManager.IMPORTANCE_MAX
                ).apply {
                    description = "تنبيه وقت الصلاة"
                    enableVibration(true)
                    setSound(
                        sound,
                        AudioAttributes.Builder()
                            .setUsage(AudioAttributes.USAGE_ALARM)
                            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                            .build()
                    )
                }
                manager.createNotificationChannel(fallback)
            }
        }
        return FALLBACK_CHANNEL
    }
}
