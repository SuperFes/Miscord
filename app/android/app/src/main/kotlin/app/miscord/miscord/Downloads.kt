package app.miscord.miscord

import android.Manifest
import android.app.Activity
import android.content.ContentValues
import android.content.Intent
import android.content.pm.PackageManager
import android.media.MediaScannerConnection
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.DocumentsContract
import android.provider.MediaStore
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

/**
 * Saving downloads where people can find them: Download/Miscord, a folder
 * they picked (kept with lasting access), or wherever the system's Save
 * dialog puts each one. Dart downloads the file into the cache first and
 * hands over its path.
 */
class Downloads(private val activity: Activity, engine: FlutterEngine) {
    private val io = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())

    // Waiting on the folder picker, the Save dialog or the storage prompt.
    private var picking: MethodChannel.Result? = null
    private var savingAs: Pending? = null
    private var permitting: Pending? = null

    private class Pending(val file: String, val name: String, val mime: String, val result: MethodChannel.Result)

    init {
        MethodChannel(engine.dartExecutor.binaryMessenger, "miscord/downloads").setMethodCallHandler { call, result ->
            val file = call.argument<String>("file")
            val name = call.argument<String>("name") ?: "download"
            val mime = call.argument<String>("mime") ?: "application/octet-stream"
            when (call.method) {
                "pickFolder" -> {
                    picking?.success(null)
                    picking = result
                    val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE)
                        .addFlags(Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION)
                    activity.startActivityForResult(intent, FOLDER_REQUEST)
                }
                "folderName" -> result.success(call.argument<String>("tree")?.let { folderName(it) })
                "toDownloads" -> toDownloads(Pending(file!!, name, mime, result))
                "toFolder" -> {
                    val tree = Uri.parse(call.argument<String>("tree")!!)
                    work(result) { toFolder(tree, file!!, name, mime) }
                }
                "saveAs" -> {
                    savingAs?.result?.success(null)
                    savingAs = Pending(file!!, name, mime, result)
                    val intent = Intent(Intent.ACTION_CREATE_DOCUMENT)
                        .addCategory(Intent.CATEGORY_OPENABLE)
                        .setType(mime)
                        .putExtra(Intent.EXTRA_TITLE, name)
                    activity.startActivityForResult(intent, SAVE_AS_REQUEST)
                }
                else -> result.notImplemented()
            }
        }
    }

    /** Copies off the main thread, answering on it: where it went, or the error. */
    private fun work(result: MethodChannel.Result, job: () -> String) {
        io.execute {
            try {
                val where = job()
                main.post { result.success(where) }
            } catch (e: Exception) {
                main.post { result.error("save", e.message ?: e.toString(), null) }
            }
        }
    }

    private fun copy(file: String, to: Uri) {
        activity.contentResolver.openOutputStream(to)?.use { out ->
            File(file).inputStream().use { it.copyTo(out) }
        } ?: throw IllegalStateException("couldn't write there")
    }

    // Android 10 and up: MediaStore's Downloads, no permission needed.
    // Android 9: the public folder itself, with the storage permission.
    private fun toDownloads(p: Pending) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            work(p.result) {
                val values = ContentValues().apply {
                    put(MediaStore.Downloads.DISPLAY_NAME, p.name)
                    put(MediaStore.Downloads.MIME_TYPE, p.mime)
                    put(MediaStore.Downloads.RELATIVE_PATH, "${Environment.DIRECTORY_DOWNLOADS}/Miscord")
                    put(MediaStore.Downloads.IS_PENDING, 1)
                }
                val resolver = activity.contentResolver
                val uri = resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
                    ?: throw IllegalStateException("Android wouldn't make the file")
                try {
                    copy(p.file, uri)
                } catch (e: Exception) {
                    resolver.delete(uri, null, null)
                    throw e
                }
                resolver.update(uri, ContentValues().apply { put(MediaStore.Downloads.IS_PENDING, 0) }, null, null)
                "Download/Miscord"
            }
            return
        }
        if (activity.checkSelfPermission(Manifest.permission.WRITE_EXTERNAL_STORAGE) != PackageManager.PERMISSION_GRANTED) {
            permitting?.result?.error("save", "asked again", null)
            permitting = p
            activity.requestPermissions(arrayOf(Manifest.permission.WRITE_EXTERNAL_STORAGE), STORAGE_REQUEST)
            return
        }
        work(p.result) {
            @Suppress("DEPRECATION")
            val dir = File(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS), "Miscord")
            dir.mkdirs()
            val target = unused(dir, p.name)
            File(p.file).copyTo(target)
            MediaScannerConnection.scanFile(activity, arrayOf(target.path), arrayOf(p.mime), null)
            "Download/Miscord"
        }
    }

    /** `name`, or `name (2)` and so on when that's taken. */
    private fun unused(dir: File, name: String): File {
        val dot = name.lastIndexOf('.').takeIf { it > 0 } ?: name.length
        var n = 1
        var file = File(dir, name)
        while (file.exists()) {
            n++
            file = File(dir, "${name.substring(0, dot)} ($n)${name.substring(dot)}")
        }
        return file
    }

    private fun toFolder(tree: Uri, file: String, name: String, mime: String): String {
        val parent = DocumentsContract.buildDocumentUriUsingTree(tree, DocumentsContract.getTreeDocumentId(tree))
        val doc = DocumentsContract.createDocument(activity.contentResolver, parent, mime, name)
            ?: throw IllegalStateException("the folder wouldn't take it")
        copy(file, doc)
        return folderName(tree.toString()) ?: "the folder"
    }

    /** The picked folder's name, or null once Miscord can't write there any more. */
    private fun folderName(tree: String): String? {
        val uri = Uri.parse(tree)
        val held = activity.contentResolver.persistedUriPermissions.any { it.uri == uri && it.isWritePermission }
        if (!held) return null
        return try {
            val doc = DocumentsContract.buildDocumentUriUsingTree(uri, DocumentsContract.getTreeDocumentId(uri))
            activity.contentResolver.query(doc, arrayOf(DocumentsContract.Document.COLUMN_DISPLAY_NAME), null, null, null)
                ?.use { if (it.moveToFirst()) it.getString(0) else null }
        } catch (e: Exception) {
            null
        }
    }

    fun onResult(requestCode: Int, resultCode: Int, data: Intent?) {
        when (requestCode) {
            FOLDER_REQUEST -> {
                val result = picking ?: return
                picking = null
                val uri = data?.data
                if (resultCode != Activity.RESULT_OK || uri == null) return result.success(null)
                val flags = Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION
                activity.contentResolver.takePersistableUriPermission(uri, flags)
                result.success(mapOf("tree" to uri.toString(), "name" to (folderName(uri.toString()) ?: "")))
            }
            SAVE_AS_REQUEST -> {
                val p = savingAs ?: return
                savingAs = null
                val uri = data?.data
                if (resultCode != Activity.RESULT_OK || uri == null) return p.result.success(null)
                work(p.result) {
                    copy(p.file, uri)
                    p.name
                }
            }
        }
    }

    fun onPermission(granted: Boolean) {
        val p = permitting ?: return
        permitting = null
        if (granted) toDownloads(p) else p.result.error("save", "Miscord wasn't allowed to save to your storage", null)
    }

    companion object {
        const val FOLDER_REQUEST = 7301
        const val SAVE_AS_REQUEST = 7302
        const val STORAGE_REQUEST = 7303
    }
}
