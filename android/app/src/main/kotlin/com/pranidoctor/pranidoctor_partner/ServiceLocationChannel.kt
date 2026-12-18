package com.pranidoctor.partner

import android.Manifest
import android.app.Activity
import android.content.pm.PackageManager
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/** One foreground fix. Automatic sync never prompts for OS permission. */
class ServiceLocationChannel(private val activity: Activity, messenger: BinaryMessenger) {
    private val manager = requireNotNull(activity.getSystemService(LocationManager::class.java))
    private val handler = Handler(Looper.getMainLooper())
    private var pending: MethodChannel.Result? = null
    private var listener: LocationListener? = null
    private val timeout = Runnable { finish(null, "LOCATION_TIMEOUT") }
    private val requestCode = 4218

    init {
        MethodChannel(messenger, "pranidoctor/service-location").setMethodCallHandler { call, result ->
            if (call.method != "current" && call.method != "currentIfGranted") result.notImplemented()
            else if (pending != null) result.error("LOCATION_BUSY", "Location request already active", null)
            else if (call.method == "currentIfGranted" &&
                !has(Manifest.permission.ACCESS_FINE_LOCATION) && !has(Manifest.permission.ACCESS_COARSE_LOCATION))
                result.error("LOCATION_DENIED", "Location permission unavailable", null)
            else {
                pending = result
                if (has(Manifest.permission.ACCESS_FINE_LOCATION) || has(Manifest.permission.ACCESS_COARSE_LOCATION)) {
                    requestFix()
                } else {
                    activity.requestPermissions(arrayOf(Manifest.permission.ACCESS_FINE_LOCATION,
                        Manifest.permission.ACCESS_COARSE_LOCATION), requestCode)
                }
            }
        }
    }

    private fun has(permission: String) = activity.checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED

    fun onPermissionResult(code: Int) {
        if (code != requestCode) return
        if (has(Manifest.permission.ACCESS_FINE_LOCATION) || has(Manifest.permission.ACCESS_COARSE_LOCATION)) requestFix()
        else finish(null, "LOCATION_DENIED")
    }

    @Suppress("DEPRECATION", "MissingPermission")
    private fun requestFix() {
        try {
            val providers = if (has(Manifest.permission.ACCESS_FINE_LOCATION))
                listOf(LocationManager.GPS_PROVIDER, LocationManager.NETWORK_PROVIDER)
            else listOf(LocationManager.NETWORK_PROVIDER)
            val provider = providers.firstOrNull { manager.isProviderEnabled(it) }
            if (provider == null) { finish(null, "LOCATION_DISABLED"); return }
            val callback = object : LocationListener {
                override fun onLocationChanged(location: Location) {
                    finish(mapOf("lat" to location.latitude, "lng" to location.longitude,
                        "accuracyM" to location.accuracy.toDouble()), null)
                }
                override fun onProviderDisabled(provider: String) { finish(null, "LOCATION_DISABLED") }
                override fun onProviderEnabled(provider: String) {}
                override fun onStatusChanged(provider: String?, status: Int, extras: Bundle?) {}
            }
            listener = callback
            handler.postDelayed(timeout, 20000)
            manager.requestSingleUpdate(provider, callback, Looper.getMainLooper())
        } catch (_: Exception) { finish(null, "LOCATION_UNAVAILABLE") }
    }

    private fun finish(value: Map<String, Double>?, error: String?) {
        handler.removeCallbacks(timeout)
        listener?.let { try { manager.removeUpdates(it) } catch (_: Exception) {} }
        listener = null
        val result = pending ?: return
        pending = null
        if (error == null) result.success(value) else result.error(error, "Location unavailable", null)
    }

    fun close() { finish(null, "LOCATION_CANCELLED") }
}
