package io.worktimer.work_timer

import android.app.NotificationManager
import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import java.util.Locale

/** What an alert sounds like, as named in `lib/data/alert_settings.dart`. */
enum class AlertSound(val key: String, val hasChime: Boolean, val hasVoice: Boolean) {
    CHIME_AND_VOICE("chimeAndVoice", true, true),
    CHIME("chime", true, false),
    VOICE("voice", false, true),
    NONE("none", false, false);

    companion object {
        private const val PREFS = "alert_settings"
        private const val KEY_SOUND = "sound"

        fun load(context: Context): AlertSound {
            val saved = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                .getString(KEY_SOUND, null)
            return entries.find { it.key == saved } ?: CHIME_AND_VOICE
        }

        fun save(context: Context, key: String) {
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                .edit().putString(KEY_SOUND, key).apply()
        }
    }
}

/** Reads alerts out with the phone's own text-to-speech. */
object AlertSpeaker {
    /** The chime's 2.6 seconds, and the time Android can take to start it. */
    private const val AFTER_CHIME_MS = 3_600L
    private const val TIMEOUT_MS = 25_000L

    /**
     * Android silences notification sounds by itself when the phone is on silent,
     * vibrate or Do Not Disturb. Speech has to check.
     */
    fun isSilenced(context: Context): Boolean {
        val audio = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
        val notifications =
            context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val filter = notifications.currentInterruptionFilter
        return audio.ringerMode != AudioManager.RINGER_MODE_NORMAL ||
            audio.getStreamVolume(AudioManager.STREAM_NOTIFICATION) == 0 ||
            (filter != NotificationManager.INTERRUPTION_FILTER_ALL &&
                filter != NotificationManager.INTERRUPTION_FILTER_UNKNOWN)
    }

    private fun isInCall(context: Context): Boolean {
        val audio = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
        return audio.mode != AudioManager.MODE_NORMAL
    }

    /** Says [text], then always calls [onDone], even if speech doesn't work. */
    fun speak(context: Context, text: String, afterChime: Boolean, onDone: () -> Unit) {
        if (isSilenced(context) || isInCall(context)) {
            onDone()
            return
        }
        val audio = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
        val handler = Handler(Looper.getMainLooper())
        val speakAt = SystemClock.uptimeMillis() + if (afterChime) AFTER_CHIME_MS else 0
        val attributes = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_NOTIFICATION)
            .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
            .build()
        // Turns music down while speaking. Newer versions of Android ignore this
        // when the app is closed, but still let it speak.
        val focus = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK)
                .setAudioAttributes(attributes)
                .build()
        } else {
            null
        }

        var tts: TextToSpeech? = null
        var finished = false
        fun finish() {
            if (finished) return
            finished = true
            handler.removeCallbacksAndMessages(null)
            tts?.shutdown()
            if (focus != null && Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                audio.abandonAudioFocusRequest(focus)
            }
            onDone()
        }
        handler.postDelayed({ finish() }, TIMEOUT_MS)

        tts = TextToSpeech(context) { status ->
            // Posted, as this can be called before `tts` has been set.
            handler.postAtTime({
                val engine = tts
                if (status != TextToSpeech.SUCCESS || engine == null) {
                    finish()
                    return@postAtTime
                }
                // The message is in English, whatever the phone's language.
                if (Locale.getDefault().language != Locale.ENGLISH.language) {
                    engine.setLanguage(Locale.US)
                }
                engine.setAudioAttributes(attributes)
                engine.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
                    override fun onStart(utteranceId: String) = Unit
                    override fun onDone(utteranceId: String) {
                        handler.post { finish() }
                    }
                    @Deprecated("Deprecated in Java")
                    override fun onError(utteranceId: String) {
                        handler.post { finish() }
                    }
                })
                if (focus != null && Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    audio.requestAudioFocus(focus)
                }
                val queued = engine.speak(text, TextToSpeech.QUEUE_ADD, Bundle(), "alert")
                if (queued != TextToSpeech.SUCCESS) finish()
            }, speakAt)
        }
    }
}
