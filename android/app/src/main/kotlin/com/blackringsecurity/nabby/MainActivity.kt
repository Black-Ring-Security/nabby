package com.blackringsecurity.nabby

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.ContentValues
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.provider.MediaStore
import android.provider.Settings
import android.system.Os
import android.system.OsConstants
import android.view.WindowManager
import android.webkit.MimeTypeMap
import androidx.activity.result.contract.ActivityResultContracts
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterFragmentActivity() {
    companion object {
        const val ALERT_CHANNEL_ID = "ssh_alerts"
        private const val ALERT_NOTIFICATION_ID = 100
        private const val REQ_NOTIFICATIONS = 1

        @Volatile
        private var current: MainActivity? = null

        /** Called by [SshKeepAliveService] for the notification's "Disconnect all" action. */
        fun requestDisconnectAll() {
            current?.disconnectAll()
        }
    }

    private class PendingSave(
        val source: File,
        val name: String,
        val result: MethodChannel.Result,
    )

    private var channel: MethodChannel? = null
    private var notificationPermissionRequested = false
    private var keepAliveCount = 0
    private var keepAliveLanguage: String? = null
    private var dartHandlerReady = false
    private var pendingDisconnectAll = false
    private var pendingSave: PendingSave? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        current = this
    }

    override fun onDestroy() {
        current = null
        // The foreground service owns background-session lifetime. Stopping it
        // from activity destruction breaks task switching and MIUI background
        // handling. Dart stops it when the final session is closed.
        super.onDestroy()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "nabby/keepalive").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "start" -> {
                        val count = call.argument<Int>("count") ?: 1
                        keepAliveLanguage = call.argument<String>("language")
                        requestNotificationPermission()
                        if (startKeepAlive(count)) {
                            result.success(null)
                        } else {
                            result.error(
                                "start_failed",
                                "Android did not allow starting the background service",
                                null,
                            )
                        }
                    }
                    "stop" -> {
                        keepAliveCount = 0
                        stopService(Intent(this@MainActivity, SshKeepAliveService::class.java))
                        result.success(null)
                    }
                    "notify" -> {
                        val host = call.argument<String>("host").orEmpty()
                        if (showDisconnectAlert(host, call.argument<String>("language"))) {
                            result.success(true)
                        } else {
                            result.error(
                                "notifications_disabled",
                                "Notifications are not enabled for Nabby",
                                null,
                            )
                        }
                    }
                    "openBatterySettings" -> {
                        openBatterySettings()
                        result.success(null)
                    }
                    "consumePendingAction" -> {
                        dartHandlerReady = true
                        val action = if (pendingDisconnectAll) "disconnectAll" else null
                        pendingDisconnectAll = false
                        result.success(action)
                    }
                    else -> result.notImplemented()
                }
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "nabby/privacy").apply {
            setMethodCallHandler { call, result ->
                if (call.method == "protectScreen") {
                    val flag = WindowManager.LayoutParams.FLAG_SECURE
                    if (call.arguments == true) window.addFlags(flag) else window.clearFlags(flag)
                    result.success(null)
                } else {
                    result.notImplemented()
                }
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "nabby/downloads").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "saveToDownloads" -> saveToDownloads(call, result)
                    else -> result.notImplemented()
                }
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "nabby/linux_env").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "getAbi" -> result.success(primaryAbi())
                    "getNativeLibraryDir" ->
                        result.success(applicationInfo.nativeLibraryDir)
                    "chmodX" -> {
                        val path = call.argument<String>("path")
                        if (path == null) {
                            result.error("bad_args", "path is required", null)
                        } else {
                            result.success(chmodExecutable(File(path)))
                        }
                    }
                    "chmodTree" -> {
                        val path = call.argument<String>("path")
                        if (path == null) {
                            result.error("bad_args", "path is required", null)
                        } else {
                            Thread {
                                val ok = try {
                                    chmodTree(File(path))
                                } catch (_: Exception) {
                                    false
                                }
                                reply(result) { it.success(ok) }
                            }.start()
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    /** Starts (or updates) the foreground service; false when Android refuses. */
    private fun startKeepAlive(count: Int): Boolean {
        keepAliveCount = count
        if (count <= 0) {
            stopService(Intent(this, SshKeepAliveService::class.java))
            return true
        }
        val intent = Intent(this, SshKeepAliveService::class.java)
            .putExtra(SshKeepAliveService.EXTRA_COUNT, count)
            .putExtra(SshKeepAliveService.EXTRA_LANGUAGE, keepAliveLanguage)
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                startForegroundService(intent)
            } else {
                startService(intent)
            }
            true
        } catch (_: Exception) {
            // Android 12+ throws ForegroundServiceStartNotAllowedException when
            // started from the background. The Dart side retries on resume.
            false
        }
    }

    private fun openBatterySettings() {
        val request = Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS).apply {
            data = Uri.parse("package:$packageName")
        }
        try {
            startActivity(request)
        } catch (_: Exception) {
            startActivity(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
        }
    }

    private fun disconnectAll() {
        if (dartHandlerReady) {
            runOnUiThread { channel?.invokeMethod("disconnectAll", null) }
        } else {
            // Dart has not installed its handler yet; it consumes this in init.
            pendingDisconnectAll = true
        }
    }

    /** Best-effort 0755 so proot/busybox can exec from app `$HOME`. */
    private fun chmodExecutable(file: File): Boolean {
        return try {
            Os.chmod(file.absolutePath, 493) // 0755
            true
        } catch (_: Exception) {
            file.setExecutable(true, false) && file.setReadable(true, false)
        }
    }

    /** Chmods regular files/dirs only, never following symlinks out of the rootfs. */
    private fun chmodTree(root: File): Boolean {
        val stat = try {
            Os.lstat(root.absolutePath)
        } catch (_: Exception) {
            return false
        }
        return when {
            OsConstants.S_ISLNK(stat.st_mode) -> true
            OsConstants.S_ISDIR(stat.st_mode) -> {
                var ok = chmodExecutable(root)
                root.listFiles()?.forEach { ok = chmodTree(it) && ok }
                ok
            }
            OsConstants.S_ISREG(stat.st_mode) -> chmodExecutable(root)
            else -> true
        }
    }

    /** Maps Android ABI → proot-distro / Termux package ABI names. */
    private fun primaryAbi(): String {
        val raw = Build.SUPPORTED_ABIS.firstOrNull() ?: "arm64-v8a"
        return when {
            raw.startsWith("arm64") || raw == "aarch64" -> "aarch64"
            raw.startsWith("armeabi") || raw == "armv7l" || raw == "arm" -> "arm"
            raw.startsWith("x86_64") -> "x86_64"
            raw.startsWith("x86") -> "x86" // 32-bit only; no i686 rootfs
            else -> "aarch64"
        }
    }

    private fun showDisconnectAlert(host: String, language: String?): Boolean {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) {
            return false
        }
        val nm = getSystemService(NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N && !nm.areNotificationsEnabled()) {
            return false
        }
        val localized = notificationContext(language)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            nm.createNotificationChannel(
                NotificationChannel(ALERT_CHANNEL_ID, localized.getString(R.string.alert_channel),
                    NotificationManager.IMPORTANCE_DEFAULT).apply {
                    description = localized.getString(R.string.alert_description)
                }
            )
        }
        // A protected window indicates that app lock is enabled. Keep host
        // labels out of notification history as well as the lock screen.
        val isProtected = (window.attributes.flags and WindowManager.LayoutParams.FLAG_SECURE) != 0
        val title = if (isProtected || host.isBlank()) {
            localized.getString(R.string.session_closed)
        } else {
            localized.getString(R.string.disconnected_from, host)
        }
        val open = PendingIntent.getActivity(
            this, 1,
            Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            android.app.Notification.Builder(this, ALERT_CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            android.app.Notification.Builder(this)
        }
        return try {
            nm.notify(
                ALERT_NOTIFICATION_ID,
                builder.setSmallIcon(R.drawable.ic_stat_terminal)
                    .setContentTitle(title)
                    .setContentText(localized.getString(R.string.open_to_reconnect))
                    .setVisibility(android.app.Notification.VISIBILITY_PRIVATE)
                    .setContentIntent(open)
                    .setAutoCancel(true)
                    .build()
            )
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun requestNotificationPermission() {
        if (notificationPermissionRequested) return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) {
            notificationPermissionRequested = true
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), REQ_NOTIFICATIONS)
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        val granted = grantResults.isNotEmpty() &&
            grantResults[0] == PackageManager.PERMISSION_GRANTED
        if (requestCode == REQ_NOTIFICATIONS && granted && keepAliveCount > 0) {
            startKeepAlive(keepAliveCount)
        }
    }

    /** Runs [block] on the UI thread unless the engine is already going away. */
    private fun reply(result: MethodChannel.Result, block: (MethodChannel.Result) -> Unit) {
        runOnUiThread {
            if (!isFinishing && !isDestroyed) block(result)
        }
    }

    private val chooseDocument = registerForActivityResult(
        ActivityResultContracts.StartActivityForResult(),
    ) { response ->
        val pending = pendingSave ?: return@registerForActivityResult
        pendingSave = null
        val uri = response.data?.data
        when {
            response.resultCode != RESULT_OK -> pending.result.success(null)
            uri == null -> pending.result.error("save_failed", "Missing destination", null)
            else -> startSave(pending, uri)
        }
    }

    /** Older devices can use the system picker without storage permissions. */
    private fun saveToDownloads(call: MethodCall, result: MethodChannel.Result) {
        val path = call.argument<String>("path")
        val name = call.argument<String>("name")?.replace(Regex("[/\\\\]"), "_")
        if (path == null || name.isNullOrBlank() || name == "." || name == "..") {
            result.error("bad_args", "A path and filename are required", null)
            return
        }
        val save = PendingSave(File(path), name, result)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startSave(save)
        } else {
            pickDestination(save)
        }
    }

    private fun pickDestination(save: PendingSave) {
        if (pendingSave != null) {
            save.result.error("busy", "Another file is waiting to be saved", null)
            return
        }
        pendingSave = save
        try {
            chooseDocument.launch(Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = mimeType(save.name)
                putExtra(Intent.EXTRA_TITLE, save.name)
            })
        } catch (e: Exception) {
            pendingSave = null
            save.result.error("save_failed", e.message, null)
        }
    }

    private fun startSave(save: PendingSave, document: Uri? = null) {
        Thread {
            try {
                val saved = when {
                    document != null -> copyToDocument(save, document)
                    Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q -> saveFileToDownloads(save)
                    else -> throw UnsupportedOperationException()
                }
                reply(save.result) { it.success(saved) }
            } catch (e: Exception) {
                reply(save.result) {
                    if (document == null && (e is SecurityException || e is UnsupportedOperationException)) {
                        pickDestination(save)
                    } else {
                        it.error("save_failed", e.message, null)
                    }
                }
            }
        }.start()
    }

    private fun copyToDocument(save: PendingSave, uri: Uri): String {
        val output = contentResolver.openOutputStream(uri, "wt")
            ?: throw IllegalStateException("Could not open the chosen file")
        output.use { out -> save.source.inputStream().use { it.copyTo(out) } }
        return queryDisplayName(uri) ?: save.name
    }

    private fun mimeType(name: String): String =
        MimeTypeMap.getSingleton().getMimeTypeFromExtension(name.substringAfterLast('.', "").lowercase())
            ?: "application/octet-stream"

    private fun queryDisplayName(uri: Uri): String? {
        return try {
            var found: String? = null
            contentResolver.query(uri, arrayOf(MediaStore.MediaColumns.DISPLAY_NAME), null, null, null)
                ?.use { c -> if (c.moveToFirst()) found = c.getString(0) }
            found
        } catch (_: Exception) {
            null
        }
    }

    @androidx.annotation.RequiresApi(Build.VERSION_CODES.Q)
    private fun saveFileToDownloads(save: PendingSave): String {
        val resolver = contentResolver
        val values = ContentValues().apply {
            put(MediaStore.MediaColumns.DISPLAY_NAME, save.name)
            put(MediaStore.MediaColumns.MIME_TYPE, mimeType(save.name))
            put(MediaStore.MediaColumns.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS + "/Nabby")
            put(MediaStore.MediaColumns.IS_PENDING, 1)
        }
        val uri = resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
            ?: throw IllegalStateException("Could not create a Downloads entry")
        try {
            val out = resolver.openOutputStream(uri)
                ?: throw IllegalStateException("Could not open the Downloads file")
            out.use { o -> save.source.inputStream().use { it.copyTo(o) } }
            values.clear()
            values.put(MediaStore.MediaColumns.IS_PENDING, 0)
            if (resolver.update(uri, values, null, null) <= 0) {
                throw IllegalStateException("Could not finalize the Downloads file")
            }
        } catch (e: Exception) {
            resolver.delete(uri, null, null)
            throw e
        }
        return "Download/Nabby/${queryDisplayName(uri) ?: save.name}"
    }
}
