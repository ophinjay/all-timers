package io.worktimer.work_timer

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build

/** Runs when a timer is ending soon or expires, and after the phone restarts. */
class AlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val app = context.applicationContext
        when (intent.action) {
            ACTION_ENDING_SOON ->
                intent.getStringExtra(EXTRA_TIMER_ID)?.let { id ->
                    // Keeps the app alive until it has finished speaking.
                    val pending = goAsync()
                    EndingAlerts.onAlarm(app, id) { pending.finish() }
                }
            ACTION_EXPIRED ->
                RunningTimer.fromIntent(intent)?.let { RunningTimers.onExpired(app, it) }
            Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_MY_PACKAGE_REPLACED,
            -> {
                val pending = goAsync()
                EndingAlerts.restore(app) { pending.finish() }
            }
        }
    }

    companion object {
        const val ACTION_ENDING_SOON = "io.worktimer.ENDING_SOON"
        const val ACTION_EXPIRED = "io.worktimer.EXPIRED"
        const val EXTRA_TIMER_ID = "timerId"
    }
}

/** Sets an alarm for exactly this time, or close to it if that isn't allowed. */
internal fun setAlarm(context: Context, type: Int, atMs: Long, intent: PendingIntent) {
    val alarms = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S || alarms.canScheduleExactAlarms()) {
        alarms.setExactAndAllowWhileIdle(type, atMs, intent)
    } else {
        alarms.setAndAllowWhileIdle(type, atMs, intent)
    }
}
