package com.ahmed.habit_tracker

import android.appwidget.AppWidgetManager
import android.content.Context
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetProvider
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

class HabitWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray, widgetData: android.content.SharedPreferences) {
        val today = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())
        // Never show yesterday's progress as if it were today's: if the app
        // has not been opened yet today, say so instead of a stale count.
        val body = if (widgetData.getString("summary_date", null) == today) {
            widgetData.getString("summary", "افتح التطبيق وعلّم على عاداتك")
        } else {
            "يوم جديد 🌅 افتح التطبيق وابدأ عاداتك"
        }
        for (id in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.habit_widget)
            views.setTextViewText(R.id.widget_body, body)
            views.setOnClickPendingIntent(R.id.widget_root, openAppIntent(context))
            appWidgetManager.updateAppWidget(id, views)
        }
    }
}
