package app.anyvids.player

import android.app.PictureInPictureParams
import android.os.Build
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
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
                else -> result.notImplemented()
            }
        }
    }

    /** Accept bare Number or {"value": Number} from Dart MethodChannel. */
    private fun brightnessArg(arguments: Any?): Double {
        return when (arguments) {
            is Number -> arguments.toDouble()
            is Map<*, *> -> (arguments["value"] as? Number)?.toDouble() ?: 0.5
            else -> 0.5
        }
    }
}
