package com.nolean.no_lean

import android.Manifest
import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.time.Instant
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.ZonedDateTime

/** Posts only current reminders. The app computes the schedule and removes
 * private content before sending it here. Android owns late delivery,
 * reboot, cancellation and notification taps while Flutter is closed. */
class EveningCheckInReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        schedule(context, deliver = intent.action == DELIVER)
    }

    private enum class Kind(val id: Int, val priority: Int, val action: String) {
        EVENING(847, 2, "recovery_check_in"),
        URGE(848, 3, "recovery_recheck:"),
        DAILY(849, 1, "recovery_receipt"),
    }

    private data class Candidate(
        val kind: Kind,
        val key: String,
        val starts: Instant,
        val expires: Instant,
        val checkInSince: Instant?,
        val body: String,
    ) {
        val ledgerKey get() = "${kind.name}:$key"
        val action get() = if (kind == Kind.URGE) kind.action + key else kind.action
    }

    companion object {
        /** Same neutral body as neutralNotificationText in notification_policy.dart. */
        private const val PRIVATE_BODY = "Open the app when you have a moment."
        private const val DELIVER = "com.nolean.no_lean.EVENING_CHECK_IN"
        private const val CHANNEL = "reality_evening_v1"
        private const val ALARM_ID = 847
        private const val DAILY_USEFUL_SECONDS = 45L * 60

        private fun prefs(context: Context) =
            context.getSharedPreferences("evening_check_in", Context.MODE_PRIVATE)

        fun replace(context: Context, plan: String) {
            val store = prefs(context)
            val before = readPlan(context)
            val payload = JSONObject(plan)
            check(payload.getInt("version") == 2)
            val now = ZonedDateTime.now()
            val eligible = candidates(payload, now)
                .filter { now.toInstant().isBefore(it.expires) }
                .map { it.ledgerKey }.toSet()
            val changePrivacy = before?.optBoolean("private") != payload.getBoolean("private")
            val manager = context.getSystemService(NotificationManager::class.java)
            for (kind in Kind.entries) {
                val displayed = store.getString("displayed_${kind.name}", null)
                if (changePrivacy || displayed !in eligible) manager.cancel(kind.id)
            }
            check(store.edit().putString("plan", plan).commit())
            schedule(context)
        }

        private fun readPlan(context: Context): JSONObject? =
            prefs(context).getString("plan", null)?.let { saved ->
                runCatching { JSONObject(saved) }.getOrNull()
            }

        private fun schedule(context: Context, deliver: Boolean = false) {
            val alarm = PendingIntent.getBroadcast(
                context, ALARM_ID, Intent(context, EveningCheckInReceiver::class.java).setAction(DELIVER),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
            )
            val manager = context.getSystemService(AlarmManager::class.java)
            manager.cancel(alarm)
            val payload = readPlan(context)?.takeIf { it.optInt("version") == 2 } ?: return
            val store = prefs(context)
            val ledger = runCatching { JSONArray(store.getString("delivered_keys", "[]")) }
                .getOrDefault(JSONArray())
            val consumed = (0 until ledger.length()).map { ledger.getString(it) }.toMutableList()
            val now = ZonedDateTime.now()
            val instant = now.toInstant()
            val quiet = payload.optJSONObject("quiet")
            val pending = candidates(payload, now).filter {
                it.ledgerKey !in consumed && instant < it.expires
            }

            if (deliver) {
                val due = pending.filter { instant >= it.starts }
                    .sortedByDescending { it.kind.priority }
                val lastUrge = store.getLong("last_urge_at", Long.MIN_VALUE / 2)
                var shown: Candidate? = null
                for (candidate in due) {
                    // Once a move is due, it either delivers now or is done.
                    // A late reminder may not interrupt quiet hours.
                    consumed.add(candidate.ledgerKey)
                    if (shown != null || quietNow(quiet, now)) continue
                    if (candidate.kind != Kind.URGE &&
                        instant.toEpochMilli() - lastUrge in 0L..DAILY_USEFUL_SECONDS * 1000
                    ) continue
                    if (candidate.checkInSince?.let {
                        hasPendingCheckIn(context, it, instant)
                    } == true) continue
                    shown = candidate
                }
                val update = store.edit().putString("delivered_keys", JSONArray(consumed.takeLast(80)).toString())
                if (shown != null) {
                    update.putString("displayed_${shown.kind.name}", shown.ledgerKey)
                    if (shown.kind == Kind.URGE) update.putLong("last_urge_at", instant.toEpochMilli())
                    if (update.commit()) post(context, payload.getBoolean("private"), shown, instant)
                } else {
                    update.commit()
                }
            }

            val next = pending.filter { it.ledgerKey !in consumed }.minOfOrNull { it.starts } ?: return
            val whenMillis = maxOf(next.toEpochMilli(), System.currentTimeMillis() + 1000)
            try {
                manager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, whenMillis, alarm)
            } catch (_: SecurityException) {
                manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, whenMillis, alarm)
            }
        }

        private fun candidates(payload: JSONObject, now: ZonedDateTime): List<Candidate> {
            val output = mutableListOf<Candidate>()
            val lastDate = LocalDate.parse(payload.getString("lastDate"))
            fun time(date: LocalDate, minute: Long) =
                date.atStartOfDay().plusMinutes(minute).atZone(now.zone).toInstant()

            val days = payload.getJSONArray("days")
            val byDate = (0 until days.length()).map { days.getJSONObject(it) }
                .associateBy { it.getString("date") }
            // Include the previous and next anchor when a window crosses midnight.
            for (offset in -1L..7L) {
                val date = now.toLocalDate().plusDays(offset)
                val planned = if (date <= lastDate) date else
                    lastDate.minusDays(Math.floorMod(lastDate.toEpochDay() - date.toEpochDay(), 7L))
                val row = byDate[planned.toString()] ?: continue
                output.add(Candidate(
                    Kind.EVENING, date.toString(), time(date, row.getLong("start")),
                    time(date, row.getLong("end")), time(date, row.getLong("since")),
                    row.getString("body"),
                ))
            }
            val daily = payload.getJSONArray("daily")
            for (index in 0 until daily.length()) {
                val row = daily.getJSONObject(index)
                val date = LocalDate.parse(row.getString("date"))
                val starts = time(date, row.getLong("start"))
                output.add(Candidate(
                    Kind.DAILY, date.toString(), starts,
                    starts.plusSeconds(DAILY_USEFUL_SECONDS), null, row.getString("body"),
                ))
            }
            payload.optJSONObject("urge")?.let { row ->
                val urge = Candidate(
                    Kind.URGE, row.getString("key"), Instant.ofEpochMilli(row.getLong("start")),
                    Instant.ofEpochMilli(row.getLong("end")), Instant.ofEpochMilli(row.getLong("since")),
                    row.getString("body"),
                )
                // Let the imminent recheck take the turn even when an evening
                // alarm nominally starts a few minutes earlier.
                if (now.toInstant() < urge.expires) {
                    output.removeAll {
                        it.starts < urge.expires && it.expires > urge.starts &&
                            it.starts >= urge.starts.minusSeconds(15 * 60)
                    }
                }
                output.add(urge)
            }
            return output
        }

        private fun quietNow(quiet: JSONObject?, now: ZonedDateTime): Boolean {
            if (quiet == null) return false
            return inQuietMinutes(
                quiet.getInt("startMinutes"),
                quiet.getInt("endMinutes"),
                now.hour * 60 + now.minute,
            )
        }

        /**
         * Same rule as NotificationPrefs.inQuietHours in notification_policy.dart:
         * start inclusive, end exclusive, start == end means all day.
         */
        @JvmStatic
        internal fun inQuietMinutes(start: Int, end: Int, minute: Int): Boolean = when {
            start == end -> true
            start < end -> minute >= start && minute < end
            else -> minute >= start || minute < end
        }

        // The regular check-in's button can record an answer before Flutter loads.
        private fun hasPendingCheckIn(context: Context, start: Instant, end: Instant): Boolean {
            val folder = File(context.filesDir, "recovery")
            return listOf("check_in_answers.jsonl", "check_in_answers.draining").any { name ->
                runCatching {
                    File(folder, name).useLines { lines ->
                        lines.any { line ->
                            runCatching {
                                val value = JSONObject(line).getString("at")
                                val at = runCatching { Instant.parse(value) }
                                    .getOrElse { LocalDateTime.parse(value).atZone(ZonedDateTime.now().zone).toInstant() }
                                at >= start && at <= end
                            }.getOrDefault(false)
                        }
                    }
                }.getOrDefault(false)
            }
        }

        private fun post(context: Context, privateCopy: Boolean, candidate: Candidate, now: Instant) {
            if (Build.VERSION.SDK_INT >= 33 &&
                context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) !=
                PackageManager.PERMISSION_GRANTED
            ) return
            val manager = context.getSystemService(NotificationManager::class.java)
            val builder = if (Build.VERSION.SDK_INT >= 26) {
                manager.createNotificationChannel(
                    NotificationChannel(
                        CHANNEL, if (privateCopy) "Reminders" else "Recovery reminders",
                        NotificationManager.IMPORTANCE_DEFAULT,
                    )
                )
                Notification.Builder(context, CHANNEL)
                    .setTimeoutAfter(candidate.expires.toEpochMilli() - now.toEpochMilli())
            } else {
                @Suppress("DEPRECATION")
                Notification.Builder(context)
            }
            val title = if (privateCopy) PrivateNotifications.REMINDER else when (candidate.kind) {
                Kind.EVENING -> "Same hour. Make a different move."
                Kind.URGE -> "The urge still needs an answer"
                Kind.DAILY -> "Face today’s record"
            }
            // Private mode stays fully neutral: same "Reminder" title and body
            // as every other private notification (notification_policy.dart).
            val body = if (privateCopy) PRIVATE_BODY else candidate.body
            val label = when (candidate.kind) {
                Kind.EVENING, Kind.URGE -> if (privateCopy) "Open" else
                    if (candidate.kind == Kind.URGE) "Rate it now" else "Check in"
                Kind.DAILY -> "Open"
            }
            val open = PendingIntent.getActivity(
                context,
                candidate.kind.id,
                Intent(context, MainActivity::class.java)
                    .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
                    .putExtra(MainActivity.EXTRA_WIDGET_ACTION, candidate.action),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
            )
            manager.notify(candidate.kind.id, builder.setSmallIcon(R.drawable.ic_stat_no_lean)
                .setContentTitle(title)
                .setContentText(body)
                .setStyle(Notification.BigTextStyle().bigText(body))
                .setVisibility(if (privateCopy) Notification.VISIBILITY_PUBLIC else Notification.VISIBILITY_PRIVATE)
                .setContentIntent(open)
                .addAction(Notification.Action.Builder(R.drawable.ic_stat_no_lean, label, open).build())
                .setAutoCancel(true)
                .build())
        }
    }
}
