package com.ahmed.habit_tracker

import android.appwidget.AppWidgetManager
import android.content.Context
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetProvider

class HabitWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray, widgetData: android.content.SharedPreferences) {
        for (id in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.habit_widget)
            views.setTextViewText(R.id.widget_body, widgetData.getString("summary", "افتح التطبيق وعلّم على عاداتك"))
            appWidgetManager.updateAppWidget(id, views)
        }
    }
}
