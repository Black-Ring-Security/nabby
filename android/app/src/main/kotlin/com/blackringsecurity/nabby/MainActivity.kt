package com.blackringsecurity.nabby

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.ContentValues
import android.content.Intent
import android.content.pm.PackageManager
import android.media.MediaScannerConnection
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.provider.MediaStore
import android.system.Os
import android.system.OsConstants
import android.webkit.MimeTypeMap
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
        private const val REQ_STORAGE = 2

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
    private var alertChannelCreated = false
    private var notificationPermissionRequested = false
    private var keepAliveCount = 0
    private var dartHandlerReady = false
    private var pendingDisconnectAll = false
    private var pendingSave: PendingSave? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        current = this
    }

    override fun onDestroy() {
        current = null
        // The Flutter engine (and its SSH sockets) goes away with this activity;
        // don't leave the foreground service and its wake lock behind.
        if (!isChangingConfigurations) {
            stopService(Intent(this, SshKeepAliveService::class.java))
        }
        super.onDestroy()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "nabby/keepalive").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "start" -> {
                        val count = call.argument<Int>("count") ?: 1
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
                        val title = call.argument<String>("title") ?: "Nabby"
                        val text = call.argument<String>("text") ?: ""
                        if (showAlert(title, text)) {
                            result.success(true)
                        } else {
                            result.error(
                                "notifications_disabled",
                                "Notifications are not enabled for Nabby",
                                null,
                            )
                        }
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
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "nabby/downloads").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "saveToDownloads" -> saveToDownloads(call, result)
                    "saveToUri" -> saveToUri(call, result)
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

    private fun showAlert(title: String, text: String): Boolean {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) {
            requestNotificationPermission()
            return false
        }
        val nm = getSystemService(NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N && !nm.areNotificationsEnabled()) {
            return false
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && !alertChannelCreated) {
            nm.createNotificationChannel(
                NotificationChannel(ALERT_CHANNEL_ID, "Connection alerts", NotificationManager.IMPORTANCE_DEFAULT)
                    .apply { description = "Tells you when an SSH session drops in the background" }
            )
            alertChannelCreated = true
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
                    .setContentText(text)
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
        when (requestCode) {
            REQ_NOTIFICATIONS -> if (granted && keepAliveCount > 0) {
                // Re-post the foreground notification now that it can be shown.
                startKeepAlive(keepAliveCount)
            }
            REQ_STORAGE -> {
                val pending = pendingSave
                pendingSave = null
                if (pending == null) return
                if (granted) {
                    startSave(pending.source, pending.name, pending.result)
                } else {
                    reply(pending.result) {
                        it.error("permission", "Storage permission denied", null)
                    }
                }
            }
        }
    }

    /** Runs [block] on the UI thread unless the engine is already going away. */
    private fun reply(result: MethodChannel.Result, block: (MethodChannel.Result) -> Unit) {
        runOnUiThread {
            if (!isFinishing && !isDestroyed) block(result)
        }
    }

    /**
     * Copies a downloaded temp file into the public Download/Nabby folder.
     * Runs on a background thread; the Flutter side streams the file, so big
     * downloads are never loaded into memory.
     */
    private fun saveToDownloads(call: MethodCall, result: MethodChannel.Result) {
        val path = call.argument<String>("path")
        val name = call.argument<String>("name")
        if (path == null || name == null) {
            result.error("bad_args", "path and name are required", null)
            return
        }
        val source = File(path)
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q &&
            checkSelfPermission(Manifest.permission.WRITE_EXTERNAL_STORAGE) != PackageManager.PERMISSION_GRANTED
        ) {
            if (pendingSave != null) {
                result.error("busy", "Another save is waiting for permission", null)
                return
            }
            // Keep the request so the save can be retried after the grant.
            pendingSave = PendingSave(source, name, result)
            requestPermissions(arrayOf(Manifest.permission.WRITE_EXTERNAL_STORAGE), REQ_STORAGE)
            return
        }
        startSave(source, name, result)
    }

    private fun startSave(source: File, name: String, result: MethodChannel.Result) {
        Thread {
            try {
                val saved = saveFileToDownloads(source, name)
                reply(result) { it.success(saved) }
            } catch (e: UnsupportedOperationException) {
                reply(result) { it.error("unsupported", e.message, null) }
            } catch (e: Exception) {
                reply(result) { it.error("save_failed", e.message ?: e.toString(), null) }
            }
        }.start()
    }

    /**
     * Streams [path] into an already picked content [uri]. Used for the system
     * save dialog on Android versions without direct Downloads access.
     */
    private fun saveToUri(call: MethodCall, result: MethodChannel.Result) {
        val path = call.argument<String>("path")
        val uriString = call.argument<String>("uri")
        val name = call.argument<String>("name")
        if (path == null || uriString == null) {
            result.error("bad_args", "path and uri are required", null)
            return
        }
        Thread {
            try {
                val source = File(path)
                val uri = Uri.parse(uriString)
                val out = contentResolver.openOutputStream(uri)
                    ?: throw IllegalStateException("Could not open $uriString")
                out.use { o -> source.inputStream().use { it.copyTo(o) } }
                reply(result) { it.success(queryDisplayName(uri) ?: name ?: source.name) }
            } catch (e: Exception) {
                reply(result) { it.error("save_failed", e.message ?: e.toString(), null) }
            }
        }.start()
    }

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

    private fun saveFileToDownloads(source: File, rawName: String): String {
        val name = rawName.replace(Regex("[/\\\\]"), "_").ifEmpty { "download" }
        val ext = name.substringAfterLast('.', "").lowercase()
        val mime = MimeTypeMap.getSingleton().getMimeTypeFromExtension(ext)
            ?: "application/octet-stream"

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val resolver = contentResolver
            val values = ContentValues().apply {
                put(MediaStore.MediaColumns.DISPLAY_NAME, name)
                put(MediaStore.MediaColumns.MIME_TYPE, mime)
                put(MediaStore.MediaColumns.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS + "/Nabby")
                put(MediaStore.MediaColumns.IS_PENDING, 1)
            }
            val uri = resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
                ?: throw IllegalStateException("Could not create a Downloads entry")
            try {
                val out = resolver.openOutputStream(uri)
                    ?: throw IllegalStateException("Could not open the Downloads file")
                out.use { o -> source.inputStream().use { it.copyTo(o) } }
                values.clear()
                values.put(MediaStore.MediaColumns.IS_PENDING, 0)
                if (resolver.update(uri, values, null, null) <= 0) {
                    throw IllegalStateException("Could not finalize the Downloads file")
                }
            } catch (e: Exception) {
                resolver.delete(uri, null, null)
                throw e
            }
            return "Download/Nabby/${queryDisplayName(uri) ?: name}"
        }

        val dir = File(
            Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS),
            "Nabby",
        )
        if (!dir.exists() && !dir.mkdirs()) {
            throw IllegalStateException("Could not create ${dir.path}")
        }
        val target = createUniqueFile(dir, name)
        try {
            target.outputStream().use { out ->
                source.inputStream().use { it.copyTo(out) }
            }
        } catch (e: Exception) {
            target.delete()
            throw e
        }
        MediaScannerConnection.scanFile(this, arrayOf(target.absolutePath), arrayOf(mime), null)
        return target.absolutePath
    }

    /**
     * Claims a free file name atomically: createNewFile means two saves cannot
     * pick the same target between the existence check and the write.
     */
    private fun createUniqueFile(dir: File, name: String): File {
        val base = name.substringBeforeLast('.', name)
        val suffix = name.substringAfterLast('.', "")
        var i = 0
        while (true) {
            val candidate = File(
                dir,
                when {
                    i == 0 -> name
                    suffix.isEmpty() -> "$base ($i)"
                    else -> "$base ($i).$suffix"
                },
            )
            i++
            if (candidate.createNewFile()) return candidate
            if (i > 999) throw IllegalStateException("Could not find a free name for $name")
        }
    }
}
