// SPDX-License-Identifier: GPL-3.0-only

package org.glucofree.cgm_app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.media.AudioAttributes
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.text.format.DateFormat
import io.flutter.plugin.common.MethodCall
import java.security.MessageDigest
import java.util.Date
import java.util.Locale
import kotlin.math.roundToInt

internal object MonitorAlert {
    val vibration = longArrayOf(0, 350, 160, 350, 160, 500)
    private const val VIBRATION_TEST_CHANNEL = "sensor.testVibration.v4"
    val soundAttributes = AudioAttributes.Builder()
        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
        .setUsage(AudioAttributes.USAGE_NOTIFICATION_EVENT)
        .build()

    private val alarmAttributes = AudioAttributes.Builder()
        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
        .setUsage(AudioAttributes.USAGE_ALARM)
        .build()

    fun openOverview(context: Context): PendingIntent {
        val intent = Intent(context, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            .putExtra("overview", true)
        return PendingIntent.getActivity(context, 94, intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    }

    @Suppress("DEPRECATION")
    fun builder(context: Context, channel: String): Notification.Builder =
        (if (Build.VERSION.SDK_INT >= 26) Notification.Builder(context, channel)
        else Notification.Builder(context))
            .setSmallIcon(R.drawable.ic_monitor_status)
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .setContentIntent(openOverview(context))

    @Suppress("DEPRECATION")
    fun post(context: Context, call: MethodCall): Boolean {
        val type = requireNotNull(call.argument<String>("type"))
        val title = requireNotNull(call.argument<String>("title"))
        val body = requireNotNull(call.argument<String>("body"))
        val urgent = type == "urgentLow"
        val simulation = call.argument<Boolean>("simulation") == true
        val vibrationTest = simulation && call.argument<Boolean>("vibrationTest") == true
        val tone = call.argument<String>("tone") ?: if (urgent) "urgent" else null
        val vibrate = urgent || call.argument<Boolean>("vibrate") == true
        val local = call.argument<String>("file")
        val attributes = if (urgent) alarmAttributes else soundAttributes
        val builtin = when (tone) {
            "urgent" -> "monitor_urgent"
            "doublePulse" -> "monitor_double_pulse"
            "chime" -> "monitor_chime"
            else -> if (urgent) "monitor_urgent" else "monitor_bell"
        }
        val sound = if (tone == null) null
            else if (tone == "local" && local != null) {
                val custom = Uri.parse(local)
                if (!urgent || runCatching {
                    context.contentResolver.openAssetFileDescriptor(custom, "r")?.use { true } == true
                }.getOrDefault(false)) custom
                else Uri.parse("android.resource://${context.packageName}/raw/$builtin")
            } else Uri.parse("android.resource://${context.packageName}/raw/$builtin")
        val channelId = if (vibrationTest) VIBRATION_TEST_CHANNEL else channelId(type, sound, vibrate)
        val manager = context.getSystemService(NotificationManager::class.java)
        val importance = when {
            urgent -> NotificationManager.IMPORTANCE_HIGH
            sound != null || vibrate -> NotificationManager.IMPORTANCE_DEFAULT
            else -> NotificationManager.IMPORTANCE_LOW
        }
        if (Build.VERSION.SDK_INT >= 26) {
            val legacy = if (vibrate && !vibrationTest) {
                manager.getNotificationChannel(channelId(type, sound, true, ".v3"))
            } else null
            val existing = manager.getNotificationChannel(channelId)
            if (existing == null && legacy?.importance == NotificationManager.IMPORTANCE_NONE) {
                return false
            }
            val migratedImportance = if (Build.VERSION.SDK_INT >= 29 && legacy?.hasUserSetImportance() == true) {
                legacy.importance
            } else importance
            createAlertChannel(manager, channelId,
                if (vibrationTest) "Prova vibrazione" else title, migratedImportance, sound, attributes, vibrate)
        }
        val notification = builder(context, channelId)
            .setContentTitle(if (vibrationTest) "Prova vibrazione" else if (simulation) "Prova · $title" else title)
            .setContentText(body)
            .setCategory(if (urgent) Notification.CATEGORY_ALARM else Notification.CATEGORY_EVENT)
            .setAutoCancel(true)
        if (Build.VERSION.SDK_INT < 26) {
            notification.setSound(sound, attributes)
            notification.setVibrate(if (vibrate) vibration else null)
            notification.setPriority(when (importance) {
                NotificationManager.IMPORTANCE_HIGH -> Notification.PRIORITY_HIGH
                NotificationManager.IMPORTANCE_LOW -> Notification.PRIORITY_LOW
                else -> Notification.PRIORITY_DEFAULT
            })
        }
        val tag = if (vibrationTest) "test.vibration" else if (simulation) "test.$type" else type
        if (simulation) manager.cancel(tag, 110)
        manager.notify(tag, 110, notification.build())
        if (!vibrationTest || Build.VERSION.SDK_INT < 26) return true
        val channel = manager.getNotificationChannel(channelId)
        return channel?.shouldVibrate() == true && channel.importance >= NotificationManager.IMPORTANCE_DEFAULT
    }

    private fun channelId(type: String, sound: Uri?, vibrate: Boolean, revision: String = ".v4"): String {
        val version = MessageDigest.getInstance("SHA-256")
            .digest("$sound/$vibrate".toByteArray())
            .take(8).joinToString("") { "%02x".format(it) }

        return "sensor.$type${if (vibrate) revision else ""}.$version"
    }

    private fun createAlertChannel(
        manager: NotificationManager,
        id: String,
        title: String,
        importance: Int,
        sound: Uri?,
        attributes: AudioAttributes,
        vibrate: Boolean,
    ) {
        val channel = NotificationChannel(id, title, importance)
        channel.setSound(sound, attributes)
        if (vibrate) channel.vibrationPattern = vibration
        channel.enableVibration(vibrate)
        manager.createNotificationChannel(channel)
    }

    fun vibrationTestChannel(context: Context): String {
        val id = VIBRATION_TEST_CHANNEL
        val manager = context.getSystemService(NotificationManager::class.java)
        createAlertChannel(manager, id, "Prova vibrazione", NotificationManager.IMPORTANCE_DEFAULT,
            null, soundAttributes, true)
        return id
    }
}

class SensorStatusService : Service() {
    private val handler = Handler(Looper.getMainLooper())
    private var status = "In attesa del sensore"
    private var reading: String? = null
    private var readingTime = 0L
    private var mmol = false
    private var points = floatArrayOf()
    private val expire = Runnable { publish() }

    override fun onCreate() {
        super.onCreate()
        current = this
        if (Build.VERSION.SDK_INT >= 26) {
            val channel = NotificationChannel(CHANNEL_ID, "Monitoraggio sensore",
                NotificationManager.IMPORTANCE_LOW)
            channel.setSound(null, null)
            channel.enableVibration(false)
            channel.setShowBadge(false)
            getSystemService(NotificationManager::class.java).createNotificationChannel(channel)
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        try {
            if (intent != null && requested) update(intent)
            else {
                publish()
                stopSelf(startId)
            }
        } catch (_: SecurityException) {
            // Android can revoke BLUETOOTH_CONNECT between sensor updates.
            // A denied connectedDevice FGS permission must not crash the app.
            requested = false
            handler.removeCallbacks(expire)
            stopForeground(STOP_FOREGROUND_REMOVE)
            stopSelf(startId)
            return START_NOT_STICKY
        } catch (_: IllegalStateException) {
            // Android may decline a foreground-service promotion in background.
            requested = false
            handler.removeCallbacks(expire)
            stopForeground(STOP_FOREGROUND_REMOVE)
            stopSelf(startId)
            return START_NOT_STICKY
        }
        return START_NOT_STICKY
    }

    internal fun update(intent: Intent) {
        status = intent.getStringExtra("status") ?: "In attesa del sensore"
        reading = intent.getStringExtra("reading")
        readingTime = intent.getLongExtra("time", 0L)
        mmol = intent.getStringExtra("unit") == "mmolL"
        points = intent.getFloatArrayExtra("points") ?: floatArrayOf()
        handler.removeCallbacks(expire)
        publish()
        val remaining = readingTime + FRESHNESS_MS - System.currentTimeMillis()
        if (reading != null && remaining > 0) handler.postDelayed(expire, remaining)
    }

    @Suppress("DEPRECATION")
    private fun publish() {
        val age = System.currentTimeMillis() - readingTime
        val fresh = reading != null && age in 0 until FRESHNESS_MS
        val title = if (fresh) requireNotNull(reading) else "GlucoFree"
        val caption = if (fresh) {
            "Lettura delle ${DateFormat.getTimeFormat(this).format(Date(readingTime))}"
        } else if (reading != null) "Nessuna lettura corrente" else status
        val builder = MonitorAlert.builder(this, CHANNEL_ID)
            .setContentTitle(title)
            .setContentText(caption)
            .setCategory(Notification.CATEGORY_SERVICE)
            .setOnlyAlertOnce(true)
            .setOngoing(true)
            .setShowWhen(false)
            .setPublicVersion(MonitorAlert.builder(this, CHANNEL_ID)
                .setContentTitle("GlucoFree").setContentText("Monitoraggio sensore").build())
        if (Build.VERSION.SDK_INT >= 31) {
            builder.setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE)
        }
        if (Build.VERSION.SDK_INT < 26) builder.setPriority(Notification.PRIORITY_LOW)
        if (fresh && points.size >= 2) {
            builder.setStyle(Notification.BigPictureStyle().bigPicture(monitorGraph(points, title, mmol))
                .setBigContentTitle(title).setSummaryText(caption))
        }
        startForeground(STATUS_ID, builder.build())
    }

    override fun onDestroy() {
        handler.removeCallbacks(expire)
        if (current === this) current = null
        stopForeground(STOP_FOREGROUND_REMOVE)
        super.onDestroy()
    }

    companion object {
        private const val CHANNEL_ID = "sensor.status"
        private const val STATUS_ID = 941
        private const val FRESHNESS_MS = 180_000L
        internal var requested = false
        internal var current: SensorStatusService? = null
            private set
    }
}

internal fun monitorGraph(points: FloatArray, reading: String, mmol: Boolean): Bitmap {
    val bitmap = Bitmap.createBitmap(800, 430, Bitmap.Config.ARGB_8888)
    val canvas = Canvas(bitmap)
    canvas.drawColor(Color.rgb(24, 27, 32))
    val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.rgb(240, 248, 245)
        textSize = 74f
        typeface = android.graphics.Typeface.create("sans-serif-medium", android.graphics.Typeface.NORMAL)
    }
    canvas.drawText(reading, 28f, 79f, paint)
    var min = 50f
    val max = 400f
    for (i in 1 until points.size step 2) {
        min = minOf(min, points[i])
    }
    val left = 112f
    val right = 770f
    val top = 108f
    val bottom = 364f
    val grid = Color.rgb(83, 95, 105)
    val axis = Color.rgb(228, 236, 241)
    paint.textSize = 34f
    paint.strokeWidth = 1.5f
    paint.textAlign = Paint.Align.RIGHT
    fun y(value: Float) = bottom - (bottom - top) * ((value.coerceAtMost(max) - min) / (max - min))
    for (value in listOf(max, 300f, 200f, 100f, min)) {
        val y = y(value)
        val label = if (mmol) String.format(Locale.ITALY, "%.1f", value / 18.0182)
            else value.roundToInt().toString()
        paint.color = grid
        canvas.drawLine(left, y, right, y, paint)
        paint.color = axis
        canvas.drawText(label, left - 14f, y + 12f, paint)
    }
    for ((index, label) in listOf("−3 h", "−2 h", "−1 h", "Ultima").withIndex()) {
        paint.textAlign = when (index) {
            0 -> Paint.Align.LEFT
            3 -> Paint.Align.RIGHT
            else -> Paint.Align.CENTER
        }
        val at = left + (right - left) * (index / 3f)
        paint.color = grid
        canvas.drawLine(at, top, at, bottom, paint)
        paint.color = axis
        canvas.drawText(label, at, 411f, paint)
    }
    val accent = Color.rgb(120, 229, 191)
    fun x(time: Float) = left + (right - left) * (time / 10_800_000f).coerceIn(0f, 1f)
    val count = points.size / 2
    val latestTime = points[(count - 1) * 2]
    paint.color = accent
    paint.style = Paint.Style.STROKE
    paint.strokeWidth = 5f
    paint.strokeCap = Paint.Cap.ROUND
    paint.strokeJoin = Paint.Join.ROUND
    for (index in 1 until count) {
        val previousTime = points[(index - 1) * 2]
        val time = points[index * 2]
        if (time - previousTime <= 900_000f) {
            canvas.drawLine(
                x(previousTime), y(points[(index - 1) * 2 + 1]),
                x(time), y(points[index * 2 + 1]), paint,
            )
        }
    }
    if (points.size >= 2 && points.size % 2 == 0) {
        val latestX = x(latestTime)
        val latestY = y(points[(count - 1) * 2 + 1])
        paint.color = Color.rgb(24, 27, 32)
        paint.style = Paint.Style.FILL
        canvas.drawCircle(latestX, latestY, 13f, paint)
        paint.color = accent
        paint.style = Paint.Style.STROKE
        paint.strokeWidth = 3f
        canvas.drawCircle(latestX, latestY, 11f, paint)
    }
    return bitmap
}
