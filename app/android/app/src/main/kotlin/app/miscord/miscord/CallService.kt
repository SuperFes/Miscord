package app.miscord.miscord

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.media.AudioDeviceCallback
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper

/**
 * Keeps a call going with the screen off or the app in the background: a
 * foreground service with an ongoing notification (Disconnect hangs up).
 * While it runs, the phone is in communication mode, so the microphone
 * gets its echo cancellation, and the sound goes to a headset when there
 * is one, otherwise to the speaker, as in Discord.
 */
class CallService : Service() {
    private val audio by lazy { getSystemService(AudioManager::class.java) }
    private var routing: AudioDeviceCallback? = null
    private var bluetooth = false

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_HANG_UP) {
            hangUp()
            stopSelf()
            return START_NOT_STICKY
        }
        val place = intent?.getStringExtra(EXTRA_PLACE) ?: ""
        val notification = notification(place)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            // Recording in the background needs the microphone type, which
            // Android only allows with the permission; without it the call
            // only plays.
            val mic = checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED
            val type = if (mic) {
                ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE or ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK
            } else {
                ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK
            }
            startForeground(NOTIFICATION_ID, notification, type)
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }
        if (routing == null) startRouting()
        return START_NOT_STICKY
    }

    // Swiped away from the recent apps: nobody is left to hang up.
    override fun onTaskRemoved(rootIntent: Intent?) {
        hangUp()
        stopSelf()
    }

    override fun onDestroy() {
        stopRouting()
        super.onDestroy()
    }

    private fun notification(place: String): Notification {
        val manager = getSystemService(NotificationManager::class.java)
        if (manager.getNotificationChannel(CHANNEL) == null) {
            manager.createNotificationChannel(
                NotificationChannel(CHANNEL, "Voice calls", NotificationManager.IMPORTANCE_LOW).apply {
                    description = "Shown while you're in a voice channel"
                    setShowBadge(false)
                }
            )
        }
        val open = PendingIntent.getActivity(
            this, 0,
            Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val hangUp = PendingIntent.getService(
            this, 1,
            Intent(this, CallService::class.java).setAction(ACTION_HANG_UP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        return Notification.Builder(this, CHANNEL)
            .setSmallIcon(R.drawable.ic_notification)
            .setContentTitle("Voice connected")
            .setContentText(place)
            .setContentIntent(open)
            .setOngoing(true)
            .setCategory(Notification.CATEGORY_CALL)
            .addAction(Notification.Action.Builder(null, "Disconnect", hangUp).build())
            .build()
    }

    private fun startRouting() {
        audio.mode = AudioManager.MODE_IN_COMMUNICATION
        route()
        val callback = object : AudioDeviceCallback() {
            override fun onAudioDevicesAdded(added: Array<out AudioDeviceInfo>) = route()
            override fun onAudioDevicesRemoved(removed: Array<out AudioDeviceInfo>) = route()
        }
        audio.registerAudioDeviceCallback(callback, Handler(Looper.getMainLooper()))
        routing = callback
    }

    private fun stopRouting() {
        routing?.let { audio.unregisterAudioDeviceCallback(it) }
        routing = null
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            audio.clearCommunicationDevice()
        } else {
            @Suppress("DEPRECATION")
            audio.isSpeakerphoneOn = false
            if (bluetooth) {
                @Suppress("DEPRECATION")
                audio.stopBluetoothSco()
                bluetooth = false
            }
        }
        audio.mode = AudioManager.MODE_NORMAL
    }

    /** The best of what's plugged in: a headset, otherwise the speaker. */
    private fun route() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val devices = audio.availableCommunicationDevices
            val best = PREFERRED.firstNotNullOfOrNull { type -> devices.firstOrNull { it.type == type } }
            if (best != null && audio.communicationDevice?.id != best.id) audio.setCommunicationDevice(best)
            return
        }
        val outputs = audio.getDevices(AudioManager.GET_DEVICES_OUTPUTS).map { it.type }
        val wired = outputs.any { it in WIRED }
        val sco = outputs.contains(AudioDeviceInfo.TYPE_BLUETOOTH_SCO)
        @Suppress("DEPRECATION")
        when {
            wired -> audio.isSpeakerphoneOn = false
            sco -> {
                audio.isSpeakerphoneOn = false
                if (!bluetooth) {
                    audio.startBluetoothSco()
                    audio.isBluetoothScoOn = true
                    bluetooth = true
                }
            }
            else -> audio.isSpeakerphoneOn = true
        }
    }

    // Leaves the call in Rust (miscord_bridge's android.rs), for when Dart
    // can't: the notification's Disconnect, or the app swiped away.
    private external fun hangUp()

    companion object {
        private const val CHANNEL = "calls"
        private const val NOTIFICATION_ID = 7001
        private const val EXTRA_PLACE = "place"
        private const val ACTION_HANG_UP = "app.miscord.miscord.HANG_UP"

        private val WIRED = listOf(
            AudioDeviceInfo.TYPE_WIRED_HEADSET,
            AudioDeviceInfo.TYPE_WIRED_HEADPHONES,
            AudioDeviceInfo.TYPE_USB_HEADSET,
        )
        private val PREFERRED = listOf(
            AudioDeviceInfo.TYPE_BLE_HEADSET,
            AudioDeviceInfo.TYPE_BLUETOOTH_SCO,
        ) + WIRED + AudioDeviceInfo.TYPE_BUILTIN_SPEAKER

        /** Shows the call in [place], e.g. "General / My Server". */
        fun start(context: Context, place: String) {
            context.startForegroundService(Intent(context, CallService::class.java).putExtra(EXTRA_PLACE, place))
        }

        fun stop(context: Context) {
            context.stopService(Intent(context, CallService::class.java))
        }
    }
}
