import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// What's heard when a timer is ending soon. The names are shared with
/// `AlertSpeaker.kt` and `AlertPlayer.swift`.
enum AlertSound { chimeAndVoice, chime, voice, none }

/// How a test alert went, where the device can tell.
enum AlertTestResult { ok, silenced, notificationsOff }

/// This device's choice of alert sound. It's kept on the native side, which
/// needs it when the app is closed.
class AlertSettings {
  const AlertSettings(this._channel);

  /// Null where there are no alerts.
  static AlertSettings? forPlatform() => switch (defaultTargetPlatform) {
    TargetPlatform.android => const AlertSettings(
      MethodChannel('work_timer/running_timers'),
    ),
    TargetPlatform.macOS => const AlertSettings(
      MethodChannel('work_timer/menu_bar'),
    ),
    _ => null,
  };

  final MethodChannel _channel;

  Future<AlertSound> load() async {
    final name = await _channel.invokeMethod<String>('getAlertSound');
    return AlertSound.values.asNameMap()[name] ?? AlertSound.chimeAndVoice;
  }

  Future<void> save(AlertSound sound) =>
      _channel.invokeMethod<void>('setAlertSound', sound.name);

  /// Plays the saved choice, as if for a timer called [timerName].
  Future<AlertTestResult> test(String timerName) async {
    final name = await _channel.invokeMethod<String>('testAlert', timerName);
    return AlertTestResult.values.asNameMap()[name] ?? AlertTestResult.ok;
  }
}
