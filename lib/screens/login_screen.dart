import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../widgets/auth_kit.dart';
import 'home_screen.dart';

/// Log in for people who already have an account (email + password).
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _loading = false;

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

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(children: [
      const AuthTitle(
        white: 'Welcome',
        teal: 'Back',
        sub: 'Log in to continue.',
      ),
      const SizedBox(height: 32),
      AuthField(
        hint: 'Email address',
        icon: Icons.mail_outline,
        controller: _email,
        keyboardType: TextInputType.emailAddress,
        onChanged: (_) => setState(() {}),
      ),
      const SizedBox(height: 16),
      AuthField(
        hint: 'Password',
        icon: Icons.lock_outline,
        controller: _password,
        obscure: true,
        onChanged: (_) => setState(() {}),
      ),
      const SizedBox(height: 40),
      GlowButton(
        label: 'Log in',
        enabled: _ok,
        loading: _loading,
        onTap: _login,
      ),
    ]);
  }
}
