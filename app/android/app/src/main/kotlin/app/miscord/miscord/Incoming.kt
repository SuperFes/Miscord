package app.miscord.miscord

import android.app.Activity
import android.content.ComponentName
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Rect
import android.graphics.RectF
import android.net.Uri
import android.provider.OpenableColumns
import android.webkit.MimeTypeMap
import androidx.core.content.IntentCompat
import androidx.core.content.pm.ShortcutInfoCompat
import androidx.core.content.pm.ShortcutManagerCompat
import androidx.core.graphics.drawable.IconCompat
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * What other apps hand Miscord, passed to Dart on `miscord/incoming`
 * (lib/src/incoming.dart): Matrix links (`matrix:` and matrix.to), and
 * text and files shared to it, copied into the cache first since the
 * permission to read them ends with the intent. Also publishes the
 * conversations Dart picks as Direct Share shortcuts.
 */
class Incoming(private val activity: Activity, messenger: BinaryMessenger, private val launcher: () -> ComponentName) {
    private val channel = MethodChannel(messenger, "miscord/incoming")

    // Held until Dart asks for them; after that, sent as they come.
    private val pending = mutableListOf<Map<String, Any?>>()
    private var dartReady = false

    // The last shortcuts, to publish again under another launcher icon.
    private var targets: List<Map<*, *>> = emptyList()

    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "take" -> {
                    dartReady = true
                    result.success(pending.toList())
                    pending.clear()
                }
                "setShareTargets" -> {
                    targets = (call.arguments as? List<*>)?.filterIsInstance<Map<*, *>>() ?: emptyList()
                    publish()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        Thread { clearOldShares() }.start()
    }

    /** Takes a link or share from [intent]; false if it holds neither. */
    fun handle(intent: Intent?): Boolean {
        intent ?: return false
        return when (intent.action) {
            Intent.ACTION_VIEW -> {
                val uri = intent.data ?: return false
                if (!isMatrixLink(uri)) return false
                send("link", uri.toString())
                true
            }
            Intent.ACTION_SEND, Intent.ACTION_SEND_MULTIPLE -> {
                val text = intent.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString()
                val subject = intent.getStringExtra(Intent.EXTRA_SUBJECT)
                val room = intent.getStringExtra(ShortcutManagerCompat.EXTRA_SHORTCUT_ID)
                val uris = streams(intent)
                // Copying may take a while (a video); not on the UI thread.
                Thread {
                    val files = uris.mapIndexedNotNull { i, uri -> copy(uri, i) }
                    activity.runOnUiThread {
                        send("share", mapOf("text" to text, "subject" to subject, "room" to room, "files" to files))
                    }
                }.start()
                true
            }
            else -> false
        }
    }

    /** Publishes the share targets again, as when the launcher icon changes. */
    fun publish() {
        val category = "${activity.packageName}.SHARE_TARGET"
        val shortcuts = targets.mapIndexedNotNull { rank, t ->
            val id = t["id"] as? String ?: return@mapIndexedNotNull null
            val name = (t["name"] as? String)?.ifEmpty { null } ?: return@mapIndexedNotNull null
            // The ID may start with its account's; the link is to the room alone.
            val room = t["room"] as? String ?: id
            val open = Intent(Intent.ACTION_VIEW, roomUri(room), activity, MainActivity::class.java)
            ShortcutInfoCompat.Builder(activity, id)
                .setShortLabel(name)
                .setLongLabel(t["long"] as? String ?: name)
                .setIcon(icon(t["icon"] as? ByteArray, t["letter"] as? String ?: "#", (t["color"] as? Number)?.toInt()))
                .setIntent(open)
                .setActivity(launcher())
                .setLongLived(true)
                .setRank(rank)
                .setCategories(setOf(category))
                .build()
        }
        try {
            ShortcutManagerCompat.setDynamicShortcuts(activity, shortcuts)
        } catch (e: Exception) {
            android.util.Log.w("Miscord", "share targets: $e")
        }
    }

    private fun send(kind: String, value: Any?) {
        if (!dartReady) {
            pending.add(mapOf("kind" to kind, "value" to value))
            return
        }
        channel.invokeMethod(kind, value)
    }

    private fun isMatrixLink(uri: Uri): Boolean =
        uri.scheme.equals("matrix", ignoreCase = true) ||
            ((uri.scheme == "https" || uri.scheme == "http") && uri.host.equals("matrix.to", ignoreCase = true))

    // `matrix:roomid/…`, which Dart opens like any link to a room.
    private fun roomUri(roomId: String): Uri = Uri.parse("matrix:roomid/${Uri.encode(roomId.removePrefix("!"))}")

    private fun streams(intent: Intent): List<Uri> {
        val uris = mutableListOf<Uri>()
        if (intent.action == Intent.ACTION_SEND_MULTIPLE) {
            IntentCompat.getParcelableArrayListExtra(intent, Intent.EXTRA_STREAM, Uri::class.java)?.let { uris += it }
        } else {
            IntentCompat.getParcelableExtra(intent, Intent.EXTRA_STREAM, Uri::class.java)?.let { uris += it }
        }
        // Some apps only put them in the clip.
        if (uris.isEmpty()) {
            val clip = intent.clipData
            if (clip != null) for (i in 0 until clip.itemCount) clip.getItemAt(i).uri?.let { uris += it }
        }
        return uris.filter { it.scheme == "content" }
    }

    /** Copies [uri] into the cache: `{path, name}`, or null if unreadable. */
    private fun copy(uri: Uri, index: Int): Map<String, String>? = try {
        val name = displayName(uri, index)
        val dir = File(sharedDir(), "${System.currentTimeMillis()}-$index").apply { mkdirs() }
        val file = File(dir, name)
        activity.contentResolver.openInputStream(uri)?.use { input ->
            file.outputStream().use { input.copyTo(it) }
        } ?: throw IllegalStateException("no stream")
        mapOf("path" to file.absolutePath, "name" to name)
    } catch (e: Exception) {
        android.util.Log.w("Miscord", "couldn't read a shared file: $e")
        null
    }

    private fun displayName(uri: Uri, index: Int): String {
        var name: String? = null
        try {
            activity.contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use {
                if (it.moveToFirst()) name = it.getString(0)
            }
        } catch (_: Exception) {
        }
        // No folders, nothing hidden.
        val clean = name?.substringAfterLast('/')?.trimStart('.')?.ifBlank { null }
        if (clean != null) return clean
        val ext = activity.contentResolver.getType(uri)?.let { MimeTypeMap.getSingleton().getExtensionFromMimeType(it) }
        return if (ext == null) "shared-${index + 1}" else "shared-${index + 1}.$ext"
    }

    private fun sharedDir() = File(activity.cacheDir, "shared")

    // Copies sent (or abandoned) a day ago.
    private fun clearOldShares() {
        val old = System.currentTimeMillis() - 24 * 60 * 60 * 1000L
        sharedDir().listFiles()?.forEach { if (it.lastModified() < old) it.deleteRecursively() }
    }

    /**
     * An adaptive icon: the room's picture inside the part a launcher
     * shows, or its first letter on its colour.
     */
    private fun icon(bytes: ByteArray?, letter: String, color: Int?): IconCompat {
        val size = 216
        val bitmap = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        canvas.drawColor(color ?: Color.rgb(0x58, 0x65, 0xF2))
        val picture = bytes?.let { BitmapFactory.decodeByteArray(it, 0, it.size) }
        if (picture != null) {
            // The middle 72 of 108dp is what's always shown.
            val inner = size * 72f / 108f
            val edge = (size - inner) / 2
            val side = minOf(picture.width, picture.height)
            val src = Rect((picture.width - side) / 2, (picture.height - side) / 2, 0, 0).apply {
                right = left + side
                bottom = top + side
            }
            canvas.drawBitmap(picture, src, RectF(edge, edge, edge + inner, edge + inner), Paint(Paint.FILTER_BITMAP_FLAG))
        } else {
            val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                this.color = Color.WHITE
                textSize = size * 0.3f
                textAlign = Paint.Align.CENTER
                isFakeBoldText = true
            }
            val y = size / 2f - (paint.descent() + paint.ascent()) / 2
            canvas.drawText(letter, size / 2f, y, paint)
        }
        return IconCompat.createWithAdaptiveBitmap(bitmap)
    }
}
