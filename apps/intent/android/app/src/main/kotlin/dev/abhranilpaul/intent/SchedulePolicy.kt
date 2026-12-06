package dev.abhranilpaul.intent

import java.util.Calendar
import java.util.TimeZone

data class LocalMoment(val dateKey: String, val previousDateKey: String, val weekday: Int, val minute: Int, val zone: String) {
    companion object {
        fun at(utcMs: Long, zone: TimeZone = TimeZone.getDefault()): LocalMoment {
            val cal = Calendar.getInstance(zone).apply { timeInMillis = utcMs }
            fun key(c: Calendar) = "%04d-%02d-%02d".format(java.util.Locale.US, c.get(Calendar.YEAR), c.get(Calendar.MONTH) + 1, c.get(Calendar.DAY_OF_MONTH))
            val date = key(cal)
            val day = (cal.get(Calendar.DAY_OF_WEEK) + 5) % 7 + 1
            val minute = cal.get(Calendar.HOUR_OF_DAY) * 60 + cal.get(Calendar.MINUTE)
            cal.add(Calendar.DAY_OF_MONTH, -1)
            return LocalMoment(date, key(cal), day, minute, zone.id)
        }
    }
}
data class SchedulePolicy(val id: String, val name: String, val weekdays: Set<Int>, val start: Int, val end: Int,
    val enabled: Boolean, val packages: Set<String>, val skippedDate: String?) {
    init {
        require(id.isNotBlank() && name.isNotBlank() && name.length <= 80 && weekdays.isNotEmpty() && weekdays.all { it in 1..7 })
        require(start in 0..1439 && end in 0..1439 && start != end && packages.size <= 50)
    }
    fun occurrence(local: LocalMoment): String? {
        if (!enabled) return null
        val key = if (start < end) {
            if (local.weekday in weekdays && local.minute >= start && local.minute < end) local.dateKey else null
        } else if (local.minute >= start && local.weekday in weekdays) local.dateKey
        else if (local.minute < end && (if (local.weekday == 1) 7 else local.weekday - 1) in weekdays) local.previousDateKey
        else null
        return if (key == skippedDate) null else key
    }
}
