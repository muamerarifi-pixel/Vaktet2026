package com.vaktet.vaktet

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.os.Build

/**
 * The nightly reminder of Muhasebe, some minutes after each day's own Jacia. The app sends the times of the next
 * nights; they are kept here, apart from the prayer alarms, so turning one off never touches the other.
 */
object MuhasebeReminder {
    const val EXTRA_OPEN = "open"
    const val ACTION_SHOW = "com.vaktet.vaktet.MUHASEBE_SHOW"
    const val ACTION_SNOOZE = "com.vaktet.vaktet.MUHASEBE_SNOOZE"
    private const val CHANNEL_ID = "vaktet_muhasebe"
    private const val PREFS_NAME = "vaktet_muhasebe_alarms"
    private const val KEY_AT = "at"
    private const val NOTIFICATION_ID = 77001
    private const val FIRST_REQUEST = 78000
    private const val SNOOZE_REQUEST = 77999
    private const val SNOOZE_MS = 30 * 60 * 1000L
    private const val MAX_NIGHTS = 40

    /** [quiet]: tonight needs no reminder any more (the day is closed, or the reminder is off). */
    fun schedule(context: Context, at: List<Long>, quiet: Boolean) {
        val times = at.take(MAX_NIGHTS)
        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .edit()
            .putString(KEY_AT, times.joinToString(","))
            .apply()
        setAll(context, times)
        if (quiet) {
            manager(context).cancel(NOTIFICATION_ID)
            alarms(context).cancel(broadcast(context, ACTION_SHOW, SNOOZE_REQUEST))
        }
    }

    fun reschedulePersisted(context: Context) {
        val raw = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE).getString(KEY_AT, null) ?: return
        setAll(context, raw.split(",").mapNotNull { it.toLongOrNull() })
    }

    private fun setAll(context: Context, times: List<Long>) {
        val now = System.currentTimeMillis()
        for (i in 0 until MAX_NIGHTS) {
            val pi = broadcast(context, ACTION_SHOW, FIRST_REQUEST + i)
            val at = times.getOrNull(i)
            if (at != null && at > now) setAt(context, at, pi) else alarms(context).cancel(pi)
        }
    }

    fun snooze(context: Context) {
        manager(context).cancel(NOTIFICATION_ID)
        setAt(context, System.currentTimeMillis() + SNOOZE_MS, broadcast(context, ACTION_SHOW, SNOOZE_REQUEST))
    }

    private fun setAt(context: Context, at: Long, pi: PendingIntent) {
        val am = alarms(context)
        val exact = Build.VERSION.SDK_INT < Build.VERSION_CODES.S || am.canScheduleExactAlarms()
        try {
            if (exact) {
                am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pi)
            } else {
                am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pi)
            }
        } catch (_: SecurityException) {
            am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pi)
        }
    }

    fun show(context: Context) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(CHANNEL_ID, "Muhasebe", NotificationManager.IMPORTANCE_DEFAULT).apply {
                description = "Një kujtesë çdo natë pas jacisë"
                lockscreenVisibility = Notification.VISIBILITY_PRIVATE
            }
            manager(context).createNotificationChannel(channel)
        }
        val open = PendingIntent.getActivity(
            context,
            NOTIFICATION_ID,
            Intent(context, MainActivity::class.java)
                .putExtra(EXTRA_OPEN, "muhasebe")
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(context, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context)
        }
        val later = Notification.Action.Builder(null, "Pas 30 minutash", broadcast(context, ACTION_SNOOZE, SNOOZE_REQUEST)).build()
        manager(context).notify(
            NOTIFICATION_ID,
            builder
                .setSmallIcon(R.drawable.ic_stat_vaktet)
                .setColor(Color.parseColor("#6E63B8"))
                .setContentTitle("Koha për muhasebe")
                .setContentText("Një minutë llogari me veten para gjumit.")
                .setContentIntent(open)
                .setAutoCancel(true)
                .setVisibility(Notification.VISIBILITY_PRIVATE)
                .setCategory(Notification.CATEGORY_REMINDER)
                .addAction(later)
                .build()
        )
    }

    private fun broadcast(context: Context, action: String, request: Int): PendingIntent =
        PendingIntent.getBroadcast(
            context,
            request,
            Intent(context, MuhasebeReceiver::class.java).setAction(action),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

    private fun alarms(context: Context) = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager

    private fun manager(context: Context) =
        context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
}

class MuhasebeReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            MuhasebeReminder.ACTION_SHOW -> MuhasebeReminder.show(context)
            MuhasebeReminder.ACTION_SNOOZE -> MuhasebeReminder.snooze(context)
        }
    }
}
