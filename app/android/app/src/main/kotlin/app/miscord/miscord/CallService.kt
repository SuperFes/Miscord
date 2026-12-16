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
 * is one, otherwise to the speaker, as in Discord. While the screen is
 * shared it's a mediaProjection service too, as Android needs for
 * [ScreenCapture], and while the camera's filming a camera one, so the
 * call keeps seeing us with Miscord in the background or the screen off.
 */
class CallService : Service() {
    private val audio by lazy { getSystemService(AudioManager::class.java) }
    private var routing: AudioDeviceCallback? = null
    private var bluetooth = false
    private var place = ""

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_HANG_UP) {
            inCall = false
            hangUp()
            stopSelf()
            return START_NOT_STICKY
        }
        when (intent?.action) {
            ACTION_SHARE -> {
                @Suppress("DEPRECATION")
                val data = intent.getParcelableExtra<Intent>(EXTRA_DATA)
                if (data == null) {
                    ScreenCapture.started?.invoke(false)
                    return START_NOT_STICKY
                }
                // The type first: Android 14 hands out the projection only then.
                try {
                    foreground(sharing = true)
                } catch (e: SecurityException) {
                    ScreenCapture.started?.invoke(false)
                    return START_NOT_STICKY
                }
                ScreenCapture.start(this, intent.getIntExtra(EXTRA_RESULT, 0), data)
                if (!ScreenCapture.capturing) foreground(sharing = false)
            }
            ACTION_UNSHARE -> {
                ScreenCapture.stop()
                foreground(sharing = false)
            }
            ACTION_CAMERA -> foreground(sharing = ScreenCapture.capturing)
            else -> {
                place = intent?.getStringExtra(EXTRA_PLACE) ?: ""
                foreground(sharing = ScreenCapture.capturing)
                if (routing == null) startRouting()
            }
        }
        return START_NOT_STICKY
    }

    private fun foreground(sharing: Boolean) {
        val notification = notification(place)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            // Recording in the background needs the microphone type, which
            // Android only allows with the permission; without it the call
            // only plays.
            val mic = checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED
            var type = ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK
            if (mic) type = type or ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE
            if (sharing) type = type or ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROJECTION
            // Filming in the background likewise needs the camera type,
            // which Android 14 hands out only while Miscord's in sight, as
            // when the camera's turned on; refused, the call goes on
            // without it, and Android takes the camera in the background.
            val camera = filming && Build.VERSION.SDK_INT >= Build.VERSION_CODES.R &&
                checkSelfPermission(Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED
            if (camera) {
                try {
                    startForeground(NOTIFICATION_ID, notification, type or ServiceInfo.FOREGROUND_SERVICE_TYPE_CAMERA)
                    return
                } catch (e: SecurityException) {
                    // As below, without it.
                }
            }
            startForeground(NOTIFICATION_ID, notification, type)
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }
    }

    // Swiped away from the recent apps: nobody is left to hang up.
    override fun onTaskRemoved(rootIntent: Intent?) {
        inCall = false
        hangUp()
        stopSelf()
    }

    override fun onDestroy() {
        if (ScreenCapture.capturing) {
            ScreenCapture.stop()
            ScreenCapture.ended?.invoke()
        }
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
        private const val ACTION_SHARE = "app.miscord.miscord.SHARE_SCREEN"
        private const val ACTION_UNSHARE = "app.miscord.miscord.UNSHARE_SCREEN"
        private const val ACTION_CAMERA = "app.miscord.miscord.CAMERA"
        private const val EXTRA_RESULT = "result"
        private const val EXTRA_DATA = "data"

        private val WIRED = listOf(
            AudioDeviceInfo.TYPE_WIRED_HEADSET,
            AudioDeviceInfo.TYPE_WIRED_HEADPHONES,
            AudioDeviceInfo.TYPE_USB_HEADSET,
        )
        private val PREFERRED = listOf(
            AudioDeviceInfo.TYPE_BLE_HEADSET,
            AudioDeviceInfo.TYPE_BLUETOOTH_SCO,
        ) + WIRED + AudioDeviceInfo.TYPE_BUILTIN_SPEAKER

        /**
         * In a call: between [start] and [stop] (or a hang-up from the
         * notification). After it, the service is going or gone, and asking
         * it for anything would start it again, notification and all.
         */
        @Volatile
        private var inCall = false

        /** The camera's filming, from [Cameras]. */
        @Volatile
        private var filming = false

        /**
         * The camera started or stopped: the call's service keeps it going
         * in the background while it films. Outside a call (the camera's
         * test in settings) there's nothing to keep.
         */
        fun filming(context: Context, on: Boolean) {
            if (filming == on) return
            filming = on
            if (!inCall) return
            context.startService(Intent(context, CallService::class.java).setAction(ACTION_CAMERA))
        }

        /** Shows the call in [place], e.g. "General / My Server". */
        fun start(context: Context, place: String) {
            inCall = true
            context.startForegroundService(Intent(context, CallService::class.java).putExtra(EXTRA_PLACE, place))
        }

        /** Shares the screen with the permission's answer. */
        fun share(context: Context, resultCode: Int, data: Intent) {
            context.startService(
                Intent(context, CallService::class.java)
                    .setAction(ACTION_SHARE)
                    .putExtra(EXTRA_RESULT, resultCode)
                    .putExtra(EXTRA_DATA, data)
            )
        }

        fun unshare(context: Context) {
            if (!ScreenCapture.capturing) return
            // The call is over: stop capturing here rather than wake the
            // service, which would bring back "Voice connected".
            if (!inCall) return ScreenCapture.stop()
            context.startService(Intent(context, CallService::class.java).setAction(ACTION_UNSHARE))
        }

        fun stop(context: Context) {
            inCall = false
            context.stopService(Intent(context, CallService::class.java))
        }
    }
}
