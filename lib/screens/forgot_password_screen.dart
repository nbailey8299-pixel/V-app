import 'package:flutter/material.dart';

import '../widgets/auth_kit.dart';
import 'sending_code_screen.dart';

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _email = TextEditingController();

  static final _valid = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
  bool get _ok => _valid.hasMatch(_email.text.trim());

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(children: [
      const AuthTitle(
        white: 'Forgot Password?',
        sub: "Enter your email address and we'll send you a code to reset your password.",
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
      GlowButton(
        label: 'Send Code',
        enabled: _ok,
        onTap: () => Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => SendingCodeScreen(
            email: _email.text.trim().toLowerCase(),
            purpose: CodePurpose.reset,
          ),
        )),
      ),
      const SizedBox(height: 24),
      SwitchLink(
        prompt: 'Back to',
        action: 'Login',
        onTap: () => Navigator.of(context).pop(),
      ),
    ]);
  }
}
