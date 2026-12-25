package com.poctafio.detoxdiary

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import java.util.Calendar

/** The evening reminder and the focus timer's notifications. */
object Alarms {
    private const val REMINDER = 1
    private const val FOCUS_DONE = 2
    private const val FOCUS_RUNNING = 3
    private const val FLAGS = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE

    private fun prefs(c: Context) = c.getSharedPreferences("alarms", Context.MODE_PRIVATE)
    private fun notes(c: Context) = c.getSystemService(NotificationManager::class.java)
    private fun clock(c: Context) = c.getSystemService(AlarmManager::class.java)

    fun allowed(c: Context) = notes(c).areNotificationsEnabled()

    private fun intent(c: Context, code: Int, action: String) =
        PendingIntent.getBroadcast(c, code, Intent(c, AlarmReceiver::class.java).setAction(action), FLAGS)

    /** [minute] is minutes after midnight, or -1 for off. */
    fun setReminder(c: Context, minute: Int) {
        prefs(c).edit().putInt("reminder", minute).apply()
        scheduleReminder(c)
    }

    fun scheduleReminder(c: Context) {
        val minute = prefs(c).getInt("reminder", -1)
        val alarm = intent(c, REMINDER, "reminder")
        if (minute < 0) return clock(c).cancel(alarm)
        val next = Calendar.getInstance().apply {
            set(Calendar.HOUR_OF_DAY, minute / 60)
            set(Calendar.MINUTE, minute % 60)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
            if (timeInMillis <= System.currentTimeMillis()) add(Calendar.DAY_OF_YEAR, 1)
        }
        clock(c).setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next.timeInMillis, alarm)
    }

    fun startFocus(c: Context, end: Long, name: String) {
        prefs(c).edit().putLong("focusEnd", end).putString("focusName", name).apply()
        clock(c).setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, end, intent(c, FOCUS_DONE, "focusDone"))
        show(c, FOCUS_RUNNING, "focus", "Focus timer", NotificationManager.IMPORTANCE_LOW) {
            setContentTitle(name).setContentText("Stay with it. Your phone can wait.")
                .setOngoing(true).setWhen(end).setShowWhen(true)
                .setUsesChronometer(true).setChronometerCountDown(true)
                .setTimeoutAfter(maxOf(1, end - System.currentTimeMillis()))
        }
    }

    fun stopFocus(c: Context) {
        prefs(c).edit().remove("focusEnd").apply()
        clock(c).cancel(intent(c, FOCUS_DONE, "focusDone"))
        notes(c).cancel(FOCUS_RUNNING)
    }

    fun focusDone(c: Context) {
        if (!prefs(c).contains("focusEnd")) return
        val name = prefs(c).getString("focusName", "Focus")
        stopFocus(c)
        show(c, FOCUS_DONE, "done", "Focus finished", NotificationManager.IMPORTANCE_HIGH) {
            setContentTitle("$name: done").setContentText("Nice work. Take a breath before you pick up your phone.")
        }
    }

    fun remind(c: Context) {
        show(c, REMINDER, "reminder", "Evening check-in", NotificationManager.IMPORTANCE_DEFAULT) {
            setContentTitle("How was today?").setContentText("One minute for your diary, then put the phone away.")
        }
        scheduleReminder(c)
    }

    /** After a restart Android has forgotten every alarm. */
    fun restore(c: Context) {
        scheduleReminder(c)
        val end = prefs(c).getLong("focusEnd", 0)
        if (end == 0L) return
        if (end <= System.currentTimeMillis()) focusDone(c)
        else startFocus(c, end, prefs(c).getString("focusName", "Focus")!!)
    }

    private fun show(
        c: Context, id: Int, channel: String, channelName: String, importance: Int,
        fill: Notification.Builder.() -> Unit,
    ) {
        if (!allowed(c)) return
        notes(c).createNotificationChannel(NotificationChannel(channel, channelName, importance))
        val open = PendingIntent.getActivity(c, 0, Intent(c, MainActivity::class.java), FLAGS)
        val note = Notification.Builder(c, channel).setSmallIcon(R.drawable.ic_note)
            .setContentIntent(open).setAutoCancel(true).apply(fill).build()
        notes(c).notify(id, note)
    }
}

class AlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            "reminder" -> Alarms.remind(context)
            "focusDone" -> Alarms.focusDone(context)
        }
    }
}

class RestartReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val expected = setOf(
            Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED,
            Intent.ACTION_TIMEZONE_CHANGED, Intent.ACTION_TIME_CHANGED,
        )
        if (intent.action in expected) Alarms.restore(context)
    }
}
