// SPDX-License-Identifier: GPL-3.0-only

package org.glucofree.cgm_app

import android.content.Context
import android.net.Network
import android.os.PersistableBundle
import com.it_nomads.fluttersecurestorage.FlutterSecureStorage
import com.it_nomads.fluttersecurestorage.FlutterSecureStorageConfig
import com.it_nomads.fluttersecurestorage.SecurePreferencesCallback
import java.net.HttpURLConnection
import java.net.URI
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone
import java.util.concurrent.CompletableFuture
import java.util.concurrent.TimeUnit
import org.json.JSONObject

internal object DexcomHistoryFetcher {
    private val SESSION = Regex("[A-Za-z0-9_-]{43}")

    sealed interface Result
    data object Expired : Result
    data class History(
        val sandbox: Boolean, val reading: String?, val recordedAt: Date?, val points: FloatArray,
        val mmol: Boolean, val checkedAt: Date,
    ) : Result

    fun refresh(context: Context, settings: PersistableBundle, network: Network?): Result? {
        val origin = settings.getString("origin") ?: return Expired
        val session = readSession(context, origin) ?: return Expired
        val endpoint = URI(origin).resolve("/api/cgm/readings").toURL()
        val connection = (network?.openConnection(endpoint) ?: endpoint.openConnection()) as HttpURLConnection
        try {
            connection.instanceFollowRedirects = false
            connection.connectTimeout = 10_000
            connection.readTimeout = 15_000
            connection.setRequestProperty("Accept", "application/json")
            connection.setRequestProperty("Authorization", "Bearer $session")
            return when (connection.responseCode) {
                200 -> connection.inputStream.bufferedReader().use { stream ->
                    toHistory(JSONObject(stream.readText()), settings.getString("unit") == "mmolL")
                }
                401 -> {
                    val error = connection.errorStream?.bufferedReader()?.use { stream ->
                        JSONObject(stream.readText()).optString("error")
                    }
                    if (error == "not_connected" || error == "authorization_expired") Expired else null
                }
                else -> null
            }
        } finally {
            connection.disconnect()
        }
    }

    private fun readSession(context: Context, origin: String): String? {
        // Match DexcomConnection's key and the pinned Flutter secure storage defaults.
        // Only the HTTPS origin and unit are passed to JobScheduler.
        val storage = FlutterSecureStorage(context.applicationContext)
        val result = CompletableFuture<String?>()
        val config = FlutterSecureStorageConfig(mapOf("migrateOnAlgorithmChange" to false))
        storage.initialize(config, object : SecurePreferencesCallback<Void> {
            override fun onSuccess(unused: Void?) {
                storage.read(storage.addPrefixToKey("dexcom.session.$origin"),
                    object : SecurePreferencesCallback<String> {
                        override fun onSuccess(value: String?) {
                            result.complete(value?.takeIf(SESSION::matches))
                        }
                        override fun onError(error: Exception) {
                            result.completeExceptionally(error)
                        }
                    })
            }
            override fun onError(error: Exception) {
                result.completeExceptionally(error)
            }
        })
        return result.get(8, TimeUnit.SECONDS)
    }

    private fun toHistory(body: JSONObject, mmol: Boolean): History {
        val sandbox = when (body.getString("mode")) {
            "sandbox" -> true
            "eu" -> false
            else -> error("Invalid Dexcom mode")
        }
        val checkedAt = Date()
        val rows = body.getJSONArray("readings")
        val timestamp = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss.SSS'Z'", Locale.ROOT).apply {
            timeZone = TimeZone.getTimeZone("UTC")
            isLenient = false
        }
        val samples = (0 until rows.length()).mapNotNull { index ->
            val row = rows.getJSONObject(index)
            val time = timestamp.parse(row.getString("timestamp"))?.time ?: return@mapNotNull null
            val value = row.getInt("mgDl")
            if (value in 39..401) time to value else null
        }
        val (end, mgDl) = samples.lastOrNull()
            ?: return History(sandbox, null, null, floatArrayOf(), mmol, checkedAt)
        val start = end - 3 * 60 * 60_000L
        val points = samples.filter { it.first in start..end }
            .flatMap { (time, value) -> listOf((time - start).toFloat(), value.toFloat()) }
            .toFloatArray()
        val bound = when (mgDl) {
            39 -> "<" to 40
            401 -> ">" to 400
            else -> "" to mgDl
        }
        val value = if (mmol) String.format(Locale.ITALY, "%.1f mmol/L", bound.second / 18.0182)
            else "${bound.second} mg/dL"
        return History(sandbox, bound.first + value, Date(end), points, mmol, checkedAt)
    }
}
