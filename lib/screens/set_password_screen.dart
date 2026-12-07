import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../widgets/auth_kit.dart';
import 'home_screen.dart';

class SetPasswordScreen extends StatefulWidget {
  const SetPasswordScreen({super.key, required this.email});

  final String email;

  @override
  State<SetPasswordScreen> createState() => _SetPasswordScreenState();
}

class _SetPasswordScreenState extends State<SetPasswordScreen> {
  final _pw = TextEditingController();
  final _confirm = TextEditingController();
  bool _loading = false;

  @override
  void dispose() {
    _pw.dispose();
    _confirm.dispose();
    super.dispose();
  }

  bool get _len => _pw.text.length >= 8;
  bool get _num => RegExp(r'\d').hasMatch(_pw.text);
  bool get _mix =>
      RegExp(r'[a-z]').hasMatch(_pw.text) && RegExp(r'[A-Z]').hasMatch(_pw.text);
  bool get _match => _pw.text.isNotEmpty && _pw.text == _confirm.text;
  bool get _ok => _len && _num && _mix && _match;

  Future<void> _continue() async {
    setState(() => _loading = true);
    try {
      final res = await Supabase.instance.client.auth
          .signUp(email: widget.email, password: _pw.text);
      if (!mounted) return;
      if (res.session != null) {
        // Account created and signed in: go to Home, clear login screens.
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const HomeScreen()),
          (route) => false,
        );
      } else {
        showAuthError(context,
            'Email confirmation is still ON in Supabase. Turn off "Confirm email".');
      }
    } on AuthException catch (e) {
      if (!mounted) return;
      final m = e.message.toLowerCase();
      showAuthError(
        context,
        m.contains('already')
            ? 'This email already has an account. Log in instead.'
            : e.message,
      );
    } catch (_) {
      if (mounted) showAuthError(context, 'Something went wrong. Try again.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Widget _rule(bool ok, String text) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(children: [
          Icon(Icons.check_circle,
              size: 22, color: ok ? kTeal : const Color(0xFF4A4A4A)),
          const SizedBox(width: 12),
          Text(text,
              style: TextStyle(
                  color: ok ? Colors.white : kMuted, fontSize: 15)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final showMismatch = _confirm.text.isNotEmpty && !_match;
    return AuthScaffold(children: [
      const AuthTitle(
        white: 'Set',
        teal: 'Password',
        sub: 'Create a strong password to secure your account.',
      ),
      const SizedBox(height: 28),
      AuthField(
        hint: 'New Password',
        icon: Icons.lock_outline,
        controller: _pw,
        obscure: true,
        onChanged: (_) => setState(() {}),
      ),
      const SizedBox(height: 16),
      AuthField(
        hint: 'Confirm Password',
        icon: Icons.lock_outline,
        controller: _confirm,
        obscure: true,
        onChanged: (_) => setState(() {}),
      ),
      if (showMismatch)
        const Padding(
          padding: EdgeInsets.only(top: 8, left: 8),
          child: Text("Passwords don't match",
              style: TextStyle(color: Color(0xFFFF6B6B), fontSize: 13)),
        ),
      const SizedBox(height: 20),
      Padding(
        padding: const EdgeInsets.only(left: 8),
        child: Column(children: [
          _rule(_len, 'At least 8 characters'),
          _rule(_num, 'Include a number'),
          _rule(_mix, 'Use a mix of letters'),
        ]),
      ),
      const SizedBox(height: 24),
      GlowButton(
        label: 'Continue',
        enabled: _ok,
        loading: _loading,
        onTap: _continue,
      ),
    ]);
  }
}
