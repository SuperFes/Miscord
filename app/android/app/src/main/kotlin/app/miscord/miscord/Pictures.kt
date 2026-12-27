package app.miscord.miscord

import android.graphics.Bitmap
import android.graphics.ColorSpace
import android.graphics.ImageDecoder
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.nio.ByteBuffer
import java.util.concurrent.Executors

/**
 * "miscord/pictures": "png" draws a HEIC picture as one Flutter can show,
 * the right way up and no bigger than "maxSide" (as on iOS): a JPEG, or a
 * PNG when it's see-through. Flutter draws HEIC itself here, but a 10-bit
 * one (most phones' photos now) comes out in false rainbow colours, as
 * Android decodes it to 10 bits a channel; decoded here, it's 8.
 */
class Pictures(engine: FlutterEngine) {
    private val main = Handler(Looper.getMainLooper())
    private val work = Executors.newSingleThreadExecutor()

    init {
        MethodChannel(engine.dartExecutor.binaryMessenger, "miscord/pictures").setMethodCallHandler { call, result ->
            if (call.method != "png") return@setMethodCallHandler result.notImplemented()
            val data = call.argument<ByteArray>("data") ?: return@setMethodCallHandler result.success(null)
            val maxSide = call.argument<Int>("maxSide")
            work.execute {
                val drawn = try {
                    draw(data, maxSide)
                } catch (e: Exception) {
                    null
                }
                main.post { result.success(drawn) }
            }
        }
    }

    private fun draw(data: ByteArray, maxSide: Int?): ByteArray? {
        val source = ImageDecoder.createSource(ByteBuffer.wrap(data))
        val decoded = ImageDecoder.decodeBitmap(source) { decoder, info, _ ->
            decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
            decoder.setTargetColorSpace(ColorSpace.get(ColorSpace.Named.SRGB))
            val side = maxOf(info.size.width, info.size.height)
            if (maxSide != null && maxSide > 0 && side > maxSide) {
                val scale = maxSide.toDouble() / side
                decoder.setTargetSize(
                    maxOf(1, (info.size.width * scale).toInt()),
                    maxOf(1, (info.size.height * scale).toInt()),
                )
            }
        }
        val bitmap = if (decoded.config == Bitmap.Config.ARGB_8888) {
            decoded
        } else {
            decoded.copy(Bitmap.Config.ARGB_8888, false).also { decoded.recycle() }
        } ?: return null
        val out = ByteArrayOutputStream()
        if (bitmap.hasAlpha()) {
            bitmap.compress(Bitmap.CompressFormat.PNG, 100, out)
        } else {
            bitmap.compress(Bitmap.CompressFormat.JPEG, 92, out)
        }
        bitmap.recycle()
        return out.toByteArray()
    }
}
