import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../widgets/auth_kit.dart';
import 'email_verify_screen.dart';

class EmailEntryScreen extends StatefulWidget {
  const EmailEntryScreen({super.key});

  @override
  State<EmailEntryScreen> createState() => _EmailEntryScreenState();
}

class _EmailEntryScreenState extends State<EmailEntryScreen> {
  final _email = TextEditingController();
  bool _loading = false;

  static final _valid = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
  bool get _ok => _valid.hasMatch(_email.text.trim());

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final email = _email.text.trim().toLowerCase();
    setState(() => _loading = true);
    try {
      await Supabase.instance.client.auth
          .signInWithOtp(email: email, shouldCreateUser: true);
      if (!mounted) return;
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => EmailVerifyScreen(email: email)),
      );
    } on AuthException catch (e) {
      if (mounted) showAuthError(context, e.message);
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
        white: 'Enter Your',
        teal: 'Email',
        sub: "We'll send a 6-digit code to verify it.",
      ),
      const SizedBox(height: 32),
      AuthField(
        hint: 'Email address',
        icon: Icons.mail_outline,
        controller: _email,
        keyboardType: TextInputType.emailAddress,
        onChanged: (_) => setState(() {}),
      ),
      const SizedBox(height: 40),
      GlowButton(
        label: 'Send Code',
        enabled: _ok,
        loading: _loading,
        onTap: _send,
      ),
    ]);
  }
}
