package app.getfarly.farly

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import java.util.GregorianCalendar

/// Posts the New Year wish.
class NewYearReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val manager = context.getSystemService(NotificationManager::class.java)
        @Suppress("DEPRECATION") // the replacement needs API 26
        val builder = if (Build.VERSION.SDK_INT >= 26) {
            // Low importance: it should not make a sound at midnight.
            manager.createNotificationChannel(
                NotificationChannel("greetings", "Greetings", NotificationManager.IMPORTANCE_LOW)
            )
            Notification.Builder(context, "greetings")
        } else {
            Notification.Builder(context)
        }
        val open = context.packageManager.getLaunchIntentForPackage(context.packageName)
        manager.notify(
            1,
            builder
                .setSmallIcon(R.mipmap.ic_launcher_foreground)
                .setContentTitle("Happy New Year! 🎉")
                .setContentText("Here's to ${intent.getIntExtra("year", 0)} and never losing the remote.")
                .setAutoCancel(true)
                .setContentIntent(
                    open?.let { PendingIntent.getActivity(context, 0, it, PendingIntent.FLAG_IMMUTABLE) }
                )
                .build()
        )
    }

    companion object {
        /// Schedules the wish for the start of [year]; null cancels it.
        // shortcut: a restart drops the alarm, add a BOOT_COMPLETED receiver if the wish must survive one
        fun schedule(context: Context, year: Int?) {
            val alarms = context.getSystemService(AlarmManager::class.java)
            val wish = PendingIntent.getBroadcast(
                context, 0,
                Intent(context, NewYearReceiver::class.java).putExtra("year", year ?: 0),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            if (year == null) return alarms.cancel(wish)
            // Ten minutes is the tightest window without the exact-alarm permission.
            alarms.setWindow(
                AlarmManager.RTC_WAKEUP, GregorianCalendar(year, 0, 1).timeInMillis, 10 * 60_000L, wish
            )
        }
    }
}
