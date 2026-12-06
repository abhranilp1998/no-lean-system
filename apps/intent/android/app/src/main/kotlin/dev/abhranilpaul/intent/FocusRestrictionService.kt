package dev.abhranilpaul.intent

import android.app.*
import android.app.usage.UsageEvents
import android.app.usage.UsageStatsManager
import android.content.Intent
import android.graphics.Color
import android.graphics.PixelFormat
import android.os.*
import android.view.Gravity
import android.view.WindowManager
import android.widget.*

/** User-armed overlay, scoped to one saved session. Never writes Flutter history. */
class FocusRestrictionService : Service() {
    private val handler = Handler(Looper.getMainLooper())
    private var overlay: android.view.View? = null
    private var shownPackage: String? = null
    private var foreground = ""
    private var since = System.currentTimeMillis() - 120000L
    private val poll = object : Runnable {
        override fun run() {
            try {
                val policy = RestrictionStorage.read(this@FocusRestrictionService)
                val elapsed = SystemClock.elapsedRealtime()
                if (policy == null || !policy.active(elapsed, RestrictionStorage.bootId(this@FocusRestrictionService)) ||
                    !RestrictionBridge.accessReady(this@FocusRestrictionService)) {
                    stopSelf()
                    return
                }
                val now = System.currentTimeMillis()
                val stats = getSystemService(USAGE_STATS_SERVICE) as UsageStatsManager
                val events = stats.queryEvents(minOf(since, now - 1000L), now)
                val event = UsageEvents.Event()
                while (events.hasNextEvent()) {
                    events.getNextEvent(event)
                    if (event.eventType == UsageEvents.Event.ACTIVITY_RESUMED) foreground = event.packageName ?: ""
                }
                since = now - 100L
                val screenOn = (getSystemService(POWER_SERVICE) as PowerManager).isInteractive
                val locked = (getSystemService(KEYGUARD_SERVICE) as KeyguardManager).isKeyguardLocked
                if (screenOn && !locked && policy.blocks(foreground, elapsed, RestrictionStorage.bootId(this@FocusRestrictionService), AppCatalog.essential(this@FocusRestrictionService))) {
                    show(policy, foreground)
                } else hide()
                heartbeat = elapsed
                handler.postDelayed(this, 750L)
            } catch (_: Exception) { stopSelf() }
        }
    }

    override fun onCreate() { super.onCreate(); current = this }
    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        try {
            val manager = getSystemService(NOTIFICATION_SERVICE) as NotificationManager
            if (Build.VERSION.SDK_INT >= 26) manager.createNotificationChannel(
                NotificationChannel("intent_focus", "Active focus session", NotificationManager.IMPORTANCE_LOW))
            val open = PendingIntent.getActivity(this, 0, Intent(this, MainActivity::class.java), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
            val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(this, "intent_focus") else Notification.Builder(this)
            startForeground(201, builder.setContentTitle("Intent focus session")
                .setContentText("Selected-app restrictions are armed. Open Intent to pause or finish.")
                .setSmallIcon(android.R.drawable.ic_lock_idle_lock).setOngoing(true).setContentIntent(open).build())
            handler.removeCallbacks(poll)
            handler.post(poll)
        } catch (_: Exception) { stopSelf() }
        return START_STICKY
    }

    private fun show(policy: FocusPolicy, pkg: String) {
        if (shownPackage == pkg && overlay != null) return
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
        text("Intent · Focus in progress", 20f)
        text(policy.title, 28f)
        text("You chose to pause this app during your session. Return to your intention, or open Intent for a timed break for this app.", 18f)
        content.addView(Button(this).apply {
            text = "Open Intent / take a break"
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
        shownPackage = pkg
    }
    private fun dp(value: Int) = (value * resources.displayMetrics.density).toInt()
    private fun hide() {
        overlay?.let { try { (getSystemService(WINDOW_SERVICE) as WindowManager).removeView(it) } catch (_: Exception) {} }
        overlay = null; shownPackage = null
    }
    override fun onDestroy() {
        handler.removeCallbacks(poll); hide(); current = null; heartbeat = 0
        super.onDestroy()
    }
    override fun onBind(intent: Intent?) = null
    companion object { @Volatile var current: FocusRestrictionService? = null; @Volatile var heartbeat = 0L }
}
