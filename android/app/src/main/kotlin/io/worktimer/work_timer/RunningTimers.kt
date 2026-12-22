package io.worktimer.work_timer

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.SystemClock
import android.view.View
import android.widget.RemoteViews
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/** One running timer, as sent from `lib/mobile/running_notifications.dart`. */
data class RunningTimer(
    val id: String,
    val name: String,
    val colorHex: String,
    val loggedMs: Long,
    val startedAtMs: Long,
    val order: Int,
    val endsAtMs: Long?,
    val endsLabel: String?,
) {
    val isExpired get() = endsAtMs != null && endsAtMs <= System.currentTimeMillis()

    fun toIntent(intent: Intent): Intent = intent.apply {
        putExtra("id", id)
        putExtra("name", name)
        putExtra("colorHex", colorHex)
        putExtra("loggedMs", loggedMs)
        putExtra("startedAtMs", startedAtMs)
        putExtra("order", order)
        endsAtMs?.let { putExtra("endsAtMs", it) }
        putExtra("endsLabel", endsLabel)
    }

    companion object {
        fun fromMap(map: Map<*, *>) = RunningTimer(
            id = map["id"] as String,
            name = map["name"] as String,
            colorHex = map["colorHex"] as String,
            loggedMs = (map["loggedMs"] as Number).toLong(),
            startedAtMs = (map["startedAtMs"] as Number).toLong(),
            order = (map["order"] as Number).toInt(),
            endsAtMs = (map["endsAtMs"] as Number?)?.toLong(),
            endsLabel = map["endsLabel"] as String?,
        )

        fun fromIntent(intent: Intent): RunningTimer? {
            return RunningTimer(
                id = intent.getStringExtra("id") ?: return null,
                name = intent.getStringExtra("name") ?: return null,
                colorHex = intent.getStringExtra("colorHex") ?: return null,
                loggedMs = intent.getLongExtra("loggedMs", 0),
                startedAtMs = intent.getLongExtra("startedAtMs", 0),
                order = intent.getIntExtra("order", 0),
                endsAtMs = intent.getLongExtra("endsAtMs", 0).takeIf { it > 0 },
                endsLabel = intent.getStringExtra("endsLabel"),
            )
        }
    }
}

/**
 * Shows one notification per running timer. Its clock ticks by itself, so it
 * stays right without the app running.
 */
object RunningTimers {
    const val EXTRA_OPEN_TIMER = "work_timer.open_timer"
    private const val METHOD_CHANNEL = "work_timer/running_timers"
    private const val NOTIFICATION_CHANNEL = "running_timers"
    private const val NOTIFICATION_ID = 7001
    private const val SUMMARY_ID = 7002

    /** Set while the app's own engine is alive, so that it can handle pauses. */
    var mainChannel: MethodChannel? = null

    fun channel(engine: FlutterEngine) =
        MethodChannel(engine.dartExecutor.binaryMessenger, METHOD_CHANNEL)

    /** Calls that work the same with or without the app's screen. */
    fun handleCommon(context: Context, call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "sync" -> {
                val timers = (call.arguments as List<*>).map { RunningTimer.fromMap(it as Map<*, *>) }
                sync(context, timers)
                result.success(null)
            }
            "syncAlerts" -> {
                val alerts = (call.arguments as List<*>).map { EndingAlert.fromMap(it as Map<*, *>) }
                EndingAlerts.sync(context, alerts)
                result.success(null)
            }
            "getAlertSound" -> result.success(AlertSound.load(context).key)
            "setAlertSound" -> {
                AlertSound.save(context, call.arguments as String)
                result.success(null)
            }
            "testAlert" -> result.success(EndingAlerts.test(context, call.arguments as String))
            else -> result.notImplemented()
        }
    }

    private fun manager(context: Context) =
        context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

    /** Makes the notifications match exactly these running timers. */
    fun sync(context: Context, timers: List<RunningTimer>) {
        ensureChannel(context)
        val manager = manager(context)
        val running = timers.map { it.id }.toSet()
        manager.activeNotifications
            .filter { (it.id == NOTIFICATION_ID || it.id == SUMMARY_ID) && it.tag !in running }
            .forEach { manager.cancel(it.tag, it.id) }
        timers.forEach { post(context, it, pausing = false) }
    }

    /** Shows a row as pausing straight away, while the server call happens. */
    fun post(context: Context, timer: RunningTimer, pausing: Boolean) {
        ensureChannel(context)
        val manager = manager(context)
        manager.notify(timer.id, SUMMARY_ID, summary(context, timer))
        manager.notify(timer.id, NOTIFICATION_ID, build(context, timer, pausing))
        scheduleExpiry(context, timer)
    }

    /** Redraws a row when its timer expires, unless it has gone by then. */
    private fun scheduleExpiry(context: Context, timer: RunningTimer) {
        val endsAtMs = timer.endsAtMs ?: return
        if (timer.isExpired) return
        val intent = timer.toIntent(Intent(context, AlarmReceiver::class.java))
            .setAction(AlarmReceiver.ACTION_EXPIRED)
            .setData(Uri.parse("worktimer://expired/${timer.id}"))
        val pending = PendingIntent.getBroadcast(
            context,
            0,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        // Nobody can see the row while the phone is asleep, so this needn't wake it.
        setAlarm(context, AlarmManager.RTC, endsAtMs, pending)
    }

    fun onExpired(context: Context, timer: RunningTimer) {
        val showing = manager(context).activeNotifications
            .any { it.id == NOTIFICATION_ID && it.tag == timer.id }
        if (showing) post(context, timer, pausing = false)
    }

    private fun ensureChannel(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        // Default importance with no sound: a low-importance channel counts as
        // silent, which lock screens can be set to hide.
        val channel = NotificationChannel(
            NOTIFICATION_CHANNEL,
            context.getString(R.string.running_timers_channel),
            NotificationManager.IMPORTANCE_DEFAULT,
        ).apply {
            setSound(null, null)
            enableVibration(false)
            enableLights(false)
            setShowBadge(false)
            lockscreenVisibility = Notification.VISIBILITY_PUBLIC
        }
        manager(context).createNotificationChannel(channel)
    }

    private fun build(context: Context, timer: RunningTimer, pausing: Boolean): Notification {
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(context, NOTIFICATION_CHANNEL)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context)
        }
        return builder
            .setSmallIcon(R.drawable.ic_notification)
            .setContentTitle(timer.name)
            .setStyle(Notification.DecoratedCustomViewStyle())
            // Android limits the first view to about 48dp, so the full tile can only
            // be the expanded view.
            .setCustomContentView(row(context, timer, pausing, R.layout.notification_timer))
            .setCustomBigContentView(row(context, timer, pausing, R.layout.notification_timer_big))
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setShowWhen(false)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setCategory(Notification.CATEGORY_STATUS)
            // A group of its own stops Android bundling four or more together.
            .setGroup("timer-${timer.id}")
            // Android orders by time, newest on top, and ignores the sort key across
            // groups. So this keeps the rows in home page order.
            .setWhen(System.currentTimeMillis() - timer.order * 1000L)
            .setContentIntent(openIntent(context, timer.id))
            .build()
    }

    /** Gives each timer's group a summary, so Android leaves the groups separate. */
    private fun summary(context: Context, timer: RunningTimer): Notification {
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(context, NOTIFICATION_CHANNEL)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context)
        }
        return builder
            .setSmallIcon(R.drawable.ic_notification)
            .setContentTitle(timer.name)
            .setGroup("timer-${timer.id}")
            .setGroupSummary(true)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setWhen(System.currentTimeMillis() - timer.order * 1000L)
            .setShowWhen(false)
            .build()
    }

    private fun row(
        context: Context,
        timer: RunningTimer,
        pausing: Boolean,
        layout: Int,
    ): RemoteViews {
        val total = timer.loggedMs + maxOf(0L, System.currentTimeMillis() - timer.startedAtMs)
        return RemoteViews(context.packageName, layout).apply {
            setInt(R.id.row, "setBackgroundResource", rowBackground(timer.colorHex))
            setTextViewText(R.id.name, timer.name)
            setChronometer(R.id.clock, SystemClock.elapsedRealtime() - total, null, !pausing)
            setViewVisibility(R.id.expired, if (timer.isExpired) View.VISIBLE else View.GONE)
            if (layout == R.layout.notification_timer_big) {
                setViewVisibility(R.id.ends, if (timer.endsLabel == null) View.GONE else View.VISIBLE)
                setTextViewText(
                    R.id.ends,
                    context.getString(
                        if (timer.isExpired) R.string.expired_at else R.string.ends_at,
                        timer.endsLabel.orEmpty(),
                    ),
                )
            }
            setViewVisibility(R.id.pause, if (pausing) View.GONE else View.VISIBLE)
            setViewVisibility(R.id.pausing, if (pausing) View.VISIBLE else View.GONE)
            setContentDescription(
                R.id.pause,
                context.getString(R.string.pause_timer, timer.name),
            )
            if (!pausing) setOnClickPendingIntent(R.id.pause, pauseIntent(context, timer))
        }
    }

    private fun rowBackground(colorHex: String) = when (colorHex.uppercase()) {
        "#8EC5FF" -> R.drawable.notification_row_sky
        "#FFD84D" -> R.drawable.notification_row_sun
        "#7FE0AE" -> R.drawable.notification_row_mint
        else -> R.drawable.notification_row_coral
    }

    /** A broadcast rather than an activity, so it works without unlocking. */
    private fun pauseIntent(context: Context, timer: RunningTimer): PendingIntent {
        val intent = timer.toIntent(Intent(context, PauseTimerReceiver::class.java))
            .setData(Uri.parse("worktimer://pause/${timer.id}"))
        return PendingIntent.getBroadcast(
            context,
            0,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    fun openIntent(context: Context, timerId: String): PendingIntent {
        val intent = Intent(context, MainActivity::class.java)
            .setData(Uri.parse("worktimer://open/$timerId"))
            .putExtra(EXTRA_OPEN_TIMER, timerId)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        return PendingIntent.getActivity(
            context,
            0,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }
}
