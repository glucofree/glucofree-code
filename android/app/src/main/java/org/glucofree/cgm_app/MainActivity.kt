package org.glucofree.cgm_app

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.media.RingtoneManager
import android.media.SoundPool
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.provider.Settings
import java.util.Date
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import java.io.File
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

  private lateinit var channel: MethodChannel
  private lateinit var soundPool: SoundPool
  private var soundIds = mutableMapOf<String, Int>()
  private var notificationManager: NotificationManagerCompat? = null
  private var notificationPermissionResult: MethodChannel.Result? = null
  private var widgetChannel: MethodChannel? = null

  companion object {
    const val CHANNEL_ID = "org.glucofree.cgm_app.notifications"
    const val CHANNEL_ID_ALERTS = "org.glucofree.cgm_app.alerts"
    const val REQUEST_NOTIFICATION_PERMISSION = 1001
  }

  override fun onCreate(savedInstanceState: Bundle?) {
    captureWidgetRoute(intent)
    super.onCreate(savedInstanceState)
  }

  override fun onNewIntent(intent: Intent) {
    super.onNewIntent(intent)
    setIntent(intent)
    captureWidgetRoute(intent)
    if (intent.data?.scheme == "glucofree") {
      widgetChannel?.invokeMethod("openRoute", intent.data?.host ?: "overview")
    }
  }

  private fun captureWidgetRoute(intent: Intent?) {
    if (intent?.data?.scheme == "glucofree") {
      getSharedPreferences("glucofree_widgets", Context.MODE_PRIVATE).edit()
        .putString("pendingRoute", intent.data?.host ?: "overview").apply()
    }
  }

  override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
    super.configureFlutterEngine(flutterEngine)
    widgetChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "org.glucofree.cgm_app/widgets")
    widgetChannel?.setMethodCallHandler { call, result ->
        when (call.method) {
          "saveSnapshot" -> {
            val snapshot = call.arguments as? Map<*, *>
            if (snapshot == null) result.error("invalid_snapshot", null, null)
            else {
              getSharedPreferences("glucofree_widgets", Context.MODE_PRIVATE).edit()
                .putString("snapshot", org.json.JSONObject(snapshot).toString()).apply()
              GlucoFreeWidgetProvider.refreshAll(this)
              result.success(null)
            }
          }
          "takeRoute" -> {
            val prefs = getSharedPreferences("glucofree_widgets", Context.MODE_PRIVATE)
            val route = prefs.getString("pendingRoute", null)
            prefs.edit().remove("pendingRoute").apply()
            result.success(route)
          }
          else -> result.notImplemented()
        }
      }
    MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "org.glucofree.cgm_app/label_ocr")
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
    channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "org.glucofree.cgm_app/notifications")
    channel.setMethodCallHandler { call, result ->
      when (call.method) {
        "vibrate" -> {
          vibrateNow()
          result.success(null)
        }
        "openVibrationChannel" -> {
          openVibrationSettings()
          result.success(null)
        }
        "openAlarmVolume" -> {
          openAlarmVolumeSettings()
          result.success(null)
        }
        "stopPreview" -> {
          stopSound()
          result.success(null)
        }
        "previewFile" -> {
          val args = call.arguments as? Map<*, *>
          val uri = args?.get("uri") as? String
          val volume = args?.get("volume") as? Double ?: 1.0
          previewSound(uri, volume.toFloat())
          result.success(null)
        }
        "pickSound" -> {
          result.success(null)
        }
        "requestPermission" -> {
          requestNotificationPermission(result)
        }
        "takeOverview" -> {
          result.success(false)
        }
        "notify" -> {
          val posted = MonitorAlert.post(this, call)
          if (call.argument<Boolean>("vibrationTest") == true && !posted) {
            result.error("channel_vibration_disabled", "Android ha disattivato la vibrazione del canale di prova.", null)
          } else {
            result.success(null)
          }
        }
        "status" -> {
          val args = call.arguments as? Map<*, *>
          updateSensorStatus(args)
          result.success(null)
        }
        "cloudStatus" -> {
          val args = call.arguments as? Map<*, *>
          result.success(updateCloudStatus(args))
        }
        "stopStatus" -> {
          stopSensorStatus()
          result.success(null)
        }
        "stopCloudStatus" -> {
          stopCloudStatus()
          result.success(null)
        }
        else -> result.notImplemented()
      }
    }
    createNotificationChannels()
    notificationManager = NotificationManagerCompat.from(this)
    initSoundPool()
  }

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

  private fun initSoundPool() {
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP) {
      val attributes = AudioAttributes.Builder()
        .setUsage(AudioAttributes.USAGE_NOTIFICATION)
        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
        .build()
      soundPool = SoundPool.Builder().setMaxStreams(5).setAudioAttributes(attributes).build()
    } else {
      soundPool = SoundPool(5, android.media.AudioManager.STREAM_NOTIFICATION, 0)
    }
    loadSound("bell", R.raw.monitor_bell)
    loadSound("doublePulse", R.raw.monitor_double_pulse)
    loadSound("chime", R.raw.monitor_chime)
    loadSound("urgent", R.raw.monitor_urgent)
  }

  private fun loadSound(name: String, resId: Int) {
    val id = soundPool.load(this, resId, 1)
    soundIds[name] = id
  }

  private fun vibrateNow() {
    val vibrator = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
      getSystemService(VibratorManager::class.java).defaultVibrator
    } else {
      @Suppress("DEPRECATION")
      getSystemService(Context.VIBRATOR_SERVICE) as Vibrator
    }
    if (!vibrator.hasVibrator()) return
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
      vibrator.vibrate(VibrationEffect.createOneShot(500, VibrationEffect.DEFAULT_AMPLITUDE))
    } else {
      vibrator.vibrate(500)
    }
  }

  private fun openVibrationSettings() {
    val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
      Intent(Settings.ACTION_CHANNEL_NOTIFICATION_SETTINGS)
        .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
        .putExtra(Settings.EXTRA_CHANNEL_ID, MonitorAlert.vibrationTestChannel(this))
    } else {
      Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName"))
    }
    if (packageManager.resolveActivity(intent, PackageManager.MATCH_DEFAULT_ONLY) != null) {
      startActivity(intent)
    }
  }

  private fun openAlarmVolumeSettings() {
    val intent = Intent(Settings.ACTION_SOUND_SETTINGS)
    if (packageManager.resolveActivity(intent, PackageManager.MATCH_DEFAULT_ONLY) != null) {
      startActivity(intent)
    }
  }

  private var previewPlayer: android.media.MediaPlayer? = null

  private fun previewSound(uriString: String?, volume: Float) {
    stopSound()
    if (uriString != null) {
      val uri = Uri.parse(uriString)
      previewPlayer = android.media.MediaPlayer().apply {
        setDataSource(this@MainActivity, uri)
        val attr = AudioAttributes.Builder()
          .setUsage(AudioAttributes.USAGE_NOTIFICATION)
          .build()
        setAudioAttributes(attr)
        setVolume(volume, volume)
        prepareAsync()
        setOnPreparedListener { it.start() }
        setOnErrorListener { _, _, _ -> false }
      }
    }
  }

  private fun stopSound() {
    soundPool.autoPause()
    previewPlayer?.stop()
    previewPlayer?.release()
    previewPlayer = null
  }

  private fun requestNotificationPermission(result: MethodChannel.Result) {
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
      if (ContextCompat.checkSelfPermission(this, android.Manifest.permission.POST_NOTIFICATIONS) ==
          PackageManager.PERMISSION_GRANTED) {
        result.success(true)
        return
      }
      notificationPermissionResult = result
      requestPermissions(
        arrayOf(android.Manifest.permission.POST_NOTIFICATIONS),
        REQUEST_NOTIFICATION_PERMISSION,
      )
      return
    }
    result.success(true)
  }

  override fun onRequestPermissionsResult(
    requestCode: Int,
    permissions: Array<out String>,
    grantResults: IntArray,
  ) {
    super.onRequestPermissionsResult(requestCode, permissions, grantResults)
    if (requestCode != REQUEST_NOTIFICATION_PERMISSION) return
    val result = notificationPermissionResult ?: return
    notificationPermissionResult = null
    result.success(grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED)
  }

  private fun createNotificationChannels() {
    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
    val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
    manager.cancel(942)

    val defaultChannel = NotificationChannel(
      CHANNEL_ID,
      "Notifiche GlucoFree",
      NotificationManager.IMPORTANCE_DEFAULT
    ).apply {
      description = "Notifiche di stato e aggiornamenti"
      enableLights(true)
      enableVibration(true)
      lockscreenVisibility = NotificationCompat.VISIBILITY_PRIVATE
    }
    manager.createNotificationChannel(defaultChannel)

    val alertChannel = NotificationChannel(
      CHANNEL_ID_ALERTS,
      "Allerte glucosio",
      NotificationManager.IMPORTANCE_HIGH
    ).apply {
      description = "Allerte ipoglicemia/iperglicemia e perdita segnale"
      enableLights(true)
      enableVibration(true)
      lockscreenVisibility = NotificationCompat.VISIBILITY_PUBLIC
    }
    manager.createNotificationChannel(alertChannel)
  }

  private fun showAlertNotification(args: Map<*, *>?) {
    if (notificationManager == null) return
    val type = args?.get("type") as? String ?: "alert"
    val title = args?.get("title") as? String ?: "GlucoFree"
    val body = args?.get("body") as? String ?: ""
    val tone = args?.get("tone") as? String
    val vibrate = args?.get("vibrate") as? Boolean ?: true

    if (vibrate) vibrateNow()
    playTone(tone)

    val intent = Intent(this, MainActivity::class.java).apply {
      flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
    }
    val pendingIntent = PendingIntent.getActivity(this, 0, intent, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)

    val builder = NotificationCompat.Builder(this, CHANNEL_ID_ALERTS)
      .setSmallIcon(R.drawable.ic_monitor_status)
      .setContentTitle(title)
      .setContentText(body)
      .setPriority(NotificationCompat.PRIORITY_HIGH)
      .setCategory(NotificationCompat.CATEGORY_ALARM)
      .setAutoCancel(true)
      .setContentIntent(pendingIntent)
      .setOnlyAlertOnce(true)
      .setWhen(System.currentTimeMillis())

    notificationManager!!.notify(type.hashCode(), builder.build())
  }

  private fun playTone(tone: String?) {
    if (tone == null || tone == "local") return
    val soundId = soundIds[tone]
    if (soundId != null) {
      soundPool.play(soundId, 1.0f, 1.0f, 1, 0, 1f)
    } else {
      // Suono di sistema di default
      val ringtone = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
      if (ringtone != null) {
        try {
          val attr = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_NOTIFICATION)
            .build()
          val player = android.media.MediaPlayer.create(this, ringtone)
          player.setAudioAttributes(attr)
          player.start()
        } catch (e: Exception) {
          // Ignora errori di riproduzione
        }
      }
    }
  }

  private fun updateSensorStatus(args: Map<*, *>?) {
    if (args == null || !notificationsAllowed()) return
    val intent = Intent(this, SensorStatusService::class.java)
      .putExtra("status", args["status"] as? String ?: "In attesa del sensore")
      .putExtra("reading", args["reading"] as? String)
      .putExtra("unit", args["unit"] as? String)
      .putExtra("time", (args["time"] as? Number)?.toLong() ?: 0L)
    val points = (args["points"] as? List<*>)?.mapNotNull { item ->
      (item as? List<*>)?.takeIf { it.size >= 2 }?.let { pair ->
        val time = (pair[0] as? Number)?.toFloat()
        val value = (pair[1] as? Number)?.toFloat()
        if (time != null && value != null) floatArrayOf(time, value) else null
      }
    }?.flatMap { it.toList() }?.toFloatArray() ?: floatArrayOf()
    intent.putExtra("points", points)
    SensorStatusService.requested = true
    val running = SensorStatusService.current
    if (running != null) running.update(intent)
    else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) startForegroundService(intent)
    else startService(intent)
  }

  private fun stopSensorStatus() {
    SensorStatusService.requested = false
    stopService(Intent(this, SensorStatusService::class.java))
  }

  private fun notificationsAllowed(): Boolean {
    if (notificationManager?.areNotificationsEnabled() != true) return false
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
      ContextCompat.checkSelfPermission(this, android.Manifest.permission.POST_NOTIFICATIONS) !=
      PackageManager.PERMISSION_GRANTED) return false
    return true
  }

  private fun updateCloudStatus(args: Map<*, *>?): Boolean {
    if (args == null || !notificationsAllowed()) return false
    val points = (args["points"] as? List<*>)?.mapNotNull { item ->
      (item as? List<*>)?.takeIf { it.size >= 2 }?.let { pair ->
        (pair[0] as? Number)?.toFloat()?.let { time ->
          (pair[1] as? Number)?.toFloat()?.let { value -> floatArrayOf(time, value) }
        }
      }
    }?.flatMap { it.toList() }?.toFloatArray() ?: floatArrayOf()
    val origin = args["origin"] as? String ?: return false
    val unit = args["unit"] as? String ?: return false
    val posted = DexcomStatusNotification.post(
      this,
      args["sandbox"] as? Boolean == true,
      args["reading"] as? String,
      (args["time"] as? Number)?.toLong()?.let(::Date),
      points,
      unit == "mmolL",
      (args["checkedAt"] as? Number)?.toLong()?.let(::Date),
    )
    if (posted) {
      DexcomHistoryJob.schedule(this, origin, unit)
      DexcomHistoryService.start(this)
    } else {
      DexcomHistoryJob.cancel(this)
    }
    return posted
  }

  private fun stopCloudStatus() {
    DexcomHistoryJob.cancel(this)
    DexcomStatusNotification.cancel(this)
  }
}
