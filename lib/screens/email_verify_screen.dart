import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../widgets/auth_kit.dart';
import 'sending_code_screen.dart';
import 'set_password_screen.dart';

const int kCodeSeconds = 3000;

class EmailVerifyScreen extends StatefulWidget {
  const EmailVerifyScreen({
    super.key,
    required this.email,
    this.purpose = CodePurpose.signup,
  });

  final String email;
  final CodePurpose purpose;

  @override
  State<EmailVerifyScreen> createState() => _EmailVerifyScreenState();
}

class _EmailVerifyScreenState extends State<EmailVerifyScreen> {
  String _code = '';
  bool _loading = false;
  int _left = kCodeSeconds;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _startTimer() {
    _timer?.cancel();
    setState(() => _left = kCodeSeconds);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      if (_left <= 1) t.cancel();
      setState(() => _left = _left - 1);
    });
  }

  String get _clock {
    final m = (_left ~/ 60).toString();
    final s = (_left % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  Future<void> _resend() async {
    try {
      final auth = Supabase.instance.client.auth;
      if (widget.purpose == CodePurpose.signup) {
        await auth.signInWithOtp(email: widget.email, shouldCreateUser: true);
      } else {
        await auth.resetPasswordForEmail(widget.email);
      }
      _startTimer();
      if (mounted) showAuthError(context, 'A new code was sent.');
    } on AuthException catch (e) {
      if (mounted) showAuthError(context, e.message);
    } catch (_) {
      if (mounted) showAuthError(context, 'Could not send the code.');
    }
  }

  Future<void> _verify([String? autoCode]) async {
    final code = (autoCode ?? _code).trim();
    if (code.length != 6 || _loading) return;
    setState(() => _loading = true);
    try {
      await Supabase.instance.client.auth.verifyOTP(
        email: widget.email,
        token: code,
        type: widget.purpose == CodePurpose.reset
            ? OtpType.recovery
            : OtpType.email,
      );
      if (!mounted) return;
      Navigator.of(context).pushReplacement(MaterialPageRoute(
        builder: (_) =>
            SetPasswordScreen(reset: widget.purpose == CodePurpose.reset),
      ));
    } on AuthException {
      if (mounted) showAuthError(context, 'Wrong or expired code.');
    } catch (_) {
      if (mounted) showAuthError(context, 'Something went wrong. Try again.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(children: [
      const AuthTitle(
        white: 'Check your email',
        sub:
            "We've sent a verification code to your email address. Enter the code below.",
      ),
      const SizedBox(height: 30),
      CodeBoxes(
        onChanged: (v) => setState(() => _code = v),
        autoSubmit: (v) => _verify(v),
      ),
      const SizedBox(height: 22),
      Center(
        child: _left > 0
            ? Text.rich(
                TextSpan(children: [
                  const TextSpan(
                      text: 'Code expires in ',
                      style: TextStyle(color: kMuted)),
                  TextSpan(
                      text: _clock, style: const TextStyle(color: Colors.white)),
                ]),
                style: const TextStyle(fontSize: 15),
              )
            : const Text('Code expired',
                style: TextStyle(color: kMuted, fontSize: 15)),
      ),
      const SizedBox(height: 26),
      GlowButton(
        label: 'Verify Code',
        enabled: _code.length == 6 && _left > 0,
        loading: _loading,
        onTap: _verify,
      ),
      const SizedBox(height: 24),
      SwitchLink(
        prompt: "Didn't receive the code?",
        action: 'Resend Code',
        onTap: _resend,
      ),
    ]);
  }
}