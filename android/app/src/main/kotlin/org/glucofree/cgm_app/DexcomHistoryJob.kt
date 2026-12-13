// SPDX-License-Identifier: GPL-3.0-only

package org.glucofree.cgm_app

import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PersistableBundle
import java.net.URI

class DexcomHistoryJob : JobService() {
    private var active: JobParameters? = null
    private val handler = Handler(Looper.getMainLooper())

    override fun onStartJob(params: JobParameters): Boolean {
        if (active != null) return false
        active = params
        Thread {
            val network = if (Build.VERSION.SDK_INT >= 28) params.network else null
            val result = runCatching {
                DexcomHistoryFetcher.refresh(this, params.extras, network)
            }.getOrNull()
            handler.post {
                if (active !== params) return@post
                active = null
                val stillEnabled = publish(this, params.extras, result)
                // Retry a failed periodic request with backoff, retaining the previous dated data.
                jobFinished(params, stillEnabled && result == null && params.jobId == ID)
            }
        }.start()
        return true
    }

    override fun onStopJob(params: JobParameters): Boolean {
        if (active === params) active = null
        return false // The next scheduled period can still run.
    }

    companion object {
        private const val ID = 942
        private const val MANUAL_ID = 943

        fun schedule(context: Context, origin: String, unit: String) {
            val parsed = URI(origin)
            require(parsed.scheme == "https" && parsed.host != null && parsed.userInfo == null &&
                parsed.rawPath.isEmpty() && parsed.rawQuery == null && parsed.rawFragment == null)
            val scheduler = context.getSystemService(JobScheduler::class.java)
            val previous = scheduler.getPendingJob(ID)
            val current = previous?.extras
            if (previous?.isPersisted == true && current?.getString("origin") == origin &&
                current.getString("unit") == unit) return
            val settings = PersistableBundle().apply {
                putString("origin", origin)
                putString("unit", unit)
            }
            scheduler.cancel(MANUAL_ID)
            val job = jobBuilder(context, ID, settings)
                .setPeriodic(15 * 60_000L)
                .setPersisted(true)
                .setBackoffCriteria(60_000L, JobInfo.BACKOFF_POLICY_EXPONENTIAL)
                .build()
            check(scheduler.schedule(job) == JobScheduler.RESULT_SUCCESS)
        }

        fun settings(context: Context): PersistableBundle? =
            context.getSystemService(JobScheduler::class.java).getPendingJob(ID)?.extras

        fun isScheduled(context: Context): Boolean = settings(context) != null

        fun matches(context: Context, origin: String, unit: String): Boolean {
            val current = context.getSystemService(JobScheduler::class.java).getPendingJob(ID)?.extras
            return current?.getString("origin") == origin && current.getString("unit") == unit
        }

        fun refreshNow(context: Context): Boolean {
            val scheduler = context.getSystemService(JobScheduler::class.java)
            val settings = scheduler.getPendingJob(ID)?.extras ?: return false
            if (scheduler.getPendingJob(MANUAL_ID) != null) return true
            return scheduler.schedule(jobBuilder(context, MANUAL_ID, settings).build()) ==
                JobScheduler.RESULT_SUCCESS
        }

        private fun jobBuilder(context: Context, id: Int, settings: PersistableBundle) =
            JobInfo.Builder(id, ComponentName(context, DexcomHistoryJob::class.java))
                .setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
                .setExtras(settings)

        private fun sameSettings(first: PersistableBundle, second: PersistableBundle) =
            first.getString("origin") == second.getString("origin") &&
                first.getString("unit") == second.getString("unit")

        internal fun publish(
            context: Context,
            previous: PersistableBundle,
            result: DexcomHistoryFetcher.Result?,
        ): Boolean {
            val current = settings(context) ?: return false
            if (!sameSettings(current, previous)) return true
            val keep = when (result) {
                is DexcomHistoryFetcher.History -> {
                    updateWidgetSnapshot(context, result)
                    DexcomStatusNotification.post(
                        context, result.sandbox, result.reading, result.recordedAt,
                        result.points, result.mmol, result.checkedAt,
                    )
                }
                DexcomHistoryFetcher.Expired -> {
                    cancel(context, keepNotification = true)
                    DexcomStatusNotification.accountExpired(context)
                    return false
                }
                null -> DexcomStatusNotification.restoreIfMissing(context)
            }
            if (!keep) {
                cancel(context)
                DexcomStatusNotification.cancel(context)
            }
            return keep
        }

        private fun updateWidgetSnapshot(context: Context, result: DexcomHistoryFetcher.History) {
            if (result.reading == null) return
            val prefs = context.getSharedPreferences("glucofree_widgets", Context.MODE_PRIVATE)
            val snapshot = runCatching { org.json.JSONObject(prefs.getString("snapshot", "{}") ?: "{}") }
                .getOrDefault(org.json.JSONObject())
            val chartValues = org.json.JSONArray()
            val sampleCount = result.points.size / 2
            val stride = maxOf(1, sampleCount / 36)
            for (index in 0 until sampleCount step stride) {
                chartValues.put(result.points[index * 2 + 1].toInt())
            }
            if (sampleCount > 0 && chartValues.length() < 36) {
                val latest = result.points[(sampleCount - 1) * 2 + 1].toInt()
                if (chartValues.length() == 0 || chartValues.optInt(chartValues.length() - 1) != latest) chartValues.put(latest)
            }
            val latestValue = result.points.lastOrNull()?.toInt() ?: 0
            val previousValue = if (sampleCount >= 2) result.points[(sampleCount - 2) * 2 + 1].toInt() else latestValue
            val delta = latestValue - previousValue
            val trend = when {
                delta >= 15 -> "↑ In salita"
                delta >= 5 -> "↗ In salita"
                delta <= -15 -> "↓ In discesa"
                delta <= -5 -> "↘ In discesa"
                else -> "→ Stabile"
            }
            snapshot.put("glucose", result.reading?.removeSuffix(" mmol/L")?.removeSuffix(" mg/dL") ?: "—")
            snapshot.put("unit", if (result.mmol) "mmol/L" else "mg/dL")
            snapshot.put("readingAge", "Lettura ${result.recordedAt?.hours?.toString()?.padStart(2, '0') ?: "--"}:${result.recordedAt?.minutes?.toString()?.padStart(2, '0') ?: "--"} · controllo ${result.checkedAt.hours}:${result.checkedAt.minutes.toString().padStart(2, '0')}")
            snapshot.put("points", chartValues)
            snapshot.put("trend", trend)
            prefs.edit().putString("snapshot", snapshot.toString()).apply()
            GlucoFreeWidgetProvider.refreshAll(context)
        }

        fun cancel(context: Context, keepNotification: Boolean = false) {
            DexcomHistoryService.stop(context, keepNotification)
            val scheduler = context.getSystemService(JobScheduler::class.java)
            scheduler.cancel(MANUAL_ID)
            scheduler.cancel(ID)
        }
    }
}

class DexcomRefreshReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        DexcomHistoryJob.refreshNow(context)
    }
}
