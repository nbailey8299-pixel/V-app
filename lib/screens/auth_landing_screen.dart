// lib/screens/auth_landing_screen.dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../widgets/auth_kit.dart';
import 'email_entry_screen.dart';
import 'login_screen.dart';
import 'splash_screen.dart';

class AuthLandingScreen extends StatefulWidget {
  const AuthLandingScreen({super.key, this.isSignup = false});

  final bool isSignup;

  @override
  State<AuthLandingScreen> createState() => _AuthLandingScreenState();
}

class _AuthLandingScreenState extends State<AuthLandingScreen> {
  bool _googleBusy = false;
  StreamSubscription<AuthState>? _authSub;

  @override
  void initState() {
    super.initState();
    _authSub = Supabase.instance.client.auth.onAuthStateChange.listen((data) {
      if (!mounted) return;
      if (data.event == AuthChangeEvent.signedIn &&
          Supabase.instance.client.auth.currentSession != null) {
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const SplashScreen(signedIn: true)),
          (_) => false,
        );
      }
    });
  }

  @override
  void dispose() {
    _authSub?.cancel();
    super.dispose();
  }

  Future<void> _google() async {
    if (_googleBusy) return;
    setState(() => _googleBusy = true);
    try {
      await Supabase.instance.client.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: 'io.supabase.vapp://login-callback',
        authScreenLaunchMode: LaunchMode.externalApplication,
      );
    } on AuthException catch (e) {
      if (mounted) showAuthError(context, e.message);
    } catch (_) {
      if (mounted) {
        showAuthError(context, 'Google login could not start.');
      }
    } finally {
      if (mounted) setState(() => _googleBusy = false);
    }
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
              icon: _googleBusy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : const GoogleG(),
              label: 'Continue with Google',
              onTap: _google,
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