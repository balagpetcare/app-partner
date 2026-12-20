package com.pranidoctor.partner

import android.app.Activity
import android.app.AlertDialog
import android.net.Uri
import android.view.ViewGroup
import android.widget.FrameLayout
import android.widget.MediaController
import android.widget.ProgressBar
import android.widget.VideoView
import android.widget.Toast
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

internal fun registerServiceVideoPreview(activity: Activity, engine: FlutterEngine) {
    MethodChannel(engine.dartExecutor.binaryMessenger, "pranidoctor/service_video")
        .setMethodCallHandler { call, result ->
            if (call.method != "open") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val raw = call.argument<String>("url")
            val uri = raw?.let { Uri.parse(it) }
            if (uri == null || uri.scheme !in listOf("https", "http") || uri.host.isNullOrBlank()) {
                result.success(false)
                return@setMethodCallHandler
            }
            val frame = FrameLayout(activity)
            frame.minimumHeight = (220 * activity.resources.displayMetrics.density).toInt()
            frame.setBackgroundColor(android.graphics.Color.BLACK)
            val video = VideoView(activity)
            val progress = ProgressBar(activity)
            frame.addView(video, FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.MATCH_PARENT))
            frame.addView(progress, FrameLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT,
                ViewGroup.LayoutParams.WRAP_CONTENT, android.view.Gravity.CENTER))
            val dialog = AlertDialog.Builder(activity).setView(frame)
                .setNegativeButton(android.R.string.cancel, null).create()
            val controller = MediaController(activity)
            controller.setAnchorView(video)
            video.setMediaController(controller)
            video.setOnPreparedListener { progress.visibility = android.view.View.GONE; video.start() }
            video.setOnErrorListener { _, _, _ ->
                dialog.dismiss()
                Toast.makeText(activity, "Video could not be played", Toast.LENGTH_SHORT).show()
                true
            }
            dialog.setOnDismissListener { video.stopPlayback() }
            dialog.show()
            video.setVideoURI(uri)
            result.success(true)
        }
}
