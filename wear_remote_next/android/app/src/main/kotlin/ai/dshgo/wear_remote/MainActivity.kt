package ai.dshgo.wear_remote

import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.os.PowerManager
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.provider.Settings
import android.provider.MediaStore
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.io.OutputStream
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.UUID
import java.util.concurrent.ConcurrentHashMap

class MainActivity : FlutterActivity() {
    private val shapeChannel = "ai.dshgo.wear_remote/shape"
    private val diagChannel = "ai.dshgo.wear_remote/diag"

    /** 后台保活开启流程中等待系统授权结果（通知权限 / 电池优化豁免）。 */
    private var pendingKeepAlive: MethodChannel.Result? = null
    private val reqNotification = 1001
    private val reqBattery = 1002

    /** 流式下载句柄：分块写入、可中途停止。 */
    private class DownloadHandle(
        val uri: Uri?,
        val file: File?,
        val out: OutputStream,
        val displayPath: String,
    ) {
        var written: Long = 0
    }

    private val downloads = ConcurrentHashMap<String, DownloadHandle>()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        installCrashHandler()
    }

    private fun crashFile(): File = File(filesDir, "last-crash.txt")

    /**
     * Java 层未捕获异常（原生闪退）写盘，下次打开由 Dart 读出来展示。
     * 只在冷启动时装一次，避免被 Plugin 覆盖。
     */
    private fun installCrashHandler() {
        val previous = Thread.getDefaultUncaughtExceptionHandler()
        if (previous is CrashSaver) return
        Thread.setDefaultUncaughtExceptionHandler(CrashSaver(previous))
    }

    private inner class CrashSaver(private val previous: Thread.UncaughtExceptionHandler?) :
        Thread.UncaughtExceptionHandler {
        override fun uncaughtException(thread: Thread, error: Throwable) {
            runCatching {
                val body = buildString {
                    appendLine("时间: " + SimpleDateFormat("yyyy-MM-dd HH:mm:ss", Locale.CHINA).format(Date()))
                    appendLine("设备: " + Build.MANUFACTURER + " " + Build.MODEL)
                    appendLine("Android: " + Build.VERSION.RELEASE + " (API " + Build.VERSION.SDK_INT + ")")
                    appendLine("屏幕: " + if (resources.configuration.isScreenRound) "圆形" else "方形")
                    appendLine("类型: Java 未捕获异常 (" + thread.name + ")")
                    appendLine()
                    appendLine(android.util.Log.getStackTraceString(error))
                }
                crashFile().writeText(body)
            }
            previous?.uncaughtException(thread, error)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, shapeChannel)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    // 圆屏手表返回 true；方屏手表 / 手机返回 false。
                    "isRound" -> result.success(resources.configuration.isScreenRound)
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, diagChannel)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "deviceInfo" -> result.success(
                        mapOf(
                            "manufacturer" to Build.MANUFACTURER,
                            "model" to Build.MODEL,
                            "release" to Build.VERSION.RELEASE,
                            "sdk" to Build.VERSION.SDK_INT,
                            "isRound" to resources.configuration.isScreenRound,
                            "appVersion" to packageManager.getPackageInfo(packageName, 0).versionName,
                        )
                    )
                    "readLastCrash" -> result.success(if (crashFile().exists()) crashFile().readText() else null)
                    "clearLastCrash" -> {
                        runCatching { crashFile().delete() }
                        result.success(null)
                    }
                    "writeDartCrash" -> {
                        val text = call.argument<String>("text") ?: ""
                        runCatching { crashFile().writeText(text) }
                        result.success(null)
                    }
                    "logcat" -> result.success(readLogcat())
                    "storageInfo" -> result.success(storageInfo())
                    "setKeepAlive" -> {
                        val on = call.argument<Boolean>("on") ?: false
                        handleSetKeepAlive(on, result)
                    }
                    "keepAlivePermissions" -> result.success(keepAlivePermissions())
                    "openKeepAlivePermission" -> {
                        openKeepAlivePermission(call.argument<String>("kind") ?: "")
                        result.success(null)
                    }
                    "listDownloads" -> result.success(listDownloads())
                    "deleteDownload" -> {
                        val uri = call.argument<String>("uri")
                        val name = call.argument<String>("name")
                        result.success(deleteDownload(uri, name))
                    }
                    "openDownload" -> result.success(openDownload(call.argument<String>("uri"), call.argument<String>("name")))
                    "shareDownload" -> result.success(shareDownload(call.argument<String>("uri"), call.argument<String>("name")))
                    "saveToDownloads" -> {
                        val name = call.argument<String>("name") ?: "download.bin"
                        val bytes = call.argument<ByteArray>("bytes")
                        if (bytes == null) {
                            result.error("BAD_ARGS", "bytes missing", null)
                        } else {
                            Thread {
                                try {
                                    val savedPath = saveToDownloads(name, bytes)
                                    runOnUiThread { result.success(savedPath) }
                                } catch (e: Exception) {
                                    runOnUiThread { result.error("SAVE_FAILED", e.message ?: "save failed", null) }
                                }
                            }.start()
                        }
                    }
                    "startDownload" -> {
                        val name = call.argument<String>("name") ?: "download.bin"
                        try {
                            result.success(startDownload(name))
                        } catch (e: Exception) {
                            result.error("START_FAILED", e.message ?: "start failed", null)
                        }
                    }
                    "appendDownload" -> {
                        val id = call.argument<String>("id")
                        val data = call.argument<ByteArray>("data")
                        val handle = if (id != null) downloads[id] else null
                        if (handle == null || data == null) {
                            result.error("BAD_DOWNLOAD", "download session missing or data missing", null)
                        } else {
                            try {
                                handle.out.write(data)
                                handle.written += data.size.toLong()
                                result.success(handle.written)
                            } catch (e: Exception) {
                                result.error("WRITE_FAILED", e.message ?: "write failed", null)
                            }
                        }
                    }
                    "finishDownload" -> {
                        val id = call.argument<String>("id")
                        val handle = if (id != null) downloads.remove(id) else null
                        if (handle == null) {
                            result.error("BAD_DOWNLOAD", "download session missing", null)
                        } else {
                            try {
                                handle.out.flush()
                                handle.out.close()
                                var published = true
                                var failure: String? = null
                                handle.uri?.let { uri ->
                                    // V26 修 76：关闭文件后必须把 IS_PENDING 置 0，文件才对文件管理/其他应用可见。
                                    // 检查 update 的返回值：0 行时重试一次，仍失败就报错，不再静默返回成功。
                                    val done = ContentValues().apply { put(MediaStore.Downloads.IS_PENDING, 0) }
                                    var rows = runCatching { contentResolver.update(uri, done, null, null) }.getOrElse { e ->
                                        failure = e.message ?: "update failed"
                                        -1
                                    }
                                    if (rows <= 0) {
                                        rows = runCatching { contentResolver.update(uri, done, null, null) }.getOrElse { e ->
                                            failure = e.message ?: "update failed"
                                            -1
                                        }
                                    }
                                    if (rows <= 0) published = false
                                }
                                if (published) {
                                    result.success(handle.displayPath)
                                } else {
                                    result.error(
                                        "FINISH_FAILED",
                                        "下载文件未能发布到下载目录（IS_PENDING 未清除）${failure?.let { "：$it" } ?: ""}",
                                        null,
                                    )
                                }
                            } catch (e: Exception) {
                                runCatching { handle.out.close() }
                                runCatching { handle.uri?.let { contentResolver.delete(it, null, null) } }
                                result.error("FINISH_FAILED", e.message ?: "finish failed", null)
                            }
                        }
                    }
                    "abortDownload" -> {
                        val id = call.argument<String>("id")
                        val handle = if (id != null) downloads.remove(id) else null
                        if (handle != null) {
                            runCatching { handle.out.close() }
                            runCatching {
                                val uri = handle.uri
                                if (uri != null) contentResolver.delete(uri, null, null) else handle.file?.delete()
                            }
                        }
                        result.success(null)
                    }
                    // 77 震动反馈：单次短震，durationMs/amplitude 由 Dart 按弱/中/强三档传入。
                    "vibrate" -> {
                        val duration = call.argument<Int>("durationMs") ?: 18
                        val amplitude = call.argument<Int>("amplitude") ?: 128
                        vibrateOnce(duration, amplitude)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    /** 单次短震：Android 12+ 走 VibratorManager，11 及以下走 VIBRATOR_SERVICE；没有马达/异常一律静默。 */
    private fun vibrateOnce(durationMs: Int, amplitude: Int) {
        runCatching {
            val d = durationMs.coerceIn(1, 500).toLong()
            val a = amplitude.coerceIn(1, 255)
            val vibrator: Vibrator? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                (getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager)?.defaultVibrator
            } else {
                @Suppress("DEPRECATION")
                getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
            }
            if (vibrator == null || !vibrator.hasVibrator()) return
            val level = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && vibrator.hasAmplitudeControl()) {
                a
            } else {
                VibrationEffect.DEFAULT_AMPLITUDE
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                vibrator.vibrate(VibrationEffect.createOneShot(d, level))
            } else {
                @Suppress("DEPRECATION")
                vibrator.vibrate(d)
            }
        }
    }

    /** 开启一次流式下载：Android 10+ 用 MediaStore.Downloads，旧版用应用外部下载目录。 */
    private fun startDownload(name: String): String {
        val safeName = name.replace(Regex("[/\\\\]"), "_").ifEmpty { "download.bin" }
        val id = "dl-" + UUID.randomUUID()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val values = ContentValues().apply {
                put(MediaStore.Downloads.DISPLAY_NAME, safeName)
                put(MediaStore.Downloads.MIME_TYPE, mimeFor(safeName))
                put(MediaStore.Downloads.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS + "/DSHGoWatch")
                put(MediaStore.Downloads.IS_PENDING, 1)
            }
            val uri = contentResolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
                ?: throw IllegalStateException("MediaStore insert failed")
            val out = contentResolver.openOutputStream(uri) ?: run {
                runCatching { contentResolver.delete(uri, null, null) }
                throw IllegalStateException("openOutputStream failed")
            }
            downloads[id] = DownloadHandle(uri, null, out, "下载/DSHGoWatch/$safeName")
        } else {
            val dir = File(getExternalFilesDir(Environment.DIRECTORY_DOWNLOADS), "DSHGoWatch")
            if (!dir.exists()) dir.mkdirs()
            val file = File(dir, safeName)
            val out = FileOutputStream(file)
            downloads[id] = DownloadHandle(null, file, out, file.absolutePath)
        }
        return id
    }

    private fun mimeFor(name: String): String {
        val ext = name.substringAfterLast('.', "").lowercase()
        return when (ext) {
            "png" -> "image/png"
            "jpg", "jpeg" -> "image/jpeg"
            "webp" -> "image/webp"
            "gif" -> "image/gif"
            "txt", "md", "log" -> "text/plain"
            "json" -> "application/json"
            "pdf" -> "application/pdf"
            "apk" -> "application/vnd.android.package-archive"
            "zip" -> "application/zip"
            else -> "application/octet-stream"
        }
    }

    /** 存到公共「下载」目录：Android 10+ 走 MediaStore.Downloads（无需存储权限）。 */
    private fun saveToDownloads(name: String, bytes: ByteArray): String {
        val safeName = name.replace(Regex("[/\\\\]"), "_")
        val ext = safeName.substringAfterLast('.', "").lowercase()
        val mime = when (ext) {
            "png" -> "image/png"
            "jpg", "jpeg" -> "image/jpeg"
            "webp" -> "image/webp"
            "gif" -> "image/gif"
            "txt", "md", "log" -> "text/plain"
            "json" -> "application/json"
            "pdf" -> "application/pdf"
            "apk" -> "application/vnd.android.package-archive"
            "zip" -> "application/zip"
            else -> "application/octet-stream"
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val resolver = contentResolver
            val values = ContentValues().apply {
                put(MediaStore.Downloads.DISPLAY_NAME, safeName)
                put(MediaStore.Downloads.MIME_TYPE, mime)
                put(MediaStore.Downloads.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS + "/DSHGoWatch")
                put(MediaStore.Downloads.IS_PENDING, 1)
            }
            val uri = resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
                ?: throw IllegalStateException("insert failed")
            try {
                val out = resolver.openOutputStream(uri) ?: throw IllegalStateException("openOutputStream failed")
                out.use { it.write(bytes) }
                val done = ContentValues().apply { put(MediaStore.Downloads.IS_PENDING, 0) }
                resolver.update(uri, done, null, null)
            } catch (e: Exception) {
                runCatching { resolver.delete(uri, null, null) }
                throw e
            }
            return "下载/DSHGoWatch/$safeName"
        }
        // Android 9 及以下：应用专属外部下载目录（无需存储权限）
        val dir = File(getExternalFilesDir(Environment.DIRECTORY_DOWNLOADS), "DSHGoWatch")
        if (!dir.exists()) dir.mkdirs()
        val file = File(dir, safeName)
        file.writeBytes(bytes)
        return file.absolutePath
    }

    /** 储存管理：数据目录占用 + 设备总/剩余空间。 */
    private fun storageInfo(): Map<String, Any?> {
        fun dirSize(dir: File): Long {
            var total = 0L
            val stack = ArrayDeque<File>()
            stack.add(dir)
            while (stack.isNotEmpty()) {
                val f = stack.removeLast()
                if (f.isFile) {
                    total += f.length()
                } else if (f.isDirectory) {
                    f.listFiles()?.forEach { stack.add(it) }
                }
            }
            return total
        }
        val stat = android.os.StatFs(filesDir.path)
        val crash = crashFile()
        val cacheDir = cacheDir
        return mapOf(
            "filesBytes" to dirSize(filesDir),
            "cacheBytes" to dirSize(cacheDir),
            "crashBytes" to (if (crash.exists()) crash.length() else 0L),
            "freeBytes" to stat.availableBytes,
            "totalBytes" to stat.totalBytes,
            "cachePath" to cacheDir.absolutePath,
        )
    }

    /** 本进程最近 400 行 logcat，用来补齐原生崩溃前的现场。 */
    private fun readLogcat(): String = runCatching {
        val process = Runtime.getRuntime().exec(
            arrayOf("logcat", "-d", "-t", "400", "-v", "threadtime", "--pid=" + android.os.Process.myPid())
        )
        val text = process.inputStream.bufferedReader().use { it.readText() }
        process.waitFor()
        text
    }.getOrElse { "读取 logcat 失败: " + it.message }

    // ---------------------------------------------------------------------
    // 后台保活：申请系统权限（通知权限 + 电池优化豁免）后再启动前台服务
    // ---------------------------------------------------------------------

    private fun handleSetKeepAlive(on: Boolean, result: MethodChannel.Result) {
        if (!on) {
            KeepAliveService.stop(applicationContext)
            result.success(true)
            return
        }
        // Android 13+ 通知权限是运行时权限；没有它前台服务通知会被拦。
        if (Build.VERSION.SDK_INT >= 33) {
            val granted = checkSelfPermission("android.permission.POST_NOTIFICATIONS") == PackageManager.PERMISSION_GRANTED
            if (!granted) {
                pendingKeepAlive = result
                requestPermissions(arrayOf("android.permission.POST_NOTIFICATIONS"), reqNotification)
                return
            }
        }
        requestBatteryExemptionThenStart(result)
    }

    private fun requestBatteryExemptionThenStart(result: MethodChannel.Result) {
        val pm = getSystemService(Context.POWER_SERVICE) as? PowerManager
        if (pm != null && !pm.isIgnoringBatteryOptimizations(packageName)) {
            pendingKeepAlive = result
            try {
                val intent = Intent(
                    Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
                    Uri.parse("package:$packageName"),
                )
                startActivityForResult(intent, reqBattery)
                return
            } catch (e: Exception) {
                // 部分 ROM 没有该界面：直接继续启动服务
                pendingKeepAlive = null
            }
        }
        startKeepAlive(result)
    }

    private fun startKeepAlive(result: MethodChannel.Result) {
        try {
            KeepAliveService.start(applicationContext)
            result.success(true)
        } catch (e: Exception) {
            result.error("KEEPALIVE_FAILED", e.message ?: "keepalive failed", null)
        }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != reqNotification) return
        val pending = pendingKeepAlive ?: return
        pendingKeepAlive = null
        val granted = grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED
        if (granted) {
            requestBatteryExemptionThenStart(pending)
        } else {
            pending.success(false)
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != reqBattery) return
        val pending = pendingKeepAlive ?: return
        pendingKeepAlive = null
        startKeepAlive(pending)
    }

    /** 保活相关权限的当前状态：通知 / 电池优化豁免 / 无障碍服务。 */
    private fun keepAlivePermissions(): Map<String, Any?> {
        val notification = if (Build.VERSION.SDK_INT >= 33) {
            checkSelfPermission("android.permission.POST_NOTIFICATIONS") == PackageManager.PERMISSION_GRANTED
        } else {
            true
        }
        val pm = getSystemService(Context.POWER_SERVICE) as? PowerManager
        val battery = pm?.isIgnoringBatteryOptimizations(packageName) ?: false
        val accessibility = isAccessibilityServiceEnabled()
        return mapOf(
            "notification" to notification,
            "battery" to battery,
            "accessibility" to accessibility,
        )
    }

    private fun isAccessibilityServiceEnabled(): Boolean {
        return try {
            val expected = "$packageName/${KeepAliveAccessibilityService::class.java.name}"
            val enabled = Settings.Secure.getString(contentResolver, Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES) ?: return false
            enabled.split(':').any { it.equals(expected, ignoreCase = true) || it.endsWith("/${KeepAliveAccessibilityService::class.java.name}") }
        } catch (e: Exception) {
            false
        }
    }

    /** 打开对应的系统授权界面。 */
    private fun openKeepAlivePermission(kind: String) {
        try {
            when (kind) {
                "notification" -> {
                    if (Build.VERSION.SDK_INT >= 33 &&
                        checkSelfPermission("android.permission.POST_NOTIFICATIONS") != PackageManager.PERMISSION_GRANTED
                    ) {
                        requestPermissions(arrayOf("android.permission.POST_NOTIFICATIONS"), reqNotification)
                    } else {
                        val intent = Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                            .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                        startActivity(intent)
                    }
                }
                "battery" -> startActivity(
                    Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS, Uri.parse("package:$packageName"))
                )
                "accessibility" -> startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS))
                "autostart" -> startActivity(
                    Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName"))
                )
            }
        } catch (e: Exception) {
            // 系统没有该界面时忽略
        }
    }

    // ---------------------------------------------------------------------
    // 下载管理：列出 / 删除 已下载到 Download/DSHGoWatch 的文件
    // ---------------------------------------------------------------------

    private fun listDownloads(): List<Map<String, Any?>> {
        val out = ArrayList<Map<String, Any?>>()
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                val base = MediaStore.Downloads.EXTERNAL_CONTENT_URI
                val projection = arrayOf(
                    MediaStore.Downloads._ID,
                    MediaStore.Downloads.DISPLAY_NAME,
                    MediaStore.Downloads.SIZE,
                    MediaStore.Downloads.DATE_MODIFIED,
                    MediaStore.Downloads.RELATIVE_PATH,
                )
                val selection = "${MediaStore.Downloads.RELATIVE_PATH} LIKE ?"
                contentResolver.query(
                    base,
                    projection,
                    selection,
                    arrayOf("%DSHGoWatch%"),
                    "${MediaStore.Downloads.DATE_MODIFIED} DESC",
                )?.use { c ->
                    val idCol = c.getColumnIndexOrThrow(MediaStore.Downloads._ID)
                    val nameCol = c.getColumnIndexOrThrow(MediaStore.Downloads.DISPLAY_NAME)
                    val sizeCol = c.getColumnIndexOrThrow(MediaStore.Downloads.SIZE)
                    val dateCol = c.getColumnIndexOrThrow(MediaStore.Downloads.DATE_MODIFIED)
                    while (c.moveToNext()) {
                        val id = c.getLong(idCol)
                        out.add(
                            mapOf(
                                "uri" to Uri.withAppendedPath(base, id.toString()).toString(),
                                "name" to (c.getString(nameCol) ?: ""),
                                "size" to c.getLong(sizeCol),
                                "date" to c.getLong(dateCol) * 1000L,
                            )
                        )
                    }
                }
            } else {
                val dir = File(getExternalFilesDir(Environment.DIRECTORY_DOWNLOADS), "DSHGoWatch")
                dir.listFiles()?.forEach { f ->
                    if (f.isFile) {
                        out.add(
                            mapOf(
                                "uri" to null,
                                "name" to f.name,
                                "size" to f.length(),
                                "date" to f.lastModified(),
                            )
                        )
                    }
                }
            }
        } catch (e: Exception) {
            // 查询失败返回已收集的
        }
        return out
    }

    private fun deleteDownload(uri: String?, name: String?): Boolean {
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q && !uri.isNullOrEmpty()) {
                contentResolver.delete(Uri.parse(uri), null, null) > 0
            } else if (!name.isNullOrEmpty()) {
                val dir = File(getExternalFilesDir(Environment.DIRECTORY_DOWNLOADS), "DSHGoWatch")
                File(dir, name.replace(Regex("[/\\\\]"), "_")).delete()
            } else {
                false
            }
        } catch (e: Exception) {
            false
        }
    }

    /** 下载完成后用其他应用打开（ACTION_VIEW + chooser）。 */
    private fun openDownload(uri: String?, name: String?): Boolean {
        return try {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q || uri.isNullOrEmpty() || name.isNullOrEmpty()) return false
            val intent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(Uri.parse(uri), mimeFor(name))
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            startActivity(Intent.createChooser(intent, "打开方式"))
            true
        } catch (e: Exception) {
            false
        }
    }

    /** 下载完成后分享给其他应用（ACTION_SEND + chooser）。 */
    private fun shareDownload(uri: String?, name: String?): Boolean {
        return try {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q || uri.isNullOrEmpty() || name.isNullOrEmpty()) return false
            val intent = Intent(Intent.ACTION_SEND).apply {
                type = mimeFor(name)
                putExtra(Intent.EXTRA_STREAM, Uri.parse(uri))
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            startActivity(Intent.createChooser(intent, "分享"))
            true
        } catch (e: Exception) {
            false
        }
    }
}
