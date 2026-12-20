import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../widgets/auth_kit.dart';
import 'login_screen.dart';
import 'sending_code_screen.dart';

/// Sign-up step 1: email, then a 6-digit code, then create password.
class EmailEntryScreen extends StatefulWidget {
  const EmailEntryScreen({super.key});

  @override
  State<EmailEntryScreen> createState() => _EmailEntryScreenState();
}

class _EmailEntryScreenState extends State<EmailEntryScreen> {
  final _email = TextEditingController();
  bool _googleBusy = false;

  static final _valid = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
  bool get _ok => _valid.hasMatch(_email.text.trim());

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  void _next() {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => SendingCodeScreen(
        email: _email.text.trim().toLowerCase(),
        purpose: CodePurpose.signup,
      ),
    ));
  }

  Future<void> _google() async {
    if (_googleBusy) return;
    setState(() => _googleBusy = true);
    try {
      await Supabase.instance.client.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: 'io.supabase.vapp://login-callback',
      );
    } on AuthException catch (e) {
      if (mounted) showAuthError(context, e.message);
    } catch (_) {
      if (mounted) {
        showAuthError(context, 'Google login could not start.');
      }
    } finally {
      if (mounted) setState(() => _googleBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(children: [
      const AuthTitle(
        white: 'Enter your email',
        sub: "We'll send a verification code to your email",
      ),
      const SizedBox(height: 30),
      AuthField(
        hint: 'Email address',
        icon: Icons.mail_outline,
        controller: _email,
        keyboardType: TextInputType.emailAddress,
        onChanged: (_) => setState(() {}),
      ),
      const SizedBox(height: 16),
      GlowButton(label: 'Continue', enabled: _ok, onTap: _next),
      const SizedBox(height: 22),
      const OrDivider(),
      const SizedBox(height: 22),
      DarkButton(
        icon: _googleBusy
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: Colors.white),
              )
            : const GoogleG(),
        label: 'Continue with Google',
        onTap: _google,
      ),
      const SizedBox(height: 24),
      SwitchLink(
        prompt: 'Already have an account?',
        action: 'Login',
        onTap: () => Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const LoginScreen()),
        ),
      ),
    ]);
  }
}