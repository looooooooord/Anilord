package com.anilord.app

import android.Manifest
import android.app.ActivityManager
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.content.pm.PackageManager
import android.graphics.drawable.ColorDrawable
import android.media.MediaScannerConnection
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.provider.MediaStore
import android.provider.Settings
import java.io.File
import java.io.FileOutputStream
import javax.crypto.Cipher
import javax.crypto.spec.IvParameterSpec
import javax.crypto.spec.SecretKeySpec
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val settingsChannel = "com.anilord.app/settings"

    /// Applies the saved appearance before the first window is created, so the
    /// native splash already has the colour the app will use.
    override fun attachBaseContext(newBase: Context) {
        val stored = NightMode.readMode(newBase)
        val night = when (stored) {
            NightMode.LIGHT -> Configuration.UI_MODE_NIGHT_NO
            NightMode.DARK -> Configuration.UI_MODE_NIGHT_YES
            else -> Configuration.UI_MODE_NIGHT_UNDEFINED
        }
        val configuration = Configuration(newBase.resources.configuration)
        configuration.uiMode = (configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK.inv()) or
            (if (night == Configuration.UI_MODE_NIGHT_UNDEFINED)
                newBase.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK
            else night)
        super.attachBaseContext(newBase.createConfigurationContext(configuration))
    }

    private val mainHandler = Handler(Looper.getMainLooper())
    private var splashTimeout: Runnable? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        NightMode.applyLauncherIcon(this)
        // Native safety net: a launch theme or a system splash can never hold
        // the screen once this timer fires, whatever Dart or a method channel
        // does. Flutter's first frame cancels it.
        val timeout = Runnable { releaseSplashFallback() }
        splashTimeout = timeout
        mainHandler.postDelayed(timeout, SPLASH_TIMEOUT_MS)
    }

    override fun onFlutterUiDisplayed() {
        super.onFlutterUiDisplayed()
        cancelSplashTimeout()
    }

    override fun onDestroy() {
        cancelSplashTimeout()
        super.onDestroy()
    }

    private fun cancelSplashTimeout() {
        splashTimeout?.let { mainHandler.removeCallbacks(it) }
        splashTimeout = null
    }

    /// Last resort if no first Flutter frame arrived: remove the launch theme
    /// and replace any splash drawable with the solid page colour. Independent
    /// of Dart, timers in Dart and method channels.
    private fun releaseSplashFallback() {
        splashTimeout = null
        try {
            setTheme(R.style.NormalTheme)
            window.setBackgroundDrawable(
                ColorDrawable(ContextCompat.getColor(this, R.color.page_background))
            )
            window.decorView.requestLayout()
            window.decorView.invalidate()
        } catch (_: Throwable) {
            // The activity is already leaving.
        }
    }

    private val mediaChannel = "com.anilord.app/media"

    private var permissionResult: MethodChannel.Result? = null

    /// Reuses the application-owned engine so downloads survive the activity
    /// being destroyed or the task being swiped away.
    override fun provideFlutterEngine(context: Context): FlutterEngine? =
        AnilordApplication.engine(context)

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, settingsChannel)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "openNotificationSettings" -> {
                        val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                                .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                        } else {
                            Intent(
                                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                Uri.parse("package:$packageName")
                            )
                        }
                        startActivity(intent)
                        result.success(null)
                    }
                    "appSettings" -> {
                        openSystemSettings(Settings.ACTION_APPLICATION_DETAILS_SETTINGS)
                        result.success(null)
                    }
                    "storageStatus" -> result.success(storageGranted())
                    "backgroundStatus" -> result.success(!backgroundRestricted())
                    "backgroundSettings" -> {
                        openSystemSettings(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
                        result.success(null)
                    }
                    "batteryStatus" -> result.success(ignoringBatteryOptimizations())
                    "installApk" -> installApk(call.argument<String>("path"), result)
                    "requestIgnoreBattery" -> {
                        val asked = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                            try {
                                startActivity(
                                    Intent(
                                        Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
                                        Uri.parse("package:$packageName")
                                    )
                                )
                                true
                            } catch (error: Throwable) {
                                false
                            }
                        } else false
                        if (!asked) openSystemSettings(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
                        result.success(asked)
                    }
                    "setNightMode" -> {
                        // Only the window's night mode is stored and applied.
                        // The launcher alias is NOT touched here: flipping it
                        // while the app is on screen makes some launchers and
                        // OEMs close the app. Dart asks for it separately, on
                        // pause, through "applyLauncherIcon" below.
                        val mode = NightMode.normalize(call.argument<String>("mode"))
                        NightMode.writeMode(this, mode)
                        NightMode.applyNightMode(this, mode)
                        result.success(null)
                    }
                    "applyLauncherIcon" -> {
                        // Called only when the app is in the background (or at
                        // a cold start), never from a resumed activity.
                        val dark = call.argument<Boolean>("dark")
                            ?: NightMode.isDark(this, NightMode.readMode(this))
                        NightMode.applyLauncherIcon(this, dark)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, mediaChannel)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "requestStoragePermission" -> requestStoragePermission(result)
                    "publish" -> publish(
                        call.argument<String>("path"),
                        call.argument<String>("displayName"),
                        call.argument<String>("title"),
                        call.argument<String>("mimeType"),
                        call.argument<String>("album"),
                        result
                    )
                    "publishImage" -> publishImage(
                        call.argument<String>("path"),
                        call.argument<String>("displayName"),
                        result
                    )
                    "batteryLevel" -> result.success(batteryLevel())
                    "deviceMemory" -> result.success(deviceMemory())
                    "displayRotation" -> result.success(displayRotation())
                    "remove" -> remove(call.argument<String>("uri"), result)
                    "mergeHls" -> mergeHls(
                        call.argument<String>("outputPath"),
                        call.argument<String>("initPath"),
                        call.argument<List<Map<String, Any?>>>("segments"),
                        result
                    )
                    else -> result.notImplemented()
                }
            }
    }

    // ------------------------------------------------------------ permission

    /// The shared Movies folder needs a permission only on Android 9 and older;
    /// from Android 10 the app writes through MediaStore without one.
    private fun storageGranted(): Boolean {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) return true
        return checkSelfPermission(Manifest.permission.WRITE_EXTERNAL_STORAGE) ==
            PackageManager.PERMISSION_GRANTED
    }

    private fun backgroundRestricted(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.P) return false
        val manager = getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
        return manager.isBackgroundRestricted
    }

    private fun ignoringBatteryOptimizations(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return true
        val manager = getSystemService(Context.POWER_SERVICE) as PowerManager
        return manager.isIgnoringBatteryOptimizations(packageName)
    }

    /// The app's own background page on every skin, with the details screen as
    /// the fallback when a manufacturer hides it.
    private fun openSystemSettings(action: String) {
        val intent = Intent(action, Uri.parse("package:$packageName"))
        try {
            startActivity(intent)
        } catch (error: Throwable) {
            try {
                startActivity(
                    Intent(
                        Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                        Uri.parse("package:$packageName")
                    )
                )
            } catch (ignored: Throwable) {
                // Nothing else to open.
            }
        }
    }

    private fun requestStoragePermission(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            result.success(true)
            return
        }
        if (checkSelfPermission(Manifest.permission.WRITE_EXTERNAL_STORAGE) ==
            PackageManager.PERMISSION_GRANTED
        ) {
            result.success(true)
            return
        }
        permissionResult = result
        requestPermissions(
            arrayOf(Manifest.permission.WRITE_EXTERNAL_STORAGE),
            STORAGE_REQUEST
        )
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != STORAGE_REQUEST) return
        val granted = grantResults.isNotEmpty() &&
            grantResults[0] == PackageManager.PERMISSION_GRANTED
        permissionResult?.success(granted)
        permissionResult = null
    }

    // --------------------------------------------------------------- publish

    private fun publish(
        sourcePath: String?,
        displayName: String?,
        title: String?,
        mimeType: String?,
        album: String?,
        result: MethodChannel.Result
    ) {
        if (sourcePath == null || displayName == null) {
            result.success(null)
            return
        }
        Thread {
            val folder = if (album.isNullOrBlank()) "Anilord" else "Anilord/$album"
            val outcome = try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    publishToMediaStore(sourcePath, displayName, title ?: displayName, mimeType ?: "video/mp4", folder)
                } else {
                    publishToFolder(sourcePath, displayName, mimeType ?: "video/mp4", folder)
                }
            } catch (error: Throwable) {
                null
            }
            runOnUiThread { result.success(outcome) }
        }.start()
    }

    private fun uniqueName(folder: String, displayName: String): String {
        val dot = displayName.lastIndexOf('.')
        val stem = if (dot > 0) displayName.substring(0, dot) else displayName
        val extension = if (dot > 0) displayName.substring(dot) else ""
        var candidate = displayName
        var index = 2
        while (existsInLibrary(folder, candidate) && index < 50) {
            candidate = "$stem ($index)$extension"
            index++
        }
        return candidate
    }

    private fun existsInLibrary(folder: String, name: String): Boolean {
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                val collection = MediaStore.Video.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
                contentResolver.query(
                    collection,
                    arrayOf(MediaStore.Video.Media._ID),
                    "${MediaStore.Video.Media.DISPLAY_NAME}=? AND ${MediaStore.Video.Media.RELATIVE_PATH}=?",
                    arrayOf(name, "$folder/"),
                    null
                )?.use { it.count > 0 } ?: false
            } else {
                File(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_MOVIES), "$folder/$name").exists()
            }
        } catch (error: Throwable) {
            false
        }
    }

    private fun publishToMediaStore(
        sourcePath: String,
        displayName: String,
        title: String,
        mimeType: String,
        folder: String
    ): Map<String, String>? {
        val source = File(sourcePath)
        if (!source.exists()) return null
        val name = uniqueName(folder, displayName)
        val relative = "Movies/$folder/"

        val values = ContentValues().apply {
            put(MediaStore.Video.Media.DISPLAY_NAME, name)
            put(MediaStore.Video.Media.TITLE, title)
            put(MediaStore.Video.Media.MIME_TYPE, mimeType)
            put(MediaStore.Video.Media.RELATIVE_PATH, relative)
            put(MediaStore.Video.Media.IS_PENDING, 1)
        }
        val collection = MediaStore.Video.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
        val uri = contentResolver.insert(collection, values) ?: return null

        contentResolver.openOutputStream(uri)?.use { output ->
            source.inputStream().use { input -> input.copyTo(output, 128 * 1024) }
        } ?: run {
            contentResolver.delete(uri, null, null)
            return null
        }

        val ready = ContentValues().apply {
            put(MediaStore.Video.Media.IS_PENDING, 0)
        }
        contentResolver.update(uri, ready, null, null)

        var path = ""
        contentResolver.query(
            uri,
            arrayOf(MediaStore.Video.Media.DATA),
            null,
            null,
            null
        )?.use { cursor ->
            if (cursor.moveToFirst()) {
                path = cursor.getString(0) ?: ""
            }
        }
        return mapOf("uri" to uri.toString(), "path" to path)
    }

    private fun publishToFolder(
        sourcePath: String,
        displayName: String,
        mimeType: String,
        folder: String
    ): Map<String, String>? {
        val source = File(sourcePath)
        if (!source.exists()) return null
        val directory = File(
            Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_MOVIES),
            folder
        )
        if (!directory.exists() && !directory.mkdirs()) return null
        val name = uniqueName(folder, displayName)
        val target = File(directory, name)
        source.inputStream().use { input ->
            FileOutputStream(target).use { output -> input.copyTo(output, 128 * 1024) }
        }
        MediaScannerConnection.scanFile(
            applicationContext,
            arrayOf(target.absolutePath),
            arrayOf(mimeType),
            null
        )
        return mapOf(
            "uri" to Uri.fromFile(target).toString(),
            "path" to target.absolutePath
        )
    }

    /// Reads the display rotation so the rotation lock keeps the current side.
    @Suppress("DEPRECATION")
    private fun displayRotation(): Int {
        return try {
            windowManager.defaultDisplay.rotation
        } catch (error: Throwable) {
            0
        }
    }

    /// Hands a downloaded update to the system installer. False means the
    /// installer refused it, so the caller falls back to the release page.
    private fun installApk(path: String?, result: MethodChannel.Result) {
        if (path == null) {
            result.success(false)
            return
        }
        val file = File(path)
        if (!file.exists()) {
            result.success(false)
            return
        }
        try {
            val uri = androidx.core.content.FileProvider.getUriForFile(
                this,
                "$packageName.updates",
                file
            )
            val intent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(uri, "application/vnd.android.package-archive")
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(intent)
            result.success(true)
        } catch (error: Throwable) {
            result.success(false)
        }
    }

    /// Total RAM in MiB and whether Android marks this a low-RAM device, used
    /// to choose the player's buffer profile.
    private fun deviceMemory(): Map<String, Any> {
        return try {
            val manager = getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
            val info = ActivityManager.MemoryInfo()
            manager.getMemoryInfo(info)
            mapOf(
                "totalRamMb" to (info.totalMem / (1024L * 1024L)).toInt(),
                "lowRam" to manager.isLowRamDevice
            )
        } catch (error: Throwable) {
            mapOf("totalRamMb" to 0, "lowRam" to false)
        }
    }

    /// Reads the battery percentage, or -1 when the platform has no value.
    private fun batteryLevel(): Int {
        return try {
            val manager = getSystemService(Context.BATTERY_SERVICE) as android.os.BatteryManager
            val level = manager.getIntProperty(android.os.BatteryManager.BATTERY_PROPERTY_CAPACITY)
            if (level in 0..100) level else -1
        } catch (error: Throwable) {
            -1
        }
    }

    /// Saves one screenshot into Pictures/Anilord through MediaStore on
    /// Android 10+ (no permission needed) and the shared Pictures folder below.
    private fun publishImage(
        sourcePath: String?,
        displayName: String?,
        result: MethodChannel.Result
    ) {
        if (sourcePath == null || displayName == null) {
            result.success(null)
            return
        }
        Thread {
            val outcome = try {
                val source = File(sourcePath)
                if (!source.exists()) {
                    null
                } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    val name = uniqueImageName(displayName)
                    val values = ContentValues().apply {
                        put(MediaStore.Images.Media.DISPLAY_NAME, name)
                        put(MediaStore.Images.Media.MIME_TYPE, "image/jpeg")
                        put(MediaStore.Images.Media.RELATIVE_PATH, "Pictures/Anilord/")
                        put(MediaStore.Images.Media.IS_PENDING, 1)
                    }
                    val collection = MediaStore.Images.Media.getContentUri(
                        MediaStore.VOLUME_EXTERNAL_PRIMARY
                    )
                    val uri = contentResolver.insert(collection, values)
                    if (uri == null) {
                        null
                    } else {
                        val output = contentResolver.openOutputStream(uri)
                        if (output == null) {
                            contentResolver.delete(uri, null, null)
                            null
                        } else {
                            output.use { stream ->
                                source.inputStream().use { input ->
                                    input.copyTo(stream, 128 * 1024)
                                }
                            }
                            val ready = ContentValues().apply {
                                put(MediaStore.Images.Media.IS_PENDING, 0)
                            }
                            contentResolver.update(uri, ready, null, null)
                            mapOf("uri" to uri.toString(), "path" to sourcePath)
                        }
                    }
                } else {
                    val directory = File(
                        Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_PICTURES),
                        "Anilord"
                    )
                    if (!directory.exists() && !directory.mkdirs()) null else {
                        var name = displayName
                        var index = 2
                        while (File(directory, name).exists() && index < 50) {
                            val dot = displayName.lastIndexOf('.')
                            name = if (dot > 0) {
                                displayName.substring(0, dot) + " ($index)" + displayName.substring(dot)
                            } else {
                                "$displayName ($index)"
                            }
                            index++
                        }
                        val target = File(directory, name)
                        source.inputStream().use { input ->
                            FileOutputStream(target).use { output ->
                                input.copyTo(output, 128 * 1024)
                            }
                        }
                        MediaScannerConnection.scanFile(
                            applicationContext,
                            arrayOf(target.absolutePath),
                            arrayOf("image/jpeg"),
                            null
                        )
                        mapOf("uri" to Uri.fromFile(target).toString(), "path" to target.absolutePath)
                    }
                }
            } catch (error: Throwable) {
                null
            }
            runOnUiThread { result.success(outcome) }
        }.start()
    }

    private fun uniqueImageName(displayName: String): String {
        val collection = MediaStore.Images.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
        val dot = displayName.lastIndexOf('.')
        val stem = if (dot > 0) displayName.substring(0, dot) else displayName
        val extension = if (dot > 0) displayName.substring(dot) else ""
        var candidate = displayName
        var index = 2
        while (index < 50) {
            val exists = try {
                contentResolver.query(
                    collection,
                    arrayOf(MediaStore.Images.Media._ID),
                    "${MediaStore.Images.Media.DISPLAY_NAME}=? AND ${MediaStore.Images.Media.RELATIVE_PATH}=?",
                    arrayOf(candidate, "Pictures/Anilord/"),
                    null
                )?.use { it.count > 0 } ?: false
            } catch (error: Throwable) {
                false
            }
            if (!exists) break
            candidate = "$stem ($index)$extension"
            index++
        }
        return candidate
    }

    private fun remove(uriText: String?, result: MethodChannel.Result) {
        if (uriText.isNullOrBlank()) {
            result.success(false)
            return
        }
        val outcome = try {
            val uri = Uri.parse(uriText)
            if (uri.scheme == "file") {
                val file = File(uri.path ?: "")
                file.exists() && file.delete()
            } else {
                contentResolver.delete(uri, null, null) > 0
            }
        } catch (error: Throwable) {
            false
        }
        result.success(outcome)
    }

    // -------------------------------------------------------------- merging

    private fun mergeHls(
        outputPath: String?,
        initPath: String?,
        segments: List<Map<String, Any?>>?,
        result: MethodChannel.Result
    ) {
        if (outputPath == null || segments == null || segments.isEmpty()) {
            result.success(false)
            return
        }
        Thread {
            val merged = try {
                File(outputPath).parentFile?.mkdirs()
                FileOutputStream(File(outputPath)).use { output ->
                    if (!initPath.isNullOrBlank()) {
                        File(initPath).inputStream().use { it.copyTo(output, 128 * 1024) }
                    }
                    var sequence = 0L
                    for (segment in segments) {
                        val path = segment["path"] as? String ?: continue
                        val keyPath = segment["keyPath"] as? String
                        val iv = segment["iv"] as? String
                        var bytes = File(path).readBytes()
                        if (!keyPath.isNullOrBlank()) {
                            val key = File(keyPath).readBytes()
                            val ivBytes = if (!iv.isNullOrBlank()) {
                                hexToBytes(iv)
                            } else {
                                sequenceToIv(sequence)
                            }
                            bytes = decryptAes(bytes, key, ivBytes)
                        }
                        output.write(bytes)
                        sequence++
                    }
                }
                true
            } catch (error: Throwable) {
                false
            }
            runOnUiThread { result.success(merged) }
        }.start()
    }

    private fun decryptAes(data: ByteArray, key: ByteArray, iv: ByteArray): ByteArray {
        val cipher = Cipher.getInstance("AES/CBC/PKCS5Padding")
        cipher.init(
            Cipher.DECRYPT_MODE,
            SecretKeySpec(key, "AES"),
            IvParameterSpec(iv)
        )
        return cipher.doFinal(data)
    }

    private fun hexToBytes(value: String): ByteArray {
        val clean = value.removePrefix("0x").removePrefix("0X")
        val output = ByteArray(clean.length / 2)
        var index = 0
        while (index < output.size) {
            output[index] = ((Character.digit(clean[index * 2], 16) shl 4) +
                Character.digit(clean[index * 2 + 1], 16)).toByte()
            index++
        }
        return output
    }

    private fun sequenceToIv(sequence: Long): ByteArray {
        val iv = ByteArray(16)
        var value = sequence
        for (index in 15 downTo 8) {
            iv[index] = (value and 0xFF).toByte()
            value = value shr 8
        }
        return iv
    }

    private companion object {
        const val STORAGE_REQUEST = 4711
        const val SPLASH_TIMEOUT_MS = 1800L
    }
}
