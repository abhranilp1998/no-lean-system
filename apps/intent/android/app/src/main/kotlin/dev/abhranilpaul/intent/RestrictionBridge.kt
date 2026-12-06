package dev.abhranilpaul.intent

import android.Manifest
import android.app.AppOpsManager
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Process
import android.os.SystemClock
import android.provider.Settings
import android.telecom.TelecomManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject

object RestrictionStorage {
    private fun prefs(context: Context) = context.getSharedPreferences("intent_restrictions_v1", Context.MODE_PRIVATE)
    fun bootId(context: Context): String = Settings.Global.getInt(context.contentResolver, Settings.Global.BOOT_COUNT, -1).toString()
    fun read(context: Context): FocusPolicy? = try {
        val raw = prefs(context).getString("policy", null)
        if (raw == null) null else decode(JSONObject(raw))
    } catch (_: Exception) { null }
    fun write(context: Context, json: JSONObject) {
        check(prefs(context).edit().putString("policy", json.toString()).commit()) { "Policy could not be saved" }
    }
    fun decode(json: JSONObject): FocusPolicy {
        require(json.getInt("version") in 1..2)
        val array = json.getJSONArray("packages")
        val packages = (0 until array.length()).map { array.getString(it) }.toSet()
        require(packages.size <= 50)
        val grants = json.getJSONObject("grants")
        val values = grants.keys().asSequence().associateWith { grants.getLong(it) }
        require(values.keys.all { it in packages })
        val rules = json.optJSONArray("schedules")
        val schedules = if (rules == null) emptyList() else (0 until rules.length()).map { index ->
            val rule = rules.getJSONObject(index)
            val days = rule.getJSONArray("weekdays")
            val apps = rule.getJSONArray("packages")
            SchedulePolicy(rule.getString("id"), rule.getString("name"), (0 until days.length()).map { days.getInt(it) }.toSet(),
                rule.getInt("startMinute"), rule.getInt("endMinute"), rule.getBoolean("enabled"),
                (0 until apps.length()).map { apps.getString(it) }.toSet(), if (rule.isNull("skippedDate")) null else rule.getString("skippedDate"))
        }
        require(schedules.size <= 20 && schedules.map { it.id }.toSet().size == schedules.size)
        return FocusPolicy(json.getLong("revision"), json.getBoolean("enabled"), json.getString("sessionId"),
            json.getString("title"), json.getString("bootId"), json.getLong("deadlineElapsedMs"), packages, values, schedules)
    }
}

object AppCatalog {
    fun essential(context: Context): Set<String> {
        val pm = context.packageManager
        val queries = listOf(
            Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME),
            Intent(Intent.ACTION_DIAL, Uri.parse("tel:112")),
            Intent(Intent.ACTION_VIEW, Uri.parse("geo:0,0")),
            Intent(Settings.ACTION_SETTINGS),
        )
        val packages = queries.flatMap { intent -> pm.queryIntentActivities(intent, 0).map { it.activityInfo.packageName } }.toMutableSet()
        packages.add(context.packageName)
        (context.getSystemService(Context.TELECOM_SERVICE) as? TelecomManager)?.defaultDialerPackage?.let { packages.add(it) }
        return packages
    }
    fun apps(context: Context): List<Map<String, Any>> {
        val essential = essential(context)
        return context.packageManager.queryIntentActivities(Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER), 0)
            .distinctBy { it.activityInfo.packageName }
            .map { info -> mapOf("package" to info.activityInfo.packageName,
                "label" to info.loadLabel(context.packageManager).toString(),
                "protected" to (info.activityInfo.packageName in essential || FocusPolicy.alwaysEssential(info.activityInfo.packageName))) }
            .sortedBy { it["label"].toString().lowercase() }
    }
}

class RestrictionBridge(private val activity: FlutterActivity, messenger: io.flutter.plugin.common.BinaryMessenger) {
    init { MethodChannel(messenger, "intent/restrictions").setMethodCallHandler(::handle) }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "status" -> result.success(status(activity))
                "apps" -> result.success(AppCatalog.apps(activity))
                "requestAccess" -> {
                    when (call.arguments as String) {
                        "usage" -> activity.startActivity(Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS, Uri.parse("package:${activity.packageName}")))
                        "overlay" -> activity.startActivity(Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION, Uri.parse("package:${activity.packageName}")))
                        "notifications" -> if (Build.VERSION.SDK_INT >= 33) activity.requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 812)
                        else -> error("Unknown permission")
                    }
                    result.success(null)
                }
                "apply" -> {
                    val json = JSONObject(call.arguments as Map<*, *>)
                    val policy = RestrictionStorage.decode(json)
                    val previous = RestrictionStorage.read(activity)
                    require(policy.revision >= (previous?.revision ?: -1)) { "Stale policy" }
                    if (policy.enabled || policy.schedules.any { it.enabled && it.packages.isNotEmpty() }) {
                        require(accessReady(activity)) { "Permission required" }
                        require(policy.bootId == RestrictionStorage.bootId(activity)) { "Different boot" }
                        val now = SystemClock.elapsedRealtime()
                        if (policy.enabled) require(policy.deadline > now && policy.deadline - now <= 10800000L)
                        val essential = AppCatalog.essential(activity)
                        require((policy.packages + policy.schedules.flatMap { it.packages }).none { it in essential || FocusPolicy.alwaysEssential(it) }) { "Essential app" }
                        require(policy.grants.values.all { it <= now + 300000L }) { "Invalid break" }
                    }
                    RestrictionStorage.write(activity, json)
                    if (policy.armed(SystemClock.elapsedRealtime(), RestrictionStorage.bootId(activity))) {
                        val intent = Intent(activity, FocusRestrictionService::class.java)
                        if (Build.VERSION.SDK_INT >= 26) activity.startForegroundService(intent) else activity.startService(intent)
                    } else {
                        activity.stopService(Intent(activity, FocusRestrictionService::class.java))
                    }
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        } catch (error: Exception) {
            result.error("intent_restrictions", error.message ?: "Native operation failed", null)
        }
    }

    companion object {
        fun usage(context: Context): Boolean {
            val ops = context.getSystemService(Context.APP_OPS_SERVICE) as AppOpsManager
            return ops.checkOpNoThrow(AppOpsManager.OPSTR_GET_USAGE_STATS, Process.myUid(), context.packageName) == AppOpsManager.MODE_ALLOWED
        }
        fun notifications(context: Context): Boolean =
            (context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager).areNotificationsEnabled()
        fun accessReady(context: Context): Boolean = usage(context) && Settings.canDrawOverlays(context) && notifications(context)
        fun status(context: Context): Map<String, Any> {
            val wall = System.currentTimeMillis()
            val local = LocalMoment.at(wall)
            return mapOf("localDateKey" to local.dateKey, "previousDateKey" to local.previousDateKey, "weekday" to local.weekday,
                "minute" to local.minute, "timeZone" to local.zone,
            "utcMs" to wall, "elapsedMs" to SystemClock.elapsedRealtime(),
            "bootId" to RestrictionStorage.bootId(context), "usageAccess" to usage(context),
            "overlay" to Settings.canDrawOverlays(context), "notifications" to notifications(context),
            "running" to (FocusRestrictionService.current != null),
            "heartbeatElapsedMs" to FocusRestrictionService.heartbeat,
            "revision" to (RestrictionStorage.read(context)?.revision ?: -1L),
        )
        }
    }
}
