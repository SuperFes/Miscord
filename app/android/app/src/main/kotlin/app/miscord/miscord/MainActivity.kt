package app.miscord.miscord

import android.content.Intent
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var auth: MethodChannel? = null

    // A sign-in redirect Dart hasn't taken yet.
    private var pendingRedirect: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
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
                else -> result.notImplemented()
            }
        }
        onRedirect(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        onRedirect(intent)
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

    companion object {
        private const val REDIRECT_SCHEME = "com.github.superfes.miscord"
    }
}
