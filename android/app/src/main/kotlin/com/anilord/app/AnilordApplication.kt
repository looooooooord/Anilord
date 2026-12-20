package com.anilord.app

import android.app.Application

/// Runs before any activity or splash window exists, so the native resources
/// already use the effective appearance (the in-app choice, else the device).
class AnilordApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        val mode = NightMode.readMode(this)
        NightMode.applyNightMode(this, mode)
        NightMode.applyLauncherIcon(this, NightMode.isDark(this, mode))
    }
}
