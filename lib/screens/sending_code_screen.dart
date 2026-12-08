import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../widgets/auth_kit.dart';
import 'email_verify_screen.dart';

/// Why we are sending a code: creating an account, or resetting a password.
enum CodePurpose { signup, reset }

/// Sends the 6-digit code, shows "Sending Code...", then opens the code page.
class SendingCodeScreen extends StatefulWidget {
  const SendingCodeScreen({
    super.key,
    required this.email,
    required this.purpose,
  });

  final String email;
  final CodePurpose purpose;

  @override
  State<SendingCodeScreen> createState() => _SendingCodeScreenState();
}

class _SendingCodeScreenState extends State<SendingCodeScreen> {
  @override
  void initState() {
    super.initState();
    _send();
  }

  Future<void> _send() async {
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    void fail(String msg) {
      if (!mounted) return;
      nav.pop();
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          content: Text(msg),
          backgroundColor: const Color(0xFF1A1A1A),
        ));
    }

    try {
      final auth = Supabase.instance.client.auth;
      if (widget.purpose == CodePurpose.signup) {
        await auth.signInWithOtp(email: widget.email, shouldCreateUser: true);
      } else {
        await auth.resetPasswordForEmail(widget.email);
      }
      if (!mounted) return;
      nav.pushReplacement(MaterialPageRoute(
        builder: (_) =>
            EmailVerifyScreen(email: widget.email, purpose: widget.purpose),
      ));
    } on AuthException catch (e) {
      fail(e.message);
    } catch (_) {
      fail('Could not send the code. Check your connection and try again.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(children: const [
      SizedBox(height: 30),
      Text(
        'Sending Code...',
        textAlign: TextAlign.center,
        style: TextStyle(
            color: Colors.white, fontSize: 26, fontWeight: FontWeight.w500),
      ),
      SizedBox(height: 30),
      Center(
        child: SizedBox(
          width: 44,
          height: 44,
          child: CircularProgressIndicator(strokeWidth: 3, color: Colors.white),
        ),
      ),
      SizedBox(height: 30),
      Text(
        "We're sending a verification code\nto your email address.",
        textAlign: TextAlign.center,
        style: TextStyle(color: kMuted, fontSize: 15, height: 1.4),
      ),
      SizedBox(height: 26),
      Text(
        'This may take a few seconds...',
        textAlign: TextAlign.center,
        style: TextStyle(color: Color(0xFF6E6E6E), fontSize: 14),
      ),
    ]);
  }
}
