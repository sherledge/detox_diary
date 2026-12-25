package com.poctafio.detoxdiary

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews
import java.util.TimeZone

/** The home screen widget: today's balance, and nothing private. */
class BalanceWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) = draw(context, manager, ids)

    companion object {
        private fun prefs(c: Context) = c.getSharedPreferences("widget", Context.MODE_PRIVATE)

        fun save(c: Context, day: Int, score: Int, word: String) {
            prefs(c).edit().putInt("day", day).putInt("score", score).putString("word", word).apply()
            val manager = AppWidgetManager.getInstance(c) ?: return
            draw(c, manager, manager.getAppWidgetIds(ComponentName(c, BalanceWidget::class.java)))
        }

        private fun today(): Int {
            val now = System.currentTimeMillis()
            return Math.floorDiv(now + TimeZone.getDefault().getOffset(now), 86_400_000L).toInt()
        }

        private fun draw(c: Context, manager: AppWidgetManager, ids: IntArray) {
            val p = prefs(c)
            val fresh = p.getInt("day", 0) == today()
            val views = RemoteViews(c.packageName, R.layout.balance_widget).apply {
                setTextViewText(R.id.score, if (fresh) p.getInt("score", 50).toString() else "–")
                setTextViewText(R.id.word, if (fresh) p.getString("word", "") else "A new day")
                setOnClickPendingIntent(
                    R.id.root,
                    PendingIntent.getActivity(c, 0, Intent(c, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE),
                )
            }
            manager.updateAppWidget(ids, views)
        }
    }
}
