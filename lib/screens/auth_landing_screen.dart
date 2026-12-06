import 'package:flutter/material.dart';

import '../style.dart';
import '../widgets/auth_options_card.dart';
import '../widgets/v_background.dart';
import '../widgets/v_logo.dart';
import 'home_screen.dart';

/// One screen, two looks:
///  - isSignup = false -> Login landing (logo centred)
///  - isSignup = true  -> "Create Account"
class AuthLandingScreen extends StatelessWidget {
  const AuthLandingScreen({super.key, this.isSignup = false});

  final bool isSignup;

  void _soon(BuildContext context, String message) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final card = AuthOptionsCard(
      onGoogle: () => _soon(context, 'Google sign-in is coming next'),
      onPhone: () => _soon(context, 'Phone sign-in is coming next'),
      onEmail: () => _soon(context, 'Email sign-up is coming next'),
    );

    return Scaffold(
      body: VBackground(
        child: SafeArea(
          child: isSignup
              ? _buildSignup(context, card)
              : _buildLogin(context, card),
        ),
      ),
    );
  }

  Widget _buildLogin(BuildContext context, Widget card) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // TEMPORARY preview shortcut: long-press the V to open Home.
            // Removed once real sign-in works.
            GestureDetector(
              onLongPress: () => Navigator.of(context).push(
                fadeRoute(const HomeScreen()),
              ),
              child: const VLogo(width: 120),
            ),
            const SizedBox(height: 72),
            card,
            const SizedBox(height: 32),
            const _OrDivider(),
            const SizedBox(height: 28),
            _SwitchLink(
              prompt: "Don't have an account?",
              action: 'Sign up',
              onTap: () => Navigator.of(context).push(
                fadeRoute(const AuthLandingScreen(isSignup: true)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSignup(BuildContext context, Widget card) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(32, 24, 32, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _BackButton(onTap: () => Navigator.of(context).pop()),
          const SizedBox(height: 24),
          const Center(child: VLogo(width: 100)),
          const SizedBox(height: 56),
          const Text.rich(
            TextSpan(
              style: TextStyle(fontSize: 38, fontWeight: FontWeight.w500),
              children: [
                TextSpan(text: 'Create ', style: TextStyle(color: Colors.white)),
                TextSpan(text: 'Account', style: TextStyle(color: VColors.accent)),
              ],
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'Join the community and be part of something bigger.',
            style: TextStyle(
              color: VColors.textSecondary,
              fontSize: 18,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 40),
          card,
          const SizedBox(height: 32),
          const _OrDivider(),
          const SizedBox(height: 28),
          Center(
            child: _SwitchLink(
              prompt: 'Already have an account?',
              action: 'Log in',
              onTap: () => Navigator.of(context).pop(),
            ),
          ),
        ],
      ),
    );
  }
}

class _BackButton extends StatelessWidget {
  const _BackButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.black.withAlpha(120),
          border: Border.all(color: Colors.white.withAlpha(40)),
        ),
        child: const Icon(Icons.chevron_left, color: Colors.white),
      ),
    );
  }
}

class _OrDivider extends StatelessWidget {
  const _OrDivider();

  @override
  Widget build(BuildContext context) {
    final line = Expanded(child: Divider(height: 1, color: Colors.white.withAlpha(35)));
    return Row(
      children: [
        line,
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16),
          child: Text('or', style: TextStyle(color: VColors.textSecondary, fontSize: 16)),
        ),
        line,
      ],
    );
  }
}

class _SwitchLink extends StatelessWidget {
  const _SwitchLink({
    required this.prompt,
    required this.action,
    required this.onTap,
  });

  final String prompt;
  final String action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '$prompt ',
          style: const TextStyle(color: VColors.textSecondary, fontSize: 16),
        ),
        GestureDetector(
          onTap: onTap,
          behavior: HitTestBehavior.opaque,
          child: Text(
            action,
            style: const TextStyle(
              color: VColors.accent,
              fontSize: 16,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }
}
