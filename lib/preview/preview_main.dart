import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../auth/google_sign_in.dart';
import '../auth/sign_in_screen.dart';
import '../data/timer_store.dart';
import '../main.dart';
import '../mobile/running_notifications.dart';
import '../timers/timers_screen.dart';
import 'fake_timer_repository.dart';

/// Tries the design with sample timers, without Supabase or Google:
/// `flutter run -t lib/preview/preview_main.dart`
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final navigatorKey = GlobalKey<NavigatorState>();
  runApp(
    WorkTimerApp(
      navigatorKey: navigatorKey,
      home: _Preview(
        notifications: defaultTargetPlatform == TargetPlatform.android
            ? RunningNotifications(navigatorKey: navigatorKey)
            : null,
      ),
    ),
  );
}

class _Preview extends StatefulWidget {
  const _Preview({this.notifications});

  final RunningNotifications? notifications;

  @override
  State<_Preview> createState() => _PreviewState();
}

class _PreviewState extends State<_Preview> {
  TimerStore? _store;

  void _signIn() {
    final store = TimerStore(FakeTimerRepository.sample(withProjects: true));
    widget.notifications?.attach(store);
    setState(() => _store = store);
  }

  Future<void> _signOut() async {
    final store = _store;
    widget.notifications?.detach();
    setState(() => _store = null);
    store?.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = _store;
    if (store == null) {
      return SignInScreen(
        authErrors: const Stream.empty(),
        onContinueWithGoogle: () async {
          await Future<void>.delayed(const Duration(seconds: 2));
          if (mounted) _signIn();
          return SignInResult.signedIn;
        },
      );
    }
    return TimersScreen(
      key: ObjectKey(store),
      store: store,
      account: const AccountInfo(name: 'Sam Rivera', email: 'sam@example.com'),
      onSignOut: _signOut,
    );
  }
}
