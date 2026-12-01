package app.miscord.miscord

import android.view.Surface
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import io.flutter.view.TextureRegistry

/**
 * "miscord/video": textures for the video in calls. Each is a Flutter
 * surface whose Surface goes to Rust, which draws each frame straight into
 * it (core/crates/miscord-bridge/src/video.rs). "create" returns
 * {texture, view, key}; "resize" sizes the surface to the frames;
 * "dispose" frees it. Rust's view number is the key.
 */
class VideoViews(engine: FlutterEngine) {
    private val registry: TextureRegistry = engine.renderer
    private val producers = HashMap<Long, TextureRegistry.SurfaceProducer>()

    init {
        MethodChannel(engine.dartExecutor.binaryMessenger, "miscord/video").setMethodCallHandler { call, result ->
            when (call.method) {
                "create" -> {
                    val producer = registry.createSurfaceProducer()
                    val view = attach(0, producer.surface)
                    if (view == 0L) {
                        producer.release()
                        result.error("unavailable", "no surface for video", null)
                        return@setMethodCallHandler
                    }
                    producer.setCallback(object : TextureRegistry.SurfaceProducer.Callback {
                        // Made anew after Miscord came back from the background.
                        override fun onSurfaceAvailable() {
                            attach(view, producer.surface)
                        }

                        override fun onSurfaceCleanup() {
                            pause(view)
                        }
                    })
                    producers[view] = producer
                    result.success(mapOf("texture" to producer.id(), "view" to view, "key" to view))
                }
                "resize" -> {
                    val key = (call.argument<Number>("key"))?.toLong()
                    val width = call.argument<Int>("width")
                    val height = call.argument<Int>("height")
                    val producer = key?.let { producers[it] }
                    if (producer != null && width != null && height != null && width > 0 && height > 0) {
                        if (producer.width != width || producer.height != height) {
                            producer.setSize(width, height)
                            // A new size can mean a new Surface.
                            attach(key, producer.surface)
                        }
                    }
                    result.success(null)
                }
                "dispose" -> {
                    val key = (call.arguments as? Number)?.toLong()
                    key?.let { producers.remove(it) }?.let {
                        detach(key)
                        it.release()
                    }
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    // Rust's side; a view of 0 makes a new one, and its number comes back.
    private external fun attach(view: Long, surface: Surface): Long
    private external fun pause(view: Long)
    private external fun detach(view: Long)
}
