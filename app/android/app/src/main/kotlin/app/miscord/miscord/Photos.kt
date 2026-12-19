package app.miscord.miscord

import android.Manifest
import android.app.Activity
import android.content.ContentResolver
import android.content.ContentUris
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import android.util.Size
import androidx.core.content.FileProvider
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.concurrent.Executors

/**
 * "miscord/photos": the phone's recent photos and videos, and the camera,
 * for the message box's "+" panel (lib/src/timeline/recent_photos.dart).
 *
 * "access" answers "all", "some" (Android 14's chosen photos only) or
 * "none"; "ask" asks for it and answers the same; "recent" gives the newest
 * [{uri, name, video, duration}]; "thumbnail" a JPEG of one; "copy" copies
 * one into the cache for sending and answers its path; "camera" takes a
 * photo with the camera app and answers its path, or null if none was
 * taken.
 */
class Photos(private val activity: Activity, engine: FlutterEngine) {
    private val main = Handler(Looper.getMainLooper())
    private val work = Executors.newSingleThreadExecutor()
    private var asking: MethodChannel.Result? = null
    private var shooting: MethodChannel.Result? = null
    private var shot: File? = null

    init {
        MethodChannel(engine.dartExecutor.binaryMessenger, "miscord/photos").setMethodCallHandler { call, result ->
            when (call.method) {
                "access" -> result.success(access())
                "ask" -> ask(result)
                "recent" -> off(result) { recent(call.argument<Int>("limit") ?: 60) }
                "thumbnail" -> off(result) {
                    thumbnail(Uri.parse(call.argument<String>("uri")), call.argument<Int>("size") ?: 256)
                }
                "copy" -> off(result) { copy(Uri.parse(call.argument<String>("uri"))) }
                "camera" -> camera(result)
                else -> result.notImplemented()
            }
        }
    }

    /** Runs [job] away from the main thread, answering on it. */
    private fun off(result: MethodChannel.Result, job: () -> Any?) {
        work.execute {
            try {
                val answer = job()
                main.post { result.success(answer) }
            } catch (e: Exception) {
                main.post { result.error("photos", e.message ?: e.toString(), null) }
            }
        }
    }

    private fun granted(permission: String) =
        activity.checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED

    private fun wanted(): Array<String> = when {
        Build.VERSION.SDK_INT >= 34 -> arrayOf(
            Manifest.permission.READ_MEDIA_IMAGES,
            Manifest.permission.READ_MEDIA_VIDEO,
            Manifest.permission.READ_MEDIA_VISUAL_USER_SELECTED,
        )
        Build.VERSION.SDK_INT >= 33 -> arrayOf(Manifest.permission.READ_MEDIA_IMAGES, Manifest.permission.READ_MEDIA_VIDEO)
        else -> arrayOf(Manifest.permission.READ_EXTERNAL_STORAGE)
    }

    private fun access(): String = when {
        Build.VERSION.SDK_INT >= 33 && granted(Manifest.permission.READ_MEDIA_IMAGES) -> "all"
        Build.VERSION.SDK_INT >= 34 && granted(Manifest.permission.READ_MEDIA_VISUAL_USER_SELECTED) -> "some"
        Build.VERSION.SDK_INT < 33 && granted(Manifest.permission.READ_EXTERNAL_STORAGE) -> "all"
        else -> "none"
    }

    private fun ask(result: MethodChannel.Result) {
        if (asking != null) {
            result.error("busy", "Already asking", null)
            return
        }
        asking = result
        activity.requestPermissions(wanted(), PHOTOS_REQUEST)
    }

    /** The answer to the photos prompt, from MainActivity. */
    fun onPhotosPermission() {
        asking?.success(access())
        asking = null
    }

    private fun recent(limit: Int): List<Map<String, Any?>> {
        val resolver = activity.contentResolver
        val columns = arrayOf(
            MediaStore.Files.FileColumns._ID,
            MediaStore.Files.FileColumns.MEDIA_TYPE,
            MediaStore.Files.FileColumns.DISPLAY_NAME,
            MediaStore.Video.VideoColumns.DURATION,
        )
        val args = Bundle().apply {
            putString(
                ContentResolver.QUERY_ARG_SQL_SELECTION,
                "${MediaStore.Files.FileColumns.MEDIA_TYPE} IN (?, ?)",
            )
            putStringArray(
                ContentResolver.QUERY_ARG_SQL_SELECTION_ARGS,
                arrayOf(
                    MediaStore.Files.FileColumns.MEDIA_TYPE_IMAGE.toString(),
                    MediaStore.Files.FileColumns.MEDIA_TYPE_VIDEO.toString(),
                ),
            )
            putStringArray(ContentResolver.QUERY_ARG_SORT_COLUMNS, arrayOf(MediaStore.Files.FileColumns.DATE_ADDED))
            putInt(ContentResolver.QUERY_ARG_SORT_DIRECTION, ContentResolver.QUERY_SORT_DIRECTION_DESCENDING)
            putInt(ContentResolver.QUERY_ARG_LIMIT, limit)
        }
        val found = mutableListOf<Map<String, Any?>>()
        resolver.query(MediaStore.Files.getContentUri("external"), columns, args, null)?.use { c ->
            while (c.moveToNext()) {
                val id = c.getLong(0)
                val video = c.getInt(1) == MediaStore.Files.FileColumns.MEDIA_TYPE_VIDEO
                val base = if (video) MediaStore.Video.Media.EXTERNAL_CONTENT_URI else MediaStore.Images.Media.EXTERNAL_CONTENT_URI
                found += mapOf(
                    "uri" to ContentUris.withAppendedId(base, id).toString(),
                    "name" to c.getString(2),
                    "video" to video,
                    "duration" to if (video && !c.isNull(3)) c.getLong(3) else null,
                )
            }
        }
        return found
    }

    private fun thumbnail(uri: Uri, size: Int): ByteArray? {
        val bitmap: Bitmap = if (Build.VERSION.SDK_INT >= 29) {
            activity.contentResolver.loadThumbnail(uri, Size(size, size), null)
        } else {
            val id = ContentUris.parseId(uri)
            @Suppress("DEPRECATION")
            if (uri.toString().contains("/video/")) {
                MediaStore.Video.Thumbnails.getThumbnail(activity.contentResolver, id, MediaStore.Video.Thumbnails.MINI_KIND, null)
            } else {
                MediaStore.Images.Thumbnails.getThumbnail(activity.contentResolver, id, MediaStore.Images.Thumbnails.MINI_KIND, null)
            } ?: return null
        }
        val out = ByteArrayOutputStream()
        bitmap.compress(Bitmap.CompressFormat.JPEG, 80, out)
        return out.toByteArray()
    }

    private fun copy(uri: Uri): String {
        val resolver = activity.contentResolver
        var name = "photo"
        resolver.query(uri, arrayOf(MediaStore.MediaColumns.DISPLAY_NAME), null, null, null)?.use { c ->
            if (c.moveToFirst() && !c.isNull(0)) name = c.getString(0)
        }
        // A folder per copy, so the file keeps its own name.
        val folder = File(activity.cacheDir, "photos/${System.nanoTime()}").apply { mkdirs() }
        val file = File(folder, name.replace('/', '_'))
        resolver.openInputStream(uri)?.use { input -> file.outputStream().use { input.copyTo(it) } }
            ?: throw IllegalStateException("Couldn't read it")
        return file.path
    }

    private fun camera(result: MethodChannel.Result) {
        if (shooting != null) {
            result.error("busy", "The camera is already open", null)
            return
        }
        shooting = result
        // Miscord asks for the camera for calls, so Android wants it allowed
        // before the camera app may take a photo for us too.
        if (granted(Manifest.permission.CAMERA)) {
            shoot()
        } else {
            activity.requestPermissions(arrayOf(Manifest.permission.CAMERA), CAMERA_REQUEST)
        }
    }

    /** The answer to the camera prompt, from MainActivity. */
    fun onCameraPermission(granted: Boolean) {
        if (granted) {
            shoot()
        } else {
            shooting?.error("camera", "Miscord isn't allowed to use the camera. Allow it in Android's settings for the app.", null)
            shooting = null
        }
    }

    private fun shoot() {
        val folder = File(activity.cacheDir, "camera").apply { mkdirs() }
        val file = File(folder, "photo-${System.currentTimeMillis()}.jpg")
        shot = file
        val uri = FileProvider.getUriForFile(activity, "${activity.packageName}.photos", file)
        val intent = Intent(MediaStore.ACTION_IMAGE_CAPTURE)
            .putExtra(MediaStore.EXTRA_OUTPUT, uri)
            .addFlags(Intent.FLAG_GRANT_WRITE_URI_PERMISSION or Intent.FLAG_GRANT_READ_URI_PERMISSION)
        try {
            activity.startActivityForResult(intent, SHOT_REQUEST)
        } catch (e: Exception) {
            shooting?.error("camera", "There's no camera app to take a photo with", null)
            shooting = null
        }
    }

    /** The camera app is done, from MainActivity. */
    fun onResult(requestCode: Int, resultCode: Int) {
        if (requestCode != SHOT_REQUEST) return
        val file = shot
        shooting?.success(if (resultCode == Activity.RESULT_OK && file != null && file.length() > 0) file.path else null)
        shooting = null
        shot = null
    }

    companion object {
        const val PHOTOS_REQUEST = 7401
        const val CAMERA_REQUEST = 7402
        const val SHOT_REQUEST = 7403
    }
}

/** Hands the camera app a file of ours to put its photo in. A class of its
 * own, as a plugin's FileProvider may be in the manifest too. */
class PhotoFileProvider : FileProvider()
