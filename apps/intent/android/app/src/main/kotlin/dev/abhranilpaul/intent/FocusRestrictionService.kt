package dev.abhranilpaul.intent

import android.app.*
import android.app.usage.UsageEvents
import android.app.usage.UsageStatsManager
import android.content.Intent
import android.content.Context
import android.content.BroadcastReceiver
import android.content.IntentFilter
import java.util.TimeZone
import android.graphics.Color
import android.graphics.PixelFormat
import android.os.*
import android.view.Gravity
import android.view.WindowManager
import android.widget.*

/** User-armed overlay for independent session/schedule owners. Never writes history. */
class FocusRestrictionService : Service() {
    private val handler = Handler(Looper.getMainLooper())
    private var overlay: android.view.View? = null
    private var shownPackage: String? = null
    private var foreground = ""
    private var activeWindow = false
    private val clockReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) { TimeZone.setDefault(null); activeWindow = false; handler.removeCallbacks(poll); handler.post(poll) }
    }
    private var since = System.currentTimeMillis() - 120000L
    private val poll = object : Runnable {
        override fun run() {
            try {
                val policy = RestrictionStorage.read(this@FocusRestrictionService)
                val elapsed = SystemClock.elapsedRealtime()
                if (policy == null || !policy.armed(elapsed, RestrictionStorage.bootId(this@FocusRestrictionService)) ||
                    !RestrictionBridge.accessReady(this@FocusRestrictionService)) {
                    stopSelf()
                    return
                }
                val now = System.currentTimeMillis()
                val local = LocalMoment.at(now)
                if (!policy.anyActive(elapsed, RestrictionStorage.bootId(this@FocusRestrictionService), local)) {
                    hide(); activeWindow = false; foreground = ""; heartbeat = elapsed; handler.postDelayed(this, 5000L); return
                }
                val stats = getSystemService(USAGE_STATS_SERVICE) as UsageStatsManager
                // A window can open while an app has stayed foreground for hours.
                // Recover its last resume once on activation, then use incremental
                // reads. Never scan history on each idle schedule tick.
                val from = if (activeWindow) minOf(since, now - 1000L) else now - 86400000L
                val events = stats.queryEvents(from, now)
                val event = UsageEvents.Event()
                while (events.hasNextEvent()) {
                    events.getNextEvent(event)
                    if (event.eventType == UsageEvents.Event.ACTIVITY_RESUMED) foreground = event.packageName ?: ""
                }
                activeWindow = true
                since = now - 100L
                val screenOn = (getSystemService(POWER_SERVICE) as PowerManager).isInteractive
                val locked = (getSystemService(KEYGUARD_SERVICE) as KeyguardManager).isKeyguardLocked
                val owners = policy.owners(foreground, elapsed, RestrictionStorage.bootId(this@FocusRestrictionService), AppCatalog.essential(this@FocusRestrictionService), local)
                if (screenOn && !locked && owners.isNotEmpty()) {
                    show(owners, foreground)
                } else hide()
                heartbeat = elapsed
                handler.postDelayed(this, 750L)
            } catch (_: Exception) { stopSelf() }
        }
    }

    override fun onCreate() {
        super.onCreate(); current = this
        val filter = IntentFilter().apply { addAction(Intent.ACTION_TIME_CHANGED); addAction(Intent.ACTION_TIMEZONE_CHANGED) }
        if (Build.VERSION.SDK_INT >= 33) registerReceiver(clockReceiver, filter, Context.RECEIVER_NOT_EXPORTED) else registerReceiver(clockReceiver, filter)
    }
    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        try {
            val manager = getSystemService(NOTIFICATION_SERVICE) as NotificationManager
            if (Build.VERSION.SDK_INT >= 26) manager.createNotificationChannel(
                NotificationChannel("intent_focus", "Active focus session", NotificationManager.IMPORTANCE_LOW))
            val open = PendingIntent.getActivity(this, 0, Intent(this, MainActivity::class.java), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
            val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(this, "intent_focus") else Notification.Builder(this)
            startForeground(201, builder.setContentTitle("Intent restrictions armed")
                .setContentText("Sessions or recurring schedules are armed. Open Intent to manage them.")
                .setSmallIcon(android.R.drawable.ic_lock_idle_lock).setOngoing(true).setContentIntent(open).build())
            handler.removeCallbacks(poll)
            handler.post(poll)
        } catch (_: Exception) { stopSelf() }
        return START_STICKY
    }

    private fun show(owners: List<String>, pkg: String) {
        val key = pkg + owners.joinToString("|")
        if (shownPackage == key && overlay != null) return
        hide()
        val content = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(28), dp(28), dp(28), dp(28))
            setBackgroundColor(Color.rgb(247, 248, 243))
        }
        fun text(value: String, size: Float) { content.addView(TextView(this).apply {
            this.text = value; textSize = size; setTextColor(Color.rgb(23, 60, 53)); setPadding(0, dp(12), 0, dp(12))
        }) }
        text("Intent · Protected by your plans", 20f)
        text(owners.joinToString("\n"), 26f)
        text("This app matches the plans listed above. Session breaks affect only the session. Manage or skip schedule occurrences in Context rules.", 18f)
        content.addView(Button(this).apply {
            text = "Open Intent / manage rules"
            setOnClickListener {
                hide()
                startActivity(Intent(this@FocusRestrictionService, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP))
            }
        })
        content.addView(Button(this).apply {
            text = "Go home"
            setOnClickListener {
                hide()
                startActivity(Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            }
        })
        val scroll = ScrollView(this).apply { isFillViewport = true; addView(content) }
        val type = if (Build.VERSION.SDK_INT >= 26) WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY else WindowManager.LayoutParams.TYPE_PHONE
        val params = WindowManager.LayoutParams(WindowManager.LayoutParams.MATCH_PARENT, WindowManager.LayoutParams.MATCH_PARENT,
            type, WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE, PixelFormat.OPAQUE)
        (getSystemService(WINDOW_SERVICE) as WindowManager).addView(scroll, params)
        overlay = scroll
        shownPackage = key
    }
    private fun dp(value: Int) = (value * resources.displayMetrics.density).toInt()
    private fun hide() {
        overlay?.let { try { (getSystemService(WINDOW_SERVICE) as WindowManager).removeView(it) } catch (_: Exception) {} }
        overlay = null; shownPackage = null
    }
    override fun onDestroy() {
        handler.removeCallbacks(poll); try { unregisterReceiver(clockReceiver) } catch (_: Exception) {}; hide(); current = null; heartbeat = 0
        super.onDestroy()
    }
    override fun onBind(intent: Intent?) = null
    companion object { @Volatile var current: FocusRestrictionService? = null; @Volatile var heartbeat = 0L }
}
