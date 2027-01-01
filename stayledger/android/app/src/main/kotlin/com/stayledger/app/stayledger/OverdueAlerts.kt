package com.stayledger.app.stayledger

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import org.json.JSONArray
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

object OverdueAlerts {
    private const val PREFS = "overdue_alerts"
    private const val SLOTS = 60

    fun save(context: Context, json: String) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .edit().putString("alerts", json).apply()
        schedule(context)
    }

    /** Replaces all pending alarms with the saved plan. */
    fun schedule(context: Context) {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val alerts = JSONArray(prefs.getString("alerts", "[]"))
        val alarms = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        for (slot in 0 until SLOTS) {
            alarms.cancel(pending(context, slot, null))
        }
        val now = System.currentTimeMillis()
        val today = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date(now))
        for (i in 0 until minOf(alerts.length(), SLOTS)) {
            val alert = alerts.getJSONObject(i)
            val at = alert.getLong("at")
            if (at > now) {
                val intent = pending(context, i, alert)
                if (Build.VERSION.SDK_INT >= 23) {
                    alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, intent)
                } else {
                    alarms.set(AlarmManager.RTC_WAKEUP, at, intent)
                }
            } else if (alert.getString("date") == today) {
                show(context, alert)
            }
        }
    }

    private fun pending(context: Context, slot: Int, alert: JSONObject?): PendingIntent {
        val intent = Intent(context, OverdueAlertReceiver::class.java)
        if (alert != null) intent.putExtra("alert", alert.toString())
        return PendingIntent.getBroadcast(
            context, slot, intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
    }

    /** Shows an alert at most once per day for each type. */
    fun show(context: Context, alert: JSONObject) {
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= 24 && !manager.areNotificationsEnabled()) return
        val type = alert.getString("type")
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        if (prefs.getString("shown_$type", "") == alert.getString("date")) return

        val builder = if (Build.VERSION.SDK_INT >= 26) {
            manager.createNotificationChannel(
                NotificationChannel(
                    type,
                    if (type == "rent") "Rent overdue" else "Electricity overdue",
                    NotificationManager.IMPORTANCE_DEFAULT
                )
            )
            Notification.Builder(context, type)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context)
        }
        val open = PendingIntent.getActivity(
            context, 0, Intent(context, MainActivity::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        builder.setSmallIcon(R.drawable.ic_notification)
            .setContentTitle(alert.getString("title"))
            .setContentText(alert.getString("body"))
            .setContentIntent(open)
            .setAutoCancel(true)
        manager.notify(if (type == "rent") 1 else 2, builder.build())
        prefs.edit().putString("shown_$type", alert.getString("date")).apply()
    }
}

class OverdueAlertReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val alert = intent.getStringExtra("alert")
        if (alert != null) {
            OverdueAlerts.show(context, JSONObject(alert))
        } else {
            // Phone restarted or app updated: alarms were cleared.
            OverdueAlerts.schedule(context)
        }
    }
}
