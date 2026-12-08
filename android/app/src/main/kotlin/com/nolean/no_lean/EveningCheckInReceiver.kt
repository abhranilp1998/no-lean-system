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
import org.json.JSONObject
import java.io.File
import java.time.Instant
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.ZonedDateTime

/** Owns Android delivery and expiry. Dart supplies a rolling calendar of
 * local wall-clock windows with privacy-filtered copy. No free text or
 * recovery database crosses this channel. */
class EveningCheckInReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        schedule(context, tryDeliver = intent.action == DELIVER)
    }

    companion object {
        private const val DELIVER = "com.nolean.no_lean.EVENING_CHECK_IN"
        private const val CHANNEL = "reality_evening_v1"
        private const val ID = 847

        private fun prefs(context: Context) =
            context.getSharedPreferences("evening_check_in", Context.MODE_PRIVATE)

        fun replace(context: Context, plan: String) {
            val store = prefs(context)
            val previous = store.getString("plan", null)
            val beforePrivate = previous?.let { JSONObject(it).getBoolean("private") }
            val payload = JSONObject(plan)
            if (beforePrivate != payload.getBoolean("private") ||
                payload.getJSONArray("days").length() == 0
            ) {
                context.getSystemService(NotificationManager::class.java).cancel(ID)
            }
            if (store.edit().putString("plan", plan).commit()) schedule(context)
        }

        private fun schedule(context: Context, tryDeliver: Boolean = false) {
            val store = prefs(context)
            val alarm = PendingIntent.getBroadcast(
                context, ID, Intent(context, EveningCheckInReceiver::class.java).setAction(DELIVER),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
            )
            val manager = context.getSystemService(AlarmManager::class.java)
            manager.cancel(alarm)
            val payload = store.getString("plan", null)?.let(::JSONObject) ?: return
            val days = payload.getJSONArray("days")
            val lastDate = LocalDate.parse(payload.getString("lastDate"))
            val now = ZonedDateTime.now()
            val today = now.toLocalDate()
            val lastDelivered = store.getString("delivered", "")
            val byDate = (0 until days.length()).map { days.getJSONObject(it) }
                .associateBy { it.getString("date") }
            // Evaluate the previous/next anchor too when a window crosses midnight.
            for (offset in -1L..7L) {
                val date = today.plusDays(offset)
                if (date.toString() == lastDelivered) continue
                val plannedDate = if (date <= lastDate) date else
                    lastDate.minusDays(Math.floorMod(lastDate.toEpochDay() - date.toEpochDay(), 7L))
                val day = byDate[plannedDate.toString()] ?: continue
                fun at(key: String) = date.atStartOfDay()
                    .plusMinutes(day.getLong(key)).atZone(now.zone).toInstant()
                val start = at("start")
                val end = at("end")
                val instant = now.toInstant()
                if (instant >= end) continue
                if (tryDeliver && instant >= start) {
                    store.edit().putString("delivered", date.toString()).commit()
                    if (!hasPendingCheckIn(context, at("since"), instant)) {
                        post(context, payload, day)
                    }
                    continue
                }
                val due = maxOf(start.toEpochMilli(), System.currentTimeMillis() + 1000)
                try {
                    manager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, due, alarm)
                } catch (_: SecurityException) {
                    manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, due, alarm)
                }
                return
            }
        }

        // Notification button answers may be queued while Flutter is closed.
        private fun hasPendingCheckIn(context: Context, start: Instant, end: Instant): Boolean {
            val folder = File(context.filesDir, "recovery")
            return listOf("check_in_answers.jsonl", "check_in_answers.draining").any { name ->
                runCatching {
                    File(folder, name).useLines { lines ->
                        lines.any { line ->
                            runCatching {
                                val entry = JSONObject(line)
                                val value = entry.getString("at")
                                val at = runCatching { Instant.parse(value) }
                                    .getOrElse { LocalDateTime.parse(value).atZone(ZonedDateTime.now().zone).toInstant() }
                                at >= start && at < end
                            }.getOrDefault(false)
                        }
                    }
                }.getOrDefault(false)
            }
        }

        private fun post(context: Context, payload: JSONObject, day: JSONObject) {
            if (Build.VERSION.SDK_INT >= 33 &&
                context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) !=
                PackageManager.PERMISSION_GRANTED
            ) return
            val manager = context.getSystemService(NotificationManager::class.java)
            val builder = if (Build.VERSION.SDK_INT >= 26) {
                manager.createNotificationChannel(
                    NotificationChannel(
                        CHANNEL,
                        if (payload.getBoolean("private")) "Reminders" else "Evening check-in",
                        NotificationManager.IMPORTANCE_DEFAULT
                    )
                )
                Notification.Builder(context, CHANNEL)
            } else {
                @Suppress("DEPRECATION")
                Notification.Builder(context)
            }
            val body = day.getString("body")
            val open = PendingIntent.getActivity(
                context, ID, Intent(context, MainActivity::class.java),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
            )
            manager.notify(ID, builder.setSmallIcon(R.drawable.ic_stat_no_lean)
                .setContentTitle(payload.getString("title"))
                .setContentText(body)
                .setStyle(Notification.BigTextStyle().bigText(body))
                .setVisibility(if (payload.getBoolean("private")) Notification.VISIBILITY_PUBLIC else Notification.VISIBILITY_PRIVATE)
                .setContentIntent(open)
                .setAutoCancel(true)
                .build())
        }
    }
}
