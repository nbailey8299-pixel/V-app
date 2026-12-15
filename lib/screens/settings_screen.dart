import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth_landing_screen.dart';
import 'official_application_screen.dart';
import 'verified_badge.dart';

const _grey = Color(0xFF8A8A8A);
const _blue = Color(0xFF4F8FE8);

/// Settings. Normal accounts can apply for Official. Official accounts can
/// unlock messages. Everyone can sign out.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _sb = Supabase.instance.client;

  bool _loading = true;
  bool _official = false;
  bool _allowMessages = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(msg),
        backgroundColor: const Color(0xFF1A1A1A),
        duration: const Duration(seconds: 2),
      ));
  }

  Future<void> _load() async {
    try {
      final uid = _sb.auth.currentUser?.id;
      if (uid == null) return;

      final me = await _sb
          .from('profiles')
          .select('account_type, allow_messages')
          .eq('id', uid)
          .maybeSingle();

      if (!mounted) return;

      setState(() {
        _official = me?['account_type'] == 'official';
        _allowMessages = me?['allow_messages'] == true;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _setAllowMessages(bool v) async {
    final uid = _sb.auth.currentUser?.id;
    if (uid == null) return;

    setState(() => _allowMessages = v);

    try {
      await _sb.from('profiles').update({'allow_messages': v}).eq('id', uid);
    } catch (_) {
      if (mounted) setState(() => _allowMessages = !v);
      _toast('Could not save. Try again.');
    }
  }

  Future<void> _signOut(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        backgroundColor: const Color(0xFF111111),
        title: const Text('Sign out?', style: TextStyle(color: Colors.white)),
        content: const Text('You will need to log in again.',
            style: TextStyle(color: _grey)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(d).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(d).pop(true),
            child: const Text('Sign out'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await Supabase.instance.client.auth.signOut();
    } catch (_) {}
    if (!context.mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const AuthLandingScreen()),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 16, 8),
            child: Row(children: [
              IconButton(
                onPressed: () => Navigator.of(context).maybePop(),
                icon: const Icon(Icons.arrow_back_ios_new,
                    color: Colors.white, size: 22),
              ),
              const Text('Settings',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.w600)),
            ]),
          ),
          if (!_loading && !_official)
            ListTile(
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const OfficialApplicationScreen(),
                ),
              ),
              leading: const Icon(Icons.verified_outlined, color: Colors.white),
              title: const Text('Apply for Official account',
                  style: TextStyle(color: Colors.white, fontSize: 17)),
              subtitle: const Padding(
                padding: EdgeInsets.only(top: 2),
                child: Text(
                  'For game owners, studios, brands and creators',
                  style: TextStyle(color: _grey, fontSize: 12.5),
                ),
              ),
              trailing: const Icon(Icons.chevron_right_rounded, color: _grey),
            ),
          if (!_loading && _official)
            const ListTile(
              leading: VerifiedBadge(size: 28),
              title: Text(
                'You are now Official',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                ),
              ),
              subtitle: Padding(
                padding: EdgeInsets.only(top: 2),
                child: Text(
                  'Your account has the green badge, and it is permanent.',
                  style: TextStyle(color: _grey, fontSize: 12.5, height: 1.3),
                ),
              ),
            ),
          if (!_loading && _official)
            SwitchListTile(
              value: _allowMessages,
              onChanged: _setAllowMessages,
              activeColor: Colors.white,
              activeTrackColor: _blue,
              inactiveTrackColor: const Color(0xFF2A2A2A),
              secondary:
                  const Icon(Icons.chat_bubble_outline, color: Colors.white),
              title: const Text('Let people message me',
                  style: TextStyle(color: Colors.white, fontSize: 17)),
              subtitle: const Padding(
                padding: EdgeInsets.only(top: 2),
                child: Text(
                  'Off: nobody can message you and the Message button is '
                  'hidden on your profile.',
                  style: TextStyle(color: _grey, fontSize: 12.5, height: 1.3),
                ),
              ),
            ),
          ListTile(
            onTap: () => _signOut(context),
            leading: const Icon(Icons.logout, color: Colors.white),
            title: const Text('Sign out',
                style: TextStyle(color: Colors.white, fontSize: 17)),
          ),
        ]),
      ),
    );
  }
}
