package com.anilord.app

import android.app.Application
import android.content.Context
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugins.GeneratedPluginRegistrant

/// Runs before any activity or splash window exists, so the native resources
/// already use the effective appearance (the in-app choice, else the device).
///
/// It also owns one cached [FlutterEngine]. The engine hosts the download
/// service; keeping it here (instead of inside the activity) lets downloads
/// continue after the task is swiped away and lets the foreground service
/// restore the queue after a process restart.
class AnilordApplication : Application() {
    companion object {
        private const val BACKGROUND_CHANNEL = "com.anilord.app/background_download"
        private const val PREFS_NAME = "anilord_downloads"
        private const val KEY_ACTIVE = "active"
        private const val KEY_PERCENT = "percent"

        @Volatile
        private var cachedEngine: FlutterEngine? = null

        @Volatile
        private var backgroundChannel: MethodChannel? = null

        @Volatile
        private var pendingWake: Boolean = false

        fun engine(context: Context): FlutterEngine =
            (context.applicationContext as AnilordApplication).ensureEngine()

        fun requestWake() {
            pendingWake = true
        }

        fun wake(): Boolean {
            val channel = backgroundChannel ?: return false
            Handler(Looper.getMainLooper()).post {
                try {
                    channel.invokeMethod("wake", null)
                } catch (_: Throwable) {
                    // The Dart handler may not be attached yet; pendingWake
                    // is consumed when it is.
                }
            }
            return true
        }
    }

    @Synchronized
    private fun ensureEngine(): FlutterEngine {
        cachedEngine?.let { return it }
        val created = FlutterEngine(applicationContext)
        GeneratedPluginRegistrant.registerWith(created)
        val channel = MethodChannel(
            created.dartExecutor.binaryMessenger,
            BACKGROUND_CHANNEL
        )
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "start" -> {
                    val title = call.argument<String>("title") ?: "Anilord"
                    val body = call.argument<String>("body") ?: ""
                    val percent = call.argument<Int>("percent") ?: 0
                    setActive(true, percent)
                    DownloadForegroundService.start(this, title, body, percent)
                    result.success(null)
                }
                "update" -> {
                    val title = call.argument<String>("title") ?: "Anilord"
                    val body = call.argument<String>("body") ?: ""
                    val percent = call.argument<Int>("percent") ?: 0
                    setActive(true, percent)
                    DownloadForegroundService.update(title, body, percent)
                    result.success(null)
                }
                "stop" -> {
                    setActive(false, 0)
                    DownloadForegroundService.stop(this)
                    result.success(null)
                }
                "consumeWake" -> {
                    val value = pendingWake
                    pendingWake = false
                    result.success(value)
                }
                else -> result.notImplemented()
            }
        }
        backgroundChannel = channel
        created.dartExecutor.executeDartEntrypoint(
            DartExecutor.DartEntrypoint.createDefault()
        )
        cachedEngine = created
        return created
    }

    private fun setActive(active: Boolean, percent: Int) {
        getSharedPreferences(PREFS_NAME, MODE_PRIVATE)
            .edit()
            .putBoolean(KEY_ACTIVE, active)
            .putInt(KEY_PERCENT, percent)
            .apply()
    }

    override fun onCreate() {
        super.onCreate()
        val mode = NightMode.readMode(this)
        NightMode.applyNightMode(this, mode)
        NightMode.applyLauncherIcon(this, NightMode.isDark(this, mode))
    }
}
