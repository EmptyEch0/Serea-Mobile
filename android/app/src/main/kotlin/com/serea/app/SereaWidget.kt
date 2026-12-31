package com.serea.app

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.widget.RemoteViews
import org.json.JSONObject

/** Home-screen widget: today's date, scan, add, and the latest documents. */
class SereaWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) =
        ids.forEach { render(context, manager, it) }

    override fun onAppWidgetOptionsChanged(
        context: Context, manager: AppWidgetManager, id: Int, options: Bundle
    ) = render(context, manager, id)

    companion object {
        const val EXTRA_ACTION = "widget_action"
        private const val MAX_ROWS = 8

        private fun prefs(context: Context) =
            context.getSharedPreferences("home_widget", Context.MODE_PRIVATE)

        /** [json] is {"locked": bool, "docs": [{"id", "name"}]}, from Dart. */
        fun save(context: Context, json: String) {
            prefs(context).edit().putString("data", json).apply()
            val manager = AppWidgetManager.getInstance(context)
            manager.getAppWidgetIds(ComponentName(context, SereaWidget::class.java))
                .forEach { render(context, manager, it) }
        }

        private fun tap(context: Context, code: Int, action: String) = PendingIntent.getActivity(
            context, code,
            Intent(context, MainActivity::class.java)
                .setAction("com.serea.app.WIDGET")
                .putExtra(EXTRA_ACTION, action)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)

        private fun render(context: Context, manager: AppWidgetManager, id: Int) {
            val data = JSONObject(prefs(context).getString("data", null) ?: "{}")
            val docs = data.optJSONArray("docs")
            // Only as many rows as fit, so none is cut in half.
            val height = manager.getAppWidgetOptions(id)
                .getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT).takeIf { it > 0 } ?: 170
            val rows = ((height - 92) / 24).coerceIn(1, MAX_ROWS)

            val views = RemoteViews(context.packageName, R.layout.serea_widget)
            views.setOnClickPendingIntent(R.id.widget_root, tap(context, 0, "open"))
            views.setOnClickPendingIntent(R.id.widget_open, tap(context, 0, "open"))
            views.setOnClickPendingIntent(R.id.widget_scan, tap(context, 1, "scan"))
            views.setOnClickPendingIntent(R.id.widget_add, tap(context, 2, "add"))
            views.removeAllViews(R.id.widget_list)

            fun addRow(text: String, code: Int, action: String) {
                val row = RemoteViews(context.packageName, R.layout.serea_widget_row)
                row.setTextViewText(R.id.widget_row_text, text)
                row.setOnClickPendingIntent(R.id.widget_row, tap(context, code, action))
                views.addView(R.id.widget_list, row)
            }
            when {
                data.optBoolean("locked") ->
                    addRow(context.getString(R.string.widget_locked), 0, "open")
                docs == null || docs.length() == 0 ->
                    addRow(context.getString(R.string.widget_empty), 2, "add")
                else -> for (i in 0 until minOf(rows, docs.length())) {
                    val doc = docs.getJSONObject(i)
                    addRow(doc.getString("name"), 10 + i, "doc:${doc.getString("id")}")
                }
            }
            manager.updateAppWidget(id, views)
        }
    }
}
