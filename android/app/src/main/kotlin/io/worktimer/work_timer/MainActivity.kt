package io.worktimer.work_timer

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null
    private var pendingOpenTimerId: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        pendingOpenTimerId = intent?.getStringExtra(RunningTimers.EXTRA_OPEN_TIMER)
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val main = RunningTimers.channel(flutterEngine)
        main.setMethodCallHandler { call, result ->
            when (call.method) {
                "takePendingOpen" -> {
                    result.success(pendingOpenTimerId)
                    pendingOpenTimerId = null
                }
                "requestPermission" -> {
                    requestNotificationPermission()
                    result.success(null)
                }
                else -> RunningTimers.handleCommon(applicationContext, call, result)
            }
        }
        channel = main
        RunningTimers.mainChannel = main
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        RunningTimers.mainChannel = null
        channel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    /** Opening a timer from its notification while the app is already running. */
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        val timerId = intent.getStringExtra(RunningTimers.EXTRA_OPEN_TIMER) ?: return
        channel?.invokeMethod("openTimer", timerId)
    }

    private fun requestNotificationPermission() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return
        if (checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
            PackageManager.PERMISSION_GRANTED
        ) {
            return
        }
        requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), PERMISSION_REQUEST)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == PERMISSION_REQUEST) channel?.invokeMethod("resend", null)
    }

    private companion object {
        const val PERMISSION_REQUEST = 4021
    }
}
