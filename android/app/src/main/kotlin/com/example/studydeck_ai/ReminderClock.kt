package com.example.studydeck_ai

import java.util.Calendar
import java.util.TimeZone

/** A daily reminder means a local wall-clock time, not a 24-hour interval. */
internal object ReminderClock {
    fun dayKey(millis: Long, zone: TimeZone = TimeZone.getDefault()): Int =
        Calendar.getInstance(zone).apply { timeInMillis = millis }.let {
            it.get(Calendar.YEAR) * 10000 +
                (it.get(Calendar.MONTH) + 1) * 100 + it.get(Calendar.DAY_OF_MONTH)
        }

    fun next(
        now: Long, hour: Int, minute: Int, lastDeliveredDay: Int,
        zone: TimeZone = TimeZone.getDefault()
    ): Long {
        require(hour in 0..23 && minute in 0..59)
        val day = Calendar.getInstance(zone).apply { timeInMillis = now }
        // Anchor the civil date at noon before changing the time. On a spring
        // DST jump Calendar rolls a missing time forward; the following date
        // still uses the originally selected hour/minute.
        day.set(Calendar.HOUR_OF_DAY, 12)
        day.set(Calendar.MINUTE, 0)
        day.set(Calendar.SECOND, 0)
        day.set(Calendar.MILLISECOND, 0)
        repeat(2) {
            val target = (day.clone() as Calendar).apply {
                set(Calendar.HOUR_OF_DAY, hour)
                set(Calendar.MINUTE, minute)
                set(Calendar.SECOND, 0)
                set(Calendar.MILLISECOND, 0)
            }.timeInMillis
            if (target > now && dayKey(target, zone) != lastDeliveredDay) return target
            day.add(Calendar.DAY_OF_MONTH, 1)
        }
        // Normally at most one increment is needed. The fallback also handles
        // an unusual civil date transition without scheduling in the past.
        return (day.clone() as Calendar).apply {
            set(Calendar.HOUR_OF_DAY, hour)
            set(Calendar.MINUTE, minute)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
        }.timeInMillis
    }

    /** No catch-up from a previous civil date and no second notification today. */
    fun canDeliver(now: Long, due: Long, lastDeliveredDay: Int,
                   zone: TimeZone = TimeZone.getDefault()): Boolean =
        now >= due && dayKey(now, zone) == dayKey(due, zone) &&
            lastDeliveredDay != dayKey(now, zone)
}

/** Deterministic guards used by the native receiver and owner reconciliation. */
internal object ReminderAlarmPolicy {
    fun mustReset(currentOwner: String?, nextOwner: String?, force: Boolean): Boolean =
        force || nextOwner == null || currentOwner != nextOwner

    fun matches(expectedToken: String, expectedDue: Long,
                receivedToken: String?, receivedDue: Long): Boolean =
        receivedToken == expectedToken && receivedDue == expectedDue
}
