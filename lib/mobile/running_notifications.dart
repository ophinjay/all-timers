import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/ending_soon.dart';
import '../data/models.dart';
import '../data/timer_store.dart';
import '../format.dart';
import '../projects/opened_screen.dart';

const runningTimersChannel = MethodChannel('work_timer/running_timers');

/// What Android needs to show each running timer, in home page order.
///
/// Running time is sent as a start time, as the notification's clock then
/// ticks by itself, even with the app closed.
List<Map<String, Object>> runningTimersPayload(
  List<WorkTimer> timers,
  DateTime now,
) => [
  for (final (index, timer) in timers.indexed)
    if (timer.runningSession case final running?)
      {
        'id': timer.id,
        'name': timer.name,
        'colorHex': timer.colorHex,
        'loggedMs': timer.loggedTotal.inMilliseconds,
        'startedAtMs': running.startedAt.millisecondsSinceEpoch,
        'order': index,
        if (timer.endsAt case final endsAt?) ...{
          'endsAtMs': endsAt.millisecondsSinceEpoch,
          'endsLabel': fixedDateTimeLabel(endsAt, now),
        },
      },
];

/// Keeps Android's lock screen rows in step with the running timers, and
/// handles taps on them. Also keeps it told of when timers will be ending soon.
/// See `RunningTimers.kt` and `EndingAlerts.kt`.
class RunningNotifications {
  RunningNotifications({required this._navigatorKey}) {
    runningTimersChannel.setMethodCallHandler(handleCall);
  }

  final GlobalKey<NavigatorState> _navigatorKey;
  TimerStore? _store;

  /// The latest payload for each method.
  final _lastSent = <String, String>{};
  bool _askedForPermission = false;

  void attach(TimerStore store) {
    _store = store;
    store.addListener(_sync);
    _sync();
    unawaited(_openPendingTimer());
  }

  /// Signed out, so no timers should stay on the lock screen.
  void detach() {
    _store?.removeListener(_sync);
    _store = null;
    _send('sync', const []);
    _send('syncAlerts', const []);
  }

  void _sync() {
    final store = _store;
    // Until the server has answered, what's on screen is the best we know.
    if (store == null || store.isLoading || store.loadFailed) return;
    final now = store.now;
    final running = runningTimersPayload(store.activeTimers, now);
    final alerts = endingSoonAlerts(
      timers: store.timers,
      projects: store.projects,
      now: now,
    );
    final canAlert = store.activeTimers.any(
      (timer) => timer.endingSoonAt != null && !timer.isExpiredAt(now),
    );
    if ((running.isNotEmpty || canAlert) && !_askedForPermission) {
      // Asked only once it's relevant, rather than at first launch.
      _askedForPermission = true;
      unawaited(_invoke('requestPermission'));
    }
    _send('sync', running);
    _send('syncAlerts', alerts);
  }

  void _send(String method, List<Map<String, Object>> payload) {
    // The store notifies each second while a timer runs, but the rows tick by
    // themselves and only need to hear about real changes.
    final encoded = jsonEncode(payload);
    if (encoded == _lastSent[method]) return;
    _lastSent[method] = encoded;
    unawaited(_invoke(method, payload));
  }

  Future<Object?> _invoke(String method, [Object? arguments]) =>
      runningTimersChannel.invokeMethod<Object?>(method, arguments).catchError((
        Object _,
      ) {
        // Not delivered, so don't treat it as a repeat next time.
        _lastSent.remove(method);
        return null;
      });

  Future<void> _openPendingTimer() async {
    final timerId = await _invoke('takePendingOpen');
    if (timerId is String) _open(timerId);
  }

  void _open(String timerId) {
    final store = _store;
    final navigator = _navigatorKey.currentState;
    if (store == null || navigator == null) return;
    navigator
      ..popUntil((route) => route.isFirst)
      ..push(
        MaterialPageRoute<void>(
          builder: (_) => OpenedScreen(store: store, id: timerId),
        ),
      );
  }

  @visibleForTesting
  Future<void> handleCall(MethodCall call) async {
    switch (call.method) {
      case 'pause':
        final store = _store;
        final timer = store?.timerById(call.arguments as String);
        if (store == null) throw StateError('Not signed in');
        // Already paused elsewhere: the row is simply out of date.
        if (timer != null && timer.isRunning) await store.toggle(timer);
        _lastSent.clear();
        _sync();
      case 'openTimer':
        _open(call.arguments as String);
      case 'resend':
        _lastSent.clear();
        _sync();
    }
  }
}
