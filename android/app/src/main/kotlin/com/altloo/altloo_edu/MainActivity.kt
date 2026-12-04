package com.altloo.altloo_edu

import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    private val channelName = "altloo/slideshow"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                if (call.method != "make") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val images = call.argument<List<String>>("images") ?: emptyList()
                val title = call.argument<String>("title") ?: ""
                val subtitle = call.argument<String>("subtitle") ?: ""
                val seconds = call.argument<Int>("seconds") ?: 60
                val size = call.argument<Int>("size") ?: 720
                if (images.isEmpty()) {
                    result.error("no_images", "no images", null)
                    return@setMethodCallHandler
                }
                val main = Handler(Looper.getMainLooper())
                Thread {
                    try {
                        val out = File(cacheDir, "altloo_" + System.currentTimeMillis() + ".mp4")
                        val path = SlideshowEncoder(
                            applicationContext, images, out, title, subtitle, seconds, size
                        ).encode()
                        main.post { result.success(path) }
                    } catch (t: Throwable) {
                        main.post { result.error("encode_failed", t.message ?: "error", null) }
                    }
                }.start()
            }
    }
}
