// lib/screens/login_screen.dart
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../widgets/auth_kit.dart';
import 'email_entry_screen.dart';
import 'forgot_password_screen.dart';
import 'home_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _loading = false;
  bool _googleBusy = false;
  bool _remember = false;

  static final _valid = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
  bool get _ok =>
      _valid.hasMatch(_email.text.trim()) && _password.text.isNotEmpty;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    setState(() => _loading = true);
    try {
      await Supabase.instance.client.auth.signInWithPassword(
        email: _email.text.trim().toLowerCase(),
        password: _password.text,
      );
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const HomeScreen()),
        (route) => false,
      );
    } on AuthException catch (e) {
      if (!mounted) return;
      final m = e.message.toLowerCase();
      showAuthError(
        context,
        m.contains('invalid') ? 'Wrong email or password.' : e.message,
      );
    } catch (_) {
      if (mounted) showAuthError(context, 'Something went wrong. Try again.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _googleLogin() async {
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
        showAuthError(
          context,
          'Google login could not start. Check internet & redirect URL.',
        );
      }
    } finally {
      if (mounted) setState(() => _googleBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(children: [
      const AuthTitle(white: 'Welcome back', sub: 'Login to continue to V'),
      const SizedBox(height: 28),
      AuthField(
        hint: 'Email address',
        icon: Icons.mail_outline,
        controller: _email,
        keyboardType: TextInputType.emailAddress,
        onChanged: (_) => setState(() {}),
      ),
      const SizedBox(height: 14),
      AuthField(
        hint: 'Password',
        icon: Icons.lock_outline,
        controller: _password,
        obscure: true,
        onChanged: (_) => setState(() {}),
      ),
      const SizedBox(height: 14),
      Row(children: [
        GestureDetector(
          onTap: () => setState(() => _remember = !_remember),
          behavior: HitTestBehavior.opaque,
          child: Row(children: [
            Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                color: _remember ? Colors.white : Colors.transparent,
                borderRadius: BorderRadius.circular(5),
                border: Border.all(color: const Color(0xFF8A8A8A), width: 1.5),
              ),
              child: _remember
                  ? const Icon(Icons.check, size: 16, color: Colors.black)
                  : null,
            ),
            const SizedBox(width: 10),
            const Text('Remember me',
                style: TextStyle(color: kMuted, fontSize: 14)),
          ]),
        ),
        const Spacer(),
        GestureDetector(
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const ForgotPasswordScreen()),
          ),
          behavior: HitTestBehavior.opaque,
          child: const Text('Forgot password?',
              style: TextStyle(color: Colors.white, fontSize: 14)),
        ),
      ]),
      const SizedBox(height: 22),
      GlowButton(
        label: 'Login',
        enabled: _ok,
        loading: _loading,
        onTap: _login,
      ),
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
        onTap: _googleLogin,
      ),
      const SizedBox(height: 24),
      SwitchLink(
        prompt: "Don't have an account?",
        action: 'Sign up',
        onTap: () => Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const EmailEntryScreen()),
        ),
      ),
    ]);
  }
}