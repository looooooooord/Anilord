package com.anilord.app

import android.Manifest
import android.app.ActivityManager
import android.app.UiModeManager
import android.content.ContentValues
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.res.Configuration
import android.content.pm.PackageManager
import android.media.MediaScannerConnection
import android.net.Uri
import android.os.BatteryManager
import android.os.Build
import android.os.Environment
import android.os.PowerManager
import java.security.MessageDigest
import android.provider.MediaStore
import android.provider.Settings
import java.io.File
import java.io.FileOutputStream
import javax.crypto.Cipher
import javax.crypto.spec.IvParameterSpec
import javax.crypto.spec.SecretKeySpec
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val settingsChannel = "com.anilord.app/settings"
    private val nightPreferences = "anilord_night"

    /// Applies the saved appearance before the first window is created, so the
    /// native splash already has the colour the app will use.
    override fun attachBaseContext(newBase: Context) {
        val stored = newBase.getSharedPreferences(nightPreferences, Context.MODE_PRIVATE)
            .getString("mode", "system")
        val night = when (stored) {
            "light" -> Configuration.UI_MODE_NIGHT_NO
            "dark" -> Configuration.UI_MODE_NIGHT_YES
            else -> Configuration.UI_MODE_NIGHT_UNDEFINED
        }
        val configuration = Configuration(newBase.resources.configuration)
        configuration.uiMode = (configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK.inv()) or
            (if (night == Configuration.UI_MODE_NIGHT_UNDEFINED)
                newBase.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK
            else night)
        // Android 12 and newer draw the very first splash themselves, from the
        // app's own night mode: keep that in step with the saved appearance so a
        // light app never opens on a dark splash.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val manager = newBase.getSystemService(Context.UI_MODE_SERVICE) as UiModeManager
            manager.setApplicationNightMode(
                when (stored) {
                    "light" -> UiModeManager.MODE_NIGHT_NO
                    "dark" -> UiModeManager.MODE_NIGHT_YES
                    else -> UiModeManager.MODE_NIGHT_AUTO
                }
            )
        }
        super.attachBaseContext(newBase.createConfigurationContext(configuration))
    }
    private val mediaChannel = "com.anilord.app/media"
    private val launcherChannel = "com.anilord.app/launcher_icon"
    private val signingChannel = "com.anilord.app/signing"

    private var permissionResult: MethodChannel.Result? = null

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
                    "storageStatus" -> result.success(storageGranted())
                    "backgroundStatus" -> result.success(!backgroundRestricted())
                    "backgroundSettings" -> {
                        openSystemSettings(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
                        result.success(null)
                    }
                    "batteryStatus" -> result.success(ignoringBatteryOptimizations())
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
                        val mode = call.argument<String>("mode") ?: "system"
                        getSharedPreferences(nightPreferences, Context.MODE_PRIVATE)
                            .edit().putString("mode", mode).apply()
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                            val manager = getSystemService(Context.UI_MODE_SERVICE) as UiModeManager
                            manager.setApplicationNightMode(
                                when (mode) {
                                    "light" -> UiModeManager.MODE_NIGHT_NO
                                    "dark" -> UiModeManager.MODE_NIGHT_YES
                                    else -> UiModeManager.MODE_NIGHT_AUTO
                                }
                            )
                        }
                        result.success(null)
                    }
                    "batteryState" -> {
                        val manager = getSystemService(Context.BATTERY_SERVICE) as BatteryManager
                        val level = manager.getIntProperty(BatteryManager.BATTERY_PROPERTY_CAPACITY)
                        val charge = registerReceiver(
                            null,
                            IntentFilter(Intent.ACTION_BATTERY_CHANGED)
                        )
                        val status = charge?.getIntExtra(BatteryManager.EXTRA_STATUS, -1) ?: -1
                        val charging = status == BatteryManager.BATTERY_STATUS_CHARGING ||
                            status == BatteryManager.BATTERY_STATUS_FULL
                        result.success(mapOf("level" to level, "charging" to charging))
                    }
                    "displayRotation" -> {
                        @Suppress("DEPRECATION")
                        val rotation = windowManager.defaultDisplay.rotation
                        result.success(rotation)
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, launcherChannel)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "current" -> result.success(currentLauncherIcon())
                    "apply" -> result.success(
                        applyLauncherIcon(call.argument<String>("mode") ?: "system")
                    )
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, signingChannel)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "certificateSha256" -> {
                        try {
                            result.success(certificateSha256())
                        } catch (error: Throwable) {
                            // The Dart side logs this and never treats it as a
                            // mismatch on its own.
                            result.error(
                                "unreadable_signature",
                                error.message ?: error.javaClass.simpleName,
                                null
                            )
                        }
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


    // ------------------------------------------------------------- signature

    /// The SHA-256 of the certificate that signed this installed copy, as
    /// lower-case hex. Android 9 and newer read the APK signing block; older
    /// versions read the single legacy signature.
    private fun certificateSha256(): String {
        val certificate = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            val info = packageManager.getPackageInfo(
                packageName,
                PackageManager.GET_SIGNING_CERTIFICATES
            )
            val signing = info.signingInfo
                ?: throw IllegalStateException("The package reports no signing info")
            val signers = if (signing.hasMultipleSigners()) {
                signing.apkContentsSigners
            } else {
                signing.signingCertificateHistory
            }
            signers.firstOrNull()
                ?: throw IllegalStateException("The package reports no signer")
        } else {
            @Suppress("DEPRECATION")
            val info = packageManager.getPackageInfo(packageName, PackageManager.GET_SIGNATURES)
            @Suppress("DEPRECATION")
            info.signatures?.firstOrNull()
                ?: throw IllegalStateException("The package reports no signature")
        }
        val digest = MessageDigest.getInstance("SHA-256").digest(certificate.toByteArray())
        return digest.joinToString("") { byte -> "%02x".format(byte) }
    }

    // ---------------------------------------------------------- launcher icon

    /// The three launcher entries are permanent activity aliases; exactly one
    /// is enabled. Switching them keeps the process alive, so it is only done
    /// while the app is in the background.
    private fun aliasName(mode: String): String = packageName + when (mode) {
        "light" -> ".IconLight"
        "dark" -> ".IconDark"
        else -> ".IconSystem"
    }

    private fun currentLauncherIcon(): String {
        for (mode in listOf("system", "light", "dark")) {
            val component = ComponentName(packageName, aliasName(mode))
            val state = packageManager.getComponentEnabledSetting(component)
            if (state == PackageManager.COMPONENT_ENABLED_STATE_ENABLED) return mode
        }
        return "system"
    }

    private fun applyLauncherIcon(mode: String): String {
        val target = aliasName(mode)
        // Enable the new entry before retiring the old ones: the home screen
        // never has a moment without an icon.
        setAlias(target, PackageManager.COMPONENT_ENABLED_STATE_ENABLED)
        for (other in listOf("system", "light", "dark").map { aliasName(it) }) {
            if (other != target) {
                setAlias(other, PackageManager.COMPONENT_ENABLED_STATE_DISABLED)
            }
        }
        return mode
    }

    private fun setAlias(name: String, state: Int) {
        try {
            packageManager.setComponentEnabledSetting(
                ComponentName(packageName, name),
                state,
                PackageManager.DONT_KILL_APP
            )
        } catch (error: Throwable) {
            // A device that refuses the change keeps the icon it already has.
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
    }
}
