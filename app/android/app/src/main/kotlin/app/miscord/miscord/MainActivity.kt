package app.miscord.miscord

import android.Manifest
import android.app.NotificationManager
import android.app.PictureInPictureParams
import android.content.ComponentName
import android.content.Intent
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.os.Build
import android.net.Uri
import android.os.Bundle
import android.provider.Settings
import android.util.Rational
import android.view.WindowManager
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// A fragment activity, for the fingerprint or face prompt of the app lock.
class MainActivity : FlutterFragmentActivity() {
    private var auth: MethodChannel? = null

    // A sign-in redirect Dart hasn't taken yet.
    private var pendingRedirect: String? = null

    // Waiting on the microphone permission prompt.
    private var askingMicrophone: MethodChannel.Result? = null

    private var incoming: Incoming? = null
    private var cameras: Cameras? = null
    private var positions: Positions? = null
    private var speech: Speech? = null
    private var photos: Photos? = null
    private var screens: Screens? = null
    private var downloads: Downloads? = null

    // Brought back after Android stopped it, with the intent it had then.
    private var restored = false

    // Calls, for telling Dart it's shrunk into picture-in-picture.
    private var callChannel: MethodChannel? = null

    // A call with something to watch: leaving Miscord shrinks it into a
    // window over other apps, rather than out of sight.
    private var pictureInPicture = false

    private val canPictureInPicture
        get() = packageManager.hasSystemFeature(PackageManager.FEATURE_PICTURE_IN_PICTURE)

    private fun pictureInPictureParams(): PictureInPictureParams {
        val params = PictureInPictureParams.Builder().setAspectRatio(Rational(16, 9))
        // Android 12 shrinks it itself, smoothly, as home's gone to.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            params.setAutoEnterEnabled(pictureInPicture).setSeamlessResizeEnabled(true)
        }
        return params.build()
    }

    private fun allowPictureInPicture(on: Boolean) {
        pictureInPicture = on
        if (canPictureInPicture) setPictureInPictureParams(pictureInPictureParams())
    }

    // Before Android 12, shrunk as we leave.
    override fun onUserLeaveHint() {
        super.onUserLeaveHint()
        if (pictureInPicture && canPictureInPicture && Build.VERSION.SDK_INT < Build.VERSION_CODES.S) {
            enterPictureInPictureMode(pictureInPictureParams())
        }
    }

    override fun onPictureInPictureModeChanged(inPictureInPicture: Boolean, newConfig: Configuration) {
        super.onPictureInPictureModeChanged(inPictureInPicture, newConfig)
        callChannel?.invokeMethod("pictureInPicture", inPictureInPicture)
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        restored = savedInstanceState != null
        super.onCreate(savedInstanceState)
        overLockScreen(intent)
    }

    // A call ringing us opens over the lock screen, as the phone's own
    // calls do (the notification's full-screen intent, or Accept); only
    // until we're out of sight again, so Miscord isn't left usable there.
    private fun overLockScreen(intent: Intent?) {
        val ring = (intent?.action == "SELECT_NOTIFICATION" || intent?.action == "SELECT_FOREGROUND_NOTIFICATION") &&
            intent.getStringExtra("payload")?.startsWith("ring\n") == true
        if (!ring) return
        setShowWhenLocked(true)
        setTurnScreenOn(true)
    }

    override fun onStop() {
        super.onStop()
        setShowWhenLocked(false)
        setTurnScreenOn(false)
    }

    // Dart's gone with the engine: the call notification's buttons go to
    // the core directly.
    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        CallService.toDart = null
        CallService.outputsToDart = null
        callChannel = null
        speech?.close()
        speech = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        VideoViews(flutterEngine)
        cameras = Cameras(this, flutterEngine)
        positions = Positions(this, flutterEngine)
        photos = Photos(this, flutterEngine)
        speech = Speech(this, flutterEngine)
        Pictures(flutterEngine)
        screens = Screens(this, flutterEngine)
        downloads = Downloads(this, flutterEngine)
        auth = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "miscord/auth").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "takeRedirect" -> {
                        result.success(pendingRedirect)
                        pendingRedirect = null
                    }
                    else -> result.notImplemented()
                }
            }
        }
        // The web view's cookies, for signing in to another chat app on its
        // own page (web_sign_in.dart): read whole, those a page's scripts
        // can't see included, as the bridge needs them.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "miscord/web_cookies").setMethodCallHandler { call, result ->
            val cookies = android.webkit.CookieManager.getInstance()
            val url = call.argument<String>("url")
            when {
                url == null -> result.error("bad_args", "no url", null)
                call.method == "get" -> result.success(cookies.getCookie(url) ?: "")
                call.method == "set" -> cookies.setCookie(url, call.argument<String>("cookie") ?: "") {
                    cookies.flush()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "miscord/desktop").setMethodCallHandler { call, result ->
            when (call.method) {
                // The wallpaper's accent, from Android 12.
                "accentColor" -> result.success(
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                        getColor(android.R.color.system_accent1_500).toLong() and 0xFFFFFFFFL
                    } else {
                        null
                    }
                )
                // The launcher icon: one activity alias per icon, only the
                // chosen one enabled. Some launchers move or drop a home
                // screen shortcut when this changes.
                "appIcon" -> result.success(ICONS.firstOrNull { aliasEnabled(it) } ?: "default")
                // No screenshots, recordings or app switcher preview, if chosen.
                "secure" -> {
                    if (call.arguments == true) {
                        window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    } else {
                        window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    }
                    result.success(null)
                }
                // The keyboard's insets sent again, as they can go stale when
                // it's put away while Miscord isn't listening (paused, between
                // screens): Flutter keeps room for a keyboard that's gone.
                // Says whether it's really showing.
                "refreshInsets" -> {
                    val view = window.decorView
                    val showing = ViewCompat.getRootWindowInsets(view)?.isVisible(WindowInsetsCompat.Type.ime()) ?: false
                    ViewCompat.requestApplyInsets(view)
                    result.success(showing)
                }
                // Mobile data, a hotspot or a capped plan, or Android's own
                // Data Saver on: for Miscord's data saver to turn on by itself.
                "metered" -> {
                    val cm = getSystemService(android.net.ConnectivityManager::class.java)
                    result.success(
                        cm != null && (cm.isActiveNetworkMetered ||
                            cm.restrictBackgroundStatus == android.net.ConnectivityManager.RESTRICT_BACKGROUND_STATUS_ENABLED)
                    )
                }
                "setAppIcon" -> {
                    val chosen = call.arguments as? String
                    if (chosen == null || chosen !in ICONS) {
                        result.error("unknown_icon", "no icon $chosen", null)
                    } else {
                        // The chosen one first, so there's always a launcher entry.
                        setAlias(chosen, true)
                        for (icon in ICONS) if (icon != chosen) setAlias(icon, false)
                        // Shortcuts belong to a launcher entry.
                        incoming?.publish()
                        result.success(null)
                    }
                }
                else -> result.notImplemented()
            }
        }
        // Calls: the microphone permission, and CallService while in one.
        val callChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "miscord/call")
        this.callChannel = callChannel
        // The call notification's Mute and Deafen go through Dart, so the
        // app shows them, while it's here.
        CallService.toDart = { method, on ->
            callChannel.invokeMethod(method, on)
            true
        }
        // What the call plays through, as it changes.
        CallService.outputsToDart = { outputs -> callChannel.invokeMethod("outputs", outputs) }
        callChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "outputs" -> result.success(CallService.outputs(this))
                "chooseOutput" -> {
                    CallService.choose(this, (call.arguments as? String)?.toIntOrNull())
                    result.success(null)
                }
                "show" -> {
                    (call.arguments as? Map<*, *>)?.let { CallService.show(this, it) }
                    result.success(null)
                }
                "askMicrophone" -> when {
                    checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED ->
                        result.success(true)
                    askingMicrophone != null -> result.error("asking", "already asking", null)
                    else -> {
                        askingMicrophone = result
                        requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), MICROPHONE_REQUEST)
                    }
                }
                "started" -> {
                    CallService.start(this, call.arguments as? String ?: "")
                    result.success(null)
                }
                "ended" -> {
                    CallService.stop(this)
                    allowPictureInPicture(false)
                    result.success(null)
                }
                "pictureInPicture" -> {
                    allowPictureInPicture(call.arguments == true)
                    result.success(null)
                }
                "ring" -> {
                    if (call.arguments == true) Ringer.start(this) else Ringer.stop()
                    result.success(null)
                }
                // Whether a call ringing while we're closed may take the
                // whole screen: Android 14 lets the user (or the Play Store)
                // take that away.
                "fullScreenCalls" -> result.success(
                    Build.VERSION.SDK_INT < Build.VERSION_CODES.UPSIDE_DOWN_CAKE ||
                        getSystemService(NotificationManager::class.java).canUseFullScreenIntent()
                )
                "allowFullScreenCalls" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                        startActivity(
                            Intent(Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT, Uri.parse("package:$packageName"))
                        )
                    }
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        incoming = Incoming(this, flutterEngine.dartExecutor.binaryMessenger) {
            alias(ICONS.firstOrNull { aliasEnabled(it) } ?: "default")
        }
        onRedirect(intent)
        // Not the share or link it was opened with, again.
        val fromHistory = (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY) != 0
        if (!restored && !fromHistory) incoming?.handle(intent)
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == Downloads.STORAGE_REQUEST) {
            downloads?.onPermission(grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED)
            return
        }
        if (requestCode == Photos.PHOTOS_REQUEST) {
            photos?.onPhotosPermission()
            return
        }
        if (requestCode == Photos.CAMERA_REQUEST) {
            photos?.onCameraPermission(grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED)
            return
        }
        if (requestCode == Positions.LOCATION_REQUEST) {
            positions?.onPermission()
            return
        }
        if (requestCode == Cameras.CAMERA_REQUEST) {
            cameras?.onPermission(grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED)
            return
        }
        if (requestCode != MICROPHONE_REQUEST) return
        askingMicrophone?.success(grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED)
        askingMicrophone = null
    }

    @Deprecated("Flutter's activity has no other way")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == Screens.SCREEN_REQUEST) screens?.onResult(resultCode, data)
        downloads?.onResult(requestCode, resultCode, data)
        photos?.onResult(requestCode, resultCode)
    }

    override fun onResume() {
        super.onResume()
        cameras?.resume()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        overLockScreen(intent)
        onRedirect(intent)
        incoming?.handle(intent)
    }

    private fun onRedirect(intent: Intent?) {
        val uri = intent?.data ?: return
        if (uri.scheme != REDIRECT_SCHEME) return
        val url = uri.toString()
        pendingRedirect = url
        // Kept for takeRedirect unless Dart is already listening.
        auth?.invokeMethod("redirect", url, object : MethodChannel.Result {
            override fun success(result: Any?) {
                if (pendingRedirect == url) pendingRedirect = null
            }
            override fun error(code: String, message: String?, details: Any?) {}
            override fun notImplemented() {}
        })
    }

    private fun alias(icon: String) =
        ComponentName(this, "$packageName.Icon${icon.replaceFirstChar { it.uppercase() }}")

    private fun aliasEnabled(icon: String): Boolean =
        when (packageManager.getComponentEnabledSetting(alias(icon))) {
            PackageManager.COMPONENT_ENABLED_STATE_ENABLED -> true
            PackageManager.COMPONENT_ENABLED_STATE_DISABLED -> false
            // As the manifest has it: only the default.
            else -> icon == "default"
        }

    private fun setAlias(icon: String, enabled: Boolean) {
        val state = if (enabled) {
            PackageManager.COMPONENT_ENABLED_STATE_ENABLED
        } else {
            PackageManager.COMPONENT_ENABLED_STATE_DISABLED
        }
        packageManager.setComponentEnabledSetting(alias(icon), state, PackageManager.DONT_KILL_APP)
    }

    companion object {
        private val ICONS = listOf("default", "bumps", "ink", "poster", "silhouette", "snow", "spray", "wax")
        private const val REDIRECT_SCHEME = "com.github.superfes.miscord"
        private const val MICROPHONE_REQUEST = 7002
    }
}
