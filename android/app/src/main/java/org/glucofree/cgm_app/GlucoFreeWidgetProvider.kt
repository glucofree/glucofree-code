package org.glucofree.cgm_app

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Path
import android.graphics.Typeface
import android.view.Gravity
import android.view.View
import android.widget.RemoteViews
import java.util.Locale
import kotlin.math.ceil
import kotlin.math.floor
import org.json.JSONObject

/** Native Android home widgets. All values are a sanitized snapshot written by Flutter. */
open class GlucoFreeWidgetProvider : AppWidgetProvider() {
  override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
    ids.forEach { id -> render(context, manager, id, javaClass.simpleName) }
  }

  override fun onAppWidgetOptionsChanged(context: Context, manager: AppWidgetManager, id: Int, newOptions: android.os.Bundle) {
    render(context, manager, id, javaClass.simpleName)
  }

  companion object {
    private val providers = listOf(
      GlucoseWidgetProvider::class.java,
      GlucoseTrendWidgetProvider::class.java,
      GlucoseChartWidgetProvider::class.java,
      DiaryWidgetProvider::class.java,
      CarbsWidgetProvider::class.java,
      OverviewWidgetProvider::class.java,
      OverviewChartWidgetProvider::class.java,
    )

    fun refreshAll(context: Context) {
      val manager = AppWidgetManager.getInstance(context)
      providers.forEach { provider ->
        val ids = manager.getAppWidgetIds(ComponentName(context, provider))
        if (ids.isNotEmpty()) provider.getDeclaredConstructor().newInstance().onUpdate(context, manager, ids)
      }
    }

    private fun render(context: Context, manager: AppWidgetManager, id: Int, provider: String) {
      val prefs = context.getSharedPreferences("glucofree_widgets", Context.MODE_PRIVATE)
      val data = runCatching { JSONObject(prefs.getString("snapshot", "{}") ?: "{}") }.getOrDefault(JSONObject())
      val mode = when (provider) {
        "GlucoseWidgetProvider" -> "glucose"
        "GlucoseTrendWidgetProvider" -> "trend"
        "GlucoseChartWidgetProvider" -> "chart"
        "DiaryWidgetProvider" -> "diary"
        "CarbsWidgetProvider" -> "carbs"
        "OverviewWidgetProvider" -> "overview"
        else -> "overview_chart"
      }
      val views = RemoteViews(context.packageName, R.layout.widget_glucofree)
      val accent = data.optInt("widgetAccent", data.optInt("accent", 0xff78e5bf.toInt()))
      val baseBackground = data.optInt("widgetBackground", 0xff171b1b.toInt())
      val opacity = data.optInt("widgetBackgroundOpacity", 100).coerceIn(60, 100)
      val background = Color.argb(
        opacity * 255 / 100,
        Color.red(baseBackground),
        Color.green(baseBackground),
        Color.blue(baseBackground),
      )
      val foreground = foregroundFor(baseBackground)
      views.setInt(R.id.widget_root, "setBackgroundColor", background)
      views.setTextColor(R.id.widget_title, accent)
      views.setTextColor(R.id.widget_value, accent)
      views.setTextColor(R.id.widget_unit, foreground)
      views.setTextColor(R.id.widget_trend, accent)
      views.setTextColor(R.id.widget_detail, foreground)
      views.setTextColor(R.id.widget_summary, foreground)
      views.setTextColor(R.id.widget_action_label, foreground)
      listOf(R.id.widget_label_overview, R.id.widget_label_settings, R.id.widget_label_connections, R.id.widget_label_diary, R.id.widget_label_carbs)
        .forEach { views.setTextColor(it, foreground) }
      val mg = data.optString("glucose", "—")
      val unit = data.optString("unit", "mg/dL")
      val trend = data.optString("trend", "")
      val options = manager.getAppWidgetOptions(id)
      val width = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH)
      val height = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT)
      val title = when (mode) {
        "glucose" -> "Glicemia"
        "trend" -> "Glicemia · tendenza"
        "chart" -> "Glicemia · 3 ore"
        "diary" -> "Diario · oggi"
        "carbs" -> "Carboidrati · oggi"
        else -> "GlucoFree · riepilogo"
      }
      views.setTextViewText(R.id.widget_title, title)
      views.setTextViewText(R.id.widget_unit, unit)
      val diary = mode == "diary"
      val carbs = mode == "carbs"
      val trendModes = mode in listOf("trend", "chart", "overview", "overview_chart")
      views.setViewVisibility(R.id.widget_title, if (carbs) View.GONE else View.VISIBLE)
      if (mode == "chart" || (mode in listOf("trend", "glucose") && height < 70)) views.setViewVisibility(R.id.widget_title, View.GONE)
      views.setViewVisibility(R.id.widget_action_group, if (carbs) View.VISIBLE else View.GONE)
      views.setViewVisibility(R.id.widget_reading_row, if (carbs) View.GONE else View.VISIBLE)
      views.setViewVisibility(R.id.widget_unit, if (diary || carbs || mode == "trend" || width < 92) View.GONE else View.VISIBLE)
      views.setViewVisibility(R.id.widget_trend, if (trendModes) View.VISIBLE else View.GONE)
      views.setTextViewText(R.id.widget_trend, compactTrend(trend))
      views.setInt(R.id.widget_action_icon, "setColorFilter", accent)
      listOf(
        R.id.widget_icon_overview to R.drawable.ic_widget_home,
        R.id.widget_icon_settings to R.drawable.ic_widget_tune,
        R.id.widget_icon_connections to R.drawable.ic_widget_link,
        R.id.widget_icon_diary to R.drawable.ic_widget_diary,
        R.id.widget_icon_carbs to R.drawable.ic_widget_carbs,
      ).forEach { (viewId, drawableId) -> views.setImageViewResource(viewId, drawableId) }
      listOf(R.id.widget_icon_overview, R.id.widget_icon_settings, R.id.widget_icon_connections, R.id.widget_icon_diary, R.id.widget_icon_carbs)
        .forEach { views.setInt(it, "setColorFilter", accent) }
      views.setTextViewText(R.id.widget_action_label, "Calcola\nDa foto")
      views.setTextViewText(R.id.widget_value, when {
        diary -> data.optString("diaryTitle", "Nessun evento oggi")
        carbs -> ""
        else -> mg
      })
      if (diary) views.setTextViewTextSize(R.id.widget_value, android.util.TypedValue.COMPLEX_UNIT_SP, 20f)
      else if (mode == "trend") views.setTextViewTextSize(R.id.widget_value, android.util.TypedValue.COMPLEX_UNIT_SP, 22f)
      else if (mode == "glucose" && height < 70) views.setTextViewTextSize(R.id.widget_value, android.util.TypedValue.COMPLEX_UNIT_SP, 21f)
      else if (width < 92) views.setTextViewTextSize(R.id.widget_value, android.util.TypedValue.COMPLEX_UNIT_SP, 24f)
      else views.setTextViewTextSize(R.id.widget_value, android.util.TypedValue.COMPLEX_UNIT_SP, 31f)
      views.setTextViewText(R.id.widget_detail, when (mode) {
        "diary" -> data.optString("diaryDetail", "Nessun evento registrato")
        "glucose" -> data.optString("readingAge", "In attesa di una lettura")
        else -> ""
      })
      val showDetail = diary || (mode == "glucose" && height >= 76)
      views.setViewVisibility(R.id.widget_detail, if (showDetail) View.VISIBLE else View.GONE)
      val combined = mode == "overview" || mode == "overview_chart"
      val lastEvent = data.optString("diaryTitle", "Nessun evento oggi")
      val hasChart = mode in listOf("chart", "overview_chart") && width >= 150 && height >= 116
      val hasLinks = combined && width >= 155 && height >= 112
      val hasSummary = (combined && width >= 160 && height >= 112) ||
        (diary && height >= 75)
      val summary = when {
        diary -> data.optString("diaryExtra", "Solo evento di oggi")
        carbs -> data.optString("carbsSummary", "Nessun pasto con carboidrati")
        else -> "Diario  ·  $lastEvent\nCarboidrati  ·  ${data.optString("carbs", "0")} g oggi"
      }
      views.setTextViewText(R.id.widget_summary, summary)
      views.setViewVisibility(R.id.widget_chart, if (hasChart) View.VISIBLE else View.GONE)
      views.setViewVisibility(R.id.widget_links, if (hasLinks) View.VISIBLE else View.GONE)
      views.setViewVisibility(R.id.widget_summary, if (!carbs && hasSummary) View.VISIBLE else View.GONE)
      val centerContent = carbs || mode == "trend" || (!combined && !hasChart && !diary && height >= 80)
      views.setInt(R.id.widget_root, "setGravity", if (centerContent) Gravity.CENTER_VERTICAL else Gravity.TOP)
      if (hasChart) views.setImageViewBitmap(R.id.widget_chart, chart(data, accent, background, mode == "overview_chart"))
      val rootIntent = if (carbs) Intent(Intent.ACTION_VIEW, android.net.Uri.parse("glucofree://carbs"), context, MainActivity::class.java)
        else Intent(context, MainActivity::class.java)
      views.setOnClickPendingIntent(R.id.widget_root, android.app.PendingIntent.getActivity(
        context, id, rootIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP),
        android.app.PendingIntent.FLAG_UPDATE_CURRENT or android.app.PendingIntent.FLAG_IMMUTABLE,
      ))
      if (hasLinks) {
        listOf(
          R.id.widget_link_overview to "overview", R.id.widget_link_settings to "settings",
          R.id.widget_link_connections to "connections", R.id.widget_link_diary to "diary",
          R.id.widget_link_carbs to "carbs",
        ).forEach { (viewId, route) ->
          val deepLink = Intent(Intent.ACTION_VIEW, android.net.Uri.parse("glucofree://$route"), context, MainActivity::class.java)
          val link = android.app.PendingIntent.getActivity(context, id * 20 + viewId, deepLink,
            android.app.PendingIntent.FLAG_UPDATE_CURRENT or android.app.PendingIntent.FLAG_IMMUTABLE)
          views.setOnClickPendingIntent(viewId, link)
        }
      }
      manager.updateAppWidget(id, views)
    }

    private fun foregroundFor(background: Int): Int =
      if (Color.luminance(background) > 0.52f) Color.rgb(25, 30, 29) else Color.rgb(230, 236, 234)

    private fun compactTrend(trend: String): String {
      val value = trend.lowercase(Locale.ROOT)
      return when {
        ("forte" in value || "double" in value) && ("salita" in value || "up" in value) -> "⇈ Rapida"
        ("forte" in value || "double" in value) && ("discesa" in value || "down" in value) -> "⇊ Rapida"
        "salita" in value || "up" in value || "↗" in trend || "↑" in trend -> "↑ Salita"
        "discesa" in value || "down" in value || "↘" in trend || "↓" in trend -> "↓ Discesa"
        "stabile" in value || "stable" in value || "→" in trend -> "→ Stabile"
        else -> "—"
      }
    }

    private fun chart(data: JSONObject, color: Int, background: Int, overview: Boolean): Bitmap {
      val width = 960
      val height = if (overview) 560 else 440
      val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
      val canvas = Canvas(bitmap)
      val paint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG)
      val mmol = data.optString("unit").contains("mmol", ignoreCase = true)
      val points = data.optJSONArray("points")
      val count = points?.length() ?: 0
      val readings = (0 until count).map { points!!.optDouble(it, 100.0).toFloat() }
      val minReading = readings.minOrNull() ?: 100f
      val maxReading = readings.maxOrNull() ?: 150f
      val low = (floor((minReading - 25f) / 25f) * 25f).coerceIn(40f, 70f)
      val high = (ceil((maxReading + 25f) / 25f) * 25f).coerceIn(180f, 400f)
      val left = 150f
      val right = width - 24f
      val top = 26f
      val bottom = height - (if (overview) 76f else 48f)
      fun y(value: Float) = bottom - (value.coerceIn(low, high) - low) * (bottom - top) / (high - low)
      paint.color = Color.argb(24, Color.red(color), Color.green(color), Color.blue(color))
      canvas.drawRect(left, y(180f), right, y(70f), paint)
      paint.textAlign = Paint.Align.RIGHT
      paint.typeface = Typeface.create("sans-serif", Typeface.NORMAL)
      paint.textSize = 60f
      for (fraction in listOf(0f, .5f, 1f)) {
        val x = left + (right - left) * fraction
        paint.color = Color.argb(42, 172, 190, 182)
        paint.strokeWidth = 2f
        canvas.drawLine(x, top, x, bottom, paint)
      }
      val axisTicks = listOf(high, 250f, 200f, 180f, 150f, 100f, 70f, low)
        .filter { it in low..high }
        .distinct()
        .sortedDescending()
      for (value in axisTicks) {
        val at = y(value)
        paint.color = if (value == 180f || value == 70f) Color.argb(110, Color.red(color), Color.green(color), Color.blue(color)) else Color.argb(78, 172, 190, 182)
        paint.strokeWidth = if (value == 180f || value == 70f) 3f else 2f
        canvas.drawLine(left, at, right, at, paint)
        paint.color = Color.argb(220, 202, 213, 207)
        val label = if (mmol) String.format(Locale.ITALY, "%.1f", value / 18.0182f) else value.toInt().toString()
        canvas.drawText(label, left - 12f, at + 10f, paint)
      }
      paint.textAlign = Paint.Align.LEFT
      paint.textSize = 52f
      paint.typeface = Typeface.create("sans-serif-medium", Typeface.NORMAL)
      val tickY = height - 14f
      val timeTicks = listOf("−3 h", "−1,5 h", "Ora")
      timeTicks.forEachIndexed { index, label ->
        val x = left + (right - left) * (index / 2f)
        paint.color = Color.argb(215, 202, 213, 207)
        paint.textAlign = when (index) { 0 -> Paint.Align.LEFT; 2 -> Paint.Align.RIGHT; else -> Paint.Align.CENTER }
        canvas.drawText(label, x, tickY, paint)
      }
      val line = Path()
      val fill = Path()
      if (count > 0) {
        for (i in 0 until count) {
          val x = left + i * (right - left) / (count - 1).coerceAtLeast(1)
          val py = y(readings[i])
          if (i == 0) { line.moveTo(x, py); fill.moveTo(x, bottom); fill.lineTo(x, py) }
          else { line.lineTo(x, py); fill.lineTo(x, py) }
        }
        val lastX = left + (count - 1) * (right - left) / (count - 1).coerceAtLeast(1)
        fill.lineTo(lastX, bottom); fill.close()
        paint.color = Color.argb(28, Color.red(color), Color.green(color), Color.blue(color)); paint.style = Paint.Style.FILL
        canvas.drawPath(fill, paint)
        paint.color = color; paint.strokeWidth = 8f; paint.style = Paint.Style.STROKE
        paint.strokeCap = Paint.Cap.ROUND; paint.strokeJoin = Paint.Join.ROUND
        canvas.drawPath(line, paint)
        val lastY = y(readings.last())
        paint.style = Paint.Style.FILL; canvas.drawCircle(right, lastY, 15f, paint)
        paint.color = background; canvas.drawCircle(right, lastY, 6f, paint)
      }
      return bitmap
    }
  }
}

class GlucoseWidgetProvider : GlucoFreeWidgetProvider()
class GlucoseTrendWidgetProvider : GlucoFreeWidgetProvider()
class GlucoseChartWidgetProvider : GlucoFreeWidgetProvider()
class DiaryWidgetProvider : GlucoFreeWidgetProvider()
class CarbsWidgetProvider : GlucoFreeWidgetProvider()
class OverviewWidgetProvider : GlucoFreeWidgetProvider()
class OverviewChartWidgetProvider : GlucoFreeWidgetProvider()
