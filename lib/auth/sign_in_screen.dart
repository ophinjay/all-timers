import 'dart:async';

import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import '../widgets/logo.dart';
import 'google_sign_in.dart';

const _googleLogo =
    '<svg viewBox="0 0 48 48" xmlns="http://www.w3.org/2000/svg">'
    '<path fill="#EA4335" d="M24 9.5c3.54 0 6.71 1.22 9.21 3.6l6.85-6.85C35.9 2.38 30.47 0 24 0 14.62 0 6.51 5.38 2.56 13.22l7.98 6.19C12.43 13.72 17.74 9.5 24 9.5z"/>'
    '<path fill="#4285F4" d="M46.98 24.55c0-1.57-.15-3.09-.38-4.55H24v9.02h12.94c-.58 2.96-2.26 5.48-4.78 7.18l7.73 6c4.51-4.18 7.09-10.36 7.09-17.65z"/>'
    '<path fill="#FBBC05" d="M10.53 28.59c-.48-1.45-.76-2.99-.76-4.59s.27-3.14.76-4.59l-7.98-6.19C.92 16.46 0 20.12 0 24c0 3.88.92 7.54 2.56 10.78l7.97-6.19z"/>'
    '<path fill="#34A853" d="M24 48c6.48 0 11.93-2.13 15.89-5.81l-7.73-6c-2.15 1.45-4.92 2.3-8.16 2.3-6.26 0-11.57-4.22-13.47-9.91l-7.98 6.19C6.51 42.62 14.62 48 24 48z"/>'
    '</svg>';

const _tagline = 'All your timers and sessions, on your phone and desktop.';
const _failedMessage = "Sign-in didn't finish. Please try again.";

enum _Stage { ready, waiting, failed }

/// The only screen shown until someone signs in. Continuing with Google signs
/// in existing users and creates an account for new ones.
class SignInScreen extends StatefulWidget {
  const SignInScreen({
    super.key,
    required this.onContinueWithGoogle,
    required this.authErrors,
  });

  /// Runs Google sign-in in its own window, and returns how that ended.
  final Future<SignInResult> Function() onContinueWithGoogle;

  /// Fires if the sign-in session reports an error later on.
  final Stream<Object> authErrors;

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  _Stage _stage = _Stage.ready;
  int _attempt = 0;
  late final StreamSubscription<Object> _errors;

  @override
  void initState() {
    super.initState();
    _errors = widget.authErrors.listen((_) {
      if (mounted) setState(() => _stage = _Stage.failed);
    });
  }

  @override
  void dispose() {
    _errors.cancel();
    super.dispose();
  }

  Future<void> _continue() async {
    final attempt = ++_attempt;
    setState(() => _stage = _Stage.waiting);
    final result = await widget.onContinueWithGoogle();
    // Once signed in, this screen is replaced. Ignore an attempt that was
    // cancelled here in the meantime.
    if (!mounted || attempt != _attempt) return;
    switch (result) {
      case SignInResult.signedIn:
        break;
      case SignInResult.cancelled:
        setState(() => _stage = _Stage.ready);
      case SignInResult.failed:
        setState(() => _stage = _Stage.failed);
    }
  }

  void _cancel() {
    _attempt++;
    setState(() => _stage = _Stage.ready);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= wideLayoutWidth;
            if (_stage == _Stage.waiting) {
              return _WaitingView(wide: wide, onCancel: _cancel);
            }
            final failed = _stage == _Stage.failed;
            return wide
                ? _WideSignIn(failed: failed, onContinue: _continue)
                : _PhoneSignIn(
                    failed: failed,
                    onContinue: _continue,
                    constraints: constraints,
                  );
          },
        ),
      ),
    );
  }
}

class _PhoneSignIn extends StatelessWidget {
  const _PhoneSignIn({
    required this.failed,
    required this.onContinue,
    required this.constraints,
  });

  final bool failed;
  final VoidCallback onContinue;
  final BoxConstraints constraints;

  @override
  Widget build(BuildContext context) {
    final logoSize = (constraints.maxWidth - 32).clamp(
      96.0,
      constraints.maxHeight * 0.47,
    );
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: constraints.maxHeight - 40),
        child: IntrinsicHeight(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(child: WorkTimerLogo(size: logoSize)),
              const SizedBox(height: 28),
              Text('Work Timer', style: BlocksType.display(42, 46)),
              const SizedBox(height: 8),
              Text(
                _tagline,
                style: BlocksType.body(17, 24, color: BlocksColors.inkMuted),
              ),
              if (failed) ...[
                const SizedBox(height: 14),
                const _FailedBanner(),
              ],
              const Spacer(),
              const SizedBox(height: 20),
              _GoogleButton(onPressed: onContinue),
              const SizedBox(height: 12),
              const _FinePrint(center: true),
            ],
          ),
        ),
      ),
    );
  }
}

class _WideSignIn extends StatelessWidget {
  const _WideSignIn({required this.failed, required this.onContinue});

  final bool failed;
  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 64, vertical: 40),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const WorkTimerLogo(size: 56),
                    const SizedBox(height: 24),
                    Text('Work Timer', style: BlocksType.display(56, 60)),
                    const SizedBox(height: 12),
                    Text(
                      _tagline,
                      style: BlocksType.body(
                        19,
                        28,
                        color: BlocksColors.inkMuted,
                      ),
                    ),
                    if (failed) ...[
                      const SizedBox(height: 20),
                      const _FailedBanner(),
                    ],
                    const SizedBox(height: 32),
                    _GoogleButton(onPressed: onContinue),
                    const SizedBox(height: 14),
                    const _FinePrint(center: false),
                  ],
                ),
              ),
            ),
          ),
        ),
        Expanded(
          child: ColoredBox(
            color: BlocksColors.track,
            child: LayoutBuilder(
              builder: (context, constraints) => Center(
                child: ExcludeSemantics(
                  child: WorkTimerLogo(
                    size: (constraints.biggest.shortestSide - 96).clamp(
                      96.0,
                      460.0,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _WaitingView extends StatelessWidget {
  const _WaitingView({required this.wide, required this.onCancel});

  final bool wide;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              WaitingBlocks(size: wide ? 150 : 120),
              SizedBox(height: wide ? 36 : 32),
              Text(
                wide ? 'Finish signing in' : 'Signing you in',
                textAlign: TextAlign.center,
                style: wide
                    ? BlocksType.display(44, 50)
                    : BlocksType.display(30, 36),
              ),
              const SizedBox(height: 10),
              Text(
                wide
                    ? 'Choose your Google account in the sign-in window. It will close by itself when you’re done.'
                    : 'Finishing up with Google.',
                textAlign: TextAlign.center,
                style: BlocksType.body(
                  wide ? 18 : 16,
                  wide ? 27 : 24,
                  color: BlocksColors.inkMuted,
                ),
              ),
              const SizedBox(height: 24),
              OutlinedButton(
                onPressed: onCancel,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 48),
                  padding: const EdgeInsets.symmetric(horizontal: 22),
                  foregroundColor: BlocksColors.ink,
                  side: const BorderSide(color: BlocksColors.ink, width: 2),
                  textStyle: BlocksType.body(15, 20, weight: FontWeight.w700),
                  shape: const StadiumBorder(),
                ),
                child: const Text('Cancel'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The logo's blocks lighting up in turn, as a loading indicator.
class WaitingBlocks extends StatefulWidget {
  const WaitingBlocks({super.key, required this.size});

  final double size;

  @override
  State<WaitingBlocks> createState() => _WaitingBlocksState();
}

class _WaitingBlocksState extends State<WaitingBlocks>
    with SingleTickerProviderStateMixin {
  // Clockwise around the 2×2 grid, whose cells run left to right.
  static const _order = [0, 1, 3, 2];
  static const _colors = [
    Color(0xFFFF8A66),
    BlocksColors.ink,
    Color(0xFF7FE0AE),
    Color(0xFFFFD84D),
  ];

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final gap = widget.size * 0.066;
    final tile = (widget.size - gap) / 2;
    return Semantics(
      label: 'Loading',
      child: SizedBox.square(
        dimension: widget.size,
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            final lit = _order[(_controller.value * 4).floor() % 4];
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (var i = 0; i < 4; i++)
                  Container(
                    width: tile,
                    height: tile,
                    decoration: BoxDecoration(
                      color: _colors[i].withValues(alpha: i == lit ? 1 : 0.25),
                      borderRadius: BorderRadius.circular(tile * 0.28),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _GoogleButton extends StatelessWidget {
  const _GoogleButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(56),
        backgroundColor: BlocksColors.surface,
        foregroundColor: const Color(0xFF1F1F1F),
        side: const BorderSide(color: Color(0xFF747775)),
        shape: const StadiumBorder(),
        textStyle: BlocksType.googleButton(),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          SvgPicture.string(_googleLogo, width: 20, height: 20),
          const SizedBox(width: 12),
          const Flexible(child: Text('Continue with Google')),
        ],
      ),
    );
  }
}

class _FailedBanner extends StatelessWidget {
  const _FailedBanner();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: BlocksColors.alert,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text(
          _failedMessage,
          style: BlocksType.body(14, 20, weight: FontWeight.w600),
        ),
      ),
    );
  }
}

class _FinePrint extends StatelessWidget {
  const _FinePrint({required this.center});

  final bool center;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: Text(
        'New here? This also creates your account.',
        textAlign: center ? TextAlign.center : TextAlign.start,
        style: BlocksType.body(13, 18, color: BlocksColors.textMuted),
      ),
    );
  }
}
