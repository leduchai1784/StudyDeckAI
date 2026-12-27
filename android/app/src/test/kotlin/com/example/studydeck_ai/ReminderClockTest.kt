package com.example.studydeck_ai

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.Calendar
import java.util.TimeZone

class ReminderClockTest {
    private val vn = TimeZone.getTimeZone("Asia/Ho_Chi_Minh")
    private val ny = TimeZone.getTimeZone("America/New_York")

    private fun local(zone: TimeZone, year: Int, month: Int, day: Int,
                      hour: Int, minute: Int) =
        Calendar.getInstance(zone).apply {
            clear()
            set(year, month - 1, day, hour, minute, 0)
        }.timeInMillis

    @Test fun selectsTodayWhenTimeIsAheadAndTomorrowOtherwise() {
        val now = local(vn, 2026, 12, 27, 6, 30)
        assertEquals(local(vn, 2026, 12, 27, 7, 0),
            ReminderClock.next(now, 7, 0, 0, vn))
        assertEquals(local(vn, 2026, 12, 28, 6, 30),
            ReminderClock.next(now, 6, 30, 0, vn))
        assertEquals(local(vn, 2026, 12, 28, 6, 0),
            ReminderClock.next(now, 6, 0, 0, vn))
    }

    @Test fun oncePerCivilDateEvenIfTimeChangesAfterDelivery() {
        val now = local(vn, 2026, 12, 27, 8, 0)
        val today = ReminderClock.dayKey(now, vn)
        assertEquals(local(vn, 2026, 12, 28, 19, 0),
            ReminderClock.next(now, 19, 0, today, vn))
        assertFalse(ReminderClock.canDeliver(now, now, today, vn))
    }

    @Test fun rejectsEarlyAndPreviousDateButAllowsLateSameDate() {
        val due = local(vn, 2026, 12, 27, 7, 0)
        assertFalse(ReminderClock.canDeliver(due - 1, due, 0, vn))
        assertTrue(ReminderClock.canDeliver(due + 45 * 60000, due, 0, vn))
        assertFalse(ReminderClock.canDeliver(
            local(vn, 2026, 12, 28, 0, 1), due, 0, vn))
    }

    @Test fun daylightSavingGapRollsForwardThenRestoresSelectedHour() {
        val now = local(ny, 2027, 3, 14, 1, 0)
        val afterGap = ReminderClock.next(now, 2, 30, 0, ny)
        assertEquals(local(ny, 2027, 3, 14, 3, 30), afterGap)
        val next = ReminderClock.next(afterGap, 2, 30,
            ReminderClock.dayKey(afterGap, ny), ny)
        assertEquals(local(ny, 2027, 3, 15, 2, 30), next)
    }

    @Test fun timezoneChangeRecomputesWallClockInsteadOfKeepingUtc() {
        val now = local(vn, 2026, 12, 27, 5, 0)
        val vietnam = ReminderClock.next(now, 7, 0, 0, vn)
        val newYork = ReminderClock.next(now, 7, 0, 0, ny)
        assertTrue(vietnam != newYork)
        val localHour = Calendar.getInstance(ny).apply { timeInMillis = newYork }
        assertEquals(7, localHour.get(Calendar.HOUR_OF_DAY))
    }

    @Test fun ownerTransitionsRequireExplicitFreshOptIn() {
        assertFalse(ReminderAlarmPolicy.mustReset("a", "a", false))
        assertTrue(ReminderAlarmPolicy.mustReset("a", "a", true))
        assertTrue(ReminderAlarmPolicy.mustReset("a", "b", false))
        assertTrue(ReminderAlarmPolicy.mustReset("a", null, false))
        assertTrue(ReminderAlarmPolicy.mustReset(null, "a", false))
    }

    @Test fun delayedCallbackMustMatchBothCurrentTokenAndDue() {
        assertTrue(ReminderAlarmPolicy.matches("token-a", 100, "token-a", 100))
        assertFalse(ReminderAlarmPolicy.matches("token-a", 100, "token-b", 100))
        assertFalse(ReminderAlarmPolicy.matches("token-a", 100, "token-a", 99))
        assertFalse(ReminderAlarmPolicy.matches("token-a", 100, null, 100))
    }
}
