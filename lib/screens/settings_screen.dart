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
const _green = Color(0xFF3DDC84);
const _cardBg = Color(0xFF111216);
const _cardBorder = Color(0xFF22242A);
const _lineColor = Color(0xFF1E2026);
const _red = Color(0xFFE5484D);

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

  Future<void> _pickOnlineMode() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF111216),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFF333333),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Online stats',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              _onlineChoice('online', 'Online', 'Show when you are active'),
              _onlineChoice('dnd', 'Do Not Disturb',
                  'Online but quiet notifications'),
              _onlineChoice('ghost', 'Ghost mode',
                  'Shows users an old last seen date'),
            ],
          ),
        ),
      ),
    );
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

  Widget _card({required Widget child}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: _cardBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _cardBorder),
      ),
      child: child,
    );
  }

  Widget _row({
    required Widget leading,
    required String title,
    String? subtitle,
    Widget? subtitleWidget,
    Widget? trailing,
    VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        child: Row(
          children: [
            SizedBox(width: 30, child: Center(child: leading)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (subtitleWidget != null) ...[
                    const SizedBox(height: 3),
                    subtitleWidget,
                  ] else if (subtitle != null && subtitle.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        color: _grey,
                        fontSize: 12.5,
                        height: 1.3,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: 8),
              trailing,
            ],
          ],
        ),
      ),
    );
  }

  Widget _chevron() =>
      const Icon(Icons.chevron_right_rounded, color: _grey, size: 22);

  Widget _premiumDiamond() {
    return Container(
      width: 28,
      height: 28,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: const [
          BoxShadow(
            color: Color(0x66FF9F43),
            blurRadius: 12,
            spreadRadius: 1,
          ),
          BoxShadow(
            color: Color(0x559B6BFF),
            blurRadius: 10,
            offset: Offset(2, 2),
          ),
        ],
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFFB84D), Color(0xFF9B6BFF)],
        ),
      ),
      child: const Icon(Icons.diamond_rounded, color: Colors.white, size: 16),
    );
  }

  Widget _onlineDot() {
    final active = _onlineMode == 'online';
    final color = active ? _green : _grey;
    return Container(
      width: 16,
      height: 16,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color,
        boxShadow: active
            ? [
                BoxShadow(
                  color: _green.withAlpha(140),
                  blurRadius: 8,
                  spreadRadius: 1,
                ),
              ]
            : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final onlineSub = _onlineMode == 'ghost'
        ? 'Ghost mode (shows old last seen)'
        : _onlineMode == 'dnd'
            ? 'Do Not Disturb'
            : 'Online';

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 16, 10),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(Icons.arrow_back_ios_new,
                        color: Colors.white, size: 20),
                  ),
                  const Text(
                    'Settings',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
                children: [
                  if (!_loading && _isAdmin)
                    _card(
                      child: _row(
                        leading: const Icon(
                          Icons.admin_panel_settings_outlined,
                          color: Colors.white,
                          size: 22,
                        ),
                        title: 'V Admin',
                        subtitle:
                            'Manage users, verification, reports & bans',
                        trailing: _chevron(),
                        onTap: () async {
                          await Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const AdminDashboardScreen(),
                            ),
                          );
                          _load();
                        },
                      ),
                    ),
                  _card(
                    child: Column(
                      children: [
                        _row(
                          leading: _premiumDiamond(),
                          title:
                              _isPremium ? 'V Premium (Active)' : 'V Premium',
                          subtitle:
                              'Custom banner, 5s animated avatar, Legendary badge & more',
                          trailing: _chevron(),
                          onTap: () async {
                            await Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => const VPremiumScreen(),
                              ),
                            );
                            _load();
                          },
                        ),
                        if (!_loading && !_official) ...[
                          const Divider(
                            color: _lineColor,
                            height: 1,
                            indent: 16,
                            endIndent: 16,
                          ),
                          _row(
                            leading: const Icon(
                              Icons.verified_outlined,
                              color: Colors.white,
                              size: 22,
                            ),
                            title: 'Apply for Official account',
                            subtitle:
                                'For game owners, studios, brands and creators',
                            trailing: _chevron(),
                            onTap: () async {
                              await Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) =>
                                      const OfficialApplicationScreen(),
                                ),
                              );
                              _load();
                            },
                          ),
                        ],
                        if (!_loading && _official) ...[
                          const Divider(
                            color: _lineColor,
                            height: 1,
                            indent: 16,
                            endIndent: 16,
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 14),
                            child: Row(
                              children: [
                                const VerifiedBadge(size: 24),
                                const SizedBox(width: 12),
                                const Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'You are now Official',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 15.5,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      SizedBox(height: 2),
                                      Text(
                                        'Your account has the badge, and it is permanent.',
                                        style: TextStyle(
                                          color: _grey,
                                          fontSize: 12.5,
                                          height: 1.3,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Divider(
                            color: _lineColor,
                            height: 1,
                            indent: 16,
                            endIndent: 16,
                          ),
                          SwitchListTile(
                            value: _allowMessages,
                            onChanged: _setAllowMessages,
                            activeColor: Colors.white,
                            activeTrackColor: _blue,
                            inactiveTrackColor: const Color(0xFF2A2A2A),
                            contentPadding:
                                const EdgeInsets.symmetric(horizontal: 16),
                            secondary: const Icon(Icons.chat_bubble_outline,
                                color: Colors.white, size: 22),
                            title: const Text(
                              'Let people message me',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 15.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            subtitle: const Text(
                              'Off: nobody can message you and the Message button is hidden on your profile.',
                              style: TextStyle(
                                color: _grey,
                                fontSize: 12.5,
                                height: 1.3,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  _card(
                    child: Column(
                      children: [
                        _row(
                          leading: const Icon(
                            Icons.visibility_outlined,
                            color: Colors.white,
                            size: 23,
                          ),
                          title: 'Visibility',
                          subtitle:
                              'Control who sees your info & who can message you',
                          trailing: _chevron(),
                          onTap: () async {
                            await Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => const _VisibilityScreen(),
                              ),
                            );
                            _load();
                          },
                        ),
                        const Divider(
                          color: _lineColor,
                          height: 1,
                          indent: 16,
                          endIndent: 16,
                        ),
                        _row(
                          leading: _onlineDot(),
                          title: 'Online stats',
                          subtitleWidget: Text(
                            onlineSub,
                            style: TextStyle(
                              color: _onlineMode == 'online' ? _green : _grey,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          trailing: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: const Color(0xFF123326),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: const Color(0xFF1E513C),
                              ),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.circle,
                                    color: _green, size: 7),
                                SizedBox(width: 5),
                                Text(
                                  'Pro',
                                  style: TextStyle(
                                    color: _green,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          onTap: _pickOnlineMode,
                        ),
                      ],
                    ),
                  ),
                  _card(
                    child: Column(
                      children: [
                        _row(
                          leading: const Icon(
                            Icons.headset_mic_outlined,
                            color: Colors.white,
                            size: 23,
                          ),
                          title: 'Support',
                          trailing: _chevron(),
                          onTap: () => _toast('Support is coming soon'),
                        ),
                        const Divider(
                          color: _lineColor,
                          height: 1,
                          indent: 16,
                          endIndent: 16,
                        ),
                        _row(
                          leading: const Icon(
                            Icons.shield_outlined,
                            color: Colors.white,
                            size: 22,
                          ),
                          title: 'About V',
                          trailing: _chevron(),
                          onTap: () => _toast('V — Social Gaming Platform'),
                        ),
                      ],
                    ),
                  ),
                  _card(
                    child: _row(
                      leading: const Icon(
                        Icons.logout_rounded,
                        color: _red,
                        size: 22,
                      ),
                      title: 'Sign out',
                      onTap: () => _signOut(context),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _onlineChoice(String key, String title, String sub) {
    final active = _onlineMode == key;
    return ListTile(
      dense: true,
      leading: Icon(
        active
            ? Icons.radio_button_checked_rounded
            : Icons.radio_button_off_rounded,
        color: active ? _blue : _grey,
        size: 20,
      ),
      title: Text(
        title,
        style: TextStyle(
          color: active ? Colors.white : const Color(0xFFCCCCCC),
          fontSize: 15,
        ),
      ),
      subtitle: Text(sub, style: const TextStyle(color: _grey, fontSize: 12)),
      onTap: () {
        _setOnlineMode(key);
        Navigator.of(context).pop();
      },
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
            .select(
                'message_privacy, allow_messages, vis_profile_picture, vis_bio, vis_status, vis_links, vis_game_tags')
            .eq('id', me)
            .maybeSingle();
        if (row != null) {
          msg = (row['message_privacy'] ?? msg).toString();
          if (row['allow_messages'] == false && msg == 'public') {
            msg = 'private';
          }
          for (final k in vis.keys) {
            final col = row['vis_$k'];
            if (col != null && col.toString().isNotEmpty) {
              vis[k] = col.toString();
            }
          }
        }
      }
    } catch (_) {
      try {
        final me = _sb.auth.currentUser?.id;
        if (me != null) {
          final row = await _sb
              .from('profiles')
              .select('message_privacy, allow_messages')
              .eq('id', me)
              .maybeSingle();
          if (row != null) {
            msg = (row['message_privacy'] ?? msg).toString();
            if (row['allow_messages'] == false && msg == 'public') {
              msg = 'private';
            }
          }
        }
      } catch (_) {}
    }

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
    setState(() => _vis[key] = value);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('v_vis_$key', value);
    try {
      final me = _sb.auth.currentUser?.id;
      if (me != null) {
        await _sb
            .from('profiles')
            .update({'vis_$key': value}).eq('id', me);
      }
    } catch (_) {}
  }

  Future<void> _saveMsg(String value) async {
    final prev = _msgPrivacy;
    setState(() => _msgPrivacy = value);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('v_msg_privacy', value);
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
        setState(() => _msgPrivacy = prev);
        _toast('Could not save privacy. Try again.');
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
      if (mounted) {
        setState(() => _blocked.removeWhere((x) => x['id'] == p['id']));
      }
    } catch (_) {}
  }

  Widget _sectionLabel(String label) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 14, 4, 8),
      child: Text(
        label,
        style: const TextStyle(
          color: _grey,
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          letterSpacing: 1.0,
        ),
      ),
    );
  }

  Widget _card({required Widget child}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: _cardBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _cardBorder),
      ),
      child: child,
    );
  }

  Widget _visTile(String key, String label, IconData icon) {
    final current = _vis[key] ?? 'everyone';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
      child: Row(
        children: [
          Icon(icon, color: Colors.white70, size: 21),
          const SizedBox(width: 13),
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFF1B2333),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFF2A3447)),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: current,
                isDense: true,
                dropdownColor: const Color(0xFF1A1A1A),
                style: const TextStyle(
                  color: Color(0xFF7AA7FF),
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
                icon: const Padding(
                  padding: EdgeInsets.only(left: 4),
                  child: Icon(
                    Icons.keyboard_arrow_down_rounded,
                    color: Color(0xFF7AA7FF),
                    size: 17,
                  ),
                ),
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
          ),
        ],
      ),
    );
  }

  Widget _msgTile(String key, String label, String sub) {
    final on = _msgPrivacy == key;
    return InkWell(
      onTap: () => _saveMsg(key),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Icon(
                on
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_off_rounded,
                color: on ? _blue : _grey,
                size: 21,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    sub,
                    style: const TextStyle(
                      color: _grey,
                      fontSize: 12.5,
                      height: 1.3,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _divider() => const Divider(
        color: _lineColor,
        height: 1,
        indent: 16,
        endIndent: 16,
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 16, 10),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(Icons.arrow_back_ios_new,
                        color: Colors.white, size: 20),
                  ),
                  const Text(
                    'Visibility',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _loading
                  ? const Center(
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                      children: [
                        _sectionLabel('WHO CAN SEE'),
                        _card(
                          child: Column(
                            children: [
                              _visTile(
                                'profile_picture',
                                'Profile picture',
                                Icons.account_circle_outlined,
                              ),
                              _divider(),
                              _visTile('bio', 'Bio', Icons.notes_rounded),
                              _divider(),
                              _visTile(
                                'status',
                                'Status',
                                Icons.sensors_rounded,
                              ),
                              _divider(),
                              _visTile('links', 'Links', Icons.link_rounded),
                              _divider(),
                              _visTile(
                                'game_tags',
                                'Game tags',
                                Icons.sports_esports_outlined,
                              ),
                            ],
                          ),
                        ),
                        _sectionLabel('MESSAGES'),
                        _card(
                          child: Column(
                            children: [
                              _msgTile(
                                'public',
                                'Public',
                                'Anyone can message you',
                              ),
                              _divider(),
                              _msgTile(
                                'private',
                                'Private',
                                'Only people in existing conversations or who you replied to can chat',
                              ),
                              _divider(),
                              _msgTile(
                                'connected',
                                'Connected',
                                'Only accepted connections can message you',
                              ),
                            ],
                          ),
                        ),
                        _sectionLabel('BLOCKED USERS'),
                        _card(
                          child: _blocked.isEmpty
                              ? const Padding(
                                  padding: EdgeInsets.symmetric(vertical: 22),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(Icons.shield_outlined,
                                          color: _grey, size: 18),
                                      SizedBox(width: 8),
                                      Text(
                                        'No blocked users.',
                                        style: TextStyle(
                                          color: _grey,
                                          fontSize: 14,
                                        ),
                                      ),
                                    ],
                                  ),
                                )
                              : Column(
                                  children: [
                                    for (var i = 0; i < _blocked.length; i++) ...[
                                      if (i > 0) _divider(),
                                      ListTile(
                                        leading: ClipOval(
                                          child: SizedBox(
                                            width: 38,
                                            height: 38,
                                            child: (_blocked[i]['avatar_url'] ??
                                                        '')
                                                    .toString()
                                                    .isEmpty
                                                ? const ColoredBox(
                                                    color: Color(0xFF1C1C1C),
                                                    child: Icon(Icons.person,
                                                        color: _grey, size: 20),
                                                  )
                                                : Image.network(
                                                    _blocked[i]['avatar_url']
                                                        .toString(),
                                                    fit: BoxFit.cover,
                                                  ),
                                          ),
                                        ),
                                        title: Text(
                                          '${_blocked[i]['display_name'] ?? _blocked[i]['username'] ?? 'V user'}',
                                          style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 15),
                                        ),
                                        trailing: TextButton(
                                          onPressed: () =>
                                              _unblock(_blocked[i]),
                                          child: const Text(
                                            'Unblock',
                                            style: TextStyle(color: _blue),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}