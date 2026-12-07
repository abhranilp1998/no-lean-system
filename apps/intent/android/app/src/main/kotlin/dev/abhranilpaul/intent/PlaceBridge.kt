package dev.abhranilpaul.intent

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.os.*
import io.flutter.embedding.android.FlutterActivity
import io.flutter.plugin.common.MethodChannel

/** Foreground, one-shot observations only. No geofence or history writer. */
class PlaceBridge(private val activity: FlutterActivity, messenger: io.flutter.plugin.common.BinaryMessenger) {
    var foreground = false
    private var pending: MethodChannel.Result? = null
    private var permission: MethodChannel.Result? = null
    private var signal: CancellationSignal? = null
    private var listener: LocationListener? = null
    private val handler = Handler(Looper.getMainLooper())
    private val manager get() = activity.getSystemService(Context.LOCATION_SERVICE) as LocationManager
    private val timeout = Runnable { complete(null) }
    init {
        MethodChannel(messenger, "intent/places").setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "requestAccess" -> {
                        if (allowed()) result.success(true)
                        else if (permission != null) result.error("busy", "An access request is already open", null)
                        else { permission = result; activity.requestPermissions(arrayOf(Manifest.permission.ACCESS_COARSE_LOCATION, Manifest.permission.ACCESS_FINE_LOCATION), 813) }
                    }
                    "check" -> check(result)
                    "cancel" -> { complete(null); result.success(null) }
                    else -> result.notImplemented()
                }
            } catch (error: Exception) { if (pending === result) complete(null) else result.error("location", "Location is unavailable", null) }
        }
    }
    private fun fine() = activity.checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED
    private fun allowed() = fine() || activity.checkSelfPermission(Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED
    fun permissionResult(code: Int) { if (code == 813) { permission?.success(allowed()); permission = null } }
    fun background() { foreground = false; complete(null) }
    private fun complete(location: Location?) {
        val result = pending ?: return
        pending = null
        handler.removeCallbacks(timeout); try { signal?.cancel() } catch (_: Exception) {}; signal = null
        listener?.let { try { manager.removeUpdates(it) } catch (_: Exception) {} }; listener = null
        if (!foreground || location == null || !location.hasAccuracy()) { result.success(null); return }
        result.success(mapOf("latitude" to location.latitude, "longitude" to location.longitude,
            "accuracy" to location.accuracy.toDouble(), "elapsedMs" to location.elapsedRealtimeNanos / 1000000L,
            "bootId" to RestrictionStorage.bootId(activity)))
    }
    private fun check(result: MethodChannel.Result) {
        if (!foreground || !allowed()) { result.success(null); return }
        if (pending != null) { result.error("busy", "A check is already running", null); return }
        pending = result
        val providers = manager.getProviders(true).filter { fine() || it != LocationManager.GPS_PROVIDER }
        val now = SystemClock.elapsedRealtime()
        val cached = providers.mapNotNull { try { manager.getLastKnownLocation(it) } catch (_: Exception) { null } }
            .filter { it.hasAccuracy() && now - it.elapsedRealtimeNanos / 1000000L in 0..120000 }
            .maxByOrNull { it.elapsedRealtimeNanos }
        if (cached != null) { complete(cached); return }
        // Prefer standalone GPS for a precise, offline check; a fused provider
        // can otherwise wait for network-dependent input on some devices.
        val candidates = if (fine()) listOf(LocationManager.GPS_PROVIDER, "fused", LocationManager.NETWORK_PROVIDER)
            else listOf("fused", LocationManager.NETWORK_PROVIDER)
        val provider = candidates.firstOrNull { it in providers }
        if (provider == null) { complete(null); return }
        handler.postDelayed(timeout, 15000)
        if (Build.VERSION.SDK_INT >= 30) {
            signal = CancellationSignal()
            manager.getCurrentLocation(provider, signal, activity.mainExecutor) { fix -> if (pending === result) complete(fix) }
        } else {
            val callback = object : LocationListener {
                override fun onLocationChanged(location: Location) { if (pending === result) complete(location) }
                override fun onStatusChanged(provider: String?, status: Int, extras: Bundle?) {}
                override fun onProviderEnabled(provider: String) {}
                override fun onProviderDisabled(provider: String) { complete(null) }
            }
            listener = callback
            manager.requestSingleUpdate(provider, callback, Looper.getMainLooper())
        }
    }
}
