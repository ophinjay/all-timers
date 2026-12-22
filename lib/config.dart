/// Connection details, passed in at build time from `env.json`:
/// `flutter run --dart-define-from-file=env.json`
abstract final class AppConfig {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabasePublishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
  );

  /// Where Google sign-in returns to. Registered in the Android manifest and
  /// Supabase's URL Configuration. macOS needs no registration for it.
  static const authRedirectUrl = 'io.worktimer.app://login-callback';

  /// False when `env.json` is missing or incomplete. A secret key is rejected
  /// because it bypasses every access rule and must never ship in an app.
  static bool get isConfigured =>
      supabaseUrl.isNotEmpty &&
      supabasePublishableKey.isNotEmpty &&
      !supabasePublishableKey.startsWith('sb_secret_');
}
