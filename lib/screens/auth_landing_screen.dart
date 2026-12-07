import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../style.dart';
import '../widgets/auth_options_card.dart';
import '../widgets/v_background.dart';
import '../widgets/v_logo.dart';
import 'email_entry_screen.dart';
import 'home_screen.dart';
import 'login_screen.dart';

/// One screen, two looks:
///  - isSignup = false -> Login landing (logo centred)
///  - isSignup = true  -> "Create Account"
///
/// Positions and sizes are fractions of the screen, measured from the
/// design pictures, so the layout matches on any phone.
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
    final size = MediaQuery.of(context).size;
    final w = math.min(size.width, 520.0);
    final h = size.height;

    final card = SizedBox(
      width: w * 0.824,
      child: AuthOptionsCard(
        width: w,
        onGoogle: () => _soon(context, 'Google sign-in is coming next'),
        onPhone: () => _soon(context, 'Phone sign-in is coming next'),
        onEmail: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) =>
                isSignup ? const EmailEntryScreen() : const LoginScreen(),
          ),
        ),
      ),
    );

    return Scaffold(
      body: VBackground(
        child: isSignup
            ? _buildSignup(context, w, h, card)
            : _buildLogin(context, w, h, card),
      ),
    );
  }

  Widget _buildLogin(BuildContext context, double w, double h, Widget card) {
    return Stack(
      fit: StackFit.expand,
      children: [
        // TEMPORARY preview shortcut: long-press the V to open Home.
        // Removed once real sign-in works.
        _centered(
          h * 0.244,
          GestureDetector(
            onLongPress: () => Navigator.of(context).push(
              fadeRoute(const HomeScreen()),
            ),
            child: VLogo(width: w * 0.141),
          ),
        ),
        _centered(h * 0.409, card),
        _centered(
          h * 0.667,
          SizedBox(width: w * 0.824, child: _OrDivider(w: w)),
        ),
        _centered(
          h * 0.72,
          _SwitchLink(
            w: w,
            prompt: "Don't have an account?",
            action: 'Sign up',
            onTap: () => Navigator.of(context).push(
              fadeRoute(const AuthLandingScreen(isSignup: true)),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSignup(BuildContext context, double w, double h, Widget card) {
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned(
          top: h * 0.045,
          left: w * 0.049,
          child: _BackButton(
            size: w * 0.088,
            onTap: () => Navigator.of(context).pop(),
          ),
        ),
        _centered(h * 0.196, VLogo(width: w * 0.122)),
        Positioned(
          top: h * 0.313,
          left: w * 0.102,
          right: w * 0.05,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text.rich(
                TextSpan(
                  style: TextStyle(
                    fontSize: w * 0.085,
                    fontWeight: FontWeight.w500,
                  ),
                  children: const [
                    TextSpan(
                      text: 'Create ',
                      style: TextStyle(color: Colors.white),
                    ),
                    TextSpan(
                      text: 'Account',
                      style: TextStyle(color: VColors.accent),
                    ),
                  ],
                ),
              ),
              SizedBox(height: w * 0.03),
              SizedBox(
                width: w * 0.62,
                child: Text(
                  'Join the community and be part of something bigger.',
                  style: TextStyle(
                    color: VColors.textSecondary,
                    fontSize: w * 0.036,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
        ),
        _centered(h * 0.464, card),
        _centered(
          h * 0.715,
          SizedBox(width: w * 0.824, child: _OrDivider(w: w)),
        ),
        _centered(
          h * 0.752,
          _SwitchLink(
            w: w,
            prompt: 'Already have an account?',
            action: 'Log in',
            onTap: () => Navigator.of(context).pop(),
          ),
        ),
      ],
    );
  }
}

/// Places [child] horizontally centred, [top] pixels from the top.
Widget _centered(double top, Widget child) {
  return Positioned(
    top: top,
    left: 0,
    right: 0,
    child: Center(child: child),
  );
}

class _BackButton extends StatelessWidget {
  const _BackButton({required this.size, required this.onTap});

  final double size;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.white.withAlpha(12),
          border: Border.all(color: Colors.white.withAlpha(40)),
        ),
        child: Icon(Icons.chevron_left, color: Colors.white, size: size * 0.7),
      ),
    );
  }
}

class _OrDivider extends StatelessWidget {
  const _OrDivider({required this.w});

  final double w;

  @override
  Widget build(BuildContext context) {
    final line = Expanded(
      child: Divider(height: 1, color: Colors.white.withAlpha(35)),
    );
    return Row(
      children: [
        line,
        Padding(
          padding: EdgeInsets.symmetric(horizontal: w * 0.04),
          child: Text(
            'or',
            style: TextStyle(color: VColors.textSecondary, fontSize: w * 0.036),
          ),
        ),
        line,
      ],
    );
  }
}

class _SwitchLink extends StatelessWidget {
  const _SwitchLink({
    required this.w,
    required this.prompt,
    required this.action,
    required this.onTap,
  });

  final double w;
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
          style: TextStyle(color: VColors.textSecondary, fontSize: w * 0.036),
        ),
        GestureDetector(
          onTap: onTap,
          behavior: HitTestBehavior.opaque,
          child: Text(
            action,
            style: TextStyle(
              color: VColors.accent,
              fontSize: w * 0.036,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }
}
