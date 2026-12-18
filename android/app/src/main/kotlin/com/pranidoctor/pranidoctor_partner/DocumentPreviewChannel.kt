package com.pranidoctor.partner

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.pdf.PdfRenderer
import android.os.ParcelFileDescriptor
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File

/** Render a single PDF page in the app sandbox. No document is shared externally. */
class DocumentPreviewChannel(context: Context, messenger: BinaryMessenger) {
    private val app = context.applicationContext
    init {
        MethodChannel(messenger, "pranidoctor/document-preview").setMethodCallHandler { call, result ->
            if (call.method != "renderPdfPage") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val bytes = call.argument<ByteArray>("bytes")
            val index = call.argument<Int>("index") ?: 0
            if (bytes == null || bytes.size > 8 * 1024 * 1024 || index < 0) {
                result.error("INVALID_DOCUMENT", "Invalid document", null)
                return@setMethodCallHandler
            }
            Thread {
                var temp: File? = null
                try {
                    temp = File.createTempFile("preview-", ".pdf", app.cacheDir)
                    temp.writeBytes(bytes)
                    val descriptor = ParcelFileDescriptor.open(temp, ParcelFileDescriptor.MODE_READ_ONLY)
                    PdfRenderer(descriptor).use { renderer ->
                        require(index < renderer.pageCount)
                        renderer.openPage(index).use { page ->
                            val scale = 1400.0 / maxOf(page.width, page.height).coerceAtLeast(1)
                            val bitmap = Bitmap.createBitmap(
                                (page.width * scale).toInt().coerceAtLeast(1),
                                (page.height * scale).toInt().coerceAtLeast(1),
                                Bitmap.Config.ARGB_8888
                            )
                            bitmap.eraseColor(Color.WHITE)
                            page.render(bitmap, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                            val output = ByteArrayOutputStream()
                            bitmap.compress(Bitmap.CompressFormat.PNG, 100, output)
                            bitmap.recycle()
                            val data = mapOf("image" to output.toByteArray(), "count" to renderer.pageCount)
                            android.os.Handler(android.os.Looper.getMainLooper()).post { result.success(data) }
                        }
                    }
                } catch (_: Exception) {
                    android.os.Handler(android.os.Looper.getMainLooper()).post {
                        result.error("PREVIEW_FAILED", "Could not render PDF", null)
                    }
                } finally {
                    temp?.delete()
                }
            }.start()
        }
    }
}
