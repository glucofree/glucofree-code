// SPDX-License-Identifier: GPL-3.0-only

package org.glucofree.cgm_app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import android.text.format.DateFormat
import java.util.Date

internal object DexcomStatusNotification {
    private const val CHANNEL_ID = "dexcom.history"
    const val STATUS_ID = 941
    private const val LEGACY_STATUS_ID = 942

    fun existing(context: Context): Notification? {
        val manager = context.getSystemService(NotificationManager::class.java)
        manager.cancel(LEGACY_STATUS_ID)
        return manager.activeNotifications.firstOrNull { it.id == STATUS_ID }?.notification
    }

    fun currentOrPending(context: Context): Notification? {
        val manager = context.getSystemService(NotificationManager::class.java)
        manager.cancel(LEGACY_STATUS_ID)
        if (!manager.areNotificationsEnabled()) return null
        return existing(context) ?: MonitorAlert.builder(context, CHANNEL_ID)
            .setContentTitle("GlucoFree")
            .setContentText("In attesa dello storico Dexcom")
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .build()
    }

    @Suppress("DEPRECATION")
    fun post(
        context: Context,
        sandbox: Boolean,
        reading: String?,
        recordedAt: Date?,
        points: FloatArray,
        mmol: Boolean,
        checkedAt: Date?,
    ): Boolean {
        val manager = context.getSystemService(NotificationManager::class.java)
        manager.cancel(LEGACY_STATUS_ID)
        if (Build.VERSION.SDK_INT >= 26) {
            val channel = NotificationChannel(
                CHANNEL_ID, "Storico Dexcom", NotificationManager.IMPORTANCE_LOW,
            )
            channel.setSound(null, null)
            channel.enableVibration(false)
            channel.setShowBadge(false)
            manager.createNotificationChannel(channel)
            if (manager.getNotificationChannel(CHANNEL_ID).importance == NotificationManager.IMPORTANCE_NONE) {
                return false
            }
        }
        if (!manager.areNotificationsEnabled()) return false

        val source = if (sandbox) "Dexcom Sandbox" else "Dexcom in differita"
        val date = DateFormat.getDateFormat(context)
        val time = DateFormat.getTimeFormat(context)
        val caption = listOfNotNull(
            source,
            recordedAt?.let { "Misurata il ${date.format(it)} alle ${time.format(it)}" },
            checkedAt?.let {
                val checkedDay = date.format(it)
                val label = if (checkedDay == date.format(Date())) time.format(it)
                    else "$checkedDay ${time.format(it)}"
                "Ultimo controllo $label"
            },
        ).joinToString(" · ")
        val title = reading ?: if (checkedAt == null) "In attesa dello storico" else "Nessuna lettura disponibile"
        val refresh = PendingIntent.getBroadcast(
            context, STATUS_ID, Intent(context, DexcomRefreshReceiver::class.java),
            PendingIntent.FLAG_IMMUTABLE,
        )
        val builder = MonitorAlert.builder(context, CHANNEL_ID)
            .setContentTitle(title)
            .setContentText(caption)
            .setOnlyAlertOnce(true)
            .setOngoing(true)
            .setShowWhen(false)
            .addAction(Notification.Action.Builder(null, "Aggiorna", refresh).build())
            .setPublicVersion(MonitorAlert.builder(context, CHANNEL_ID)
                .setContentTitle("GlucoFree").setContentText("Storico Dexcom").build())
        if (Build.VERSION.SDK_INT >= 31) {
            builder.setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE)
        }
        if (Build.VERSION.SDK_INT < 26) builder.setPriority(Notification.PRIORITY_LOW)
        if (reading != null && points.size >= 2) {
            builder.setStyle(Notification.BigPictureStyle()
                .bigPicture(monitorGraph(points, reading, mmol))
                .setBigContentTitle(title).setSummaryText(caption))
        }
        manager.notify(STATUS_ID, builder.build())
        return true
    }

    fun restoreIfMissing(context: Context): Boolean {
        val manager = context.getSystemService(NotificationManager::class.java)
        if (Build.VERSION.SDK_INT >= 26 &&
            manager.getNotificationChannel(CHANNEL_ID)?.importance == NotificationManager.IMPORTANCE_NONE) {
            return false
        }
        if (existing(context) != null) return true
        val pending = currentOrPending(context) ?: return false
        manager.notify(STATUS_ID, pending)
        return true
    }

    fun accountExpired(context: Context) {
        val manager = context.getSystemService(NotificationManager::class.java)
        manager.cancel(LEGACY_STATUS_ID)
        if (!manager.areNotificationsEnabled()) return
        val status = MonitorAlert.builder(context, CHANNEL_ID)
            .setContentTitle("Ricollega Dexcom")
            .setContentText("La sessione è scaduta. Apri GlucoFree per accedere.")
            .setOnlyAlertOnce(true)
            .setShowWhen(false)
            .build()
        manager.notify(STATUS_ID, status)
    }

    fun cancel(context: Context) {
        context.getSystemService(NotificationManager::class.java).apply {
            cancel(STATUS_ID)
            cancel(LEGACY_STATUS_ID)
        }
    }
}
