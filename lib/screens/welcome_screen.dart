import 'package:flutter/material.dart';

import '../style.dart';
import '../widgets/v_logo.dart';

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  void _soon(BuildContext context, String message) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Column(
            children: [
              const Align(
                alignment: Alignment.centerRight,
                child: Padding(
                  padding: EdgeInsets.only(top: 32),
                  child: VLogo(width: 44),
                ),
              ),
              const Spacer(flex: 3),
              _AuthOption(
                icon: const Text(
                  'G',
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                label: 'Continue with Google',
                onTap: () => _soon(context, 'Google sign-in is coming next'),
              ),
              _AuthOption(
                icon: const Icon(Icons.apple, size: 28),
                label: 'Continue with Apple',
                enabled: false,
                onTap: () => _soon(context, 'Apple sign-in is coming later'),
              ),
              _AuthOption(
                icon: const Icon(Icons.phone_outlined, size: 26),
                label: 'Continue with Phone',
                onTap: () => _soon(context, 'Phone sign-in is coming next'),
              ),
              _AuthOption(
                icon: const Icon(Icons.mail_outline, size: 26),
                label: 'Continue with Email',
                onTap: () => _soon(context, 'Email sign-up is coming next'),
              ),
              const Spacer(flex: 2),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Text(
                    'Already have an account? ',
                    style: TextStyle(color: VColors.textSecondary),
                  ),
                  GestureDetector(
                    onTap: () => _soon(context, 'Login is coming next'),
                    child: const Text(
                      'Login',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 48),
            ],
          ),
        ),
      ),
    );
  }
}

class _AuthOption extends StatelessWidget {
  const _AuthOption({
    required this.icon,
    required this.label,
    required this.onTap,
    this.enabled = true,
  });

  final Widget icon;
  final String label;
  final VoidCallback onTap;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: enabled ? 1 : 0.35,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 68,
          child: Row(
            children: [
              SizedBox(width: 32, child: Center(child: icon)),
              Expanded(
                child: Center(
                  child: Text(label, style: const TextStyle(fontSize: 17)),
                ),
              ),
              const Icon(
                Icons.chevron_right,
                color: VColors.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
