package com.pranidoctor.partner

import android.app.Activity
import android.app.Dialog
import android.graphics.Color
import android.net.Uri
import android.os.Build
import android.view.Gravity
import android.view.KeyEvent
import android.view.View
import android.view.Window
import android.view.WindowManager
import android.webkit.WebResourceRequest
import android.webkit.WebView
import android.webkit.WebViewClient
import android.webkit.WebChromeClient
import android.widget.LinearLayout
import android.widget.ProgressBar
import android.widget.TextView
import android.widget.Toast
import io.flutter.plugin.common.MethodChannel

/** Hosted payment page. No JavaScript bridge or access to local files is exposed. */
class PaymentCheckout(private val activity: Activity) {
    private var dialog: Dialog? = null
    private var web: WebView? = null
    private var pending: MethodChannel.Result? = null

    fun open(url: String, apiOrigin: String, title: String, allowedHosts: List<String>, result: MethodChannel.Result) {
        if (pending != null) {
            result.error("CHECKOUT_BUSY", "Checkout is already open", null)
            return
        }
        val initial = Uri.parse(url)
        val origin = Uri.parse(apiOrigin)
        val host = initial.host?.lowercase().orEmpty()
        val trustedHosts = allowedHosts.map { it.trim().lowercase() }
            .filter { it.matches(Regex("[a-z0-9]+(?:[.-][a-z0-9]+)*")) }.toSet()
        fun trusted(target: Uri): Boolean {
            val targetHost = target.host?.lowercase().orEmpty()
            return target.scheme == "https" && target.userInfo == null &&
                (targetHost == "eps.com.bd" || targetHost.endsWith(".eps.com.bd") || targetHost in trustedHosts)
        }
        fun isReturn(target: Uri): Boolean =
            target.scheme == origin.scheme && target.host == origin.host && target.port == origin.port &&
                target.userInfo == null && target.path == "/api/telemed/payments/return"
        if (initial.scheme != "https" || initial.userInfo != null ||
            !(host == "eps.com.bd" || host.endsWith(".eps.com.bd")) ||
            origin.scheme != "https" || origin.host.isNullOrEmpty() || origin.userInfo != null) {
            result.error("CHECKOUT_URL", "Invalid checkout address", null)
            return
        }
        pending = result
        val sheet = Dialog(activity, android.R.style.Theme_Material_Light_NoActionBar)
        dialog = sheet
        sheet.requestWindowFeature(Window.FEATURE_NO_TITLE)
        sheet.window?.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        val layout = LinearLayout(activity).apply { orientation = LinearLayout.VERTICAL }
        val bar = LinearLayout(activity).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(16, 8, 16, 8)
        }
        val close = TextView(activity).apply {
            text = "×"
            textSize = 28f
            gravity = Gravity.CENTER
            contentDescription = if (title.any { it.code > 127 }) "পেমেন্ট বন্ধ করুন" else "Close checkout"
            setOnClickListener { finish("closed") }
        }
        val label = TextView(activity).apply {
            text = title
            textSize = 18f
            setPadding(16, 0, 0, 0)
            gravity = Gravity.CENTER_VERTICAL
        }
        bar.addView(close, LinearLayout.LayoutParams(56.dp(), 56.dp()))
        bar.addView(label, LinearLayout.LayoutParams(0, 56.dp(), 1f))
        layout.addView(bar)
        val domain = TextView(activity).apply {
            text = host
            textSize = 12f
            setPadding(24.dp(), 0, 24.dp(), 8.dp())
        }
        layout.addView(domain)
        val progress = ProgressBar(activity, null, android.R.attr.progressBarStyleHorizontal).apply {
            max = 100
        }
        layout.addView(progress, LinearLayout.LayoutParams(-1, 3.dp()))
        val page = WebView(activity)
        web = page
        page.settings.apply {
            javaScriptEnabled = true
            domStorageEnabled = true
            allowFileAccess = false
            allowContentAccess = false
            if (Build.VERSION.SDK_INT >= 21) mixedContentMode = android.webkit.WebSettings.MIXED_CONTENT_NEVER_ALLOW
        }
        page.webViewClient = object : WebViewClient() {
            override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest): Boolean {
                if (!request.isForMainFrame) return false
                val target = request.url
                if (isReturn(target)) {
                    finish("returned")
                    return true
                }
                if (!trusted(target)) {
                    Toast.makeText(activity, if (title.any { it.code > 127 }) "এই পদ্ধতি অ্যাপে সমর্থিত নয়" else "This payment method cannot open here", Toast.LENGTH_LONG).show()
                    return true
                }
                domain.text = target.host.orEmpty()
                return false
            }
            override fun onPageStarted(view: WebView, url: String?, favicon: android.graphics.Bitmap?) {
                if (url == null) return
                val target = Uri.parse(url)
                if (isReturn(target)) {
                    view.stopLoading()
                    finish("returned")
                    return
                }
                if (!trusted(target)) {
                    view.stopLoading()
                    finish("blocked")
                }
            }
        }
        page.webChromeClient = object : WebChromeClient() {
            override fun onProgressChanged(view: WebView, value: Int) {
                progress.progress = value
                progress.visibility = if (value >= 100) View.GONE else View.VISIBLE
            }
        }
        layout.addView(page, LinearLayout.LayoutParams(-1, 0, 1f))
        sheet.setContentView(layout)
        sheet.setOnCancelListener { finish("closed") }
        sheet.setOnKeyListener { _, key, event ->
            if (key == KeyEvent.KEYCODE_BACK && event.action == KeyEvent.ACTION_UP) {
                if (page.canGoBack()) page.goBack() else finish("closed")
                true
            } else false
        }
        sheet.show()
        sheet.window?.setLayout(WindowManager.LayoutParams.MATCH_PARENT, WindowManager.LayoutParams.MATCH_PARENT)
        page.loadUrl(url)
    }

    fun close() = finish("closed")

    private fun finish(state: String) {
        val result = pending
        pending = null
        dialog?.dismiss()
        dialog = null
        web?.let { page ->
            (page.parent as? android.view.ViewGroup)?.removeView(page)
            page.stopLoading()
            page.destroy()
        }
        web = null
        result?.success(state)
    }

    private fun Int.dp(): Int = (this * activity.resources.displayMetrics.density + 0.5f).toInt()
}
