package com.ahmed.habit_tracker

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetProvider
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

private fun isToday(data: SharedPreferences): Boolean {
    val today = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())
    return data.getString("summary_date", null) == today
}

class SmallHabitWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(context: Context, mgr: AppWidgetManager, ids: IntArray, data: SharedPreferences) {
        for (id in ids) {
            val v = RemoteViews(context.packageName, R.layout.small_habit_widget)
            if (isToday(data)) {
                v.setTextViewText(R.id.widget_habit, data.getString("small_habit", "🌱 عاداتي"))
                v.setTextViewText(R.id.widget_habit_sub, data.getString("small_habit_sub", ""))
            } else {
                v.setTextViewText(R.id.widget_habit, "يوم جديد 🌅")
                v.setTextViewText(R.id.widget_habit_sub, "افتح التطبيق وابدأ")
            }
            mgr.updateAppWidget(id, v)
        }
    }
}

class ProgressWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(context: Context, mgr: AppWidgetManager, ids: IntArray, data: SharedPreferences) {
        for (id in ids) {
            val v = RemoteViews(context.packageName, R.layout.progress_widget)
            if (isToday(data)) {
                v.setTextViewText(R.id.widget_progress, data.getString("progress_text", "0/0"))
                v.setProgressBar(R.id.widget_bar, 100, data.getInt("progress_pct", 0), false)
            } else {
                v.setTextViewText(R.id.widget_progress, "يوم جديد 🌅")
                v.setProgressBar(R.id.widget_bar, 100, 0, false)
            }
            mgr.updateAppWidget(id, v)
        }
    }
}

class StreaksWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(context: Context, mgr: AppWidgetManager, ids: IntArray, data: SharedPreferences) {
        for (id in ids) {
            val v = RemoteViews(context.packageName, R.layout.streaks_widget)
            v.setTextViewText(R.id.widget_streaks,
                if (isToday(data)) data.getString("streaks", "لسه مفيش سلاسل")
                else "يوم جديد 🌅\nافتح التطبيق")
            mgr.updateAppWidget(id, v)
        }
    }
}
