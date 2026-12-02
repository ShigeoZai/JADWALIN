
package com.example.jadwalin

import android.app.AlarmManager
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    private val DND_CHANNEL = "com.example.jadwalin/focus_mode"
    private val ALARM_CHANNEL = "com.example.jadwalin/focus_alarm"

    private val PREFS_NAME = "jadwalin_focus_settings"
    private val PREF_PREVIOUS_FILTER = "previous_interruption_filter"
    private val PREF_DND_ACTIVE = "dnd_active"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // Channel Do Not Disturb yang sudah ada
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            DND_CHANNEL
        ).setMethodCallHandler { call, result ->

            val notificationManager =
                getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

            val preferences = getSharedPreferences(
                PREFS_NAME,
                Context.MODE_PRIVATE
            )

            when (call.method) {
                "isDndAccessGranted" -> {
                    result.success(
                        notificationManager.isNotificationPolicyAccessGranted
                    )
                }

                "requestDndAccess" -> {
                    try {
                        startActivity(
                            Intent(Settings.ACTION_NOTIFICATION_POLICY_ACCESS_SETTINGS)
                        )
                        result.success(true)
                    } catch (e: Exception) {
                        result.error(
                            "DND_SETTINGS_ERROR",
                            "Tidak dapat membuka pengaturan DND.",
                            e.message
                        )
                    }
                }

                "setDndEnabled" -> {
                    val enabled = call.argument<Boolean>("enabled") ?: false

                    if (!notificationManager.isNotificationPolicyAccessGranted) {
                        result.error(
                            "DND_PERMISSION_DENIED",
                            "Izin Do Not Disturb belum diberikan.",
                            null
                        )
                        return@setMethodCallHandler
                    }

                    try {
                        if (enabled) {
                            val alreadyActive = preferences.getBoolean(
                                PREF_DND_ACTIVE,
                                false
                            )

                            if (!alreadyActive) {
                                preferences.edit()
                                    .putInt(
                                        PREF_PREVIOUS_FILTER,
                                        notificationManager.currentInterruptionFilter
                                    )
                                    .putBoolean(PREF_DND_ACTIVE, true)
                                    .apply()
                            }

                            notificationManager.setInterruptionFilter(
                                NotificationManager.INTERRUPTION_FILTER_ALARMS
                            )
                        } else {
                            val wasActive = preferences.getBoolean(
                                PREF_DND_ACTIVE,
                                false
                            )

                            if (wasActive) {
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

                        result.success(true)
                    } catch (e: Exception) {
                        result.error(
                            "DND_CHANGE_ERROR",
                            "Gagal mengubah pengaturan Do Not Disturb.",
                            e.message
                        )
                    }
                }

                else -> result.notImplemented()
            }
        }

        // Channel alarm Focus Mode
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            ALARM_CHANNEL
        ).setMethodCallHandler { call, result ->

            when (call.method) {
                "scheduleFocusAlarm" -> {
                    val triggerAtMillis =
                        call.argument<Long>("triggerAtMillis")

                    val title = call.argument<String>("title")
                        ?: "Waktu Fokus Selesai!"

                    val body = call.argument<String>("body")
                        ?: "Saatnya beristirahat."

                    if (triggerAtMillis == null) {
                        result.error(
                            "INVALID_TIME",
                            "Waktu alarm tidak valid.",
                            null
                        )
                        return@setMethodCallHandler
                    }

                    try {
                        val alarmManager =
                            getSystemService(Context.ALARM_SERVICE) as AlarmManager

                        if (
                            Build.VERSION.SDK_INT >= Build.VERSION_CODES.S &&
                            !alarmManager.canScheduleExactAlarms()
                        ) {
                            result.error(
                                "EXACT_ALARM_PERMISSION",
                                "Izin alarm presisi belum diberikan.",
                                null
                            )
                            return@setMethodCallHandler
                        }

                        val alarmIntent = Intent(
                            this,
                            FocusAlarmReceiver::class.java
                        ).apply {
                            putExtra(FocusAlarmService.EXTRA_TITLE, title)
                            putExtra(FocusAlarmService.EXTRA_BODY, body)
                        }

                        val pendingIntent = PendingIntent.getBroadcast(
                            this,
                            91000,
                            alarmIntent,
                            PendingIntent.FLAG_UPDATE_CURRENT or
                                    PendingIntent.FLAG_IMMUTABLE
                        )

                        val showIntent = PendingIntent.getActivity(
                            this,
                            91001,
                            Intent(this, MainActivity::class.java),
                            PendingIntent.FLAG_UPDATE_CURRENT or
                                    PendingIntent.FLAG_IMMUTABLE
                        )

                        val alarmClockInfo = AlarmManager.AlarmClockInfo(
                            triggerAtMillis,
                            showIntent
                        )

                        alarmManager.setAlarmClock(
                            alarmClockInfo,
                            pendingIntent
                        )

                        result.success(true)

                    } catch (e: Exception) {
                        result.error(
                            "SCHEDULE_ALARM_ERROR",
                            "Gagal menjadwalkan alarm Focus Mode.",
                            e.message
                        )
                    }
                }

                "cancelFocusAlarm" -> {
                    try {
                        val alarmManager =
                            getSystemService(Context.ALARM_SERVICE) as AlarmManager

                        val alarmIntent = Intent(
                            this,
                            FocusAlarmReceiver::class.java
                        )

                        val pendingIntent = PendingIntent.getBroadcast(
                            this,
                            91000,
                            alarmIntent,
                            PendingIntent.FLAG_NO_CREATE or
                                    PendingIntent.FLAG_IMMUTABLE
                        )

                        if (pendingIntent != null) {
                            alarmManager.cancel(pendingIntent)
                            pendingIntent.cancel()
                        }

                        result.success(true)
                    } catch (e: Exception) {
                        result.error(
                            "CANCEL_ALARM_ERROR",
                            "Gagal membatalkan alarm.",
                            e.message
                        )
                    }
                }

                "stopFocusAlarm" -> {
                    try {
                        val stopIntent = Intent(
                            this,
                            FocusAlarmService::class.java
                        ).apply {
                            action = FocusAlarmService.ACTION_STOP
                        }

                        startService(stopIntent)
                        result.success(true)
                    } catch (e: Exception) {
                        result.error(
                            "STOP_ALARM_ERROR",
                            "Gagal menghentikan alarm.",
                            e.message
                        )
                    }
                }

                else -> result.notImplemented()
            }
        }
    }
}
