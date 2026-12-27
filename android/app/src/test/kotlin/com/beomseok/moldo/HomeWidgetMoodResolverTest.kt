package com.beomseok.moldo

import android.content.Intent
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDate

class HomeWidgetMoodResolverTest {
    private val day = 86_400_000L
    private val start = 1_700_000_000_000L

    @Test
    fun elapsedBoundariesAreExact() {
        assertEquals(CharacterMood.NORMAL, mood(day - 1))
        assertEquals(CharacterMood.WAITING, mood(day))
        assertEquals(CharacterMood.WAITING, mood(3 * day - 1))
        assertEquals(CharacterMood.SLEEPY, mood(3 * day))
        assertEquals(CharacterMood.SLEEPY, mood(7 * day - 1))
        assertEquals(CharacterMood.ASLEEP, mood(7 * day))
    }

    @Test
    fun happyOverridesAbsenceOnlyUntilItsBoundedExpiry() {
        val now = start + 8 * day
        assertEquals(
            CharacterMood.HAPPY,
            HomeWidgetMoodResolver.resolve(now, start, now + 1),
        )
        assertEquals(
            CharacterMood.ASLEEP,
            HomeWidgetMoodResolver.resolve(now, start, now),
        )
    }

    @Test
    fun missingOrFutureTimestampIsNormalAfterRebootOrClockCorrection() {
        assertEquals(CharacterMood.NORMAL, HomeWidgetMoodResolver.resolve(start, null, null))
        assertEquals(
            CharacterMood.NORMAL,
            HomeWidgetMoodResolver.resolve(start, start + 1, null),
        )
    }

    @Test
    fun rebootAndPackageUpdateRefreshWhileUnrelatedBroadcastsDoNot() {
        assertTrue(HomeWidgetRefreshAction.shouldRefresh(Intent.ACTION_BOOT_COMPLETED))
        assertTrue(HomeWidgetRefreshAction.shouldRefresh(Intent.ACTION_MY_PACKAGE_REPLACED))
        assertFalse(HomeWidgetRefreshAction.shouldRefresh(Intent.ACTION_TIME_CHANGED))
        assertFalse(HomeWidgetRefreshAction.shouldRefresh(null))
    }

    @Test
    fun midnightRenderDerivesTodayAndRecentSevenFromStoredDayRecords() {
        val snapshot = HomeWidgetDayResolver.resolve(
            """[
                {"date":"2026-09-06","focusedSeconds":600},
                {"date":"2026-09-10","focusedSeconds":1200},
                {"date":"2026-09-12","focusedSeconds":3600}
            ]""".trimIndent(),
            LocalDate.of(2026, 9, 13),
        )

        assertEquals(0, snapshot.todayFocusedSeconds)
        assertEquals(
            listOf(
                LocalDate.of(2026, 9, 7),
                LocalDate.of(2026, 9, 8),
                LocalDate.of(2026, 9, 9),
                LocalDate.of(2026, 9, 10),
                LocalDate.of(2026, 9, 11),
                LocalDate.of(2026, 9, 12),
                LocalDate.of(2026, 9, 13),
            ),
            snapshot.recentDays.map { it.date },
        )
        assertEquals(listOf(0, 0, 0, 1200, 0, 3600, 0),
            snapshot.recentDays.map { it.focusedSeconds })
    }

    @Test
    fun normalizationFillsCalendarDaysAndDropsInvalidOrOutOfWindowRecords() {
        val snapshot = HomeWidgetDayResolver.resolve(
            """[
                {"date":"2026-03-07","focusedSeconds":60},
                {"date":"2026-03-08","focusedSeconds":120},
                {"date":"2026-03-08","focusedSeconds":180},
                {"date":"2026-03-09","focusedSeconds":-1},
                {"date":"invalid","focusedSeconds":999},
                {"date":"2026-03-15","focusedSeconds":999}
            ]""".trimIndent(),
            LocalDate.of(2026, 3, 8),
        )

        assertEquals(LocalDate.of(2026, 3, 2), snapshot.recentDays.first().date)
        assertEquals(LocalDate.of(2026, 3, 8), snapshot.recentDays.last().date)
        assertEquals(300, snapshot.todayFocusedSeconds)
        assertEquals(listOf(0, 0, 0, 0, 0, 60, 300),
            snapshot.recentDays.map { it.focusedSeconds })
    }

    @Test
    fun goalProgressUsesGoalFocusAndFallsBackToTotalForOlderSnapshots() {
        val day = LocalDate.of(2026, 9, 13)
        val current = HomeWidgetDayResolver.resolve(
            """[{"date":"2026-09-13","focusedSeconds":3600,"goalFocusedSeconds":3000}]""",
            day,
        )
        val older = HomeWidgetDayResolver.resolve(
            """[{"date":"2026-09-13","focusedSeconds":3600}]""",
            day,
        )

        assertEquals(3600, current.todayFocusedSeconds)
        assertEquals(3000, current.todayGoalFocusedSeconds)
        assertEquals(3600, older.todayGoalFocusedSeconds)
        assertEquals(600, current.todayFreeFocusedSeconds)
        assertEquals(0, older.todayFreeFocusedSeconds)
    }

    private fun mood(elapsed: Long) =
        HomeWidgetMoodResolver.resolve(start + elapsed, start, null)
}
