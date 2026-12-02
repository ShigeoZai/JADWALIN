
package com.example.jadwalin

import android.app.NotificationManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build

class FocusAlarmReceiver : BroadcastReceiver() {

    companion object {
        private const val PREFS_NAME = "jadwalin_focus_settings"
        private const val PREF_PREVIOUS_FILTER =
            "previous_interruption_filter"
        private const val PREF_DND_ACTIVE = "dnd_active"
    }

    override fun onReceive(context: Context, intent: Intent?) {

        // Pulihkan DND ketika sesi fokus selesai.
        try {
            val preferences = context.getSharedPreferences(
                PREFS_NAME,
                Context.MODE_PRIVATE
            )

            val wasActive = preferences.getBoolean(
                PREF_DND_ACTIVE,
                false
            )

            if (wasActive) {
                val notificationManager =
                    context.getSystemService(
                        Context.NOTIFICATION_SERVICE
                    ) as NotificationManager

                if (notificationManager.isNotificationPolicyAccessGranted) {
                    val previousFilter = preferences.getInt(
                        PREF_PREVIOUS_FILTER,
                        NotificationManager.INTERRUPTION_FILTER_ALL
                    )

                    notificationManager.setInterruptionFilter(
                        previousFilter
                    )

                    preferences.edit()
                        .putBoolean(PREF_DND_ACTIVE, false)
                        .remove(PREF_PREVIOUS_FILTER)
                        .apply()
                }
            }
        } catch (e: Exception) {
            e.printStackTrace()
        }

        // Tetap jalankan alarm native.
        val serviceIntent = Intent(
            context,
            FocusAlarmService::class.java
        ).apply {
            putExtra(
                FocusAlarmService.EXTRA_TITLE,
                intent?.getStringExtra(
                    FocusAlarmService.EXTRA_TITLE
                ) ?: "Waktu Fokus Selesai!"
            )

            putExtra(
                FocusAlarmService.EXTRA_BODY,
                intent?.getStringExtra(
                    FocusAlarmService.EXTRA_BODY
                ) ?: "Saatnya beristirahat."
            )
        }

        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(serviceIntent)
            } else {
                context.startService(serviceIntent)
            }
        } catch (e: Exception) {
            e.printStackTrace()
        }
    }
}
