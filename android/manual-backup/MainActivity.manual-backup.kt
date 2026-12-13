// SPDX-License-Identifier: GPL-3.0-only

package dev.tracciacgm.cgm_app

import android.Manifest
import android.app.NotificationManager
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.net.Uri
import android.os.Build
import android.os.VibrationAttributes
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.provider.OpenableColumns
import android.provider.Settings
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.Date

class MainActivity : FlutterActivity() {
    private var bridge: MethodChannel? = null
    private var picker: MethodChannel.Result? = null
    private var permission: MethodChannel.Result? = null
    private var preview: MediaPlayer? = null

    private fun readNutritionLabel(path: String, result: MethodChannel.Result) {
        val image = try {
            InputImage.fromFilePath(this, Uri.fromFile(File(path)))
        } catch (_: Exception) {
            result.error("invalid_photo", null, null)
            return
        }
        val recognizer = TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
        recognizer.process(image)
            .addOnSuccessListener { text ->
                val words = text.textBlocks.flatMap { it.lines }.flatMap { it.elements }.mapNotNull { word ->
                    val box = word.boundingBox ?: return@mapNotNull null
                    mapOf("text" to word.text, "left" to box.left, "top" to box.top,
                        "right" to box.right, "bottom" to box.bottom)
                }
                result.success(words)
            }
            .addOnFailureListener { result.error("ocr_failed", null, null) }
            .addOnCompleteListener { recognizer.close() }
    }

    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        MethodChannel(engine.dartExecutor.binaryMessenger, "dev.tracciacgm.cgm_app/label_ocr")
            .setMethodCallHandler { call, result ->
                val path = call.argument<String>("path")
                if (call.method != "read") {
                    result.notImplemented()
                } else if (path.isNullOrBlank()) {
                    result.error("invalid_photo", null, null)
                } else {
                    readNutritionLabel(path, result)
                }
            }
        bridge = MethodChannel(engine.dartExecutor.binaryMessenger, "dev.tracciacgm.cgm_app/notifications")
        bridge?.setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "vibrate" -> {
                        vibratePreview()
                        result.success(null)
                    }
                    "pickSound" -> pickSound(result)
                    "requestPermission" -> requestNotificationAccess(result)
                    "openVibrationChannel" -> {
                        val settings = if (Build.VERSION.SDK_INT >= 26) {
                            Intent(Settings.ACTION_CHANNEL_NOTIFICATION_SETTINGS)
                                .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                                .putExtra(Settings.EXTRA_CHANNEL_ID, MonitorAlert.vibrationTestChannel(this))
                        } else Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName"))
                        startActivity(settings)
                        result.success(null)
                    }
                    "openAlarmVolume" -> {
                        startActivity(Intent(Settings.ACTION_SOUND_SETTINGS))
                        result.success(null)
                    }
                    "takeOverview" -> {
                        result.success(intent.getBooleanExtra("overview", false))
                        intent.removeExtra("overview")
                    }
                    "previewFile" -> {
                        playPreview(Uri.parse(requireNotNull(call.argument<String>("uri"))),
                            call.argument<Double>("volume")?.toFloat() ?: 1f)
                        result.success(null)
                    }
                    "stopPreview" -> {
                        stopPreview()
                        result.success(null)
                    }
                    "notify" -> {
                        if (!getSystemService(NotificationManager::class.java).areNotificationsEnabled()) {
                            result.error("notifications_disabled", null, null)
                        } else {
                            val vibrating = MonitorAlert.post(this, call)
                            if (!vibrating && call.argument<Boolean>("vibrationTest") == true) {
                                result.error("channel_vibration_disabled", null, null)
                                return@setMethodCallHandler
                            }
                            result.success(null)
                        }
                    }
                    "status" -> {
                        val extras = Intent(this, SensorStatusService::class.java)
                            .putExtra("status", call.argument<String>("status"))
                            .putExtra("reading", call.argument<String>("reading"))
                            .putExtra("unit", call.argument<String>("unit"))
                            .putExtra("time", call.argument<Number>("time")?.toLong() ?: 0L)
                        val points = call.argument<List<List<Number>>>("points").orEmpty()
                        extras.putExtra("points", points.flatMap { point -> point.map(Number::toFloat) }.toFloatArray())
                        SensorStatusService.requested = true
                        val running = SensorStatusService.current
                        when {
                            running != null -> running.update(extras)
                            Build.VERSION.SDK_INT >= 26 -> startForegroundService(extras)
                            else -> startService(extras)
                        }
                        result.success(null)
                    }
                    "stopStatus" -> {
                        SensorStatusService.requested = false
                        if (SensorStatusService.current != null) {
                            stopService(Intent(this, SensorStatusService::class.java))
                        }
                        result.success(null)
                    }
                    "cloudStatus" -> {
                        val points = call.argument<List<List<Number>>>("points").orEmpty()
                            .flatMap { point -> point.map(Number::toFloat) }.toFloatArray()
                        val origin = requireNotNull(call.argument<String>("origin"))
                        val unit = requireNotNull(call.argument<String>("unit"))
                        val restoring = call.argument<Number>("checkedAt") == null &&
                            call.argument<String>("reading") == null &&
                            DexcomHistoryJob.matches(this, origin, unit) &&
                            DexcomStatusNotification.existing(this) != null &&
                            getSystemService(NotificationManager::class.java).areNotificationsEnabled()
                        val posted = restoring || DexcomStatusNotification.post(
                            this, call.argument<Boolean>("sandbox") == true,
                            call.argument<String>("reading"),
                            call.argument<Number>("time")?.toLong()?.let { Date(it) }, points,
                            call.argument<String>("unit") == "mmolL",
                            call.argument<Number>("checkedAt")?.toLong()?.let { Date(it) },
                        )
                        if (posted) {
                            DexcomHistoryJob.schedule(this, origin, unit)
                            DexcomHistoryService.start(this)
                        } else {
                            DexcomHistoryJob.cancel(this)
                        }
                        result.success(posted)
                    }
                    "stopCloudStatus" -> {
                        DexcomHistoryJob.cancel(this)
                        DexcomStatusNotification.cancel(this)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            } catch (_: Exception) {
                if (picker === result) picker = null
                if (permission === result) permission = null
                result.error("android_notifications", "Operazione Android non disponibile.", null)
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        if (intent.getBooleanExtra("overview", false)) bridge?.invokeMethod("openOverview", null)
    }

    private fun requestNotificationAccess(result: MethodChannel.Result) {
        if (getSystemService(NotificationManager::class.java).areNotificationsEnabled()) {
            result.success(true)
            return
        }
        if (Build.VERSION.SDK_INT >= 33 &&
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
            if (permission != null) {
                result.error("permission_pending", null, null)
                return
            }
            val prompts = getPreferences(MODE_PRIVATE)
            if (prompts.getBoolean("notificationsRequested", false) &&
                !shouldShowRequestPermissionRationale(Manifest.permission.POST_NOTIFICATIONS)) {
                openNotificationSettings()
                result.success(false)
            } else {
                prompts.edit().putBoolean("notificationsRequested", true).apply()
                permission = result
                requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 701)
            }
        } else {
            openNotificationSettings()
            result.success(false)
        }
    }

    private fun openNotificationSettings() {
        val intent = if (Build.VERSION.SDK_INT >= 26) {
            Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
        } else Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName"))
        startActivity(intent)
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == 701) {
            permission?.success(getSystemService(NotificationManager::class.java).areNotificationsEnabled())
            permission = null
        }
    }

    @Suppress("DEPRECATION")
    private fun vibratePreview() {
        val vibrator = if (Build.VERSION.SDK_INT >= 31) {
            getSystemService(VibratorManager::class.java).defaultVibrator
        } else getSystemService(Vibrator::class.java)
        check(vibrator.hasVibrator())
        val pattern = MonitorAlert.vibration
        if (Build.VERSION.SDK_INT >= 26) {
            val effect = VibrationEffect.createWaveform(pattern, -1)
            if (Build.VERSION.SDK_INT >= 33) {
                vibrator.vibrate(effect, VibrationAttributes.createForUsage(VibrationAttributes.USAGE_TOUCH))
            } else {
                vibrator.vibrate(effect)
            }
        } else {
            vibrator.vibrate(pattern, -1)
        }
    }

    @Suppress("DEPRECATION")
    private fun pickSound(result: MethodChannel.Result) {
        if (picker != null) {
            result.error("picker_pending", null, null)
            return
        }
        picker = result
        startActivityForResult(Intent(Intent.ACTION_OPEN_DOCUMENT)
            .setType("audio/*")
            .addCategory(Intent.CATEGORY_OPENABLE)
            .putExtra(Intent.EXTRA_LOCAL_ONLY, true)
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION), 702)
    }

    @Deprecated("FlutterActivity compatibility callback")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != 702) return
        val reply = picker ?: return
        picker = null
        val uri = data?.data
        if (resultCode != RESULT_OK || uri == null) {
            reply.success(null)
            return
        }
        try {
            contentResolver.takePersistableUriPermission(uri, Intent.FLAG_GRANT_READ_URI_PERMISSION)
            val name = contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
                ?.use { if (it.moveToFirst()) it.getString(0) else null } ?: "File audio"
            reply.success(mapOf("uri" to uri.toString(), "name" to name))
        } catch (_: Exception) {
            reply.error("file_unavailable", null, null)
        }
    }

    private fun playPreview(uri: Uri, volume: Float) {
        stopPreview()
        val player = MediaPlayer()
        preview = player
        try {
            player.setAudioAttributes(AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_NOTIFICATION_EVENT).build())
            player.setDataSource(this, uri)
            player.setVolume(volume, volume)
            player.setOnPreparedListener { it.start() }
            player.setOnCompletionListener { stopPreview() }
            player.setOnErrorListener { _, _, _ ->
                stopPreview()
                true
            }
            player.prepareAsync()
        } catch (error: Exception) {
            stopPreview()
            throw error
        }
    }

    private fun stopPreview() {
        preview?.release()
        preview = null
    }

    override fun onDestroy() {
        stopPreview()
        super.onDestroy()
    }
}
