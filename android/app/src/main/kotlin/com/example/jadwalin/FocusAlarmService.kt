
package com.example.jadwalin

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.media.Ringtone
import android.media.RingtoneManager
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import androidx.core.app.NotificationCompat

class FocusAlarmService : Service() {

    companion object {
        const val ACTION_STOP = "com.example.jadwalin.STOP_FOCUS_ALARM"
        const val EXTRA_TITLE = "alarm_title"
        const val EXTRA_BODY = "alarm_body"

        private const val CHANNEL_ID = "jadwalin_focus_alarm"
        private const val NOTIFICATION_ID = 91001
    }

    private var ringtone: Ringtone? = null
    private var wakeLock: PowerManager.WakeLock? = null

    override fun onCreate() {
        super.onCreate()
        createNotificationChannel()
    }

    override fun onStartCommand(
        intent: Intent?,
        flags: Int,
        startId: Int
    ): Int {

        if (intent?.action == ACTION_STOP) {
            stopAlarm()
            return START_NOT_STICKY
        }

        val title = intent?.getStringExtra(EXTRA_TITLE)
            ?: "Waktu Fokus Selesai!"

        val body = intent?.getStringExtra(EXTRA_BODY)
            ?: "Saatnya beristirahat."

        startForeground(NOTIFICATION_ID, createNotification(title, body))
        startAlarmSound()

        return START_STICKY
    }

    private fun startAlarmSound() {
        if (ringtone?.isPlaying == true) return

        try {
            val alarmUri = RingtoneManager.getDefaultUri(
                RingtoneManager.TYPE_ALARM
            ) ?: RingtoneManager.getDefaultUri(
                RingtoneManager.TYPE_NOTIFICATION
            )

            ringtone = RingtoneManager.getRingtone(this, alarmUri)

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                ringtone?.isLooping = true
            }

            ringtone?.play()

            val powerManager =
                getSystemService(Context.POWER_SERVICE) as PowerManager

            wakeLock = powerManager.newWakeLock(
                PowerManager.PARTIAL_WAKE_LOCK,
                "Jadwalin:FocusAlarmWakeLock"
            ).apply {
                acquire(10 * 60 * 1000L)
            }

        } catch (e: Exception) {
            e.printStackTrace()
        }
    }

    private fun createNotification(
        title: String,
        body: String
    ): Notification {

        val stopIntent = Intent(this, FocusAlarmService::class.java).apply {
            action = ACTION_STOP
        }

        val stopPendingIntent = PendingIntent.getService(
            this,
            91002,
            stopIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val openAppIntent = packageManager.getLaunchIntentForPackage(packageName)

        val contentPendingIntent = openAppIntent?.let {
            PendingIntent.getActivity(
                this,
                91003,
                it,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
        }

        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(title)
            .setContentText(body)
            .setCategory(NotificationCompat.CATEGORY_ALARM)
            .setPriority(NotificationCompat.PRIORITY_MAX)
            .setOngoing(true)
            .setAutoCancel(false)
            .setContentIntent(contentPendingIntent)
            .addAction(
                android.R.drawable.ic_media_pause,
                "Matikan Alarm",
                stopPendingIntent
            )
            .build()
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                "Alarm Focus Mode",
                NotificationManager.IMPORTANCE_HIGH
            ).apply {
                description = "Alarm saat sesi fokus atau istirahat selesai"
                setSound(null, null)
                enableVibration(true)
            }

            val manager =
                getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

            manager.createNotificationChannel(channel)
        }
    }

    private fun stopAlarm() {
        try {
            ringtone?.stop()
            ringtone = null

            wakeLock?.let {
                if (it.isHeld) it.release()
            }
            wakeLock = null

            val manager =
                getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

            manager.cancel(NOTIFICATION_ID)

            stopForeground(STOP_FOREGROUND_REMOVE)
            stopSelf()

        } catch (e: Exception) {
            e.printStackTrace()
            stopSelf()
        }
    }

    override fun onDestroy() {
        ringtone?.stop()
        ringtone = null

        wakeLock?.let {
            if (it.isHeld) it.release()
        }
        wakeLock = null

        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null
}
