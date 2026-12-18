package com.pranidoctor.partner

import android.Manifest
import android.content.pm.PackageManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/** Requests media permissions only when a participant chooses to join a call. */
class CallMediaPermissions(private val activity: android.app.Activity, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "pranidoctor/call_permissions")
    private var pending: MethodChannel.Result? = null
    private val code = 4211

    init {
        channel.setMethodCallHandler { call, result ->
            if (call.method != "request") {
                result.notImplemented()
            } else if (pending != null) {
                result.error("BUSY", "Permission request in progress", null)
            } else {
                val video = call.argument<Boolean>("video") == true
                val permissions = if (video) arrayOf(Manifest.permission.RECORD_AUDIO, Manifest.permission.CAMERA)
                    else arrayOf(Manifest.permission.RECORD_AUDIO)
                val missing = permissions.filter { activity.checkSelfPermission(it) != PackageManager.PERMISSION_GRANTED }
                if (missing.isEmpty()) result.success(status())
                else {
                    pending = result
                    activity.requestPermissions(missing.toTypedArray(), code)
                }
            }
        }
    }

    private fun status() = mapOf(
        "microphone" to (activity.checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED),
        "camera" to (activity.checkSelfPermission(Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED)
    )

    fun onPermissionResult(requestCode: Int) {
        if (requestCode != code) return
        pending?.success(status())
        pending = null
    }

    fun close() {
        pending?.error("CLOSED", "Activity closed", null)
        pending = null
        channel.setMethodCallHandler(null)
    }
}
