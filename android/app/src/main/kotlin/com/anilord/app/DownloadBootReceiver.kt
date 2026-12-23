package com.anilord.app

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/// Restores the download foreground service after a reboot only when the queue
/// had active or queued work when the device shut down. The Dart restore path
/// then starts exactly those tasks and never completed or user-paused ones.
class DownloadBootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        val action = intent?.action ?: return
        if (action != Intent.ACTION_BOOT_COMPLETED &&
            action != "android.intent.action.QUICKBOOT_POWERON"
        ) return
        val prefs = context.getSharedPreferences("anilord_downloads", Context.MODE_PRIVATE)
        if (!prefs.getBoolean("active", false)) return
        val percent = prefs.getInt("percent", 0)
        try {
            DownloadForegroundService.start(context, "Anilord", "", percent)
        } catch (_: Throwable) {
            // Some Android versions restrict foreground starts from boot; the
            // queue resumes the next time the user opens the app.
        }
    }
}
