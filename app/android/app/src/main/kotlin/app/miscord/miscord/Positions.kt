package app.miscord.miscord

import android.Manifest
import android.app.Activity
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.os.Build
import android.os.CancellationSignal
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * "miscord/location": where the phone is, from Android's own location
 * service (GPS and the network's, no Google services), for sharing it.
 * "current" gives {latitude, longitude, accuracy} once, or an error;
 * "watch" (its argument the notification's text) sends Dart "position"
 * with each new one, and keeps doing it with Miscord in the background or
 * the screen off through [SharingService]; "unwatch" stops. The
 * notification's Stop sends Dart "stop".
 */
class Positions(private val activity: Activity, engine: FlutterEngine) {
    private val manager = activity.getSystemService(LocationManager::class.java)
    private val main = Handler(Looper.getMainLooper())
    private val channel = MethodChannel(engine.dartExecutor.binaryMessenger, "miscord/location")

    /** Waiting on the permission prompt: what to do once allowed. */
    private var allowed: (() -> Unit)? = null
    private var refused: (() -> Unit)? = null
    private var listener: LocationListener? = null

    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "current" -> withPermission(result) { current(result) }
                "watch" -> withPermission(result) {
                    watch(call.arguments as? String ?: "")
                    result.success(null)
                }
                "unwatch" -> {
                    unwatch()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        stopFromNotification = { main.post { channel.invokeMethod("stop", null) } }
    }

    private fun granted() = PERMISSIONS.any { activity.checkSelfPermission(it) == PackageManager.PERMISSION_GRANTED }

    private fun withPermission(result: MethodChannel.Result, then: () -> Unit) {
        if (granted()) return then()
        if (allowed != null) {
            result.error("busy", "Already asking", null)
            return
        }
        allowed = then
        refused = {
            result.error("denied", "Miscord isn't allowed to know where you are. Allow it in Android's settings for the app.", null)
        }
        activity.requestPermissions(PERMISSIONS, LOCATION_REQUEST)
    }

    /** The answer to the permission prompt, from MainActivity. */
    fun onPermission() {
        val then = if (granted()) allowed else refused
        allowed = null
        refused = null
        then?.invoke()
    }

    private fun providers() = listOf(LocationManager.GPS_PROVIDER, LocationManager.NETWORK_PROVIDER)
        .let { if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) listOf(LocationManager.FUSED_PROVIDER) + it else it }
        .filter { runCatching { manager.isProviderEnabled(it) }.getOrDefault(false) }

    private fun map(l: Location): Map<String, Any?> = mapOf(
        "latitude" to l.latitude,
        "longitude" to l.longitude,
        "accuracy" to if (l.hasAccuracy()) l.accuracy.toDouble() else null,
    )

    @Suppress("MissingPermission")
    private fun current(result: MethodChannel.Result) {
        val providers = providers()
        if (providers.isEmpty()) {
            result.error("off", "Location is turned off on this phone. Turn it on in Android's quick settings.", null)
            return
        }
        // A fresh enough fix the phone already has.
        val known = providers.mapNotNull { runCatching { manager.getLastKnownLocation(it) }.getOrNull() }
            .filter { System.currentTimeMillis() - it.time < 60_000 && (!it.hasAccuracy() || it.accuracy < 100f) }
            .minByOrNull { if (it.hasAccuracy()) it.accuracy else Float.MAX_VALUE }
        if (known != null) {
            result.success(map(known))
            return
        }
        var answered = false
        val cancel = CancellationSignal()
        fun answer(l: Location?) {
            if (answered) return
            answered = true
            cancel.cancel()
            if (l != null) {
                result.success(map(l))
            } else {
                result.error("none", "The phone couldn't tell where it is. Try again outside or by a window.", null)
            }
        }
        // Whichever answers first; up to half a minute for the GPS.
        main.postDelayed({ answer(null) }, 30_000)
        for (provider in providers) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                manager.getCurrentLocation(provider, cancel, activity.mainExecutor) { l -> if (l != null) answer(l) }
            } else {
                @Suppress("DEPRECATION")
                manager.requestSingleUpdate(provider, { l: Location -> answer(l) }, Looper.getMainLooper())
            }
        }
    }

    @Suppress("MissingPermission")
    private fun watch(text: String) {
        unwatch()
        val send = LocationListener { l -> channel.invokeMethod("position", map(l)) }
        listener = send
        // Every 10 s at most, or 10 m moved, from each the phone has on.
        for (provider in providers()) {
            manager.requestLocationUpdates(provider, 10_000L, 10f, send, Looper.getMainLooper())
        }
        SharingService.text = text
        try {
            activity.startForegroundService(Intent(activity, SharingService::class.java))
        } catch (e: Exception) {
            // In sight it goes on regardless; Android may stop it out of sight.
        }
    }

    private fun unwatch() {
        listener?.let { manager.removeUpdates(it) }
        listener = null
        activity.stopService(Intent(activity, SharingService::class.java))
    }

    companion object {
        const val LOCATION_REQUEST = 7501
        private val PERMISSIONS = arrayOf(Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION)

        /** Tells Dart the notification's Stop was pressed. */
        var stopFromNotification: (() -> Unit)? = null
    }
}

/**
 * While sharing where we are live: an ongoing notification saying so, with
 * Stop, which as a location service lets Android go on giving positions
 * with Miscord in the background or the screen off.
 */
class SharingService : Service() {
    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP) {
            Positions.stopFromNotification?.invoke()
            stopSelf()
            return START_NOT_STICKY
        }
        val manager = getSystemService(NotificationManager::class.java)
        if (manager.getNotificationChannel(CHANNEL) == null) {
            manager.createNotificationChannel(
                NotificationChannel(CHANNEL, "Live location", NotificationManager.IMPORTANCE_LOW).apply {
                    description = "Shown while you're sharing where you are"
                    setShowBadge(false)
                }
            )
        }
        val open = PendingIntent.getActivity(
            this, 0,
            Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val stop = PendingIntent.getService(
            this, 1, Intent(this, SharingService::class.java).setAction(ACTION_STOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val notification = Notification.Builder(this, CHANNEL)
            .setSmallIcon(R.drawable.ic_notification)
            .setContentTitle(text.ifEmpty { "Sharing your location" })
            .setContentIntent(open)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .addAction(Notification.Action.Builder(null, "Stop", stop).build())
            .build()
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                startForeground(NOTIFICATION_ID, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION)
            } else {
                startForeground(NOTIFICATION_ID, notification)
            }
        } catch (e: Exception) {
            stopSelf()
        }
        return START_NOT_STICKY
    }

    companion object {
        private const val CHANNEL = "live_location"
        private const val NOTIFICATION_ID = 7502
        private const val ACTION_STOP = "app.miscord.miscord.STOP_SHARING_LOCATION"
        var text = ""
    }
}
