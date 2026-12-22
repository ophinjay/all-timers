import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/ending_soon.dart';
import '../data/timer_store.dart';
import '../format.dart';
import '../projects/opened_screen.dart';

/// Connects the app to the macOS menu bar panel, which is drawn natively in
/// `macos/Runner/MenuBarView.swift`.
///
/// This side stays the single source of truth: the panel only shows the state
/// sent here, and asks this side to start or pause timers. So both use one
/// sign-in and one copy of the data.
class MenuBarBridge {
  MenuBarBridge({required this._navigatorKey}) {
    _channel.setMethodCallHandler(handleCall);
    _send();
  }

  static const _channel = MethodChannel('work_timer/menu_bar');

  final GlobalKey<NavigatorState> _navigatorKey;
  TimerStore? _store;
  String? _error;
  String? _lastSent;

  /// Shows this signed-in user's timers in the panel.
  void attach(TimerStore store) {
    _store = store;
    _error = null;
    store.addListener(_send);
    _send();
  }

  /// Switches the panel to its signed-out state.
  void detach() {
    _store?.removeListener(_send);
    _store = null;
    _error = null;
    _send();
  }

  /// What the panel should show. Running time is sent as a start time, which
  /// lets the panel tick by itself rather than needing an update each second.
  @visibleForTesting
  Map<String, Object?> buildState() {
    final store = _store;
    if (store == null) return const {'signedIn': false};
    final now = store.now;
    return {
      'signedIn': true,
      'loading': store.isLoading,
      'summary': store.summary,
      'error': _error ?? (store.loadFailed ? "Can't reach server" : null),
      // When to ping. Left out until the timers are known, as an empty list
      // means there are none.
      'alerts': store.isLoading || store.loadFailed
          ? null
          : endingSoonAlerts(
              timers: store.timers,
              projects: store.projects,
              now: now,
            ),
      'timers': [
        for (final timer in store.activeTimers)
          {
            'id': timer.id,
            'name': timer.name,
            'colorHex': timer.colorHex,
            'meta': timerMeta(timer, now),
            'endLabel': timerEndLabel(timer, now),
            'expired': timer.isExpiredAt(now),
            'loggedMs': timer.loggedTotal.inMilliseconds,
            'startedAtMs':
                timer.runningSession?.startedAt.millisecondsSinceEpoch,
            'busy': store.isBusy(timer.id),
          },
      ],
    };
  }

  void _send() {
    final state = buildState();
    // The store notifies every second while a timer runs, but the panel only
    // needs to hear about real changes.
    final encoded = jsonEncode(state);
    if (encoded == _lastSent) return;
    _lastSent = encoded;
    unawaited(
      _channel.invokeMethod<void>('update', state).catchError((Object _) {
        // Not delivered, so don't treat it as a repeat next time.
        _lastSent = null;
      }),
    );
  }

  @visibleForTesting
  Future<void> handleCall(MethodCall call) async {
    final store = _store;
    switch (call.method) {
      case 'refresh':
        // The panel just opened, so make sure it has the latest state.
        _lastSent = null;
        _send();
        await store?.load();
      case 'toggle':
        final timer = store?.timerById(call.arguments as String);
        if (store == null || timer == null) return;
        _error = null;
        try {
          await store.toggle(timer);
        } catch (_) {
          _error =
              "Couldn't ${timer.isRunning ? 'pause' : 'start'} ${timer.name}. "
              'Check your connection and try again.';
          _send();
        }
      case 'openTimer':
        final timerId = call.arguments as String;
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
  }
}
