package com.pranidoctor.partner

import android.content.Intent

import android.content.pm.ApplicationInfo
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val paymentCheckout by lazy { PaymentCheckout(this) }
    private var serviceLocation: ServiceLocationChannel? = null
    private var callPermissions: CallMediaPermissions? = null

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        serviceLocation?.onPermissionResult(requestCode)
        callPermissions?.onPermissionResult(requestCode)
    }

    override fun onDestroy() {
        lockHandler.removeCallbacks(lockTimeout)
        removeCallCover()
        paymentCheckout.close()
        callPermissions?.close()
        callPermissions = null
        serviceLocation?.close()
        serviceLocation = null
        super.onDestroy()
    }

    private var callRingtone: android.media.Ringtone? = null

    private var callCover: android.view.View? = null
    private var coverNeeded = false
    private val lockHandler = android.os.Handler(android.os.Looper.getMainLooper())
    private val lockTimeout = Runnable { setCallLockScreen(false) }

    private fun removeCallCover() {
        (callCover?.parent as? android.view.ViewGroup)?.removeView(callCover)
        callCover = null
    }

    private fun installCallCover() {
        if (!coverNeeded || callCover != null) return
        coverNeeded = false
        val decor = window.decorView as? android.view.ViewGroup ?: return
        val cover = android.widget.FrameLayout(this).apply {
            setBackgroundColor(android.graphics.Color.rgb(18, 32, 27))
            isClickable = true
            isFocusable = true
            addView(android.widget.ProgressBar(context), android.widget.FrameLayout.LayoutParams(
                (48 * resources.displayMetrics.density).toInt(),
                (48 * resources.displayMetrics.density).toInt(),
                android.view.Gravity.CENTER
            ))
        }
        decor.addView(cover, android.view.ViewGroup.LayoutParams(
            android.view.ViewGroup.LayoutParams.MATCH_PARENT,
            android.view.ViewGroup.LayoutParams.MATCH_PARENT
        ))
        callCover = cover
    }

    @Suppress("DEPRECATION")
    private fun setCallLockScreen(enabled: Boolean) {
        if (android.os.Build.VERSION.SDK_INT >= 27) {
            setShowWhenLocked(enabled)
            setTurnScreenOn(enabled)
        }
        val flags = android.view.WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
            android.view.WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON
        if (enabled) window.addFlags(flags) else {
            window.clearFlags(flags)
            lockHandler.removeCallbacks(lockTimeout)
            coverNeeded = false
            removeCallCover()
        }
    }

    private fun handleCallIntent(intent: android.content.Intent?) {
        if (intent?.action != "SELECT_NOTIFICATION") return
        val payload = intent.getStringExtra("payload") ?: return
        if (!payload.matches(Regex("call_[a-f0-9]{20}"))) return
        val pending = getSharedPreferences("FlutterSharedPreferences", MODE_PRIVATE)
            .getString("flutter.telemed.pendingCall", null) ?: return
        val parts = pending.split("|")
        val expires = parts.getOrNull(1)?.toLongOrNull() ?: return
        if (parts.getOrNull(0) != payload.removePrefix("call_") || expires <= System.currentTimeMillis()) return
        coverNeeded = getSystemService(android.app.KeyguardManager::class.java).isKeyguardLocked
        setCallLockScreen(true)
        lockHandler.removeCallbacks(lockTimeout)
        lockHandler.postDelayed(lockTimeout, (expires - System.currentTimeMillis()).coerceIn(0L, 120000L))
    }

    override fun onCreate(savedInstanceState: android.os.Bundle?) {
        handleCallIntent(intent)
        super.onCreate(savedInstanceState)
        installCallCover()
    }

    override fun onNewIntent(intent: android.content.Intent) {
        super.onNewIntent(intent)
        handleCallIntent(intent)
        installCallCover()
    }
    override fun onUserLeaveHint() {
        if (!getSystemService(android.app.KeyguardManager::class.java).isKeyguardLocked) {
            setCallLockScreen(false)
        }
        super.onUserLeaveHint()
    }

    override fun onStop() {
        callRingtone?.stop()
        callRingtone = null
        super.onStop()
    }
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        registerServiceVideoPreview(this, flutterEngine)
        registerSystemShare(this, flutterEngine)
        DocumentPreviewChannel(this, flutterEngine.dartExecutor.binaryMessenger)
        callPermissions = CallMediaPermissions(this, flutterEngine.dartExecutor.binaryMessenger)
        serviceLocation = ServiceLocationChannel(this, flutterEngine.dartExecutor.binaryMessenger)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "pranidoctor/payment")
            .setMethodCallHandler { call, result ->
                if (call.method == "checkout") {
                    paymentCheckout.open(
                        call.argument<String>("url").orEmpty(),
                        call.argument<String>("apiOrigin").orEmpty(),
                        call.argument<String>("title").orEmpty(),
                        call.argument<List<String>>("allowedHosts").orEmpty(),
                        result
                    )
                } else result.notImplemented()
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "pranidoctor/ringtone")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "callUiReady" -> {
                        removeCallCover()
                        result.success(null)
                    }
                    "unlockForCall" -> {
                        val keyguard = getSystemService(android.app.KeyguardManager::class.java)
                        if (!keyguard.isKeyguardLocked) {
                            result.success(true)
                        } else if (android.os.Build.VERSION.SDK_INT >= 26) {
                            try {
                                keyguard.requestDismissKeyguard(this, object : android.app.KeyguardManager.KeyguardDismissCallback() {
                                    override fun onDismissSucceeded() { result.success(true) }
                                    override fun onDismissCancelled() { result.success(false) }
                                    override fun onDismissError() { result.success(false) }
                                })
                            } catch (_: Exception) { result.success(false) }
                        } else result.success(false)
                    }
                    "fullScreenAllowed" -> {
                        val allowed = if (android.os.Build.VERSION.SDK_INT >= 34) {
                            getSystemService(android.app.NotificationManager::class.java).canUseFullScreenIntent()
                        } else true
                        result.success(allowed)
                    }
                    "notificationSettings" -> {
                        try {
                            val intent = if (android.os.Build.VERSION.SDK_INT >= 26) {
                                Intent(android.provider.Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                                    .putExtra(android.provider.Settings.EXTRA_APP_PACKAGE, packageName)
                            } else {
                                Intent(android.provider.Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                    android.net.Uri.parse("package:$packageName"))
                            }
                            startActivity(intent)
                            result.success(null)
                        } catch (_: Exception) { result.error("SETTINGS", "Settings unavailable", null) }
                    }
                    "chime" -> {
                        try {
                            val uri = android.media.RingtoneManager.getDefaultUri(android.media.RingtoneManager.TYPE_NOTIFICATION)
                            android.media.RingtoneManager.getRingtone(this, uri)?.play()
                            result.success(null)
                        } catch (_: Exception) { result.error("CHIME", "Sound unavailable", null) }
                    }
                    "play" -> {
                        try {
                            callRingtone?.stop()
                            val uri = android.media.RingtoneManager.getDefaultUri(android.media.RingtoneManager.TYPE_RINGTONE)
                            callRingtone = android.media.RingtoneManager.getRingtone(this, uri)
                            if (android.os.Build.VERSION.SDK_INT >= 28) callRingtone?.isLooping = true
                            callRingtone?.play()
                            result.success(null)
                        } catch (_: Exception) { result.error("RINGTONE", "Ringtone unavailable", null) }
                    }
                    "prepareCalls" -> {
                        if (android.os.Build.VERSION.SDK_INT >= 26) {
                            val manager = getSystemService(android.app.NotificationManager::class.java)
                            val channel = android.app.NotificationChannel("pranidoctor_calls", "Incoming calls",
                                android.app.NotificationManager.IMPORTANCE_HIGH)
                            channel.setSound(android.media.RingtoneManager.getDefaultUri(android.media.RingtoneManager.TYPE_RINGTONE),
                                android.media.AudioAttributes.Builder()
                                    .setUsage(android.media.AudioAttributes.USAGE_NOTIFICATION_RINGTONE)
                                    .setContentType(android.media.AudioAttributes.CONTENT_TYPE_SONIFICATION).build())
                            manager.createNotificationChannel(channel)
                            manager.createNotificationChannel(android.app.NotificationChannel(
                                "pranidoctor_chat", "Telemedicine messages", android.app.NotificationManager.IMPORTANCE_HIGH
                            ).apply { lockscreenVisibility = android.app.Notification.VISIBILITY_PRIVATE })
                            manager.createNotificationChannel(android.app.NotificationChannel(
                                "pranidoctor_emergency", "Urgent consultations", android.app.NotificationManager.IMPORTANCE_HIGH
                            ).apply {
                                setSound(android.media.RingtoneManager.getDefaultUri(android.media.RingtoneManager.TYPE_RINGTONE),
                                    android.media.AudioAttributes.Builder()
                                        .setUsage(android.media.AudioAttributes.USAGE_NOTIFICATION_RINGTONE)
                                        .setContentType(android.media.AudioAttributes.CONTENT_TYPE_SONIFICATION).build())
                            })
                        }
                        result.success(null)
                    }
                    "clearLock" -> {
                        setCallLockScreen(false)
                        result.success(null)
                    }
                    "stop" -> {
                        callRingtone?.stop()
                        callRingtone = null
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "pranidoctor/partner_dev")
            .setMethodCallHandler { call, result ->
                if (call.method != "host") {
                    result.notImplemented()
                } else if ((applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE) != 0) {
                    val id = resources.getIdentifier("partner_dev_host", "string", packageName)
                    val emulator = android.os.Build.FINGERPRINT.startsWith("generic") ||
                        android.os.Build.FINGERPRINT.contains("emulator") ||
                        android.os.Build.MODEL.contains("Emulator") ||
                        android.os.Build.MODEL.contains("sdk_gphone")
                    result.success(if (emulator) "10.0.2.2" else if (id != 0) getString(id) else "")
                } else {
                    result.success("")
                }
            }
    }
}

