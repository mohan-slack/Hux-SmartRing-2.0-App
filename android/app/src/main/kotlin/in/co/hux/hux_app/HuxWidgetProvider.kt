package `in`.co.hux.hux_app

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews
import org.json.JSONObject

/**
 * HUX home-screen widget: Charge, today's headline and session.
 * The app writes one JSON snapshot (lib/core/home/home_widget_bridge.dart);
 * this only draws it. Tap opens HUX.
 */
class HuxWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        for (id in ids) manager.updateAppWidget(id, views(context))
    }

    companion object {
        private const val PREFS = "hux_widget"
        private const val KEY = "snapshot"

        /** Saves [json] and redraws every HUX widget. */
        fun save(context: Context, json: String) {
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putString(KEY, json).apply()
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(ComponentName(context, HuxWidgetProvider::class.java))
            for (id in ids) manager.updateAppWidget(id, views(context))
        }

        private fun views(context: Context): RemoteViews {
            val v = RemoteViews(context.packageName, R.layout.hux_widget)
            val raw = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString(KEY, null)
            if (raw != null) {
                try {
                    val j = JSONObject(raw)
                    v.setTextViewText(R.id.hux_widget_charge, j.optString("charge", "—"))
                    val demo = if (j.optBoolean("demo", false)) "Demo · " else ""
                    v.setTextViewText(R.id.hux_widget_headline, demo + j.optString("headline", "Today"))
                    v.setTextViewText(R.id.hux_widget_session, j.optString("session", ""))
                } catch (_: Exception) {
                    // Keep the layout's defaults.
                }
            }
            val open = Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            val pi = PendingIntent.getActivity(
                context, 0, open, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            v.setOnClickPendingIntent(R.id.hux_widget_root, pi)
            return v
        }
    }
}
