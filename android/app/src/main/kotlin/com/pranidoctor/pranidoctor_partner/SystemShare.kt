package com.pranidoctor.partner

import android.app.Activity
import android.content.Intent
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/** Opens the Android share sheet for plain text. Answers true only when the sheet was opened. */
internal fun registerSystemShare(activity: Activity, engine: FlutterEngine) {
    MethodChannel(engine.dartExecutor.binaryMessenger, "pranidoctor/share")
        .setMethodCallHandler { call, result ->
            if (call.method != "text") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val text = call.argument<String>("text").orEmpty().take(4000)
            if (text.isBlank()) {
                result.success(false)
                return@setMethodCallHandler
            }
            try {
                val send = Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, text)
                activity.startActivity(Intent.createChooser(send, null))
                result.success(true)
            } catch (_: Exception) {
                result.success(false)
            }
        }
}
