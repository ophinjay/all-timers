package io.worktimer.work_timer

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Handler
import android.os.Looper
import android.widget.Toast
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel

/**
 * Pauses a timer from its notification. If the app is alive it does the work,
 * so there's only ever one signed-in client. Otherwise a short-lived background
 * engine runs `backgroundPause` from `lib/main.dart`.
 */
class PauseTimerReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val app = context.applicationContext
        val timer = RunningTimer.fromIntent(intent) ?: return
        val pending = goAsync()
        RunningTimers.post(app, timer, pausing = true)

        var finished = false
        var engine: FlutterEngine? = null
        val handler = Handler(Looper.getMainLooper())

        fun finish(succeeded: Boolean) {
            if (finished) return
            finished = true
            handler.removeCallbacksAndMessages(null)
            engine?.destroy()
            if (!succeeded) {
                // Put the row back as it was, as the timer is still running.
                RunningTimers.post(app, timer, pausing = false)
                Toast.makeText(
                    app,
                    app.getString(R.string.pause_failed, timer.name),
                    Toast.LENGTH_LONG,
                ).show()
            }
            pending.finish()
        }

        handler.postDelayed({ finish(false) }, TIMEOUT_MS)

        val main = RunningTimers.mainChannel
        if (main != null) {
            main.invokeMethod("pause", timer.id, object : MethodChannel.Result {
                override fun success(result: Any?) = finish(true)
                override fun error(code: String, message: String?, details: Any?) = finish(false)
                override fun notImplemented() = finish(false)
            })
            return
        }

        val loader = FlutterInjector.instance().flutterLoader()
        loader.startInitialization(app)
        loader.ensureInitializationCompleteAsync(app, null, handler) {
            val background = FlutterEngine(app)
            engine = background
            RunningTimers.channel(background).setMethodCallHandler { call, result ->
                if (call.method == "done") {
                    result.success(null)
                    finish(call.arguments == true)
                } else {
                    RunningTimers.handleCommon(app, call, result)
                }
            }
            background.dartExecutor.executeDartEntrypoint(
                DartExecutor.DartEntrypoint(
                    loader.findAppBundlePath(),
                    "package:work_timer/main.dart",
                    "backgroundPause",
                ),
                listOf(timer.id),
            )
        }
    }

    private companion object {
        const val TIMEOUT_MS = 20_000L
    }
}
