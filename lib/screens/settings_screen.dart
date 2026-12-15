import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth_landing_screen.dart';
import 'official_application_screen.dart';

const _grey = Color(0xFF8A8A8A);

/// Settings: apply for an Official account, and sign out.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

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
