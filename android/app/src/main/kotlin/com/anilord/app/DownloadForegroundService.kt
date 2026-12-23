package com.anilord.app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.Color
import android.os.Build
import android.os.IBinder
import androidx.core.app.NotificationCompat

/// A `dataSync` foreground service that keeps the app process (and therefore
/// the cached FlutterEngine running the download engine) alive after the user
/// leaves the app or swipes the task away. Its persistent notification mirrors
/// the queue progress; Dart starts it with the first active download and stops
/// it when the queue is empty or fully paused.
class DownloadForegroundService : Service() {
    companion object {
        const val CHANNEL_ID = "downloads"
        const val NOTIFICATION_ID = 9003
        const val ACTION_START = "com.anilord.app.action.DOWNLOAD_START"
        const val ACTION_STOP = "com.anilord.app.action.DOWNLOAD_STOP"

        @Volatile
        private var instance: DownloadForegroundService? = null

        fun start(context: Context, title: String, body: String, percent: Int) {
            val intent = Intent(context, DownloadForegroundService::class.java).apply {
                action = ACTION_START
                putExtra("title", title)
                putExtra("body", body)
                putExtra("percent", percent)
            }
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    context.startForegroundService(intent)
                } else {
                    context.startService(intent)
                }
            } catch (_: Throwable) {
                // Background start restrictions: the engine still runs while
                // the app process lives.
            }
        }

        fun update(title: String, body: String, percent: Int) {
            val service = instance ?: return
            service.title = title
            service.body = body
            service.percent = percent.coerceIn(0, 100)
            service.postNotification()
        }

        fun stop(context: Context) {
            val service = instance
            if (service != null) {
                service.stopForegroundCompat()
                service.stopSelf()
            } else {
                try {
                    context.stopService(
                        Intent(context, DownloadForegroundService::class.java)
                    )
                } catch (_: Throwable) {
                    // Already stopped.
                }
            }
        }
    }

    private var title: String = "Anilord"
    private var body: String = ""
    private var percent: Int = 0

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        instance = this
        createChannel()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP) {
            stopForegroundCompat()
            stopSelf()
            return START_NOT_STICKY
        }
        title = intent?.getStringExtra("title") ?: "Anilord"
        body = intent?.getStringExtra("body") ?: ""
        percent = (intent?.getIntExtra("percent", percent) ?: percent)
            .coerceIn(0, 100)
        // The foreground notification goes up first, within the platform's
        // five-second window, before the cached engine is started.
        startForegroundCompat(buildNotification())
        // Starting the cached engine here restores queued work after a process
        // restart or reboot; Dart reads consumeWake() and starts the service.
        AnilordApplication.requestWake()
        AnilordApplication.wake()
        try {
            AnilordApplication.engine(applicationContext)
        } catch (_: Throwable) {
            // The Dart engine will start when the activity opens.
        }
        return START_STICKY
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        // Swiping the task away must not stop an active download. The service
        // keeps running until Dart stops it or the system kills the process.
        super.onTaskRemoved(rootIntent)
    }

    override fun onDestroy() {
        if (instance === this) instance = null
        super.onDestroy()
    }

    private fun createChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (manager.getNotificationChannel(CHANNEL_ID) != null) return
        val channel = NotificationChannel(
            CHANNEL_ID,
            "التنزيلات",
            NotificationManager.IMPORTANCE_LOW
        ).apply {
            description = "Downloads"
            setShowBadge(false)
        }
        manager.createNotificationChannel(channel)
    }

    private fun buildNotification(): Notification {
        val flags = PendingIntent.FLAG_UPDATE_CURRENT or
            (if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M)
                PendingIntent.FLAG_IMMUTABLE else 0)
        val launch = packageManager.getLaunchIntentForPackage(packageName)
            ?: Intent(this, MainActivity::class.java)
        launch.addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        val contentIntent = PendingIntent.getActivity(this, 0, launch, flags)
        val icon = resources.getIdentifier("ic_stat_anilord", "drawable", packageName)
            .let { if (it != 0) it else android.R.drawable.stat_sys_download }
        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(icon)
            .setContentTitle(title)
            .setContentText(body)
            .setContentIntent(contentIntent)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setShowWhen(false)
            .setCategory(NotificationCompat.CATEGORY_PROGRESS)
            .setColor(Color.rgb(245, 4, 23))
            .setProgress(100, percent, false)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .build()
    }

    private fun postNotification() {
        try {
            val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            manager.notify(NOTIFICATION_ID, buildNotification())
        } catch (_: Throwable) {
            // Notification permission may be denied; the service still runs.
        }
    }

    private fun startForegroundCompat(notification: Notification) {
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                startForeground(
                    NOTIFICATION_ID,
                    notification,
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC
                )
            } else {
                startForeground(NOTIFICATION_ID, notification)
            }
        } catch (_: Throwable) {
            // A refused foreground start still leaves the Dart engine alive
            // while the process is not killed.
        }
    }

    private fun stopForegroundCompat() {
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                stopForeground(STOP_FOREGROUND_REMOVE)
            } else {
                @Suppress("DEPRECATION")
                stopForeground(true)
            }
        } catch (_: Throwable) {
            // Already stopped.
        }
    }
}
