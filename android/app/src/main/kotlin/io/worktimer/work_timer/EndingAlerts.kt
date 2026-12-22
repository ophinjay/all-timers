package io.worktimer.work_timer

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.net.Uri
import android.os.Build
import org.json.JSONArray
import org.json.JSONObject

/** When one timer, or a project's task, is ending soon, as sent from `lib/data/ending_soon.dart`. */
data class EndingAlert(
    val id: String,
    val name: String,
    val atMs: Long,
    val endsAtMs: Long,
    val endsLabel: String,
    /** Then [name] is the project's. */
    val isTask: Boolean,
) {
    /** Different if the timer's times change, so that it can alert again. */
    val key get() = "$id@$atMs"

    fun toJson(): JSONObject = JSONObject()
        .put("id", id)
        .put("name", name)
        .put("atMs", atMs)
        .put("endsAtMs", endsAtMs)
        .put("endsLabel", endsLabel)
        .put("isTask", isTask)

    companion object {
        fun fromMap(map: Map<*, *>) = EndingAlert(
            id = map["id"] as String,
            name = map["name"] as String,
            atMs = (map["atMs"] as Number).toLong(),
            endsAtMs = (map["endsAtMs"] as Number).toLong(),
            endsLabel = map["endsLabel"] as String,
            isTask = map["kind"] == "task",
        )

        fun fromJson(json: JSONObject) = EndingAlert(
            id = json.getString("id"),
            name = json.getString("name"),
            atMs = json.getLong("atMs"),
            endsAtMs = json.getLong("endsAtMs"),
            endsLabel = json.getString("endsLabel"),
            // Missing from alerts saved by an earlier version.
            isTask = json.optBoolean("isTask"),
        )
    }
}

/**
 * Notifies when a timer is ending soon, with the chosen [AlertSound]. System
 * alarms do the waiting, so it works with the app closed. The alerts are saved,
 * as alarms are lost when the phone restarts.
 */
object EndingAlerts {
    /** A channel's sound can't be changed by the app, so there's one for each. */
    private const val CHIME_CHANNEL = "ending_soon_chime"
    private const val QUIET_CHANNEL = "ending_soon_quiet"

    /** Replaced by the two above. */
    private const val OLD_CHANNEL = "ending_soon"
    private const val TEST_TAG = "test"
    private const val TEST_SHOWN_MS = 15_000L
    private const val NOTIFICATION_ID = 7003
    private const val PREFS = "ending_alerts"
    private const val KEY_ALERTS = "alerts"
    private const val KEY_SHOWN = "shown"

    private fun prefs(context: Context) =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    private fun manager(context: Context) =
        context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

    private fun load(context: Context): List<EndingAlert> {
        val saved = JSONArray(prefs(context).getString(KEY_ALERTS, "[]"))
        return List(saved.length()) { EndingAlert.fromJson(saved.getJSONObject(it)) }
    }

    private fun shown(context: Context): Set<String> =
        prefs(context).getStringSet(KEY_SHOWN, null).orEmpty()

    /** Replaces every alert with these. */
    fun sync(context: Context, alerts: List<EndingAlert>) {
        val keys = alerts.map { it.key }.toSet()
        // By key, as a project's timer keeps its id from one task to the next.
        load(context).filter { it.key !in keys }.forEach {
            cancelAlarm(context, it)
            manager(context).cancel(it.id, NOTIFICATION_ID)
        }
        prefs(context).edit()
            .putString(KEY_ALERTS, JSONArray(alerts.map { it.toJson() }).toString())
            .putStringSet(KEY_SHOWN, shown(context).intersect(keys))
            .apply()
        alerts.forEach { update(context, it) }
    }

    /** Sets the alarms again after a restart. */
    fun restore(context: Context, onDone: () -> Unit) {
        val alerts = load(context)
        var remaining = alerts.size
        if (remaining == 0) onDone()
        alerts.forEach { alert ->
            update(context, alert) { if (--remaining == 0) onDone() }
        }
    }

    fun onAlarm(context: Context, timerId: String, onDone: () -> Unit) {
        val alert = load(context).find { it.id == timerId }
        if (alert == null) onDone() else update(context, alert, onDone)
    }

    /**
     * Shows an alert that's due, or sets an alarm for one that isn't yet. Calls
     * [onDone] once nothing is left to say.
     */
    private fun update(context: Context, alert: EndingAlert, onDone: () -> Unit = {}) {
        val now = System.currentTimeMillis()
        when {
            alert.endsAtMs <= now || alert.key in shown(context) -> cancelAlarm(context, alert)
            alert.atMs <= now -> {
                show(context, alert, onDone)
                return
            }
            else -> setAlarm(
                context,
                AlarmManager.RTC_WAKEUP,
                alert.atMs,
                alarmIntent(context, alert),
            )
        }
        onDone()
    }

    private fun show(context: Context, alert: EndingAlert, onDone: () -> Unit) {
        // Still due if permission is given later.
        if (!manager(context).areNotificationsEnabled()) {
            onDone()
            return
        }
        prefs(context).edit().putStringSet(KEY_SHOWN, shown(context) + alert.key).apply()
        announce(
            context,
            tag = alert.id,
            title = context.getString(
                if (alert.isTask) R.string.ending_soon_task_title else R.string.ending_soon_title,
                alert.name,
            ),
            speech = context.getString(
                if (alert.isTask) R.string.ending_soon_task_speech else R.string.ending_soon_speech,
                alert.name,
            ),
            text = context.getString(R.string.ending_soon_text, alert.endsLabel),
            onDone = onDone,
        ) { setContentIntent(RunningTimers.openIntent(context, alert.id)) }
    }

    /**
     * Shows what an alert is like. Returns `ok`, or why it can't be heard:
     * `notificationsOff` or `silenced`.
     */
    fun test(context: Context, name: String): String {
        if (!manager(context).areNotificationsEnabled()) return "notificationsOff"
        announce(
            context,
            tag = TEST_TAG,
            title = context.getString(R.string.ending_soon_title, name),
            speech = context.getString(R.string.ending_soon_speech, name),
            text = context.getString(R.string.test_alert_text),
            onDone = {},
        ) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) setTimeoutAfter(TEST_SHOWN_MS)
        }
        return if (AlertSpeaker.isSilenced(context)) "silenced" else "ok"
    }

    private fun announce(
        context: Context,
        tag: String,
        title: String,
        speech: String,
        text: String,
        onDone: () -> Unit,
        customise: Notification.Builder.() -> Unit,
    ) {
        val sound = AlertSound.load(context)
        val manager = manager(context)
        val channel = if (sound.hasChime) CHIME_CHANNEL else QUIET_CHANNEL
        ensureChannels(context)
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(context, channel)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context)
                .setPriority(Notification.PRIORITY_HIGH)
                .apply { if (sound.hasChime) setSound(chimeUri(context), soundAttributes) }
        }
        manager.notify(
            tag,
            NOTIFICATION_ID,
            builder
                .setSmallIcon(R.drawable.ic_notification)
                .setContentTitle(title)
                .setContentText(text)
                .setStyle(Notification.BigTextStyle().bigText(text))
                .setCategory(Notification.CATEGORY_REMINDER)
                .setVisibility(Notification.VISIBILITY_PUBLIC)
                .setAutoCancel(true)
                .apply(customise)
                .build(),
        )
        // Turned off for this kind of notification, in the phone's settings.
        val blocked = Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            manager.getNotificationChannel(channel)?.importance ==
            NotificationManager.IMPORTANCE_NONE
        if (!sound.hasVoice || blocked) {
            onDone()
            return
        }
        AlertSpeaker.speak(
            context,
            speech,
            afterChime = sound.hasChime,
            onDone = onDone,
        )
    }

    private val soundAttributes: AudioAttributes
        get() = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_NOTIFICATION)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()

    /**
     * By name, as a channel keeps its first sound for good, and resource numbers
     * can change with each build. `raw/keep.xml` stops it looking unused.
     */
    private fun chimeUri(context: Context): Uri =
        Uri.parse("android.resource://${context.packageName}/raw/chime")

    private fun ensureChannels(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        fun create(id: String, name: Int, sound: Uri?) {
            val channel = NotificationChannel(
                id,
                context.getString(name),
                NotificationManager.IMPORTANCE_HIGH,
            ).apply {
                setSound(sound, if (sound == null) null else soundAttributes)
                enableVibration(true)
                lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            }
            manager(context).createNotificationChannel(channel)
        }
        manager(context).deleteNotificationChannel(OLD_CHANNEL)
        create(CHIME_CHANNEL, R.string.ending_soon_chime_channel, chimeUri(context))
        create(QUIET_CHANNEL, R.string.ending_soon_quiet_channel, null)
    }

    private fun alarmIntent(context: Context, alert: EndingAlert): PendingIntent {
        val intent = Intent(context, AlarmReceiver::class.java)
            .setAction(AlarmReceiver.ACTION_ENDING_SOON)
            .setData(Uri.parse("worktimer://ending/${alert.id}"))
            .putExtra(AlarmReceiver.EXTRA_TIMER_ID, alert.id)
        return PendingIntent.getBroadcast(
            context,
            0,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private fun cancelAlarm(context: Context, alert: EndingAlert) {
        val alarms = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        alarms.cancel(alarmIntent(context, alert))
    }
}
