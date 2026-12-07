import 'package:flutter/material.dart';

import '../widgets/auth_kit.dart';
import 'set_password_screen.dart';

/// Step 1 of sign-up: ask for the email, then go to Set Password.
/// (Temporary quick route: no email code yet. The code screens stay in the
/// project and come back when custom SMTP is set up.)
class EmailEntryScreen extends StatefulWidget {
  const EmailEntryScreen({super.key});

  @override
  State<EmailEntryScreen> createState() => _EmailEntryScreenState();
}

class _EmailEntryScreenState extends State<EmailEntryScreen> {
  final _email = TextEditingController();

  static final _valid = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
  bool get _ok => _valid.hasMatch(_email.text.trim());

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  void _next() {
    final email = _email.text.trim().toLowerCase();
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => SetPasswordScreen(email: email)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(children: [
      const AuthTitle(
        white: 'Enter Your',
        teal: 'Email',
        sub: 'Use the email you want for your account.',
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
        label: 'Continue',
        enabled: _ok,
        onTap: _next,
      ),
    ]);
  }
}
