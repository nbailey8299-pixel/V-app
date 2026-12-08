import 'package:flutter/material.dart';

import '../widgets/auth_kit.dart';
import 'email_entry_screen.dart';
import 'login_screen.dart';

/// Welcome screen: Google and Email only (phone login was removed).
/// [isSignup] is kept so older files that pass it still compile.
class AuthLandingScreen extends StatelessWidget {
  const AuthLandingScreen({super.key, this.isSignup = false});

  final bool isSignup;

  void _soon(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(message),
        backgroundColor: const Color(0xFF1A1A1A),
      ));
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(children: [
        Positioned(
          top: size.height * 0.34,
          left: 0,
          right: 0,
          child: Center(child: VMark(width: size.width * 0.28)),
        ),
        Positioned(
          top: size.height * 0.60,
          left: size.width * 0.15,
          right: size.width * 0.15,
          child: Column(children: [
            DarkButton(
              icon: const GoogleG(),
              label: 'Continue with Google',
              onTap: () => _soon(context, 'Google sign-in is coming soon'),
            ),
            const SizedBox(height: 12),
            DarkButton(
              icon: const Icon(Icons.mail_outline, color: Colors.white),
              label: 'Continue with Email',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const EmailEntryScreen()),
              ),
            ),
            const SizedBox(height: 22),
            const OrDivider(),
            const SizedBox(height: 22),
            SwitchLink(
              prompt: 'Already have an account?',
              action: 'Login',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const LoginScreen()),
              ),
            ),
          ]),
        ),
      ]),
    );
  }
}
