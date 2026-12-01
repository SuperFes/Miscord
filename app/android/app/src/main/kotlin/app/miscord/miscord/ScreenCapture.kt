package app.miscord.miscord

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.graphics.PixelFormat
import android.graphics.Point
import android.hardware.display.DisplayManager
import android.hardware.display.VirtualDisplay
import android.media.ImageReader
import android.media.projection.MediaProjection
import android.media.projection.MediaProjectionManager
import android.os.Handler
import android.os.HandlerThread
import android.os.Looper
import android.os.SystemClock
import android.view.Display
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.nio.ByteBuffer

/**
 * "miscord/screen": sharing the screen in calls. "start" asks Android's
 * permission (which also picks the whole screen or one app, from Android
 * 14) and answers true once capturing, false when turned down; "stop"
 * stops. Dart hears "ended" when Android stops it, as from the status
 * bar's chip. Capturing needs [CallService] running as a mediaProjection
 * service, so it happens there, in [ScreenCapture].
 */
class Screens(private val activity: Activity, engine: FlutterEngine) {
    private val channel = MethodChannel(engine.dartExecutor.binaryMessenger, "miscord/screen")

    /** Waiting on the permission's answer. */
    private var starting: MethodChannel.Result? = null

    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "start" -> start(result)
                "stop" -> {
                    // Still asking: not shared once answered.
                    starting?.success(false)
                    starting = null
                    CallService.unshare(activity)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        ScreenCapture.ended = { channel.invokeMethod("ended", null) }
    }

    private fun start(result: MethodChannel.Result) {
        if (starting != null) {
            result.error("busy", "Already asking", null)
            return
        }
        starting = result
        val manager = activity.getSystemService(MediaProjectionManager::class.java)
        activity.startActivityForResult(manager.createScreenCaptureIntent(), SCREEN_REQUEST)
    }

    /** The permission's answer, from MainActivity. */
    fun onResult(resultCode: Int, data: Intent?) {
        val result = starting ?: return
        starting = null
        if (resultCode != Activity.RESULT_OK || data == null) {
            result.success(false)
            return
        }
        ScreenCapture.started = { ok ->
            if (ok) result.success(true) else result.error("screen", "The screen can't be shared", null)
        }
        CallService.share(activity, resultCode, data)
    }

    companion object {
        const val SCREEN_REQUEST = 7103
    }
}

/**
 * Captures the screen with MediaProjection into a virtual display the
 * size of the screen, made to fit 1080p, resized as the phone turns. Each
 * frame goes to Rust (miscord_bridge's video.rs) as RGBA; Android only
 * sends one when something changes, so the last is sent again now and
 * then, for those who start watching.
 */
object ScreenCapture {
    private val main = Handler(Looper.getMainLooper())

    private var projection: MediaProjection? = null
    private var display: VirtualDisplay? = null
    private var reader: ImageReader? = null
    private var thread: HandlerThread? = null
    private var handler: Handler? = null
    private var dpi = 0

    /** Stops hearing the phone turn. */
    private var unregister: (() -> Unit)? = null

    /** When the last frame came, in uptime milliseconds. */
    @Volatile
    private var lastFrame = 0L

    /** Hears whether starting worked, once. */
    var started: ((Boolean) -> Unit)? = null

    /** Hears when Android stops it. */
    var ended: (() -> Unit)? = null

    val capturing get() = projection != null

    /** With [CallService] already a mediaProjection service. */
    fun start(context: Context, resultCode: Int, data: Intent) {
        stop()
        val manager = context.getSystemService(MediaProjectionManager::class.java)
        val projection = try {
            manager.getMediaProjection(resultCode, data)
        } catch (e: SecurityException) {
            null
        }
        if (projection == null) {
            answer(false)
            return
        }
        this.projection = projection
        val thread = HandlerThread("screen").also { it.start() }
        val handler = Handler(thread.looper)
        this.thread = thread
        this.handler = handler
        // Before the display, as Android 14 insists.
        projection.registerCallback(object : MediaProjection.Callback() {
            override fun onStop() {
                if (this@ScreenCapture.projection !== projection) return
                stop()
                ended?.invoke()
            }

            // One app shared, or the phone turned: its new size.
            override fun onCapturedContentResize(width: Int, height: Int) {
                if (this@ScreenCapture.projection === projection) resize(width, height)
            }
        }, main)

        val displays = context.getSystemService(DisplayManager::class.java)
        val screen = displays.getDisplay(Display.DEFAULT_DISPLAY)
        val (width, height) = fit(size(screen))
        val reader = reader(width, height)
        this.reader = reader
        dpi = context.resources.displayMetrics.densityDpi
        display = try {
            projection.createVirtualDisplay(
                "Miscord", width, height, dpi,
                DisplayManager.VIRTUAL_DISPLAY_FLAG_AUTO_MIRROR,
                reader.surface, null, null,
            )
        } catch (e: SecurityException) {
            null
        }
        if (display == null) {
            stop()
            answer(false)
            return
        }
        // Turned, before Android 14 says so itself.
        val listener = object : DisplayManager.DisplayListener {
            override fun onDisplayChanged(id: Int) {
                if (id == Display.DEFAULT_DISPLAY) size(screen).let { resize(it.x, it.y) }
            }
            override fun onDisplayAdded(id: Int) {}
            override fun onDisplayRemoved(id: Int) {}
        }
        displays.registerDisplayListener(listener, main)
        unregister = { displays.unregisterDisplayListener(listener) }
        handler.postDelayed(::stillness, STILL_MS)
        answer(true)
    }

    private fun answer(ok: Boolean) {
        val started = started ?: return
        this.started = null
        started(ok)
    }

    @Suppress("DEPRECATION")
    private fun size(screen: Display): Point = Point().also { screen.getRealSize(it) }

    private fun reader(width: Int, height: Int): ImageReader {
        val reader = ImageReader.newInstance(width, height, PixelFormat.RGBA_8888, 2)
        reader.setOnImageAvailableListener({ r ->
            // Closed meanwhile, as the phone turned or sharing stopped.
            val image = try {
                r.acquireLatestImage()
            } catch (e: IllegalStateException) {
                null
            } ?: return@setOnImageAvailableListener
            try {
                val plane = image.planes[0]
                lastFrame = SystemClock.uptimeMillis()
                frame(image.width, image.height, plane.buffer, plane.rowStride)
            } catch (e: IllegalStateException) {
                // As above.
            } finally {
                image.close()
            }
        }, handler)
        return reader
    }

    /** The screen became [width]×[height]: the display follows it. */
    private fun resize(width: Int, height: Int) {
        val display = display ?: return
        val (w, h) = fit(Point(width, height))
        if (reader?.width == w && reader?.height == h) return
        val old = reader
        val reader = reader(w, h)
        this.reader = reader
        display.resize(w, h, dpi)
        display.surface = reader.surface
        old?.close()
    }

    /** Nothing new for a while: the last frame again. */
    private fun stillness() {
        if (projection == null) return
        if (SystemClock.uptimeMillis() - lastFrame >= STILL_MS) repeat()
        handler?.postDelayed(::stillness, STILL_MS)
    }

    fun stop() {
        unregister?.invoke()
        unregister = null
        display?.release()
        display = null
        projection?.let {
            projection = null
            it.stop()
        }
        reader?.close()
        reader = null
        handler?.removeCallbacksAndMessages(null)
        handler = null
        thread?.quitSafely()
        thread = null
        forget()
    }

    /** As 1080p, turned to suit the screen, with even sides. */
    private fun fit(size: Point): Pair<Int, Int> {
        val (mostWide, mostHigh) = if (size.y > size.x) 1080 to 1920 else 1920 to 1080
        val scale = minOf(1.0, mostWide / size.x.toDouble(), mostHigh / size.y.toDouble())
        fun even(side: Int) = maxOf(2, (side * scale).toInt() and 1.inv())
        return even(size.x) to even(size.y)
    }

    private const val STILL_MS = 500L

    // Rust's side.
    @JvmStatic
    private external fun frame(width: Int, height: Int, rgba: ByteBuffer, stride: Int)

    @JvmStatic
    private external fun repeat()

    @JvmStatic
    private external fun forget()
}
