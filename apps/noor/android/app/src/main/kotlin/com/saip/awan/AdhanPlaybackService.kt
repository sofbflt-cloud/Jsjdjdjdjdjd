package com.saip.awan

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.MediaPlayer
import android.net.Uri
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import android.util.Log
import java.util.Locale

/**
 * Plays the full bundled adhan as a foreground media-playback service.
 * The service notification channel is deliberately silent: the MediaPlayer
 * owns the recording, so Android's short notification-sound cutoff cannot
 * truncate the adhan and no second sound is played over it.
 */
class AdhanPlaybackService : Service() {

    companion object {
        const val ACTION_START = "com.saip.awan.action.START_ADHAN_PLAYBACK"
        const val ACTION_STOP = "com.saip.awan.action.STOP_ADHAN_PLAYBACK"

        private const val TAG = "AwanAdhanPlayback"
        private const val CHANNEL_TONE = "awan.adhan.playback.v1"
        private const val WAKE_LOCK_TIMEOUT_MS = 8L * 60L * 1000L

        fun start(
            context: Context,
            title: String,
            body: String,
            soundChannel: String,
            countdownTo: Long,
            payload: String,
            id: Int,
        ): Boolean {
            val intent = Intent(context, AdhanPlaybackService::class.java).apply {
                action = ACTION_START
                putExtra("title", title)
                putExtra("body", body)
                putExtra("soundChannel", soundChannel)
                putExtra("countdown", countdownTo)
                putExtra("payload", payload)
                putExtra("id", id)
            }
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    context.startForegroundService(intent)
                } else {
                    context.startService(intent)
                }
                return true
            } catch (error: Exception) {
                Log.e(TAG, "Could not start adhan playback service; using notification fallback", error)
                val posted = AdhanNotification.post(
                    context, title, body, soundChannel, countdownTo, payload,
                )
                if (posted) AdhanAlarm.markDelivered(context, id, payload)
                return posted
            }
        }
    }

    private var mediaPlayer: MediaPlayer? = null
    private var wakeLock: PowerManager.WakeLock? = null
    private var audioManager: AudioManager? = null
    private var audioFocusRequest: AudioFocusRequest? = null
    private var stopping = false
    private var pausedForFocus = false

    private fun isPhoneCallActive(): Boolean {
        val manager = audioManager
            ?: (getSystemService(Context.AUDIO_SERVICE) as AudioManager)
        return manager.mode == AudioManager.MODE_IN_CALL ||
            manager.mode == AudioManager.MODE_IN_COMMUNICATION ||
            manager.mode == AudioManager.MODE_RINGTONE
    }

    private val audioFocusListener = AudioManager.OnAudioFocusChangeListener { change ->
        when (change) {
            AudioManager.AUDIOFOCUS_LOSS -> {
                if (isPhoneCallActive()) {
                    stopPlayback()
                } else {
                    // A music/navigation app must not cancel a scheduled prayer call.
                    Log.w(TAG, "Permanent audio-focus loss outside a call; keeping adhan audible.")
                    mediaPlayer?.let { player ->
                        runCatching { player.setVolume(1.0f, 1.0f) }
                    }
                }
            }
            AudioManager.AUDIOFOCUS_LOSS_TRANSIENT -> {
                if (isPhoneCallActive()) {
                    mediaPlayer?.let { player ->
                        runCatching { player.pause() }
                        pausedForFocus = true
                    }
                } else {
                    // Duck for short prompts, but do not pause or discard the adhan.
                    mediaPlayer?.let { player ->
                        runCatching { player.setVolume(0.35f, 0.35f) }
                    }
                }
            }
            AudioManager.AUDIOFOCUS_LOSS_TRANSIENT_CAN_DUCK -> {
                mediaPlayer?.let { player ->
                    runCatching { player.setVolume(0.25f, 0.25f) }
                }
            }
            AudioManager.AUDIOFOCUS_GAIN -> {
                mediaPlayer?.let { player ->
                    runCatching {
                        player.setVolume(1.0f, 1.0f)
                        if (pausedForFocus) player.start()
                    }
                    pausedForFocus = false
                }
            }
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        return when (intent?.action) {
            ACTION_STOP -> {
                stopPlayback()
                START_NOT_STICKY
            }
            ACTION_START -> {
                stopping = false
                pausedForFocus = false
                val title = intent.getStringExtra("title") ?: "حان وقت الصلاة"
                val body = intent.getStringExtra("body") ?: ""
                val channel = intent.getStringExtra("soundChannel") ?: ""
                val countdown = intent.getLongExtra("countdown", 0L)
                val payload = intent.getStringExtra("payload") ?: ""
                val id = intent.getIntExtra("id", -1)
                startPlayback(title, body, channel, countdown, payload, id)
                START_REDELIVER_INTENT
            }
            else -> {
                stopSelf()
                START_NOT_STICKY
            }
        }
    }

    private fun startPlayback(
        title: String,
        body: String,
        soundChannel: String,
        countdownTo: Long,
        payload: String,
        id: Int,
    ) {
        releasePlayerAndFocus()
        releaseWakeLock()
        try {
            val channelId = ensurePlaybackChannel()
            val notification = buildPlaybackNotification(title, body, channelId, countdownTo, payload)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                startForeground(
                    AdhanNotification.ID,
                    notification,
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK,
                )
            } else {
                startForeground(AdhanNotification.ID, notification)
            }

            val powerManager = getSystemService(Context.POWER_SERVICE) as PowerManager
            wakeLock = powerManager.newWakeLock(
                PowerManager.PARTIAL_WAKE_LOCK,
                "Awan:AdhanPlayback",
            ).apply {
                setReferenceCounted(false)
                acquire(WAKE_LOCK_TIMEOUT_MS)
            }

            val attributes = AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_ALARM)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build()
            val manager = getSystemService(Context.AUDIO_SERVICE) as AudioManager
            // USAGE_ALARM isolates this path from media/ringtone volume. Android
            // still owns alarm volume and DND policy: an app cannot force audio
            // through a muted alarm stream or a strict Do Not Disturb rule.
            val alarmVolume = manager.getStreamVolume(AudioManager.STREAM_ALARM)
            if (alarmVolume <= 0) {
                Log.e(TAG, "Alarm stream volume is zero; ask the user to raise alarm volume.")
            }

            val focusGranted = requestAudioFocus(attributes)
            val phoneCallActive = isPhoneCallActive()
            if (!focusGranted && phoneCallActive) {
                throw IllegalStateException("Deferring adhan audio while a phone/voice call is active.")
            }
            if (!focusGranted) {
                // Focus is advisory for scheduled alarm audio. Do not silently
                // drop the prayer call because another app briefly holds focus.
                Log.w(TAG, "Audio focus denied outside a call; continuing alarm playback.")
            }

            val rawId = if (soundChannel.contains("s-adhan2")) R.raw.adhan_2 else R.raw.adhan_1
            val soundUri = Uri.parse("android.resource://$packageName/$rawId")
            val player = MediaPlayer()
            player.setAudioAttributes(attributes)
            player.setVolume(1.0f, 1.0f)
            player.setWakeMode(applicationContext, PowerManager.PARTIAL_WAKE_LOCK)
            player.setOnCompletionListener { stopPlayback() }
            player.setOnErrorListener { _, what, extra ->
                Log.e(TAG, "Adhan MediaPlayer error: what=$what extra=$extra")
                stopPlayback()
                true
            }
            player.setDataSource(this, soundUri)
            player.prepare()
            mediaPlayer = player
            player.start()
            AdhanAlarm.markDelivered(this, id, payload)
            Log.i(TAG, "Started full adhan playback from raw resource $rawId for id=$id")
        } catch (error: Exception) {
            Log.e(TAG, "Adhan playback failed; falling back to notification sound", error)
            stopPlayback()
            val posted = AdhanNotification.post(this, title, body, soundChannel, countdownTo, payload)
            if (posted) AdhanAlarm.markDelivered(this, id, payload)
        }
    }

    private fun requestAudioFocus(attributes: AudioAttributes): Boolean {
        val manager = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        audioManager = manager
        val result = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val request = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN)
                .setAudioAttributes(attributes)
                .setOnAudioFocusChangeListener(audioFocusListener)
                .setAcceptsDelayedFocusGain(false)
                .build()
            audioFocusRequest = request
            manager.requestAudioFocus(request)
        } else {
            @Suppress("DEPRECATION")
            manager.requestAudioFocus(
                audioFocusListener,
                AudioManager.STREAM_ALARM,
                AudioManager.AUDIOFOCUS_GAIN,
            )
        }
        return result == AudioManager.AUDIOFOCUS_REQUEST_GRANTED
    }

    private fun ensurePlaybackChannel(): String {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return CHANNEL_TONE
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (manager.getNotificationChannel(CHANNEL_TONE) == null) {
            val channel = NotificationChannel(
                CHANNEL_TONE,
                "الأذان الكامل",
                NotificationManager.IMPORTANCE_HIGH,
            ).apply {
                description = "تشغيل الأذان الكامل مع عناصر تحكم الإيقاف"
                setSound(null, null)
                enableVibration(true)
                vibrationPattern = longArrayOf(0L, 350L, 220L, 350L)
                setShowBadge(false)
            }
            manager.createNotificationChannel(channel)
        }
        return CHANNEL_TONE
    }

    private fun buildPlaybackNotification(
        title: String,
        body: String,
        channelId: String,
        countdownTo: Long,
        payload: String,
    ): Notification {
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val openIntent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            putExtra("prayerPayload", payload)
        }
        val openPendingIntent = PendingIntent.getActivity(
            this, 29101, openIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val stopIntent = Intent(this, AdhanPlaybackService::class.java).apply {
            action = ACTION_STOP
        }
        val stopPendingIntent = PendingIntent.getService(
            this, 29102, stopIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, channelId)
        } else {
            Notification.Builder(this)
        }
        val fullScreenAllowed = Build.VERSION.SDK_INT < 34 || manager.canUseFullScreenIntent()
        builder
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(Notification.BigTextStyle().bigText(body))
            .setCategory(Notification.CATEGORY_ALARM)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setOngoing(true)
            .setAutoCancel(false)
            .setContentIntent(openPendingIntent)
            .setFullScreenIntent(
                openPendingIntent,
                (payload.startsWith("prayer:") || payload.startsWith("prayer-snooze:")) &&
                    fullScreenAllowed,
            )
            .addAction(
                Notification.Action.Builder(
                    android.R.drawable.ic_media_pause,
                    if (Locale.getDefault().language == "ar") "إيقاف الأذان" else "Stop adhan",
                    stopPendingIntent,
                ).build(),
            )
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            builder.setTimeoutAfter(WAKE_LOCK_TIMEOUT_MS)
        } else {
            @Suppress("DEPRECATION")
            builder.setPriority(Notification.PRIORITY_MAX)
        }
        if (countdownTo > 0L) {
            builder.setWhen(countdownTo).setShowWhen(true).setUsesChronometer(true)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) builder.setChronometerCountDown(true)
        }
        return builder.build()
    }

    private fun stopPlayback() {
        if (stopping) return
        stopping = true
        releasePlayerAndFocus()
        releaseWakeLock()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            stopForeground(STOP_FOREGROUND_REMOVE)
        } else {
            @Suppress("DEPRECATION")
            stopForeground(true)
        }
        stopSelf()
    }

    private fun releaseWakeLock() {
        wakeLock?.let { lock -> if (lock.isHeld) runCatching { lock.release() } }
        wakeLock = null
    }

    private fun releasePlayerAndFocus() {
        mediaPlayer?.let { player ->
            runCatching { player.setOnCompletionListener(null) }
            runCatching { player.stop() }
            runCatching { player.release() }
        }
        mediaPlayer = null
        pausedForFocus = false
        val manager = audioManager
        if (manager != null) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                audioFocusRequest?.let { runCatching { manager.abandonAudioFocusRequest(it) } }
            } else {
                @Suppress("DEPRECATION")
                runCatching { manager.abandonAudioFocus(audioFocusListener) }
            }
        }
        audioFocusRequest = null
        audioManager = null
    }

    override fun onDestroy() {
        releasePlayerAndFocus()
        releaseWakeLock()
        super.onDestroy()
    }
}
