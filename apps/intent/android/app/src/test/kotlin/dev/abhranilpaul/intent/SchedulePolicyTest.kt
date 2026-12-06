package dev.abhranilpaul.intent

import java.io.File
import java.text.SimpleDateFormat
import java.util.TimeZone
import org.junit.Assert.*
import org.junit.Test

class SchedulePolicyTest {
    @Test fun sharedDartNativeBoundaryCases() {
        val file = listOf(File("../../test/fixtures/schedule_cases.tsv"), File("../test/fixtures/schedule_cases.tsv")).first { it.exists() }
        for (line in file.readLines().filter { it.isNotBlank() && !it.startsWith("#") }) {
            val f = line.split('\t')
            val rule = SchedulePolicy("r", "Rule", f[5].split(',').map { it.toInt() }.toSet(), f[3].toInt(), f[4].toInt(), true, setOf("example.app.one"), f[8].takeUnless { it == "-" })
            assertEquals(f[0], f[9].takeUnless { it == "-" }, rule.occurrence(LocalMoment(f[6], f[7], f[1].toInt(), f[2].toInt(), "test")))
        }
    }
    @Test fun independentOwnersSurviveSessionPauseAndGrant() {
        val local = LocalMoment("2026-12-07", "2026-12-06", 1, 600, "UTC")
        val ruleA = SchedulePolicy("a", "A", setOf(1), 540, 660, true, setOf("example.app.one"), null)
        val ruleB = ruleA.copy(id="b", name="B")
        val policy = FocusPolicy(3, true, "s", "Session", "boot", 500000, setOf("example.app.one"), mapOf("example.app.one" to 100000), listOf(ruleA, ruleB))
        assertEquals(listOf("A", "B"), policy.owners("example.app.one", 1000, "boot", emptySet(), local))
        assertEquals(listOf("A", "B"), policy.copy(enabled=false).owners("example.app.one", 1000, "boot", emptySet(), local))
        assertEquals(listOf("B"), policy.copy(enabled=false, schedules=listOf(ruleA.copy(skippedDate=local.dateKey),ruleB)).owners("example.app.one", 1000, "boot", emptySet(), local))
        assertTrue(policy.copy(enabled=false).armed(1000, "boot"))
        assertTrue(policy.owners("com.nolean.no_lean", 1000, "boot", emptySet(), local).isEmpty())
    }
    @Test fun timezoneAndDstFollowLocalClockMinutes() {
        val parser = SimpleDateFormat("yyyy-MM-dd HH:mm", java.util.Locale.US).apply { timeZone = TimeZone.getTimeZone("UTC") }
        val zone = TimeZone.getTimeZone("America/New_York")
        val first = LocalMoment.at(parser.parse("2026-11-01 05:30")!!.time, zone)
        val second = LocalMoment.at(parser.parse("2026-11-01 06:30")!!.time, zone)
        assertEquals(90, first.minute); assertEquals(90, second.minute); assertEquals(first.dateKey, second.dateKey)
        val rule = SchedulePolicy("a","A",setOf(7),75,105,true,emptySet(),null)
        assertEquals(first.dateKey, rule.occurrence(first)); assertEquals(first.dateKey, rule.occurrence(second))
        val afterGap = LocalMoment.at(parser.parse("2026-03-08 07:00")!!.time, zone)
        assertEquals(180, afterGap.minute)
        assertNull(rule.copy(start=135,end=165).occurrence(afterGap))
    }
}
