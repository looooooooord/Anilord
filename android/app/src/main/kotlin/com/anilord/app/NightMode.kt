package com.anilord.app

import android.app.UiModeManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.os.Build
import androidx.appcompat.app.AppCompatDelegate

/// One place for the appearance choice: the stored value, the native night
/// mode it maps to, and the launcher alias that matches it.
object NightMode {
    private const val FLUTTER_PREFERENCES = "FlutterSharedPreferences"
    private const val FLUTTER_THEME_KEY = "flutter.appearance.themeMode"
    private const val LEGACY_PREFERENCES = "anilord_night"
    private const val LEGACY_KEY = "mode"

    const val LIGHT = "light"
    const val DARK = "dark"
    const val SYSTEM = "system"

    fun normalize(value: String?): String = when (value) {
        LIGHT -> LIGHT
        DARK, "black" -> DARK
        else -> SYSTEM
    }

    /// The in-app choice. The Flutter side stores it under its own key; the
    /// legacy key covers an install that has not written the Flutter value yet.
    fun readMode(context: Context): String {
        val flutter = context
            .getSharedPreferences(FLUTTER_PREFERENCES, Context.MODE_PRIVATE)
            .getString(FLUTTER_THEME_KEY, null)
        if (flutter != null) return normalize(flutter)
        val legacy = context
            .getSharedPreferences(LEGACY_PREFERENCES, Context.MODE_PRIVATE)
            .getString(LEGACY_KEY, null)
        return normalize(legacy)
    }

    fun writeMode(context: Context, mode: String) {
        context
            .getSharedPreferences(LEGACY_PREFERENCES, Context.MODE_PRIVATE)
            .edit()
            .putString(LEGACY_KEY, normalize(mode))
            .apply()
    }

    /// True when the app must draw its dark resources right now: the explicit
    /// choice wins, otherwise the device night setting decides.
    fun isDark(
        context: Context,
        mode: String = readMode(context),
        configuration: Configuration = context.resources.configuration
    ): Boolean = when (normalize(mode)) {
        LIGHT -> false
        DARK -> true
        else -> (configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) ==
            Configuration.UI_MODE_NIGHT_YES
    }

    /// Applies the effective appearance to the native layer. AppCompat keeps
    /// the default night mode for every activity; Android 12+ also stores the
    /// application night mode so the system splash of the next launch agrees.
    fun applyNightMode(context: Context, mode: String) {
        val normalized = normalize(mode)
        AppCompatDelegate.setDefaultNightMode(
            when (normalized) {
                LIGHT -> AppCompatDelegate.MODE_NIGHT_NO
                DARK -> AppCompatDelegate.MODE_NIGHT_YES
                else -> AppCompatDelegate.MODE_NIGHT_FOLLOW_SYSTEM
            }
        )
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val manager = context.getSystemService(Context.UI_MODE_SERVICE) as UiModeManager
            manager.setApplicationNightMode(
                when (normalized) {
                    LIGHT -> UiModeManager.MODE_NIGHT_NO
                    DARK -> UiModeManager.MODE_NIGHT_YES
                    else -> UiModeManager.MODE_NIGHT_AUTO
                }
            )
        }
    }

    /// Keeps exactly one of the two launcher aliases enabled. The manifest
    /// default follows the device theme at install; this only writes when the
    /// effective appearance differs, so a start never causes a component change
    /// or a restart.
    fun applyLauncherIcon(
        context: Context,
        dark: Boolean = isDark(context)
    ) {
        val manager = context.packageManager
        val packageName = context.packageName
        val light = ComponentName(packageName, "$packageName.LightIcon")
        val darkAlias = ComponentName(packageName, "$packageName.DarkIcon")
        val desired = if (dark) darkAlias else light
        val other = if (dark) light else darkAlias

        val desiredState = manager.getComponentEnabledSetting(desired)
        val otherState = manager.getComponentEnabledSetting(other)
        if (desiredState == PackageManager.COMPONENT_ENABLED_STATE_ENABLED &&
            otherState == PackageManager.COMPONENT_ENABLED_STATE_DISABLED
        ) {
            return
        }
        if (desiredState == PackageManager.COMPONENT_ENABLED_STATE_DEFAULT &&
            otherState == PackageManager.COMPONENT_ENABLED_STATE_DEFAULT
        ) {
            // The resource default in the manifest already selected the right
            // alias at install: leave the default state untouched.
            if (activeLauncherAlias(context) == desired) return
        }
        // Enable the wanted alias first, then disable the other one, so the
        // app never ends up with no launcher entry.
        if (desiredState != PackageManager.COMPONENT_ENABLED_STATE_ENABLED) {
            manager.setComponentEnabledSetting(
                desired,
                PackageManager.COMPONENT_ENABLED_STATE_ENABLED,
                PackageManager.DONT_KILL_APP
            )
        }
        if (otherState != PackageManager.COMPONENT_ENABLED_STATE_DISABLED) {
            manager.setComponentEnabledSetting(
                other,
                PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
                PackageManager.DONT_KILL_APP
            )
        }
    }

    private fun activeLauncherAlias(context: Context): ComponentName? {
        val packageName = context.packageName
        val intent = Intent(Intent.ACTION_MAIN)
            .addCategory(Intent.CATEGORY_LAUNCHER)
            .setPackage(packageName)
        val names = context.packageManager
            .queryIntentActivities(intent, 0)
            .map { it.activityInfo.name }
            .toSet()
        val lightName = "$packageName.LightIcon"
        val darkName = "$packageName.DarkIcon"
        return when {
            names == setOf(lightName) -> ComponentName(packageName, lightName)
            names == setOf(darkName) -> ComponentName(packageName, darkName)
            else -> null
        }
    }
}
