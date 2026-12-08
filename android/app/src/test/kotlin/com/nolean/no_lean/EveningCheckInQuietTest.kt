package com.nolean.no_lean

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** Must match NotificationPrefs.quietMinute in notification_policy.dart. */
class EveningCheckInQuietTest {
    private fun q(start: Int, end: Int, minute: Int) =
        EveningCheckInReceiver.inQuietMinutes(start, end, minute)

    @Test fun overnightEndMinuteIsExclusive() {
        assertTrue(q(22 * 60, 7 * 60, 22 * 60))
        assertTrue(q(22 * 60, 7 * 60, 6 * 60 + 59))
        assertFalse(q(22 * 60, 7 * 60, 7 * 60))
        assertFalse(q(22 * 60, 7 * 60, 21 * 60 + 59))
    }

    @Test fun sameDayEndMinuteIsExclusive() {
        assertTrue(q(13 * 60, 15 * 60, 13 * 60))
        assertTrue(q(13 * 60, 15 * 60, 14 * 60 + 59))
        assertFalse(q(13 * 60, 15 * 60, 15 * 60))
        assertFalse(q(13 * 60, 15 * 60, 12 * 60 + 59))
    }

    @Test fun equalStartAndEndIsAllDay() {
        assertTrue(q(9 * 60, 9 * 60, 0))
        assertTrue(q(9 * 60, 9 * 60, 23 * 60 + 59))
    }
}
