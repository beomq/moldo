package com.beomseok.moldo

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.graphics.BitmapFactory
import android.net.Uri
import android.os.Bundle
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetProvider
import org.json.JSONArray
import java.time.Instant
import java.time.LocalDate

internal enum class CharacterMood { NORMAL, WAITING, SLEEPY, ASLEEP, HAPPY }

internal object HomeWidgetMoodResolver {
    private const val HOUR_MS = 3_600_000L
    private const val DAY_MS = 24 * HOUR_MS

    fun resolve(nowMs: Long, lastForegroundMs: Long?, happyUntilMs: Long?): CharacterMood {
        if (happyUntilMs != null && nowMs < happyUntilMs) return CharacterMood.HAPPY
        if (lastForegroundMs == null || nowMs < lastForegroundMs) return CharacterMood.NORMAL
        val elapsed = nowMs - lastForegroundMs
        return when {
            elapsed >= 7 * DAY_MS -> CharacterMood.ASLEEP
            elapsed >= 3 * DAY_MS -> CharacterMood.SLEEPY
            elapsed >= DAY_MS -> CharacterMood.WAITING
            else -> CharacterMood.NORMAL
        }
    }
}

internal data class HomeWidgetDay(
    val date: LocalDate,
    val focusedSeconds: Int,
    val goalFocusedSeconds: Int,
)

internal data class HomeWidgetDaySnapshot(val recentDays: List<HomeWidgetDay>) {
    val todayFocusedSeconds: Int get() = recentDays.last().focusedSeconds
    val todayGoalFocusedSeconds: Int get() = recentDays.last().goalFocusedSeconds
    val todayFreeFocusedSeconds: Int
        get() = (todayFocusedSeconds - todayGoalFocusedSeconds).coerceAtLeast(0)
}

internal object HomeWidgetDayResolver {
    fun resolve(json: String, today: LocalDate = LocalDate.now()): HomeWidgetDaySnapshot {
        val firstDay = today.minusDays(6)
        val focusedByDay = mutableMapOf<LocalDate, Int>()
        val goalFocusedByDay = mutableMapOf<LocalDate, Int>()
        runCatching { JSONArray(json) }.getOrNull()?.let { records ->
            for (index in 0 until records.length()) {
                val record = records.optJSONObject(index) ?: continue
                val date = runCatching { LocalDate.parse(record.optString("date")) }
                    .getOrNull() ?: continue
                val focused = record.optInt("focusedSeconds", -1)
                if (date.isBefore(firstDay) || date.isAfter(today) || focused < 0) continue
                focusedByDay[date] = (focusedByDay[date] ?: 0) + focused
                // 앱을 갱신하기 전에 저장된 값에는 goalFocusedSeconds가 없다.
                goalFocusedByDay[date] = (goalFocusedByDay[date] ?: 0) +
                    record.optInt("goalFocusedSeconds", focused)
            }
        }
        return HomeWidgetDaySnapshot(
            List(7) { offset ->
                val date = firstDay.plusDays(offset.toLong())
                HomeWidgetDay(date, focusedByDay[date] ?: 0, goalFocusedByDay[date] ?: 0)
            },
        )
    }
}

class MoldoHomeWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        appWidgetIds.forEach { updateOne(context, appWidgetManager, it, widgetData) }
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle,
    ) {
        super.onAppWidgetOptionsChanged(context, appWidgetManager, appWidgetId, newOptions)
        updateOne(context, appWidgetManager, appWidgetId, data(context))
    }

    companion object {
        private const val START_SETTINGS_URI =
            "moldo://timer/start-settings?homeWidget=true"

        fun refreshAll(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val component = ComponentName(context, MoldoHomeWidgetProvider::class.java)
            val ids = manager.getAppWidgetIds(component)
            val preferences = data(context)
            ids.forEach { updateOne(context, manager, it, preferences) }
        }

        private fun data(context: Context): SharedPreferences =
            context.getSharedPreferences("HomeWidgetPreferences", Context.MODE_PRIVATE)

        private fun updateOne(
            context: Context,
            manager: AppWidgetManager,
            widgetId: Int,
            data: SharedPreferences,
        ) {
            val width = manager.getAppWidgetOptions(widgetId)
                .getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH)
            val isWide = width >= 250
            val layout = if (isWide) R.layout.moldo_home_widget_wide
                else R.layout.moldo_home_widget_small
            val views = RemoteViews(context.packageName, layout)
            val hasData = data.getBoolean("has_data", false)
            views.setViewVisibility(R.id.widget_content, if (hasData) View.VISIBLE else View.GONE)
            views.setViewVisibility(R.id.widget_signed_out, if (hasData) View.GONE else View.VISIBLE)
            val launchIntent = Intent(context, MainActivity::class.java).apply {
                action = "es.antonborri.home_widget.action.LAUNCH"
                setData(Uri.parse(START_SETTINGS_URI))
            }
            views.setOnClickPendingIntent(
                R.id.widget_root,
                PendingIntent.getActivity(
                    context,
                    widgetId,
                    launchIntent,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
                ),
            )

            if (hasData) {
                val nowMs = System.currentTimeMillis()
                val mood = HomeWidgetMoodResolver.resolve(
                    nowMs,
                    parseInstant(data.getString("last_foreground_at", null)),
                    parseInstant(data.getString("happy_until", null)),
                )
                val moodPath = data.getString("avatar_path_${mood.name.lowercase()}", null)
                val normalPath = data.getString("avatar_path_normal", null)
                val imagePath = moodPath?.takeIf(String::isNotBlank)
                    ?: normalPath?.takeIf(String::isNotBlank)
                val bitmap = imagePath?.let(BitmapFactory::decodeFile)
                if (bitmap == null) {
                    views.setViewVisibility(R.id.widget_avatar, View.INVISIBLE)
                } else {
                    views.setImageViewBitmap(R.id.widget_avatar, bitmap)
                    views.setViewVisibility(R.id.widget_avatar, View.VISIBLE)
                }
                val daySnapshot = HomeWidgetDayResolver.resolve(
                    data.getString("recent_days", "[]") ?: "[]",
                )
                val focused = daySnapshot.todayFocusedSeconds
                views.setTextViewText(R.id.widget_focus_time, formatFocus(focused))
                if (isWide) {
                    views.setTextViewText(
                        R.id.widget_nickname,
                        data.getString("nickname", null)?.takeIf(String::isNotBlank)
                            ?: "몰두 사용자",
                    )
                    val goal = data.getInt("goal_seconds", 0)
                    val percent = if (goal > 0) ((daySnapshot.todayGoalFocusedSeconds.toDouble() / goal) * 100)
                        .toInt().coerceIn(0, 100) else 0
                    views.setProgressBar(R.id.widget_goal_progress, 100, percent, false)
                    val goalText = if (goal > 0) "목표 진행 $percent%" else "목표 없음"
                    val free = daySnapshot.todayFreeFocusedSeconds
                    views.setTextViewText(
                        R.id.widget_goal_text,
                        if (free > 0) "$goalText · 자유 집중 ${formatFocus(free)}" else goalText,
                    )
                    views.setTextViewText(
                        R.id.widget_week_summary,
                        weekSummary(daySnapshot.recentDays),
                    )
                }
            }
            manager.updateAppWidget(widgetId, views)
        }

        private fun parseInstant(value: String?): Long? = try {
            value?.takeIf(String::isNotBlank)?.let { Instant.parse(it).toEpochMilli() }
        } catch (_: Exception) {
            null
        }

        private fun formatFocus(seconds: Int): String {
            val hours = seconds / 3_600
            val minutes = (seconds % 3_600) / 60
            return if (hours > 0) "${hours}시간 ${minutes}분" else "${minutes}분"
        }

        private fun weekSummary(days: List<HomeWidgetDay>): String =
            days.joinToString("  ") { day ->
                "${day.date.dayOfMonth}일 ${formatFocus(day.focusedSeconds)}"
            }
    }
}
