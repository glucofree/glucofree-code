// SPDX-License-Identifier: GPL-3.0-only

package org.glucofree.cgm_app

import android.app.Service
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper

/** Keeps the user-visible cloud notification refreshing while Android permits data sync. */
class DexcomHistoryService : Service() {
    private val handler = Handler(Looper.getMainLooper())
    private var destroyed = false
    private var polling = false
    private val poll = Runnable { pollHistory() }

    private fun pollHistory() {
        if (polling) return
        val settings = DexcomHistoryJob.settings(this) ?: run {
            stopSelf()
            return
        }
        polling = true
        Thread {
            val result = runCatching { DexcomHistoryFetcher.refresh(this, settings, null) }.getOrNull()
            handler.post {
                if (destroyed) return@post
                polling = false
                if (DexcomHistoryJob.publish(this, settings, result)) {
                    handler.postDelayed(poll, if (result == null) 60_000L else 5 * 60_000L)
                } else {
                    stopSelf()
                }
            }
        }.start()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val notification = DexcomStatusNotification.currentOrPending(this)
        if (!DexcomHistoryJob.isScheduled(this) || notification == null) {
            stopSelf(startId)
            return START_NOT_STICKY
        }
        try {
            startForeground(DexcomStatusNotification.STATUS_ID, notification)
        } catch (_: IllegalStateException) {
            stopSelf(startId)
            return START_NOT_STICKY
        }
        current = this
        if (!polling) {
            handler.removeCallbacks(poll)
            handler.postDelayed(poll, 5 * 60_000L)
        }
        return START_STICKY
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        if (DexcomHistoryJob.isScheduled(this)) {
            handler.removeCallbacks(poll)
            pollHistory()
        }
        super.onTaskRemoved(rootIntent)
    }

    override fun onTimeout(startId: Int, fgsType: Int) {
        stopForeground(STOP_FOREGROUND_DETACH)
        stopSelf(startId)
    }

    override fun onDestroy() {
        destroyed = true
        handler.removeCallbacksAndMessages(null)
        if (current === this) current = null
        stopForeground(if (keepOnStop) STOP_FOREGROUND_DETACH else STOP_FOREGROUND_REMOVE)
        super.onDestroy()
    }

    private var keepOnStop = true

    companion object {
        private var current: DexcomHistoryService? = null

        fun start(context: Context) {
            if (current != null) return
            val intent = Intent(context, DexcomHistoryService::class.java)
            try {
                if (Build.VERSION.SDK_INT >= 26) context.startForegroundService(intent)
                else context.startService(intent)
            } catch (_: IllegalStateException) {
                // Android may decline a foreground start. The periodic job remains scheduled.
            }
        }

        fun stop(context: Context, keepNotification: Boolean) {
            current?.keepOnStop = keepNotification
            context.stopService(Intent(context, DexcomHistoryService::class.java))
        }
    }
}
