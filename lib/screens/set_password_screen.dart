import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../widgets/auth_kit.dart';
import 'home_screen.dart';
import 'profile_setup_screen.dart';

/// Used twice:
///  - after the sign-up code is verified (reset = false)
///  - after the forgot-password code is verified (reset = true)
class SetPasswordScreen extends StatefulWidget {
  const SetPasswordScreen({super.key, this.reset = false, this.email = ''});

  final bool reset;
  final String email; // not used any more, kept so older calls still compile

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
  bool get _mix =>
      RegExp(r'[A-Za-z]').hasMatch(_pw.text) && RegExp(r'\d').hasMatch(_pw.text);
  bool get _noSpace => _pw.text.isNotEmpty && !RegExp(r'\s').hasMatch(_pw.text);
  bool get _match => _pw.text.isNotEmpty && _pw.text == _confirm.text;
  bool get _ok => _len && _mix && _noSpace && _match;

  Future<void> _continue() async {
    setState(() => _loading = true);
    try {
      await Supabase.instance.client.auth
          .updateUser(UserAttributes(password: _pw.text));
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(
          builder: (_) => widget.reset
              ? const HomeScreen()
              : const ProfileSetupScreen(),
        ),
        (route) => false,
      );
    } on AuthException catch (e) {
      if (mounted) showAuthError(context, e.message);
    } catch (_) {
      if (mounted) showAuthError(context, 'Something went wrong. Try again.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Widget _rule(bool ok, String text) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(children: [
          Icon(ok ? Icons.check_circle : Icons.radio_button_unchecked,
              size: 22, color: ok ? Colors.white : const Color(0xFF6E6E6E)),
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
      AuthTitle(
        white: widget.reset ? 'Set New Password' : 'Set Password',
        sub: widget.reset
            ? 'Create a new password for your account.'
            : 'Create a strong password to secure your account.',
      ),
      const SizedBox(height: 28),
      AuthField(
        hint: 'New Password',
        icon: Icons.lock_outline,
        controller: _pw,
        obscure: true,
        onChanged: (_) => setState(() {}),
      ),
      const SizedBox(height: 14),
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
      const SizedBox(height: 18),
      Padding(
        padding: const EdgeInsets.only(left: 6),
        child: Column(children: [
          _rule(_len, 'At least 8 characters'),
          _rule(_mix, 'Include a letter and a number'),
          _rule(_noSpace, 'No spaces'),
        ]),
      ),
      const SizedBox(height: 14),
      GlowButton(
        label: widget.reset ? 'Reset Password' : 'Continue',
        enabled: _ok,
        loading: _loading,
        onTap: _continue,
      ),
    ]);
  }
}
