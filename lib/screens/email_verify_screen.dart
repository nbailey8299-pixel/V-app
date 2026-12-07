import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../widgets/auth_kit.dart';
import 'set_password_screen.dart';

class EmailVerifyScreen extends StatefulWidget {
  const EmailVerifyScreen({super.key, required this.email});
  final String email;

  @override
  State<EmailVerifyScreen> createState() => _EmailVerifyScreenState();
}

class _EmailVerifyScreenState extends State<EmailVerifyScreen> {
  String _code = '';
  bool _loading = false;
  int _left = 60;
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
    setState(() => _left = 60);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_left <= 1) {
        t.cancel();
      }
      if (mounted) setState(() => _left = _left - 1);
    });
  }

  String get _masked {
    final parts = widget.email.split('@');
    if (parts.length != 2 || parts[0].isEmpty) return widget.email;
    return '${parts[0][0]}***@${parts[1]}';
  }

  Future<void> _resend() async {
    try {
      await Supabase.instance.client.auth
          .signInWithOtp(email: widget.email, shouldCreateUser: true);
      _startTimer();
    } on AuthException catch (e) {
      if (mounted) showAuthError(context, e.message);
    }
  }

  Future<void> _verify() async {
    setState(() => _loading = true);
    try {
      await Supabase.instance.client.auth.verifyOTP(
        email: widget.email,
        token: _code,
        type: OtpType.email,
      );
      if (!mounted) return;
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => SetPasswordScreen(email: widget.email)),
      );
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
    final canResend = _left <= 0;
    return AuthScaffold(children: [
      AuthTitle(
        white: 'Verify Your',
        teal: 'Email',
        sub: "We've sent a 6-digit code to",
        highlight: _masked,
      ),
      const SizedBox(height: 36),
      CodeBoxes(onChanged: (v) => setState(() => _code = v)),
      const SizedBox(height: 28),
      Center(
        child: GestureDetector(
          onTap: canResend ? _resend : null,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.refresh, color: canResend ? kTeal : kMuted, size: 24),
            const SizedBox(width: 12),
            Text('Resend Code',
                style: TextStyle(
                    color: canResend ? kTeal : kMuted, fontSize: 16)),
            if (!canResend) ...[
              const SizedBox(width: 10),
              Text('in ${_left}s',
                  style: const TextStyle(color: kTeal, fontSize: 16)),
            ],
          ]),
        ),
      ),
      const SizedBox(height: 56),
      GlowButton(
        label: 'Verify',
        enabled: _code.length == 6,
        loading: _loading,
        onTap: _verify,
      ),
      const SizedBox(height: 24),
      Center(
        child: GestureDetector(
          onTap: () => Navigator.of(context).pop(),
          child: const Text.rich(TextSpan(children: [
            TextSpan(text: 'Wrong email?  ', style: TextStyle(color: kMuted)),
            TextSpan(text: 'Go back', style: TextStyle(color: kTeal)),
          ]), style: TextStyle(fontSize: 16)),
        ),
      ),
    ]);
  }
}
