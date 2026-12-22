import 'package:flutter/services.dart';

import '../config.dart';

enum SignInResult { signedIn, cancelled, failed }

/// Signs in with Google in a window that closes itself when it's done: Apple's
/// sign-in window on macOS, and an Auth Tab or Custom Tab on Android.
///
/// The three steps are passed in, so this logic can be tested without them.
Future<SignInResult> signInWithGoogle({
  required Future<String> Function() getSignInUrl,
  required Future<String> Function(String url, String callbackScheme)
  openSignInWindow,
  required Future<void> Function(String code) finishSignIn,
}) async {
  try {
    final url = await getSignInUrl();
    final callback = Uri.parse(
      await openSignInWindow(url, Uri.parse(AppConfig.authRedirectUrl).scheme),
    );
    // Supabase sends either a code to exchange, or the reason it failed.
    final code = callback.queryParameters['code'];
    if (code == null) return SignInResult.failed;
    await finishSignIn(code);
    return SignInResult.signedIn;
  } on PlatformException catch (error) {
    return error.code == 'CANCELED'
        ? SignInResult.cancelled
        : SignInResult.failed;
  } catch (_) {
    return SignInResult.failed;
  }
}
