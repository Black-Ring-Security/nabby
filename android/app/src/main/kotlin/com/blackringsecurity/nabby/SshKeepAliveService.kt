package com.blackringsecurity.nabby

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.content.res.Configuration
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import java.util.Locale

/** Resolve notification strings using the language selected inside Nabby. */
internal fun Context.notificationContext(language: String?): Context {
    if (language != "ar" && language != "en") return this
    val config = Configuration(resources.configuration)
    config.setLocale(Locale.forLanguageTag(language))
    return createConfigurationContext(config)
}

/** Foreground service that keeps the process (and its SSH sockets) alive in the background. */
class SshKeepAliveService : Service() {
    companion object {
        const val EXTRA_COUNT = "count"
        const val EXTRA_LANGUAGE = "language"
        const val ACTION_DISCONNECT_ALL = "com.blackringsecurity.nabby.DISCONNECT_ALL"
        private const val CHANNEL_ID = "ssh_sessions"
        private const val NOTIFICATION_ID = 1
        private const val WAKE_LOCK_TIMEOUT_MS = 10 * 60 * 1000L
        private const val WAKE_LOCK_RENEW_MS = 9 * 60 * 1000L
    }

    private var wakeLock: PowerManager.WakeLock? = null
    private val handler = Handler(Looper.getMainLooper())
    private val renewWakeLock = object : Runnable {
        override fun run() {
            acquireWakeLock()
            handler.postDelayed(this, WAKE_LOCK_RENEW_MS)
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        // A sticky service can be recreated with a null intent after the
        // process was killed. Dart owns the actual SSH sessions, so do not
        // show a false active-session notification in that situation.
        if (intent == null) {
            stopSelf()
            return START_NOT_STICKY
        }
        if (intent.action == ACTION_DISCONNECT_ALL) {
            MainActivity.requestDisconnectAll()
            stopSelf()
            return START_NOT_STICKY
        }
        val count = intent.getIntExtra(EXTRA_COUNT, 1)
        if (count <= 0) {
            stopSelf()
            return START_NOT_STICKY
        }
        val notification = buildNotification(count, intent.getStringExtra(EXTRA_LANGUAGE))
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                startForeground(NOTIFICATION_ID, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
            } else {
                startForeground(NOTIFICATION_ID, notification)
            }
        } catch (_: Exception) {
            // E.g. notifications are blocked hard enough that startForeground
            // fails; don't leave a half-started service behind.
            stopSelf()
            return START_NOT_STICKY
        }
        acquireWakeLock()
        handler.removeCallbacks(renewWakeLock)
        handler.postDelayed(renewWakeLock, WAKE_LOCK_RENEW_MS)
        // Keep the service registered if the task is removed or MIUI briefly
        // reclaims the process. The Flutter side stops it when the last tab
        // closes or background sessions are disabled.
        return START_STICKY
    }

    private fun acquireWakeLock() {
        val lock = wakeLock ?: (getSystemService(POWER_SERVICE) as PowerManager)
            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "nabby:ssh")
            .apply { setReferenceCounted(false) }
            .also { wakeLock = it }
        // A renewal runs before the previous timeout. Skipping a held lock
        // here would leave a gap until the next scheduled renewal.
        lock.acquire(WAKE_LOCK_TIMEOUT_MS)
    }

    private fun releaseWakeLock() {
        handler.removeCallbacks(renewWakeLock)
        wakeLock?.let { if (it.isHeld) it.release() }
        wakeLock = null
    }

    private fun buildNotification(count: Int, language: String?): Notification {
        val localized = notificationContext(language)
        val nm = getSystemService(NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            nm.createNotificationChannel(
                NotificationChannel(CHANNEL_ID, localized.getString(R.string.session_channel),
                    NotificationManager.IMPORTANCE_LOW)
            )
        }
        val open = PendingIntent.getActivity(
            this, 0,
            Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )
        // The service is not exported, so only Nabby can deliver this action.
        val disconnect = PendingIntent.getService(
            this, 2,
            Intent(this, SshKeepAliveService::class.java)
                .setAction(ACTION_DISCONNECT_ALL),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )
        val action = Notification.Action.Builder(null,
            localized.getString(R.string.disconnect_all), disconnect).apply {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) setAuthenticationRequired(true)
        }.build()
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
        return builder
            .setSmallIcon(R.drawable.ic_stat_terminal)
            .addAction(action)
            .setContentTitle(getString(R.string.app_name))
            .setContentText(localized.resources.getQuantityString(R.plurals.active_sessions, count, count))
            .setOnlyAlertOnce(true)
            .setContentIntent(open)
            .setOngoing(true)
            .build()
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        // Do not stop here. Removing the activity task is not the same as
        // disconnecting the user's SSH sessions, especially on MIUI devices.
        super.onTaskRemoved(rootIntent)
    }

    override fun onDestroy() {
        releaseWakeLock()
        super.onDestroy()
    }
}
