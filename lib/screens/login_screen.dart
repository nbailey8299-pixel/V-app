// lib/screens/login_screen.dart
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../widgets/auth_kit.dart';
import 'email_entry_screen.dart';
import 'forgot_password_screen.dart';
import 'home_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _loading = false;
  bool _googleBusy = false;
  bool _remember = false;

  String _savedEmail = '';
  String _savedPassword = '';
  String _savedName = '';
  String _savedAvatar = '';

  static final _valid = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
  bool get _ok =>
      _valid.hasMatch(_email.text.trim()) && _password.text.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _loadSaved();
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _loadSaved() async {
    final prefs = await SharedPreferences.getInstance();
    final email = prefs.getString('remember_email') ?? '';
    final pass = prefs.getString('remember_password') ?? '';
    final name = prefs.getString('remember_name') ?? '';
    final avatar = prefs.getString('remember_avatar') ?? '';
    if (!mounted) return;
    setState(() {
      _savedEmail = email;
      _savedPassword = pass;
      _savedName = name;
      _savedAvatar = avatar;
      _remember = email.isNotEmpty && pass.isNotEmpty;
    });
  }

  void _fillSaved() {
    if (_savedEmail.isEmpty || _savedPassword.isEmpty) return;
    setState(() {
      _email.text = _savedEmail;
      _password.text = _savedPassword;
      _remember = true;
    });
  }

  Future<void> _clearSavedPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('remember_email');
    await prefs.remove('remember_password');
    await prefs.remove('remember_name');
    await prefs.remove('remember_avatar');
  }

  Future<void> _clearSaved() async {
    await _clearSavedPrefs();
    if (!mounted) return;
    setState(() {
      _savedEmail = '';
      _savedPassword = '';
      _savedName = '';
      _savedAvatar = '';
      _remember = false;
    });
  }

  Future<void> _saveAccount() async {
    final sb = Supabase.instance.client;
    final user = sb.auth.currentUser;
    if (user == null) return;
    final email = _email.text.trim().toLowerCase();
    var name = email.isNotEmpty ? email.split('@').first : 'V user';
    var avatar = '';
    try {
      final p = await sb
          .from('profiles')
          .select('username, display_name, avatar_url')
          .eq('id', user.id)
          .maybeSingle();
      if (p != null) {
        name = (p['display_name'] ?? p['username'] ?? name).toString();
        avatar = (p['avatar_url'] ?? '').toString();
      }
    } catch (_) {}
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('remember_email', email);
    await prefs.setString('remember_password', _password.text);
    await prefs.setString('remember_name', name);
    await prefs.setString('remember_avatar', avatar);
  }

  Future<void> _login() async {
    setState(() => _loading = true);
    try {
      await Supabase.instance.client.auth.signInWithPassword(
        email: _email.text.trim().toLowerCase(),
        password: _password.text,
      );
      if (_remember) {
        await _saveAccount();
      } else {
        await _clearSavedPrefs();
      }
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

  Future<void> _googleLogin() async {
    if (_googleBusy) return;
    setState(() => _googleBusy = true);
    try {
      await Supabase.instance.client.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: 'io.supabase.vapp://login-callback',
      );
    } on AuthException catch (e) {
      if (mounted) showAuthError(context, e.message);
    } catch (_) {
      if (mounted) {
        showAuthError(
          context,
          'Google login could not start. Check internet & redirect URL.',
        );
      }
    } finally {
      if (mounted) setState(() => _googleBusy = false);
    }
  }

  Widget _savedAccountCard() {
    final hasAvatar = _savedAvatar.isNotEmpty;
    final label = _savedName.isNotEmpty ? _savedName : _savedEmail;
    final initial = label.isNotEmpty ? label[0].toUpperCase() : 'V';
    return GestureDetector(
      onTap: _fillSaved,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFF141414),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFF2A2A2A)),
        ),
        child: Row(children: [
          ClipOval(
            child: Container(
              width: 44,
              height: 44,
              color: const Color(0xFF1C1C1C),
              child: hasAvatar
                  ? Image.network(
                      _savedAvatar,
                      fit: BoxFit.cover,
                      errorBuilder: (c, e, s) => Center(
                        child: Text(initial,
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.w600)),
                      ),
                    )
                  : Center(
                      child: Text(initial,
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.w600)),
                    ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(_savedEmail,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: kMuted, fontSize: 12.5)),
              ],
            ),
          ),
          IconButton(
            onPressed: _clearSaved,
            icon: const Icon(Icons.close, color: kMuted, size: 18),
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasSaved = _savedEmail.isNotEmpty && _savedPassword.isNotEmpty;
    return AuthScaffold(children: [
      const AuthTitle(white: 'Welcome back', sub: 'Login to continue to V'),
      const SizedBox(height: 24),
      if (hasSaved) ...[
        _savedAccountCard(),
        const SizedBox(height: 16),
      ],
      AuthField(
        hint: 'Email address',
        icon: Icons.mail_outline,
        controller: _email,
        keyboardType: TextInputType.emailAddress,
        onChanged: (_) => setState(() {}),
      ),
      const SizedBox(height: 14),
      AuthField(
        hint: 'Password',
        icon: Icons.lock_outline,
        controller: _password,
        obscure: true,
        onChanged: (_) => setState(() {}),
      ),
      const SizedBox(height: 14),
      Row(children: [
        GestureDetector(
          onTap: () => setState(() => _remember = !_remember),
          behavior: HitTestBehavior.opaque,
          child: Row(children: [
            Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                color: _remember ? Colors.white : Colors.transparent,
                borderRadius: BorderRadius.circular(5),
                border: Border.all(color: const Color(0xFF8A8A8A), width: 1.5),
              ),
              child: _remember
                  ? const Icon(Icons.check, size: 16, color: Colors.black)
                  : null,
            ),
            const SizedBox(width: 10),
            const Text('Remember me',
                style: TextStyle(color: kMuted, fontSize: 14)),
          ]),
        ),
        const Spacer(),
        GestureDetector(
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const ForgotPasswordScreen()),
          ),
          behavior: HitTestBehavior.opaque,
          child: const Text('Forgot password?',
              style: TextStyle(color: Colors.white, fontSize: 14)),
        ),
      ]),
      const SizedBox(height: 22),
      GlowButton(
        label: 'Login',
        enabled: _ok,
        loading: _loading,
        onTap: _login,
      ),
      const SizedBox(height: 22),
      const OrDivider(),
      const SizedBox(height: 22),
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
        onTap: _googleLogin,
      ),
      const SizedBox(height: 24),
      SwitchLink(
        prompt: "Don't have an account?",
        action: 'Sign up',
        onTap: () => Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const EmailEntryScreen()),
        ),
      ),
    ]);
  }
}