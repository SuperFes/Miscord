package app.miscord.miscord

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.pm.PackageManager
import android.graphics.ImageFormat
import android.hardware.camera2.CameraAccessException
import android.hardware.camera2.CameraCaptureSession
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraDevice
import android.hardware.camera2.CameraManager
import android.hardware.camera2.CaptureRequest
import android.media.ImageReader
import android.os.Build
import android.os.Handler
import android.os.HandlerThread
import android.os.Looper
import android.util.Range
import android.util.Size
import android.view.Surface
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.nio.ByteBuffer

/**
 * "miscord/camera": filming with Camera2 for calls. Each frame goes to Rust
 * (core/crates/miscord-bridge/src/video.rs), which shows it to us and sends
 * it. "list" gives [{id, name}]; "start" (an id, or null for the front
 * camera) asks for the permission first and answers once filming, or with
 * an error; "stop" stops. In a call, [CallService] keeps it going in the
 * background; otherwise Android takes it away there, and it's opened again
 * as soon as it's free.
 */
class Cameras(private val activity: Activity, engine: FlutterEngine) {
    private val manager = activity.getSystemService(Context.CAMERA_SERVICE) as CameraManager
    // The camera's state is kept on the main thread; frames come on [thread].
    private val main = Handler(Looper.getMainLooper())

    /** Filming or opening the camera, while there's one. */
    private var thread: HandlerThread? = null

    /** The camera wanted, while filming is. */
    private var wanted: String? = null
    private var device: CameraDevice? = null
    private var session: CameraCaptureSession? = null
    private var reader: ImageReader? = null

    /** Clockwise degrees the sensor is turned from the phone; front-facing. */
    private var sensor = 0
    private var front = false

    /** Waiting on "start": the permission prompt or the camera opening. */
    private var starting: MethodChannel.Result? = null

    init {
        MethodChannel(engine.dartExecutor.binaryMessenger, "miscord/camera").setMethodCallHandler { call, result ->
            when (call.method) {
                "list" -> result.success(list())
                "start" -> start(call.arguments as? String, result)
                "stop" -> {
                    stop()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        // Free again, as when Miscord comes back from the background.
        manager.registerAvailabilityCallback(object : CameraManager.AvailabilityCallback() {
            override fun onCameraAvailable(id: String) {
                if (id == wanted && thread == null) open(id)
            }
        }, main)
    }

    private fun list(): List<Map<String, String>> {
        val ids = try {
            manager.cameraIdList.toList()
        } catch (e: CameraAccessException) {
            emptyList()
        }
        val names = ids.map { id ->
            when (manager.getCameraCharacteristics(id).get(CameraCharacteristics.LENS_FACING)) {
                CameraCharacteristics.LENS_FACING_FRONT -> "Front camera"
                CameraCharacteristics.LENS_FACING_BACK -> "Back camera"
                else -> "External camera"
            }
        }
        // Phones with several back cameras: numbered after the first.
        return ids.mapIndexed { i, id ->
            val same = names.take(i).count { it == names[i] }
            mapOf("id" to id, "name" to if (same == 0) names[i] else "${names[i]} ${same + 1}")
        }
    }

    private fun start(id: String?, result: MethodChannel.Result) {
        if (starting != null) {
            result.error("busy", "The camera is already starting", null)
            return
        }
        val chosen = id?.takeIf { it in manager.cameraIdList } ?: frontCamera()
        if (chosen == null) {
            result.error("none", "There's no camera", null)
            return
        }
        stop()
        wanted = chosen
        starting = result
        if (activity.checkSelfPermission(Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED) {
            open(chosen)
        } else {
            activity.requestPermissions(arrayOf(Manifest.permission.CAMERA), CAMERA_REQUEST)
        }
    }

    /** Miscord is in sight again: the camera can be had back. */
    fun resume() {
        val id = wanted ?: return
        if (thread == null) open(id)
    }

    /** The answer to the permission prompt, from MainActivity. */
    fun onPermission(granted: Boolean) {
        val id = wanted
        if (granted && id != null) {
            open(id)
        } else {
            wanted = null
            answer("Miscord isn't allowed to use the camera. Allow it in Android's settings for the app.")
        }
    }

    private fun frontCamera(): String? {
        val ids = manager.cameraIdList
        return ids.firstOrNull {
            manager.getCameraCharacteristics(it).get(CameraCharacteristics.LENS_FACING) ==
                CameraCharacteristics.LENS_FACING_FRONT
        } ?: ids.firstOrNull()
    }

    private fun open(id: String) {
        val characteristics = manager.getCameraCharacteristics(id)
        sensor = characteristics.get(CameraCharacteristics.SENSOR_ORIENTATION) ?: 0
        front = characteristics.get(CameraCharacteristics.LENS_FACING) == CameraCharacteristics.LENS_FACING_FRONT
        val sizes = characteristics.get(CameraCharacteristics.SCALER_STREAM_CONFIGURATION_MAP)
            ?.getOutputSizes(ImageFormat.YUV_420_888)
            .orEmpty()
        val size = choose(sizes)
        if (size == null) {
            answer("The camera can't film for calls")
            return
        }
        val fps = characteristics.get(CameraCharacteristics.CONTROL_AE_AVAILABLE_TARGET_FPS_RANGES)
            .orEmpty()
            .filter { it.upper <= 30 }
            .maxWithOrNull(compareBy<Range<Int>> { it.upper }.thenBy { -it.lower })

        // Told while Miscord's in sight, as Android 14 needs for the call
        // to keep filming in the background.
        CallService.filming(activity, true)
        val thread = HandlerThread("camera").also { it.start() }
        val handler = Handler(thread.looper)
        this.thread = thread
        val reader = ImageReader.newInstance(size.width, size.height, ImageFormat.YUV_420_888, 3)
        reader.setOnImageAvailableListener({ r ->
            val image = r.acquireLatestImage() ?: return@setOnImageAvailableListener
            try {
                val (y, u, v) = image.planes
                frame(
                    image.width, image.height,
                    y.buffer, y.rowStride,
                    u.buffer, v.buffer, u.rowStride, u.pixelStride,
                    rotation(),
                )
            } finally {
                image.close()
            }
        }, handler)
        this.reader = reader
        try {
            manager.openCamera(id, object : CameraDevice.StateCallback() {
                // Each opening is told apart by its reader: a stopped one's
                // callbacks change nothing.
                override fun onOpened(camera: CameraDevice) {
                    if (this@Cameras.reader !== reader || wanted != id) {
                        camera.close()
                        return
                    }
                    device = camera
                    configure(camera, reader, fps)
                }

                override fun onDisconnected(camera: CameraDevice) {
                    // Taken away, as in the background: opened again when free.
                    camera.close()
                    if (this@Cameras.reader !== reader) return
                    closeCamera()
                    answer("The camera is in use by another app")
                }

                override fun onError(camera: CameraDevice, error: Int) {
                    camera.close()
                    if (this@Cameras.reader !== reader) return
                    closeCamera()
                    answer(
                        when (error) {
                            ERROR_CAMERA_IN_USE, ERROR_MAX_CAMERAS_IN_USE -> "The camera is in use by another app"
                            ERROR_CAMERA_DISABLED -> "The camera is turned off on this phone"
                            else -> "The camera stopped working"
                        }
                    )
                }
            }, main)
        } catch (e: SecurityException) {
            closeCamera()
            answer("Miscord isn't allowed to use the camera")
        } catch (e: CameraAccessException) {
            closeCamera()
            answer(e.message ?: "The camera can't be used")
        }
    }

    @Suppress("DEPRECATION")
    private fun configure(camera: CameraDevice, reader: ImageReader, fps: Range<Int>?) {
        val target: Surface = reader.surface
        val ready = object : CameraCaptureSession.StateCallback() {
            override fun onConfigured(session: CameraCaptureSession) {
                if (device != camera) {
                    session.close()
                    return
                }
                this@Cameras.session = session
                val request = camera.createCaptureRequest(CameraDevice.TEMPLATE_RECORD).apply {
                    addTarget(target)
                    fps?.let { set(CaptureRequest.CONTROL_AE_TARGET_FPS_RANGE, it) }
                    set(CaptureRequest.CONTROL_MODE, CaptureRequest.CONTROL_MODE_AUTO)
                    set(CaptureRequest.CONTROL_AF_MODE, CaptureRequest.CONTROL_AF_MODE_CONTINUOUS_VIDEO)
                }
                try {
                    session.setRepeatingRequest(request.build(), null, main)
                    answer(null)
                } catch (e: CameraAccessException) {
                    answer(e.message ?: "The camera can't be used")
                }
            }

            override fun onConfigureFailed(session: CameraCaptureSession) {
                answer("The camera can't film for calls")
            }
        }
        camera.createCaptureSession(listOf(target), ready, main)
    }

    /** Clockwise degrees to turn the picture upright, as WebRTC does it. */
    private fun rotation(): Int {
        val display = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            activity.display?.rotation
        } else {
            @Suppress("DEPRECATION")
            activity.windowManager.defaultDisplay.rotation
        } ?: Surface.ROTATION_0
        val degrees = when (display) {
            Surface.ROTATION_90 -> 90
            Surface.ROTATION_180 -> 180
            Surface.ROTATION_270 -> 270
            else -> 0
        }
        return if (front) (sensor + degrees) % 360 else (sensor - degrees + 360) % 360
    }

    /** "start"'s answer: null for filming, otherwise why not. */
    private fun answer(error: String?) {
        main.post {
            val result = starting ?: return@post
            starting = null
            if (error == null) {
                result.success(null)
            } else {
                stop()
                result.error("camera", error, null)
            }
        }
    }

    private fun closeCamera() {
        session?.close()
        session = null
        device?.close()
        device = null
        reader?.close()
        reader = null
        thread?.quitSafely()
        thread = null
    }

    private fun stop() {
        wanted = null
        closeCamera()
        CallService.filming(activity, false)
    }

    // Rust's side: one frame, in YUV_420_888's planes.
    private external fun frame(
        width: Int, height: Int,
        y: ByteBuffer, yStride: Int,
        u: ByteBuffer, v: ByteBuffer, uvStride: Int, uvPixelStride: Int,
        rotation: Int,
    )

    companion object {
        const val CAMERA_REQUEST = 7102

        /** The biggest up to 720p, as Discord sends, preferring 16:9. */
        fun choose(sizes: Array<out Size>): Size? {
            val fits = sizes.filter { it.width * it.height <= 1280 * 720 }
            return fits.maxWithOrNull(
                compareBy<Size> { it.width * 9 == it.height * 16 }.thenBy { it.width * it.height }
            ) ?: sizes.minByOrNull { it.width * it.height }
        }
    }
}
