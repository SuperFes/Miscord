package app.miscord.miscord

import android.content.Context
import android.speech.tts.TextToSpeech
import android.speech.tts.Voice
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.Locale

/**
 * "miscord/speech": reading aloud with Android's text-to-speech, only its
 * voices that speak on the phone (none that send the text away).
 * "available" says whether there's an engine; "voices" (a language, "en",
 * or null) gives [{id, name, language}]; "speak" ({text, voice, rate})
 * says it after what's being said; "stop" cuts it off and drops the rest.
 */
class Speech(private val context: Context, engine: FlutterEngine) {
    private val channel = MethodChannel(engine.dartExecutor.binaryMessenger, "miscord/speech")
    private var tts: TextToSpeech? = null
    /** null until the engine has started; then whether it did. */
    private var ready: Boolean? = null
    private val waiting = mutableListOf<(Boolean) -> Unit>()
    private var said = 0

    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "available" -> started { result.success(it) }
                "voices" -> started { ok ->
                    val language = call.arguments as? String
                    result.success(if (ok) voices(language) else emptyList<Map<String, String>>())
                }
                "speak" -> {
                    val text = call.argument<String>("text") ?: ""
                    val voice = call.argument<String>("voice")
                    val rate = (call.argument<Double>("rate") ?: 1.0).toFloat()
                    started { ok -> result.success(ok && speak(text, voice, rate)) }
                }
                "stop" -> {
                    tts?.stop()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    /** [then] once the engine has started (or couldn't). */
    private fun started(then: (Boolean) -> Unit) {
        ready?.let { return then(it) }
        waiting.add(then)
        if (tts != null) return
        tts = TextToSpeech(context.applicationContext) { status ->
            val ok = status == TextToSpeech.SUCCESS
            ready = ok
            val all = waiting.toList()
            waiting.clear()
            all.forEach { it(ok) }
        }
    }

    /** Voices that speak on the phone, and are there to speak with. */
    private fun local(): List<Voice> = (tts?.voices ?: emptySet()).filter {
        !it.isNetworkConnectionRequired &&
            !it.features.contains(TextToSpeech.Engine.KEY_FEATURE_NOT_INSTALLED)
    }

    private fun voices(language: String?): List<Map<String, String>> = local()
        .filter { language == null || it.locale.language == Locale(language).language }
        .sortedWith(compareBy({ it.locale.toLanguageTag() }, { it.name }))
        .map {
            mapOf(
                "id" to it.name,
                "name" to "${it.locale.displayName} (${it.name})",
                "language" to it.locale.toLanguageTag(),
            )
        }

    private fun speak(text: String, voice: String?, rate: Float): Boolean {
        val engine = tts ?: return false
        if (text.isBlank()) return false
        val voices = local()
        // The one picked, or the engine's own if it speaks here, or one
        // that does in its language.
        val chosen = voices.firstOrNull { it.name == voice }
            ?: engine.defaultVoice?.takeIf { d -> voices.any { it.name == d.name } }
            ?: engine.defaultVoice?.let { d -> voices.firstOrNull { it.locale == d.locale } }
            ?: voices.firstOrNull { it.locale.language == Locale.getDefault().language }
            ?: return false
        engine.voice = chosen
        engine.setSpeechRate(rate.coerceIn(0.5f, 2.0f))
        said += 1
        return engine.speak(text, TextToSpeech.QUEUE_ADD, null, "miscord-$said") == TextToSpeech.SUCCESS
    }

    fun close() {
        tts?.shutdown()
        tts = null
        ready = null
        channel.setMethodCallHandler(null)
    }
}
