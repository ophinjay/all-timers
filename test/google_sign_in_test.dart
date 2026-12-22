import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:work_timer/auth/google_sign_in.dart';

void main() {
  String? exchanged;

  Future<SignInResult> run({
    Future<String> Function()? getUrl,
    required Future<String> Function() window,
    Future<void> Function(String)? finish,
  }) {
    exchanged = null;
    return signInWithGoogle(
      getSignInUrl: getUrl ?? () async => 'https://example.test/authorize',
      openSignInWindow: (url, scheme) {
        expect(url, 'https://example.test/authorize');
        expect(scheme, 'io.worktimer.app');
        return window();
      },
      finishSignIn: finish ?? (code) async => exchanged = code,
    );
  }

  test('exchanges the code from the return link', () async {
    final result = await run(
      window: () async => 'io.worktimer.app://login-callback?code=abc123',
    );
    expect(result, SignInResult.signedIn);
    expect(exchanged, 'abc123');
  });

  test('closing the sign-in window counts as a cancel, not an error', () async {
    final result = await run(
      window: () async => throw PlatformException(code: 'CANCELED'),
    );
    expect(result, SignInResult.cancelled);
    expect(exchanged, isNull);
  });

  test('other window errors count as failures', () async {
    final result = await run(
      window: () async => throw PlatformException(code: 'EUNKNOWN'),
    );
    expect(result, SignInResult.failed);
  });

  test('a return link with an error instead of a code fails', () async {
    final result = await run(
      window: () async =>
          'io.worktimer.app://login-callback?error=access_denied',
    );
    expect(result, SignInResult.failed);
    expect(exchanged, isNull);
  });

  test('failing to get the sign-in address fails', () async {
    final result = await signInWithGoogle(
      getSignInUrl: () async => throw StateError('offline'),
      openSignInWindow: (_, _) async => fail('should not open'),
      finishSignIn: (_) async => fail('should not finish'),
    );
    expect(result, SignInResult.failed);
  });

  test('failing to exchange the code fails', () async {
    final result = await run(
      window: () async => 'io.worktimer.app://login-callback?code=abc123',
      finish: (_) async => throw StateError('expired'),
    );
    expect(result, SignInResult.failed);
  });
}
