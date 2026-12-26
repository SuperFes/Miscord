package app.miscord.miscord

import android.Manifest
import android.app.Notification
import android.app.Person
import android.graphics.drawable.Icon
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
import android.os.PowerManager

/**
 * Keeps a call going with the screen off or the app in the background: a
 * foreground service with an ongoing notification, shown as the phone's own
 * calls are (a call chip in the status bar with its timer, on the lock
 * screen and a watch too), with Mute, Deafen, Speaker and Disconnect.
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

    // Something to listen through other than the phone itself: the
    // speaker button's only there without one.
    private var headset = false

    // The phone's held to the ear: its screen goes off when it's near.
    private var nearEar: PowerManager.WakeLock? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_HANG_UP) {
            inCall = false
            hangUp()
            stopSelf()
            return START_NOT_STICKY
        }
        // A button on a call that's gone: nothing to do it to.
        if (!inCall && intent?.action in CONTROLS) {
            stopSelf()
            return START_NOT_STICKY
        }
        when (intent?.action) {
            ACTION_SHOW -> show()
            ACTION_MUTE -> {
                val on = intent.getBooleanExtra(EXTRA_ON, true)
                muted = on
                // Unmuting while deafened undeafens, as in the app.
                if (!on && deafened) deafened = false
                if (toDart?.invoke("muted", on) != true) {
                    setMuted(on)
                    if (!on) setDeafened(false)
                }
                show()
            }
            ACTION_DEAFEN -> {
                val on = intent.getBooleanExtra(EXTRA_ON, true)
                deafened = on
                if (toDart?.invoke("deafened", on) != true) setDeafened(on)
                show()
            }
            ACTION_SPEAKER -> {
                speaker = intent.getBooleanExtra(EXTRA_ON, true)
                // The notification's Speaker is a choice between the phone's own.
                chosen = null
                route()
                show()
            }
            ACTION_ROUTE -> {
                route()
                show()
            }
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
        val notification = notification()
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
        speaker = true
        chosen = null
        playing = null
        playingId = null
        outputsToDart?.invoke(emptyList())
        super.onDestroy()
    }

    /** Shows what's changed: who's in, muted or deafened, the speaker. */
    private fun show() {
        if (!inCall) return
        try {
            getSystemService(NotificationManager::class.java).notify(NOTIFICATION_ID, notification())
        } catch (e: RuntimeException) {
            // Android wouldn't have the call's look outside the service's
            // own start: plainly then.
            getSystemService(NotificationManager::class.java).notify(NOTIFICATION_ID, notification(plain = true))
        }
    }

    private fun notification(plain: Boolean = false): Notification {
        val manager = getSystemService(NotificationManager::class.java)
        if (manager.getNotificationChannel(CHANNEL) == null) {
            manager.createNotificationChannel(
                NotificationChannel(CHANNEL, "Voice calls", NotificationManager.IMPORTANCE_LOW).apply {
                    description = "Shown while you're in a voice channel"
                    setShowBadge(false)
                }
            )
        }
        // On the lock screen, the call and its buttons, but not where it is.
        val public = build(label("title", "Voice connected"), null, plain).build()
        return build(place.ifEmpty { label("title", "Voice connected") }, label("text", ""), plain)
            .setPublicVersion(public)
            .build()
    }

    private fun build(name: String, text: String?, plain: Boolean): Notification.Builder {
        val open = PendingIntent.getActivity(
            this, 0,
            Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val hangUp = action(1, ACTION_HANG_UP, null)
        val builder = Notification.Builder(this, CHANNEL)
            .setSmallIcon(R.drawable.ic_notification)
            .setContentIntent(open)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setCategory(Notification.CATEGORY_CALL)
            .setVisibility(Notification.VISIBILITY_PRIVATE)
        connectedAt.takeIf { it > 0 }?.let { builder.setWhen(it).setShowWhen(true).setUsesChronometer(true) }
        val mute = if (muted) {
            button(R.drawable.ic_call_mic_off, label("unmute", "Unmute"), action(2, ACTION_MUTE, false))
        } else {
            button(R.drawable.ic_call_mic, label("mute", "Mute"), action(2, ACTION_MUTE, true))
        }
        // The speaker with nothing else to listen through, as a phone's
        // call has; deafening otherwise. Android shows three buttons at most.
        val second = when {
            !headset && playing == AudioDeviceInfo.TYPE_BUILTIN_SPEAKER ->
                button(R.drawable.ic_call_speaker, label("speakerOff", "Speaker off"), action(3, ACTION_SPEAKER, false))
            !headset -> button(R.drawable.ic_call_speaker, label("speaker", "Speaker"), action(3, ACTION_SPEAKER, true))
            deafened ->
                button(R.drawable.ic_call_headset, label("undeafen", "Undeafen"), action(4, ACTION_DEAFEN, false))
            else -> button(R.drawable.ic_call_headset, label("deafen", "Deafen"), action(4, ACTION_DEAFEN, true))
        }
        if (!plain && Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val person = Person.Builder()
                .setName(name)
                .setIcon(Icon.createWithResource(this, R.mipmap.ic_launcher))
                .setImportant(true)
                .build()
            builder.setStyle(Notification.CallStyle.forOngoingCall(person, hangUp))
            if (text != null) builder.setContentText(text)
            return builder.addAction(mute).addAction(second)
        }
        builder.setContentTitle(name)
        if (text != null) builder.setContentText(text)
        return builder
            .addAction(mute)
            .addAction(second)
            .addAction(button(R.drawable.ic_call_end, label("hangUp", "Disconnect"), hangUp))
    }

    private fun action(code: Int, action: String, on: Boolean?): PendingIntent {
        val intent = Intent(this, CallService::class.java).setAction(action)
        if (on != null) intent.putExtra(EXTRA_ON, on)
        return PendingIntent.getService(
            this, code, intent,
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
    }

    private fun button(icon: Int, label: String, intent: PendingIntent) =
        Notification.Action.Builder(Icon.createWithResource(this, icon), label, intent).build()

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
        earpiece(false)
    }

    /**
     * Playing from the earpiece, the phone's held to the ear: the screen
     * goes off near it, so a cheek doesn't press anything, as in a phone's
     * own calls.
     */
    private fun earpiece(on: Boolean) {
        if (on == (nearEar != null)) return
        if (!on) {
            nearEar?.let { if (it.isHeld) it.release() }
            nearEar = null
            return
        }
        val power = getSystemService(PowerManager::class.java)
        if (!power.isWakeLockLevelSupported(PowerManager.PROXIMITY_SCREEN_OFF_WAKE_LOCK)) return
        nearEar = power.newWakeLock(PowerManager.PROXIMITY_SCREEN_OFF_WAKE_LOCK, "miscord:call").apply {
            setReferenceCounted(false)
            acquire()
        }
    }

    /**
     * The best of what's plugged in: a headset, otherwise the speaker, or
     * the earpiece with the speaker turned off from the notification.
     */
    private fun route() {
        val wasHeadset = headset
        val wasPlaying = playing
        routeNow()
        earpiece(playing == AudioDeviceInfo.TYPE_BUILTIN_EARPIECE)
        // The speaker button comes and goes with the headset, and says
        // whether the speaker's on.
        if ((wasHeadset != headset || wasPlaying != playing) && routing != null) show()
        outputsToDart?.invoke(outputs(this))
    }

    private fun routeNow() {
        val outputs = callOutputs(audio)
        val external = PREFERRED_EXTERNAL.firstNotNullOfOrNull { type -> outputs.firstOrNull { it.type == type } }
        headset = external != null
        val builtIn = if (speaker) AudioDeviceInfo.TYPE_BUILTIN_SPEAKER else AudioDeviceInfo.TYPE_BUILTIN_EARPIECE
        // What was chosen in the app, while it's there; else the best of
        // what's plugged in.
        val best = chosen?.let { id -> outputs.firstOrNull { it.id == id } }
            ?: external
            ?: outputs.firstOrNull { it.type == builtIn }
        playing = best?.type
        playingId = best?.id
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            if (best != null && audio.communicationDevice?.id != best.id) audio.setCommunicationDevice(best)
            return
        }
        @Suppress("DEPRECATION")
        when (best?.type) {
            AudioDeviceInfo.TYPE_BLUETOOTH_SCO -> {
                audio.isSpeakerphoneOn = false
                if (!bluetooth) {
                    audio.startBluetoothSco()
                    audio.isBluetoothScoOn = true
                    bluetooth = true
                }
            }
            else -> {
                if (bluetooth) {
                    audio.isBluetoothScoOn = false
                    audio.stopBluetoothSco()
                    bluetooth = false
                }
                audio.isSpeakerphoneOn = best?.type == AudioDeviceInfo.TYPE_BUILTIN_SPEAKER
            }
        }
    }

    // Leaves the call in Rust (miscord_bridge's android.rs), for when Dart
    // can't: the notification's Disconnect, or the app swiped away.
    private external fun hangUp()

    // Likewise mute and deafen, when Dart isn't there to.
    private external fun setMuted(muted: Boolean)

    private external fun setDeafened(deafened: Boolean)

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
        private val PREFERRED_EXTERNAL = listOf(
            AudioDeviceInfo.TYPE_BLE_HEADSET,
            AudioDeviceInfo.TYPE_BLUETOOTH_SCO,
        ) + WIRED

        private const val ACTION_SHOW = "app.miscord.miscord.SHOW_CALL"
        private const val ACTION_MUTE = "app.miscord.miscord.MUTE"
        private const val ACTION_DEAFEN = "app.miscord.miscord.DEAFEN"
        private const val ACTION_SPEAKER = "app.miscord.miscord.SPEAKER"
        private const val ACTION_ROUTE = "app.miscord.miscord.ROUTE"
        private const val EXTRA_ON = "on"
        private val CONTROLS = setOf(ACTION_SHOW, ACTION_MUTE, ACTION_DEAFEN, ACTION_SPEAKER, ACTION_ROUTE)

        /** As Dart last said: muted, deafened, the words, when we got in. */
        @Volatile
        private var muted = false

        @Volatile
        private var deafened = false

        @Volatile
        private var connectedAt = 0L

        @Volatile
        private var labels: Map<String, String> = emptyMap()

        /**
         * The speaker's on without a headset, as in Discord; the earpiece
         * with it turned off from the notification, for this call.
         */
        @Volatile
        private var speaker = true

        /** The output chosen in the app, by its id; null for the best there is. */
        @Volatile
        private var chosen: Int? = null

        /** The kind of output the call plays through, and which. */
        @Volatile
        private var playing: Int? = null

        @Volatile
        private var playingId: Int? = null

        /** Tells Dart the outputs as they change, while it's there. */
        @Volatile
        var outputsToDart: ((List<Map<String, Any?>>) -> Unit)? = null

        /** Plays the call through output [id], or the best there is with null. */
        fun choose(context: Context, id: Int?) {
            chosen = id
            if (!inCall) return
            context.startService(Intent(context, CallService::class.java).setAction(ACTION_ROUTE))
        }

        /**
         * What a call can play through, one of each: the phone's earpiece
         * and speaker, headsets, and Bluetooth devices by their names.
         */
        private fun callOutputs(audio: AudioManager): List<AudioDeviceInfo> {
            val all = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                audio.availableCommunicationDevices
            } else {
                audio.getDevices(AudioManager.GET_DEVICES_OUTPUTS).filter { it.type in OLD_CALL_OUTPUTS }
            }
            return all.distinctBy { if (it.type in BLUETOOTH) "bt:${it.productName}" else "type:${it.type}" }
        }

        /** The call's outputs for Dart, in the call; none out of it. */
        fun outputs(context: Context): List<Map<String, Any?>> {
            if (!inCall) return emptyList()
            val audio = context.getSystemService(AudioManager::class.java)
            return callOutputs(audio).mapNotNull { device ->
                val kind = when (device.type) {
                    AudioDeviceInfo.TYPE_BUILTIN_EARPIECE -> "earpiece"
                    AudioDeviceInfo.TYPE_BUILTIN_SPEAKER -> "speaker"
                    AudioDeviceInfo.TYPE_WIRED_HEADSET, AudioDeviceInfo.TYPE_WIRED_HEADPHONES -> "wired"
                    AudioDeviceInfo.TYPE_USB_HEADSET -> "usb"
                    in BLUETOOTH -> "bluetooth"
                    AudioDeviceInfo.TYPE_HEARING_AID -> "hearingAid"
                    else -> return@mapNotNull null
                }
                mapOf(
                    "id" to device.id.toString(),
                    "kind" to kind,
                    "name" to device.productName?.toString(),
                    "playing" to (device.id == playingId),
                    "chosen" to (device.id == chosen),
                )
            }
        }

        private val BLUETOOTH = listOf(AudioDeviceInfo.TYPE_BLUETOOTH_SCO, AudioDeviceInfo.TYPE_BLE_HEADSET)

        private val OLD_CALL_OUTPUTS = listOf(
            AudioDeviceInfo.TYPE_BUILTIN_EARPIECE,
            AudioDeviceInfo.TYPE_BUILTIN_SPEAKER,
            AudioDeviceInfo.TYPE_WIRED_HEADSET,
            AudioDeviceInfo.TYPE_WIRED_HEADPHONES,
            AudioDeviceInfo.TYPE_USB_HEADSET,
            AudioDeviceInfo.TYPE_BLUETOOTH_SCO,
        )

        private fun label(key: String, otherwise: String) = labels[key]?.takeIf { it.isNotEmpty() } ?: otherwise

        /**
         * Tells Dart the notification's Mute or Deafen was pressed, while
         * it's there (MainActivity's engine); false when it isn't, and the
         * core's told directly.
         */
        @Volatile
        var toDart: ((String, Boolean) -> Boolean)? = null

        /** What the notification shows, from Dart (CallNotice). */
        fun show(context: Context, notice: Map<*, *>) {
            muted = notice["muted"] == true
            deafened = notice["deafened"] == true
            connectedAt = (notice["connectedAt"] as? Number)?.toLong() ?: 0L
            labels = notice.entries.mapNotNull { (k, v) -> if (k is String && v is String) k to v else null }.toMap()
            if (!inCall) return
            context.startService(Intent(context, CallService::class.java).setAction(ACTION_SHOW))
        }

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
            connectedAt = 0L
            context.stopService(Intent(context, CallService::class.java))
        }
    }
}
