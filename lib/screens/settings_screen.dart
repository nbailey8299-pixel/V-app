import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../v_block.dart';
import 'admin_dashboard_screen.dart';
import 'auth_landing_screen.dart';
import 'official_application_screen.dart';
import 'profile_parts.dart';
import 'v_premium_screen.dart';
import 'verified_badge.dart';

const _grey = Color(0xFF8A8A8A);
const _blue = Color(0xFF4F8FE8);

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
  bool _isAdmin = false;
  bool _isPremium = false;
  String _onlineMode = 'online';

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
          .select(
              'account_type, allow_messages, message_privacy, is_premium, premium_until')
          .eq('id', uid)
          .maybeSingle();

      bool isAdmin = false;
      try {
        final adminRow = await _sb
            .from('admin_users')
            .select('role')
            .eq('user_id', uid)
            .maybeSingle();
        isAdmin = adminRow != null;
      } catch (_) {}

      final prefs = await SharedPreferences.getInstance();
      final mode = prefs.getString('v_online_mode') ?? 'online';

      final pUntil = me?['premium_until']?.toString();
      final pActive = me?['is_premium'] == true &&
          pUntil != null &&
          (DateTime.tryParse(pUntil)?.isAfter(DateTime.now()) ?? false);

      if (!mounted) return;
      setState(() {
        _official = me?['account_type'] == 'official';
        _allowMessages = (me?['message_privacy'] == 'public') ||
            (me?['allow_messages'] == true);
        _isAdmin = isAdmin;
        _isPremium = pActive;
        _onlineMode = mode;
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
      await _sb.from('profiles').update({
        'allow_messages': v,
        'message_privacy': v ? 'public' : 'private',
      }).eq('id', uid);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('v_msg_privacy', v ? 'public' : 'private');
    } catch (_) {
      if (mounted) setState(() => _allowMessages = !v);
      _toast('Could not save. Try again.');
    }
  }

  Future<void> _setOnlineMode(String mode) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('v_online_mode', mode);
    if (mounted) setState(() => _onlineMode = mode);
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
                    color: Colors.white, size: 21),
              ),
              const Text('Settings',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 19.5,
                      fontWeight: FontWeight.w600)),
            ]),
          ),
          Expanded(
            child: ListView(
              children: [
                if (!_loading && _isAdmin)
                  ListTile(
                    onTap: () async {
                      await Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const AdminDashboardScreen(),
                        ),
                      );
                    },
                    leading: const Icon(Icons.admin_panel_settings_outlined,
                        color: Colors.white),
                    title: const Text('V Admin',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 16.5,
                            fontWeight: FontWeight.w600)),
                    subtitle: const Padding(
                      padding: EdgeInsets.only(top: 2),
                      child: Text(
                        'Manage users, verification, reports & bans',
                        style: TextStyle(color: _grey, fontSize: 12.5),
                      ),
                    ),
                    trailing:
                        const Icon(Icons.chevron_right_rounded, color: _grey),
                  ),
                ListTile(
                  onTap: () async {
                    await Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const VPremiumScreen(),
                      ),
                    );
                    _load();
                  },
                  leading: const Icon(Icons.diamond_outlined,
                      color: Colors.white),
                  title: Text(_isPremium ? 'V Premium (Active)' : 'V Premium',
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16.5,
                          fontWeight: FontWeight.w600)),
                  subtitle: const Padding(
                    padding: EdgeInsets.only(top: 2),
                    child: Text(
                      'Custom banner, 5s animated avatar, Legendary badge & more',
                      style: TextStyle(color: _grey, fontSize: 12.5),
                    ),
                  ),
                  trailing:
                      const Icon(Icons.chevron_right_rounded, color: _grey),
                ),
                if (!_loading && !_official)
                  ListTile(
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const OfficialApplicationScreen(),
                      ),
                    ),
                    leading:
                        const Icon(Icons.verified_outlined, color: Colors.white),
                    title: const Text('Apply for Official account',
                        style: TextStyle(color: Colors.white, fontSize: 16.5)),
                    subtitle: const Padding(
                      padding: EdgeInsets.only(top: 2),
                      child: Text(
                        'For game owners, studios, brands and creators',
                        style: TextStyle(color: _grey, fontSize: 12.5),
                      ),
                    ),
                    trailing:
                        const Icon(Icons.chevron_right_rounded, color: _grey),
                  ),
                if (!_loading && _official)
                  const ListTile(
                    leading: VerifiedBadge(size: 26),
                    title: Text(
                      'You are now Official',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 16.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Padding(
                      padding: EdgeInsets.only(top: 2),
                      child: Text(
                        'Your account has the badge, and it is permanent.',
                        style:
                            TextStyle(color: _grey, fontSize: 12.5, height: 1.3),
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
                    secondary: const Icon(Icons.chat_bubble_outline,
                        color: Colors.white),
                    title: const Text('Let people message me',
                        style: TextStyle(color: Colors.white, fontSize: 16.5)),
                    subtitle: const Padding(
                      padding: EdgeInsets.only(top: 2),
                      child: Text(
                        'Off: nobody can message you and the Message button is hidden on your profile.',
                        style: TextStyle(
                            color: _grey, fontSize: 12.5, height: 1.3),
                      ),
                    ),
                  ),
                ListTile(
                  leading: const Icon(Icons.visibility_outlined,
                      color: Colors.white),
                  title: const Text('Visibility',
                      style: TextStyle(color: Colors.white, fontSize: 16.5)),
                  subtitle: const Padding(
                    padding: EdgeInsets.only(top: 2),
                    child: Text(
                      'Control who sees your info & who can message you',
                      style: TextStyle(color: _grey, fontSize: 12.5),
                    ),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded, color: _grey),
                  onTap: () {
                    Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => const _VisibilityScreen(),
                    ));
                  },
                ),
                ExpansionTile(
                  leading:
                      const Icon(Icons.circle, color: Colors.white, size: 16),
                  iconColor: Colors.white,
                  collapsedIconColor: _grey,
                  title: const Text('Online stats',
                      style: TextStyle(color: Colors.white, fontSize: 16.5)),
                  subtitle: Text(
                    _onlineMode == 'ghost'
                        ? 'Ghost mode (shows old last seen)'
                        : _onlineMode == 'dnd'
                            ? 'Do Not Disturb'
                            : 'Online',
                    style: const TextStyle(color: _grey, fontSize: 12.5),
                  ),
                  children: [
                    _onlineChoice('online', 'Online', 'Show when you are active'),
                    _onlineChoice('dnd', 'Do Not Disturb',
                        'Online but quiet notifications'),
                    _onlineChoice('ghost', 'Ghost mode',
                        'Shows users an old last seen date'),
                  ],
                ),
                ListTile(
                  leading: const Icon(Icons.support_agent_outlined,
                      color: Colors.white),
                  title: const Text('Support',
                      style: TextStyle(color: Colors.white, fontSize: 16.5)),
                  trailing: const Icon(Icons.chevron_right_rounded, color: _grey),
                  onTap: () => _toast('Support is coming soon'),
                ),
                ListTile(
                  leading: const Icon(Icons.info_outline, color: Colors.white),
                  title: const Text('About V',
                      style: TextStyle(color: Colors.white, fontSize: 16.5)),
                  trailing: const Icon(Icons.chevron_right_rounded, color: _grey),
                  onTap: () => _toast('V — Social Gaming Platform'),
                ),
                ListTile(
                  onTap: () => _signOut(context),
                  leading: const Icon(Icons.logout, color: Colors.white),
                  title: const Text('Sign out',
                      style: TextStyle(color: Colors.white, fontSize: 16.5)),
                ),
              ],
            ),
          ),
        ]),
      ),
    );
  }

  Widget _onlineChoice(String key, String title, String sub) {
    final active = _onlineMode == key;
    return ListTile(
      dense: true,
      contentPadding: const EdgeInsets.only(left: 52, right: 16),
      leading: Icon(
        active ? Icons.radio_button_checked : Icons.radio_button_off,
        color: active ? _blue : _grey,
        size: 20,
      ),
      title: Text(title,
          style: TextStyle(
              color: active ? Colors.white : const Color(0xFFCCCCCC),
              fontSize: 15)),
      subtitle: Text(sub,
          style: const TextStyle(color: _grey, fontSize: 12)),
      onTap: () => _setOnlineMode(key),
    );
  }
}

class _VisibilityScreen extends StatefulWidget {
  const _VisibilityScreen();

  @override
  State<_VisibilityScreen> createState() => _VisibilityScreenState();
}

class _VisibilityScreenState extends State<_VisibilityScreen> {
  final _sb = Supabase.instance.client;

  Map<String, String> _vis = {
    'profile_picture': 'everyone',
    'bio': 'everyone',
    'status': 'everyone',
    'links': 'everyone',
    'game_tags': 'everyone',
  };
  String _msgPrivacy = 'public';
  List<Map<String, dynamic>> _blocked = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final vis = <String, String>{};
    for (final k in _vis.keys) {
      vis[k] = prefs.getString('v_vis_$k') ?? 'everyone';
    }
    String msg = prefs.getString('v_msg_privacy') ?? 'public';
    try {
      final me = _sb.auth.currentUser?.id;
      if (me != null) {
        final row = await _sb
            .from('profiles')
            .select('message_privacy, allow_messages')
            .eq('id', me)
            .maybeSingle();
        if (row != null) {
          msg = (row['message_privacy'] ?? 'public').toString();
          if (row['allow_messages'] == false && msg == 'public') {
            msg = 'private';
          }
        }
      }
    } catch (_) {}

    final list = <Map<String, dynamic>>[];
    try {
      final me = _sb.auth.currentUser?.id;
      if (me != null) {
        final rows = await _sb
            .from('blocks')
            .select('blocked_id, created_at')
            .eq('blocker_id', me)
            .order('created_at', ascending: false);
        final ids = [for (final r in rows) r['blocked_id'].toString()];
        if (ids.isNotEmpty) {
          final profs = await _sb
              .from('profiles')
              .select('id, username, display_name, avatar_url')
              .inFilter('id', ids);
          final map = {
            for (final p in profs) p['id'].toString(): p,
          };
          for (final r in rows) {
            final id = r['blocked_id'].toString();
            final p = map[id];
            if (p != null) list.add(Map<String, dynamic>.from(p));
          }
        }
      }
    } catch (_) {}

    if (!mounted) return;
    setState(() {
      _vis = vis;
      _msgPrivacy = msg;
      _blocked = list;
      _loading = false;
    });
  }

  Future<void> _saveVis(String key, String value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('v_vis_$key', value);
    if (mounted) setState(() => _vis[key] = value);
  }

  Future<void> _saveMsg(String value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('v_msg_privacy', value);
    if (mounted) setState(() => _msgPrivacy = value);
    try {
      final me = _sb.auth.currentUser?.id;
      if (me != null) {
        await _sb.from('profiles').update({
          'message_privacy': value,
          'allow_messages': value == 'public',
        }).eq('id', me);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not save privacy. Try again.'),
            backgroundColor: Color(0xFF1A1A1A),
          ),
        );
      }
    }
  }

  Future<void> _unblock(Map<String, dynamic> p) async {
    final me = _sb.auth.currentUser?.id;
    if (me == null) return;
    try {
      await _sb
          .from('blocks')
          .delete()
          .eq('blocker_id', me)
          .eq('blocked_id', p['id']);
      if (mounted) setState(() => _blocked.removeWhere((x) => x['id'] == p['id']));
    } catch (_) {}
  }

  Widget _visTile(String key, String label) {
    final current = _vis[key] ?? 'everyone';
    return ListTile(
      dense: true,
      title: Text(label,
          style: const TextStyle(color: Colors.white, fontSize: 15.5)),
      trailing: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: current,
          dropdownColor: const Color(0xFF1A1A1A),
          style: const TextStyle(color: Colors.white70, fontSize: 13.5),
          icon: const Icon(Icons.keyboard_arrow_down, color: _grey, size: 19),
          items: const [
            DropdownMenuItem(value: 'everyone', child: Text('Everyone')),
            DropdownMenuItem(value: 'friends', child: Text('Friends')),
            DropdownMenuItem(value: 'only_me', child: Text('Only you')),
          ],
          onChanged: (v) {
            if (v != null) _saveVis(key, v);
          },
        ),
      ),
    );
  }

  Widget _msgTile(String key, String label, String sub) {
    final on = _msgPrivacy == key;
    return ListTile(
      dense: true,
      contentPadding: const EdgeInsets.only(left: 20, right: 16),
      leading: Icon(
        on ? Icons.radio_button_checked : Icons.radio_button_off,
        color: on ? _blue : _grey,
        size: 20,
      ),
      title: Text(label,
          style: TextStyle(
              color: on ? Colors.white : const Color(0xFFCCCCCC),
              fontSize: 15)),
      subtitle: Text(sub, style: const TextStyle(color: _grey, fontSize: 12)),
      onTap: () => _saveMsg(key),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 16, 8),
            child: Row(children: [
              IconButton(
                onPressed: () => Navigator.of(context).maybePop(),
                icon: const Icon(Icons.arrow_back_ios_new,
                    color: Colors.white, size: 21),
              ),
              const Text('Visibility',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 19.5,
                      fontWeight: FontWeight.w600)),
            ]),
          ),
          Expanded(
            child: _loading
                ? const Center(
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white),
                  )
                : ListView(
                    children: [
                      const Padding(
                        padding: EdgeInsets.fromLTRB(20, 14, 20, 6),
                        child: Text('WHO CAN SEE',
                            style: TextStyle(
                                color: _grey,
                                fontSize: 11.5,
                                letterSpacing: 1.1)),
                      ),
                      _visTile('profile_picture', 'Profile picture'),
                      _visTile('bio', 'Bio'),
                      _visTile('status', 'Status'),
                      _visTile('links', 'Links'),
                      _visTile('game_tags', 'Game tags'),
                      const Divider(color: Color(0xFF1E1E1E), height: 28),
                      const Padding(
                        padding: EdgeInsets.fromLTRB(20, 0, 20, 6),
                        child: Text('MESSAGES',
                            style: TextStyle(
                                color: _grey,
                                fontSize: 11.5,
                                letterSpacing: 1.1)),
                      ),
                      _msgTile('public', 'Public',
                          'Anyone can message you'),
                      _msgTile('private', 'Private',
                          'Only people in existing conversations or who you replied to can chat'),
                      _msgTile('connected', 'Connected',
                          'Only accepted connections can message you'),
                      const Divider(color: Color(0xFF1E1E1E), height: 28),
                      const Padding(
                        padding: EdgeInsets.fromLTRB(20, 0, 20, 6),
                        child: Text('BLOCKED USERS',
                            style: TextStyle(
                                color: _grey,
                                fontSize: 11.5,
                                letterSpacing: 1.1)),
                      ),
                      if (_blocked.isEmpty)
                        const Padding(
                          padding: EdgeInsets.all(28),
                          child: Center(
                            child: Text('No blocked users.',
                                style: TextStyle(color: _grey, fontSize: 14)),
                          ),
                        )
                      else
                        for (final p in _blocked)
                          ListTile(
                            leading: ClipOval(
                              child: SizedBox(
                                width: 38,
                                height: 38,
                                child: (p['avatar_url'] ?? '').toString().isEmpty
                                    ? const ColoredBox(
                                        color: Color(0xFF1C1C1C),
                                        child: Icon(Icons.person,
                                            color: _grey, size: 20),
                                      )
                                    : Image.network(
                                        p['avatar_url'].toString(),
                                        fit: BoxFit.cover,
                                      ),
                              ),
                            ),
                            title: Text(
                              '${p['display_name'] ?? p['username'] ?? 'V user'}',
                              style: const TextStyle(
                                  color: Colors.white, fontSize: 15),
                            ),
                            trailing: TextButton(
                              onPressed: () => _unblock(p),
                              child: const Text('Unblock',
                                  style: TextStyle(color: _blue)),
                            ),
                          ),
                      const SizedBox(height: 30),
                    ],
                  ),
          ),
        ]),
      ),
    );
  }
}