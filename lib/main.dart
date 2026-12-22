import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth/google_sign_in.dart';
import 'auth/sign_in_screen.dart';
import 'config.dart';
import 'desktop/menu_bar_bridge.dart';
import 'mobile/running_notifications.dart';
import 'data/alert_settings.dart';
import 'data/timer_repository.dart';
import 'data/timer_store.dart';
import 'theme.dart';
import 'timers/timers_screen.dart';

Future<void> _initializeSupabase() => Supabase.initialize(
  url: AppConfig.supabaseUrl,
  publishableKey: AppConfig.supabasePublishableKey,
  // The sign-in window hands back its result directly, so Supabase doesn't
  // need to watch for links as well.
  authOptions: const FlutterAuthClientOptions(detectSessionInUri: false),
);

/// Runs in a short-lived background engine when a timer is paused from its
/// notification while the app isn't running. See `PauseTimerReceiver.kt`.
@pragma('vm:entry-point')
Future<void> backgroundPause(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  var succeeded = false;
  try {
    await _initializeSupabase();
    final client = Supabase.instance.client;
    await client.rpc<dynamic>(
      'pause_timer',
      params: {'p_timer_id': args.single},
    );
    await runningTimersChannel.invokeMethod<void>(
      'sync',
      runningTimersPayload(
        (await fetchTimerData(client)).activeTimers,
        DateTime.now(),
      ),
    );
    succeeded = true;
  } catch (_) {
    // Reported below, and the row is restored.
  }
  await runningTimersChannel.invokeMethod<void>('done', succeeded);
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (AppConfig.isConfigured) {
    await _initializeSupabase();
  }
  final navigatorKey = GlobalKey<NavigatorState>();
  // The menu bar panel only exists in the macOS app.
  final menuBar =
      AppConfig.isConfigured && defaultTargetPlatform == TargetPlatform.macOS
      ? MenuBarBridge(navigatorKey: navigatorKey)
      : null;
  // The lock screen rows only exist in the Android app.
  final notifications =
      AppConfig.isConfigured && defaultTargetPlatform == TargetPlatform.android
      ? RunningNotifications(navigatorKey: navigatorKey)
      : null;
  runApp(
    WorkTimerApp(
      navigatorKey: navigatorKey,
      home: AppConfig.isConfigured
          ? _AuthGate(menuBar: menuBar, notifications: notifications)
          : const _MissingConfiguration(),
    ),
  );
}

class WorkTimerApp extends StatelessWidget {
  const WorkTimerApp({super.key, required this.home, this.navigatorKey});

  final Widget home;
  final GlobalKey<NavigatorState>? navigatorKey;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: navigatorKey,
      title: 'Work Timer',
      debugShowCheckedModeBanner: false,
      theme: buildBlocksTheme(),
      home: home,
    );
  }
}

/// Timers can only be reached with a signed-in session.
class _AuthGate extends StatefulWidget {
  const _AuthGate({this.menuBar, this.notifications});

  final MenuBarBridge? menuBar;
  final RunningNotifications? notifications;

  @override
  State<_AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<_AuthGate> {
  GoTrueClient get _auth => Supabase.instance.client.auth;
  final _authErrors = StreamController<Object>.broadcast();
  late final StreamSubscription<AuthState> _authChanges;
  Session? _session;

  @override
  void initState() {
    super.initState();
    _session = _auth.currentSession;
    _authChanges = _auth.onAuthStateChange.listen(
      (state) {
        if (!mounted) return;
        // Signed out or expired: close any open timer page so that nothing
        // stays on screen above the sign-in screen.
        if (state.session == null) {
          Navigator.of(context).popUntil((route) => route.isFirst);
        }
        setState(() => _session = state.session);
      },
      // Errors coming back from the browser, such as a cancelled sign-in.
      onError: _authErrors.add,
    );
  }

  @override
  void dispose() {
    _authChanges.cancel();
    _authErrors.close();
    super.dispose();
  }

  Future<SignInResult> _continueWithGoogle() => signInWithGoogle(
    getSignInUrl: () async {
      final response = await _auth.getOAuthSignInUrl(
        provider: OAuthProvider.google,
        redirectTo: AppConfig.authRedirectUrl,
      );
      return response.url;
    },
    openSignInWindow: (url, callbackScheme) => FlutterWebAuth2.authenticate(
      url: url,
      callbackUrlScheme: callbackScheme,
    ),
    finishSignIn: _auth.exchangeCodeForSession,
  );

  @override
  Widget build(BuildContext context) {
    final user = _session?.user;
    if (user == null) {
      return SignInScreen(
        onContinueWithGoogle: _continueWithGoogle,
        authErrors: _authErrors.stream,
      );
    }
    // Keyed by user, so nothing carries over from a previous account.
    return _SignedIn(
      key: ValueKey(user.id),
      user: user,
      onSignOut: _auth.signOut,
      menuBar: widget.menuBar,
      notifications: widget.notifications,
    );
  }
}

class _SignedIn extends StatefulWidget {
  const _SignedIn({
    super.key,
    required this.user,
    required this.onSignOut,
    this.menuBar,
    this.notifications,
  });

  final User user;
  final Future<void> Function() onSignOut;
  final MenuBarBridge? menuBar;
  final RunningNotifications? notifications;

  @override
  State<_SignedIn> createState() => _SignedInState();
}

class _SignedInState extends State<_SignedIn> {
  late final TimerStore _store = TimerStore(
    SupabaseTimerRepository(Supabase.instance.client, userId: widget.user.id),
  );

  @override
  void initState() {
    super.initState();
    widget.menuBar?.attach(_store);
    widget.notifications?.attach(_store);
  }

  @override
  void dispose() {
    widget.menuBar?.detach();
    widget.notifications?.detach();
    _store.dispose();
    super.dispose();
  }

  AccountInfo get _account {
    final meta = widget.user.userMetadata ?? const <String, dynamic>{};
    final email = widget.user.email ?? '';
    final name = (meta['full_name'] ?? meta['name']) as String?;
    return AccountInfo(
      name: name == null || name.trim().isEmpty ? email : name,
      email: email,
      photoUrl: (meta['avatar_url'] ?? meta['picture']) as String?,
    );
  }

  @override
  Widget build(BuildContext context) {
    return TimersScreen(
      store: _store,
      account: _account,
      onSignOut: widget.onSignOut,
      alertSettings: AlertSettings.forPlatform(),
    );
  }
}

class _MissingConfiguration extends StatelessWidget {
  const _MissingConfiguration();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Text(
            'Missing Supabase settings. Run the app with '
            '--dart-define-from-file=env.json',
            textAlign: TextAlign.center,
            style: BlocksType.body(16, 24),
          ),
        ),
      ),
    );
  }
}
