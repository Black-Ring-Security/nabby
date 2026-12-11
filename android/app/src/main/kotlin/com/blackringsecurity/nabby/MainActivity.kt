package com.blackringsecurity.nabby

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.ContentValues
import android.content.Intent
import android.content.pm.PackageManager
import android.media.MediaScannerConnection
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import android.system.Os
import android.webkit.MimeTypeMap
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    companion object {
        const val ACTION_DISCONNECT_ALL = "com.blackringsecurity.nabby.DISCONNECT_ALL"
        const val ALERT_CHANNEL_ID = "ssh_alerts"
    }

    private var channel: MethodChannel? = null
    private var alertId = 100

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "nabby/keepalive").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "start" -> {
                        requestNotificationPermission()
                        val count = call.argument<Int>("count") ?: 1
                        val intent = Intent(this@MainActivity, SshKeepAliveService::class.java)
                            .putExtra(SshKeepAliveService.EXTRA_COUNT, count)
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            startForegroundService(intent)
                        } else {
                            startService(intent)
                        }
                        result.success(null)
                    }
                    "stop" -> {
                        stopService(Intent(this@MainActivity, SshKeepAliveService::class.java))
                        result.success(null)
                    }
                    "notify" -> {
                        showAlert(call.argument<String>("title") ?: "Nabby", call.argument<String>("text") ?: "")
                        result.success(null)
                    }
                    else -> result.notImplemented()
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
                                try {
                                    chmodTree(File(path))
                                    runOnUiThread { result.success(true) }
                                } catch (e: Exception) {
                                    runOnUiThread {
                                        result.error("chmod_failed", e.message, null)
                                    }
                                }
                            }.start()
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        }
        handleIntent(intent)
    }

    /** Best-effort 0755 so proot/busybox can exec from app `$HOME`. */
    private fun chmodExecutable(file: File): Boolean {
        if (!file.exists()) return false
        return try {
            Os.chmod(file.absolutePath, 493) // 0755
            true
        } catch (_: Exception) {
            file.setExecutable(true, false) || file.setReadable(true, false)
        }
    }

    private fun chmodTree(root: File) {
        if (!root.exists()) return
        root.walkTopDown().forEach { f ->
            if (f.isFile) chmodExecutable(f)
        }
    }

    /** Maps Android ABI → proot-distro / Termux package ABI names. */
    private fun primaryAbi(): String {
        val raw = Build.SUPPORTED_ABIS.firstOrNull() ?: "arm64-v8a"
        return when {
            raw.startsWith("arm64") || raw == "aarch64" -> "aarch64"
            raw.startsWith("armeabi") || raw == "armv7l" || raw == "arm" -> "arm"
            raw.startsWith("x86_64") -> "x86_64"
            raw.startsWith("x86") -> "x86_64" // best-effort; no i686 rootfs
            else -> "aarch64"
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        handleIntent(intent)
    }

    private fun handleIntent(intent: Intent?) {
        if (intent?.action == ACTION_DISCONNECT_ALL) {
            intent.action = null
            channel?.invokeMethod("disconnectAll", null)
            stopService(Intent(this, SshKeepAliveService::class.java))
        }
    }

    private fun showAlert(title: String, text: String) {
        val nm = getSystemService(NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            nm.createNotificationChannel(
                NotificationChannel(ALERT_CHANNEL_ID, "Connection alerts", NotificationManager.IMPORTANCE_DEFAULT)
                    .apply { description = "Tells you when an SSH session drops in the background" }
            )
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
        nm.notify(
            alertId++,
            builder.setSmallIcon(R.drawable.ic_stat_terminal)
                .setContentTitle(title)
                .setContentText(text)
                .setContentIntent(open)
                .setAutoCancel(true)
                .build()
        )
    }

    private fun requestNotificationPermission() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) {
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 1)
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
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q &&
            checkSelfPermission(Manifest.permission.WRITE_EXTERNAL_STORAGE) != PackageManager.PERMISSION_GRANTED
        ) {
            requestPermissions(arrayOf(Manifest.permission.WRITE_EXTERNAL_STORAGE), 2)
            result.error("permission", "Storage permission requested", null)
            return
        }
        Thread {
            try {
                val saved = saveFileToDownloads(File(path), name)
                runOnUiThread { result.success(saved) }
            } catch (e: UnsupportedOperationException) {
                runOnUiThread { result.error("unsupported", e.message, null) }
            } catch (e: Exception) {
                runOnUiThread { result.error("save_failed", e.message ?: e.toString(), null) }
            }
        }.start()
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
                resolver.update(uri, values, null, null)
            } catch (e: Exception) {
                resolver.delete(uri, null, null)
                throw e
            }
            var savedName = name
            resolver.query(uri, arrayOf(MediaStore.MediaColumns.DISPLAY_NAME), null, null, null)
                ?.use { c -> if (c.moveToFirst()) savedName = c.getString(0) }
            return "Download/Nabby/$savedName"
        }

        val dir = File(
            Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS),
            "Nabby",
        )
        if (!dir.exists() && !dir.mkdirs()) {
            throw IllegalStateException("Could not create ${dir.path}")
        }
        val base = name.substringBeforeLast('.', name)
        val suffix = name.substringAfterLast('.', "")
        var target = File(dir, name)
        var i = 1
        while (target.exists()) {
            target = File(dir, if (suffix.isEmpty()) "$base (${i++})" else "$base (${i++}).$suffix")
        }
        source.copyTo(target)
        MediaScannerConnection.scanFile(this, arrayOf(target.absolutePath), arrayOf(mime), null)
        return target.absolutePath
    }
}
