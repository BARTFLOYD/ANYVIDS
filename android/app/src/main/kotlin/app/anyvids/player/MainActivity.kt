package app.anyvids.player

import android.app.PictureInPictureParams
import android.content.ContentUris
import android.content.Intent
import android.os.Build
import android.provider.MediaStore
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import org.json.JSONObject

class MainActivity : FlutterFragmentActivity() {

    private var sessionEvents: EventChannel.EventSink? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        instance = this

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "anyvids/platform"
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "isPipSupported" -> result.success(
                    Build.VERSION.SDK_INT >= Build.VERSION_CODES.O
                )
                "enterPip" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        try {
                            val params = PictureInPictureParams.Builder().build()
                            enterPictureInPictureMode(params)
                            result.success(true)
                        } catch (e: IllegalStateException) {
                            result.error("pip", e.message, null)
                        }
                    } else {
                        result.success(false)
                    }
                }
                "setBrightness" -> {
                    val v = brightnessArg(call.arguments)
                    runOnUiThread {
                        val lp = window.attributes
                        lp.screenBrightness = v.coerceIn(0.01, 1.0).toFloat()
                        window.attributes = lp
                    }
                    result.success(v)
                }
                "getBrightness" -> {
                    val b = window.attributes.screenBrightness
                    result.success(if (b < 0f) 0.5 else b.toDouble())
                }
                "queryMediaStore" -> {
                    try {
                        val kind = (call.arguments as? Map<*, *>)?.get("kind") as? String ?: "all"
                        result.success(queryMediaStore(kind))
                    } catch (e: Exception) {
                        result.error("mediastore", e.message, null)
                    }
                }
                "sessionStart" -> {
                    val i = Intent(this, MediaPlaybackService::class.java)
                    ContextCompat.startForegroundService(this, i)
                    result.success(true)
                }
                "sessionUpdate" -> {
                    val args = call.arguments as? Map<*, *> ?: emptyMap<String, Any>()
                    val i = Intent(this, MediaPlaybackService::class.java).apply {
                        action = MediaPlaybackService.ACTION_UPDATE
                        putExtra(MediaPlaybackService.EXTRA_TITLE, args["title"] as? String ?: "ANYVIDS")
                        putExtra(MediaPlaybackService.EXTRA_ARTIST, args["artist"] as? String ?: "")
                        putExtra(MediaPlaybackService.EXTRA_PLAYING, args["playing"] as? Boolean ?: false)
                        putExtra(MediaPlaybackService.EXTRA_POSITION, (args["position"] as? Number)?.toLong() ?: 0L)
                        putExtra(MediaPlaybackService.EXTRA_DURATION, (args["duration"] as? Number)?.toLong() ?: 0L)
                        putExtra(MediaPlaybackService.EXTRA_ART_PATH, args["artPath"] as? String)
                    }
                    // Updates must not re-issue startForegroundService every tick (A14 quirks).
                    // Service already started via sessionStart; startService delivers onStartCommand.
                    startService(i)
                    result.success(true)
                }
                "sessionStop" -> {
                    val i = Intent(this, MediaPlaybackService::class.java).apply {
                        action = MediaPlaybackService.ACTION_STOP
                    }
                    startService(i)
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }

        EventChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "anyvids/session_events"
        ).setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                sessionEvents = events
            }
            override fun onCancel(arguments: Any?) {
                sessionEvents = null
            }
        })
    }

    private fun brightnessArg(arguments: Any?): Double {
        return when (arguments) {
            is Number -> arguments.toDouble()
            is Map<*, *> -> (arguments["value"] as? Number)?.toDouble() ?: 0.5
            else -> 0.5
        }
    }

    private fun queryMediaStore(kind: String): String {
        val files = JSONArray()
        val resolver = contentResolver
        fun scan(
            collection: android.net.Uri,
            idCol: String,
            dataCol: String?,
            sizeCol: String,
            dateCol: String,
            mediaKind: String,
        ) {
            val projection = mutableListOf(idCol, sizeCol, dateCol)
            if (dataCol != null) projection.add(dataCol)
            resolver.query(collection, projection.toTypedArray(), null, null, "$dateCol DESC")
                ?.use { c ->
                    val iId = c.getColumnIndexOrThrow(idCol)
                    val iSize = c.getColumnIndexOrThrow(sizeCol)
                    val iDate = c.getColumnIndexOrThrow(dateCol)
                    val iData = if (dataCol != null) c.getColumnIndex(dataCol) else -1
                    while (c.moveToNext()) {
                        val id = c.getLong(iId)
                        val size = c.getLong(iSize)
                        val mtime = c.getLong(iDate)
                        val path = if (iData >= 0) c.getString(iData) ?: "" else ""
                        val uri = ContentUris.withAppendedId(collection, id).toString()
                        val name = if (path.isNotEmpty()) path.substringAfterLast('/') else "media_$id"
                        val ext = name.substringAfterLast('.', missingDelimiterValue = "").lowercase()
                        val obj = JSONObject()
                        obj.put("path", if (path.isNotEmpty()) path else uri)
                        obj.put("size", size)
                        obj.put("mtime", mtime)
                        obj.put("ext", ext)
                        obj.put("kind", mediaKind)
                        obj.put("uri", uri)
                        files.put(obj)
                    }
                }
        }

        val videoCollection = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            MediaStore.Video.Media.getContentUri(MediaStore.VOLUME_EXTERNAL)
        } else {
            MediaStore.Video.Media.EXTERNAL_CONTENT_URI
        }
        val audioCollection = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            MediaStore.Audio.Media.getContentUri(MediaStore.VOLUME_EXTERNAL)
        } else {
            MediaStore.Audio.Media.EXTERNAL_CONTENT_URI
        }

        if (kind == "all" || kind == "video") {
            scan(
                videoCollection,
                MediaStore.Video.Media._ID,
                MediaStore.Video.Media.DATA,
                MediaStore.Video.Media.SIZE,
                MediaStore.Video.Media.DATE_MODIFIED,
                "video",
            )
        }
        if (kind == "all" || kind == "audio") {
            scan(
                audioCollection,
                MediaStore.Audio.Media._ID,
                MediaStore.Audio.Media.DATA,
                MediaStore.Audio.Media.SIZE,
                MediaStore.Audio.Media.DATE_MODIFIED,
                "audio",
            )
        }
        val root = JSONObject()
        root.put("files", files)
        return root.toString()
    }

    companion object {
        @Volatile private var instance: MainActivity? = null

        fun emitSessionEvent(data: Map<String, Any?>) {
            instance?.runOnUiThread {
                instance?.sessionEvents?.success(data)
            }
        }
    }
}
