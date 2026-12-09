package com.nolean.no_lean

import java.util.Calendar
import java.util.TimeZone
import org.junit.Assert.assertEquals
import org.junit.Test

class WidgetPackTest {
    @Test fun defaultRiskWindowEndsAt2100() {
        // Codex had moved this to 22:00 with no data behind it.
        assertEquals(21 * 60, WidgetPack.DEFAULT_RISK_END_MINUTES)
    }

    private val zone = TimeZone.getTimeZone("Asia/Kolkata")

    @Test fun gardenPicksTodayThenTomorrowAfterMidnight() {
        val dir = "/d"
        assertEquals("/d/garden_today_day.png", WidgetPack.gardenFile(dir, "2026-10-30", "2026-10-31", "2026-10-30", false))
        assertEquals("/d/garden_tomorrow_evening.png", WidgetPack.gardenFile(dir, "2026-10-30", "2026-10-31", "2026-10-31", true))
        // App not opened for days: best available is tomorrow's art.
        assertEquals("/d/garden_tomorrow_day.png", WidgetPack.gardenFile(dir, "2026-10-30", "2026-10-31", "2026-11-03", false))
    }

    @Test fun nextLocalHourUsesLocalTimeNotUtc() {
        val cal = Calendar.getInstance(zone).apply { clear(); set(2026, Calendar.OCTOBER, 30, 19, 10) }
        val next = WidgetPack.nextLocalHour(cal.timeInMillis, Calendar.getInstance(zone))
        cal.set(Calendar.HOUR_OF_DAY, 20); cal.set(Calendar.MINUTE, 0)
        assertEquals(cal.timeInMillis, next)
        assertEquals("2026-10-30", WidgetPack.dateKey(next, Calendar.getInstance(zone)))
    }
}

class WidgetSizingTest {
    @org.junit.Test
    fun bucketsGrowWithoutLimit() {
        org.junit.Assert.assertEquals(WidgetBucket.COMPACT, WidgetSizing.bucketFor(180, 110))
        org.junit.Assert.assertEquals(WidgetBucket.FULL, WidgetSizing.bucketFor(250, 250))
        org.junit.Assert.assertEquals(WidgetBucket.LARGE, WidgetSizing.bucketFor(300, 420))
        org.junit.Assert.assertEquals(WidgetBucket.HUGE, WidgetSizing.bucketFor(400, 800))
        org.junit.Assert.assertEquals(WidgetBucket.HUGE, WidgetSizing.bucketFor(5000, 5000))
        // Wide but short stays compact rather than looking stretched.
        org.junit.Assert.assertEquals(WidgetBucket.COMPACT, WidgetSizing.bucketFor(900, 120))
    }

    @org.junit.Test
    fun stretchedNoLeanFollowsTheEvening() {
        val h = 3_600_000L
        val start = 100 * h
        org.junit.Assert.assertEquals(WidgetPack.Stretched.SHIELD, WidgetPack.stretchedView(NightTimeline.Phase.ACTIVE, start + h, start, false))
        org.junit.Assert.assertEquals(WidgetPack.Stretched.NIGHT, WidgetPack.stretchedView(NightTimeline.Phase.UPCOMING, start - 2 * h, start, false))
        org.junit.Assert.assertEquals(WidgetPack.Stretched.GARDEN, WidgetPack.stretchedView(NightTimeline.Phase.UPCOMING, start - 6 * h, start, false))
        org.junit.Assert.assertEquals(WidgetPack.Stretched.NIGHT, WidgetPack.stretchedView(NightTimeline.Phase.BEATEN, start + 5 * h, start, false))
        org.junit.Assert.assertEquals(WidgetPack.Stretched.NIGHT, WidgetPack.stretchedView(NightTimeline.Phase.ACTIVE, start + h, start, true))
    }

    @org.junit.Test
    fun noteIsSealedOutsideTheEvening() {
        org.junit.Assert.assertEquals(NoteWidgetProvider.Status.EMPTY, NoteWidgetProvider.status(false, NightTimeline.Phase.ACTIVE))
        org.junit.Assert.assertEquals(NoteWidgetProvider.Status.SEALED, NoteWidgetProvider.status(true, NightTimeline.Phase.UPCOMING))
        org.junit.Assert.assertEquals(NoteWidgetProvider.Status.READY, NoteWidgetProvider.status(true, NightTimeline.Phase.ACTIVE))
    }
}

class StretchedViewsTest {
    private val h = 3_600_000L
    private val start = 100 * h

    @org.junit.Test
    fun classicWidgetsFillTallSizesWithTheirTallLayout() {
        org.junit.Assert.assertEquals(R.layout.no_lean_widget, NoLeanWidgetSize.MEDIUM.layoutFor(WidgetBucket.COMPACT))
        org.junit.Assert.assertEquals(R.layout.no_lean_widget_tall, NoLeanWidgetSize.MEDIUM.layoutFor(WidgetBucket.FULL))
        org.junit.Assert.assertEquals(R.layout.no_lean_widget_large_tall, NoLeanWidgetSize.LARGE.layoutFor(WidgetBucket.FULL))
        org.junit.Assert.assertEquals(R.layout.no_lean_widget_large_tall, NoLeanWidgetSize.LARGE.layoutFor(WidgetBucket.HUGE))
        org.junit.Assert.assertEquals(R.layout.no_lean_widget_small, NoLeanWidgetSize.SMALL.layoutFor(WidgetBucket.HUGE))
    }

    @org.junit.Test
    fun tonightShowsTwoRowsWhenJustBigEnough() {
        val hours = listOf(1, 2, 3, 4)
        org.junit.Assert.assertEquals(listOf(3, 4), NightTimelineWidgetProvider.visibleHours(hours, WidgetBucket.FULL) { it < 3 })
        org.junit.Assert.assertEquals(listOf(4), NightTimelineWidgetProvider.visibleHours(hours, WidgetBucket.FULL) { true })
        org.junit.Assert.assertEquals(hours, NightTimelineWidgetProvider.visibleHours(hours, WidgetBucket.HUGE) { it < 3 })
    }

    @org.junit.Test
    fun tallClassicShowsMilestoneProgress() {
        val day = 86_400_000L
        org.junit.Assert.assertEquals(NoLeanWidgetProvider.Milestone(1, 50, "12H"), NoLeanWidgetProvider.milestone(day / 2))
        org.junit.Assert.assertEquals(NoLeanWidgetProvider.Milestone(7, 50, "2D"), NoLeanWidgetProvider.milestone(5 * day))
        org.junit.Assert.assertEquals(730, NoLeanWidgetProvider.milestone(400 * day).nextDays)
        org.junit.Assert.assertEquals("1Y", NoLeanWidgetProvider.dayLabel(365))
        org.junit.Assert.assertEquals("WK2 \u25A0\u0020\u25A0 \u25A1 \u25A1 \u25A1 \u25A1 \u25A1", NoLeanWidgetProvider.weekStrip(9))
    }

    @org.junit.Test
    fun onlyClassicWidgetsAndFullCanBeAddedFromTheApp() {
        org.junit.Assert.assertEquals(NoLeanFullWidgetProvider::class.java, StretchedViews.providerFor("full"))
        org.junit.Assert.assertEquals(NoLeanWidgetProvider::class.java, StretchedViews.providerFor("medium"))
        org.junit.Assert.assertNull(StretchedViews.providerFor("garden"))
        org.junit.Assert.assertFalse(StretchedViews.CLASSIC in StretchedViews.CHOICES)
    }

    @org.junit.Test
    fun fixedChoicesWinOverTimeOfDay() {
        val p = NightTimeline.Phase.ACTIVE
        org.junit.Assert.assertEquals(StretchedViews.View.GARDEN, StretchedViews.resolve("garden", p, start + h, start, false))
        org.junit.Assert.assertEquals(StretchedViews.View.WAVE, StretchedViews.resolve("wave", p, start + h, start, false))
        org.junit.Assert.assertEquals(StretchedViews.View.MAP, StretchedViews.resolve("map", p, start + h, start, false))
        org.junit.Assert.assertEquals(StretchedViews.View.NOTE, StretchedViews.resolve("note", p, start + h, start, false))
        org.junit.Assert.assertEquals(StretchedViews.View.SHIELD, StretchedViews.resolve("auto", p, start + h, start, false))
        org.junit.Assert.assertEquals(
            StretchedViews.View.GARDEN,
            StretchedViews.resolve(null, NightTimeline.Phase.UPCOMING, start - 6 * h, start, false),
        )
    }

    @org.junit.Test
    fun privacyForcesTheNeutralView() {
        StretchedViews.CHOICES.forEach {
            org.junit.Assert.assertEquals(
                StretchedViews.View.NIGHT,
                StretchedViews.resolve(it, NightTimeline.Phase.ACTIVE, start + h, start, true),
            )
        }
    }
}

class WidgetLiveStateTest {
    private val zone = java.util.TimeZone.getTimeZone("Asia/Kolkata")
    private fun at(day: Int, hour: Int, minute: Int = 0, month: Int = java.util.Calendar.NOVEMBER): Long =
        java.util.Calendar.getInstance(zone).apply { clear(); set(2026, month, day, hour, minute) }.timeInMillis
    private fun cal() = java.util.Calendar.getInstance(zone)

    @Test fun riskBadgeFlipsAtTheWindowEdgesWithoutTheApp() {
        val start = 17 * 60
        val end = 21 * 60
        assertEquals(false, WidgetPack.riskActive(at(26, 16, 59), start, end, cal()))
        assertEquals(true, WidgetPack.riskActive(at(26, 17, 0), start, end, cal()))
        assertEquals(true, WidgetPack.riskActive(at(26, 20, 59), start, end, cal()))
        // The end minute is outside, same as the night timeline and its alarm.
        assertEquals(false, WidgetPack.riskActive(at(26, 21, 0), start, end, cal()))
        assertEquals(false, WidgetPack.riskActive(at(26, 3, 0), start, end, cal()))
    }

    @Test fun overnightWindowSpansMidnight() {
        val start = 22 * 60
        val end = 2 * 60
        assertEquals(true, WidgetPack.riskActive(at(26, 23, 30), start, end, cal()))
        assertEquals(true, WidgetPack.riskActive(at(27, 1, 59), start, end, cal()))
        assertEquals(false, WidgetPack.riskActive(at(27, 2, 0), start, end, cal()))
        assertEquals(false, WidgetPack.riskActive(at(26, 12, 0), start, end, cal()))
    }

    @Test fun equalStartAndEndMeansAllDay() {
        assertEquals(true, WidgetPack.riskActive(at(26, 4, 0), 9 * 60, 9 * 60, cal()))
        assertEquals(true, WidgetPack.riskActive(at(26, 15, 0), 9 * 60, 9 * 60, cal()))
    }

    @Test fun pledgeLockEndsAtLocalMidnight() {
        val pledge = at(26, 23, 50)
        assertEquals(true, WidgetPack.pledgedToday(at(26, 23, 59), pledge, false, cal()))
        assertEquals(false, WidgetPack.pledgedToday(at(27, 0, 5), pledge, true, cal()))
    }

    @Test fun pledgeFallsBackToTheStoredFlagBeforeTheFirstSync() {
        assertEquals(true, WidgetPack.pledgedToday(at(26, 10, 0), 0L, true, cal()))
        assertEquals(false, WidgetPack.pledgedToday(at(26, 10, 0), 0L, false, cal()))
    }

    @Test fun pledgeUsesTheLocalDateNotUtc() {
        // 00:30 IST on the 27th is still the 26th in UTC.
        val pledge = at(27, 0, 30)
        assertEquals(true, WidgetPack.pledgedToday(at(27, 22, 0), pledge, false, cal()))
        assertEquals(false, WidgetPack.pledgedToday(at(26, 22, 0), pledge, false, cal()))
    }
}
