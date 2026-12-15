import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'official_profile_screen.dart';

/// Decides which profile screen to open: the Official one or the normal one.
/// userId null means "my own profile".
///
/// Official accounts get OfficialProfileScreen. Everyone else gets whatever
/// [normal] builds (your existing profile screen).
class ProfileGate extends StatefulWidget {
  const ProfileGate({super.key, this.userId, required this.normal});

  final String? userId;
  final WidgetBuilder normal;

  @override
  State<ProfileGate> createState() => _ProfileGateState();
}

class _ProfileGateState extends State<ProfileGate> {
  final _sb = Supabase.instance.client;

  String? get _uid => widget.userId ?? _sb.auth.currentUser?.id;

  late final Future<String?> _type = _load();

  Future<String?> _load() async {
    final uid = _uid;
    if (uid == null) return null;

    try {
      final r = await _sb
          .from('profiles')
          .select('account_type')
          .eq('id', uid)
          .maybeSingle();

      return r?['account_type']?.toString();
    } catch (_) {
      // if this check fails, show the normal profile (the safe default)
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String?>(
      future: _type,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Scaffold(
            backgroundColor: Colors.black,
            body: Center(
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            ),
          );
        }

        if (snap.data == 'official' && _uid != null) {
          return OfficialProfileScreen(userId: _uid!);
        }

        return widget.normal(context);
      },
    );
  }
}
