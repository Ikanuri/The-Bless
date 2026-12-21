package com.thebless.app

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.view.View
import android.widget.RemoteViews
import org.json.JSONObject

/**
 * Widget layar utama: daftar acara terdekat. Datanya ditulis aplikasi Flutter
 * (SharedPreferences, kunci "flutter.widget_agenda") setelah tiap sinkronisasi;
 * widget hanya menampilkan dan menyaring yang sudah berakhir.
 */
class AgendaWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, appWidgetIds: IntArray) {
        for (id in appWidgetIds) manager.updateAppWidget(id, build(context))
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        if (intent.action == REFRESH_ACTION) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(ComponentName(context, AgendaWidgetProvider::class.java))
            onUpdate(context, manager, ids)
        }
    }

    private fun build(context: Context): RemoteViews {
        val views = RemoteViews(context.packageName, R.layout.widget_agenda)
        val titles = intArrayOf(R.id.title1, R.id.title2, R.id.title3, R.id.title4, R.id.title5, R.id.title6)
        val whens = intArrayOf(R.id.when1, R.id.when2, R.id.when3, R.id.when4, R.id.when5, R.id.when6)
        val rows = intArrayOf(R.id.row1, R.id.row2, R.id.row3, R.id.row4, R.id.row5, R.id.row6)

        val now = System.currentTimeMillis()
        var shown = 0
        try {
            val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            val json = prefs.getString("flutter.widget_agenda", null)
            if (json != null) {
                val items = JSONObject(json).getJSONArray("items")
                for (i in 0 until items.length()) {
                    if (shown >= rows.size) break
                    val item = items.getJSONObject(i)
                    if (item.optLong("endMs", 0L) <= now) continue
                    views.setTextViewText(titles[shown], item.optString("title"))
                    views.setTextViewText(whens[shown], item.optString("when"))
                    views.setViewVisibility(rows[shown], View.VISIBLE)
                    shown++
                }
            }
        } catch (_: Exception) {
            // Data rusak: tampilkan kosong, jangan membuat widget error.
        }
        for (i in shown until rows.size) views.setViewVisibility(rows[i], View.GONE)
        views.setViewVisibility(R.id.widget_empty, if (shown == 0) View.VISIBLE else View.GONE)

        val open = PendingIntent.getActivity(
            context, 0, Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        views.setOnClickPendingIntent(R.id.widget_root, open)
        return views
    }

    companion object {
        const val REFRESH_ACTION = "com.thebless.app.REFRESH_WIDGET"
    }
}
