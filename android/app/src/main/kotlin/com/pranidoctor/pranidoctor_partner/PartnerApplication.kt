package com.pranidoctor.partner

import android.app.Application
import android.app.NotificationChannel
import android.app.NotificationManager
import android.os.Build

class PartnerApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                "pranidoctor_presence",
                "অনলাইন উপস্থিতি",
                NotificationManager.IMPORTANCE_LOW,
            ).apply {
                description = "অনলাইন অবস্থার চলমান বিজ্ঞপ্তি"
            }
            getSystemService(NotificationManager::class.java).createNotificationChannel(channel)
        }
    }
}
