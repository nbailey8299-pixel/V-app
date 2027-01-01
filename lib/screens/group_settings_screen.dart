// group_settings_screen.dart
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../offline_cache.dart';
import 'chat_screen.dart' show ChatAvatar;
import 'community_widgets.dart' show commBannerOpacity;

const _grey = Color(0xFF8A8A8A);
const _soft = Color(0xFFD5DAE3);
const _line = Color(0xFF1E1E1E);
const _track = Color(0xFF3A4150);
const _redSoft = Color(0xFFD5DAE3);

Future<bool> _ask(
  BuildContext context, {
  required String title,
  required String body,
  required String action,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (d) => AlertDialog(
      backgroundColor: const Color(0xFF111111),
      title: Text(title, style: const TextStyle(color: Colors.white)),
      content: Text(body, style: const TextStyle(color: _grey, height: 1.35)),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(d).pop(false),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.of(d).pop(true),
          child: Text(action),
        ),
      ],
    ),
  );

  return ok == true;
}

class GroupSettingsScreen extends StatefulWidget {
  const GroupSettingsScreen({super.key, required this.conversationId});

  final String conversationId;

  @override
  State<GroupSettingsScreen> createState() => _GroupSettingsScreenState();
}

class _GroupSettingsScreenState extends State<GroupSettingsScreen> {
  final _sb = Supabase.instance.client;

  Map<String, dynamic>? _state;
  Map<String, dynamic> _conv = {};
  Map<String, dynamic> _groupSettings = {};
  List<Map<String, dynamic>> _members = [];
  List<Map<String, dynamic>> _joinRequests = [];
  bool _loading = true;
  String? _error;
  double _bannerOpacity = 0.6;
  bool _canPin = false;
  bool _canAdd = true;

  bool get _isAdmin {
    final role = _state?['my_role']?.toString();
    return role == 'admin' || role == 'owner';
  }

  bool get _locked => _state?['locked'] == true;
  bool get _isPrivate => _conv['is_private'] == true;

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

  double? _parseOpacity(dynamic raw) {
    if (raw == null) return null;
    if (raw is num) return raw.toDouble().clamp(0.0, 1.0);
    return double.tryParse(raw.toString())?.clamp(0.0, 1.0);
  }

  Future<void> _load() async {
    try {
      final s = await _sb
          .rpc('group_state', params: {'p_cid': widget.conversationId});
      final m = await _sb
          .rpc('group_members', params: {'p_cid': widget.conversationId});

      Map<String, dynamic> conv = {};
      try {
        final c = await _sb
            .from('conversations')
            .select(
                'is_private, description, name, banner_url, banner_opacity, locked')
            .eq('id', widget.conversationId)
            .maybeSingle();
        if (c != null) conv = Map<String, dynamic>.from(c);
      } catch (_) {
        try {
          final c = await _sb
              .from('conversations')
              .select('is_private, description, name, banner_url')
              .eq('id', widget.conversationId)
              .maybeSingle();
          if (c != null) conv = Map<String, dynamic>.from(c);
        } catch (_) {}
      }

      Map<String, dynamic> gs = {};
      try {
        final st = await _sb
            .rpc('group_get_settings', params: {'p_cid': widget.conversationId});
        if (st is List && st.isNotEmpty) {
          gs = Map<String, dynamic>.from(st.first as Map);
        }
      } catch (_) {}

      List<Map<String, dynamic>> reqs = [];
      try {
        final rows = await _sb
            .from('group_join_requests')
            .select(
                'id, user_id, created_at, profiles!user_id(username, display_name, avatar_url)')
            .eq('conversation_id', widget.conversationId)
            .eq('status', 'pending')
            .order('created_at', ascending: false);
        reqs = [for (final r in rows) Map<String, dynamic>.from(r as Map)];
      } catch (_) {}

      final stateList = s as List;
      if (!mounted) return;

      final stateMap = stateList.isEmpty
          ? null
          : Map<String, dynamic>.from(stateList.first as Map);

      final initialOpacity = _parseOpacity(gs['banner_opacity']) ??
          _parseOpacity(conv['banner_opacity']) ??
          _parseOpacity(stateMap?['banner_opacity']) ??
          0.6;

      setState(() {
        _state = stateMap;
        _conv = conv;
        _groupSettings = gs;
        _bannerOpacity = initialOpacity;
        _canPin = gs['members_can_pin'] == true;
        _canAdd = gs['members_can_add'] != false;
        _members = [
          for (final r in (m as List)) Map<String, dynamic>.from(r as Map),
        ];
        _joinRequests = reqs;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  Future<bool> _call(String fn, Map<String, dynamic> params) async {
    try {
      await _sb.rpc(fn, params: params);
      await _load();
      return true;
    } on PostgrestException catch (e) {
      _toast(e.message);
    } catch (_) {
      _toast('Something went wrong. Try again.');
    }
    return false;
  }

  Future<void> _setPrivate(bool v) async {
    setState(() => _conv['is_private'] = v);
    try {
      await _sb.rpc('group_set_private', params: {
        'p_cid': widget.conversationId,
        'p_private': v,
      });
    } catch (_) {
      if (mounted) setState(() => _conv['is_private'] = !v);
      _toast('Could not update.');
    }
  }

  Future<void> _setCanPin(bool v) async {
    setState(() => _canPin = v);
    try {
      await _sb.rpc('group_set_settings', params: {
        'p_cid': widget.conversationId,
        'p_bio': (_groupSettings['bio'] ?? '').toString(),
        'p_can_pin': v,
        'p_can_add': _canAdd,
      });
      _groupSettings['members_can_pin'] = v;
    } catch (_) {
      if (mounted) setState(() => _canPin = !v);
      _toast('Could not update.');
    }
  }

  Future<void> _setCanAdd(bool v) async {
    setState(() => _canAdd = v);
    try {
      await _sb.rpc('group_set_settings', params: {
        'p_cid': widget.conversationId,
        'p_bio': (_groupSettings['bio'] ?? '').toString(),
        'p_can_pin': _canPin,
        'p_can_add': v,
      });
      _groupSettings['members_can_add'] = v;
    } catch (_) {
      if (mounted) setState(() => _canAdd = !v);
      _toast('Could not update.');
    }
  }

  Future<void> _saveBannerOpacity(double v) async {
    final clamped = v.clamp(0.0, 1.0);
    setState(() => _bannerOpacity = clamped);
    commBannerOpacity.value = clamped;

    try {
      await _sb.rpc('group_set_banner_opacity', params: {
        'p_cid': widget.conversationId,
        'p_opacity': clamped,
      });
      _conv['banner_opacity'] = clamped;
      _groupSettings['banner_opacity'] = clamped;

      try {
        final cached = await OfflineCache.loadList('comms_groups');
        if (cached.isNotEmpty) {
          var changed = false;
          for (final g in cached) {
            if (g['conversation_id']?.toString() == widget.conversationId) {
              g['banner_opacity'] = clamped;
              changed = true;
            }
          }
          if (changed) await OfflineCache.save('comms_groups', cached);
        }
      } catch (_) {}
    } on PostgrestException catch (e) {
      _toast(e.message);
    } catch (_) {
      _toast('Could not save banner opacity.');
    }
  }

  Future<void> _approveRequest(Map<String, dynamic> r) async {
    try {
      await _sb.rpc('approve_group_request', params: {'p_req_id': r['id']});
      await _load();
      _toast('Approved');
    } catch (_) {
      _toast('Could not approve.');
    }
  }

  Future<void> _rejectRequest(Map<String, dynamic> r) async {
    try {
      await _sb.rpc('reject_group_request', params: {'p_req_id': r['id']});
      await _load();
      _toast('Rejected');
    } catch (_) {
      _toast('Could not reject.');
    }
  }

  Future<void> _passOwnership() async {
    final me = _sb.auth.currentUser?.id;
    final others = _members
        .where((m) =>
            m['user_id']?.toString() != me &&
            m['role']?.toString() != 'owner')
        .toList();

    if (others.isEmpty) {
      _toast('There is no one to pass ownership to yet');
      return;
    }

    final picked = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      backgroundColor: const Color(0xFF111111),
      isScrollControlled: true,
      builder: (sheet) => SizedBox(
        height: MediaQuery.of(context).size.height * 0.6,
        child: Column(
          children: [
            const SizedBox(height: 16),
            const Text(
              'Pass ownership to',
              style: TextStyle(
                color: Colors.white,
                fontSize: 17,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: ListView.builder(
                itemCount: others.length,
                itemBuilder: (context, i) {
                  final p = others[i];
                  final name =
                      (p['display_name'] ?? p['username'] ?? 'V user')
                          .toString();

                  return ListTile(
                    leading: ChatAvatar(
                      url: p['avatar_url']?.toString(),
                      size: 44,
                    ),
                    title: Text(
                      name,
                      style: const TextStyle(color: Colors.white),
                    ),
                    subtitle: Text(
                      '@${p['username'] ?? ''}',
                      style: const TextStyle(color: _grey),
                    ),
                    onTap: () => Navigator.of(sheet).pop(p),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );

    if (picked == null || !mounted) return;

    final name =
        (picked['display_name'] ?? picked['username'] ?? 'V user').toString();

    final ok = await _ask(
      context,
      title: 'Pass ownership to $name?',
      body: '$name becomes the owner and you become an admin. '
          'You cannot undo this yourself.',
      action: 'Pass ownership',
    );
    if (!ok) return;

    if (await _call('group_pass_admin', {
      'p_cid': widget.conversationId,
      'p_user': picked['user_id'],
    })) {
      _toast('$name is now the owner');
    }
  }

  Future<void> _deleteAll() async {
    final ok = await _ask(
      context,
      title: 'Delete all messages?',
      body: 'Every message in this group is removed for everyone. '
          'This cannot be undone.',
      action: 'Delete all',
    );
    if (!ok) return;

    if (await _call('group_delete_all_messages', {
      'p_cid': widget.conversationId,
    })) {
      _toast('All messages deleted');
    }
  }

  Widget _sectionLabel(String label) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
      child: Text(
        label,
        style: const TextStyle(
          color: _grey,
          fontSize: 11.5,
          letterSpacing: 0.9,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _card(List<Widget> children) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 14),
      decoration: BoxDecoration(
        color: const Color(0xFF111216),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _line),
      ),
      child: Column(children: children),
    );
  }

  Widget _tile(
    IconData icon,
    String title,
    String sub,
    VoidCallback onTap, {
    Color color = Colors.white,
  }) {
    return ListTile(
      onTap: onTap,
      leading: Icon(icon, color: color, size: 23),
      title: Text(title, style: TextStyle(color: color, fontSize: 15)),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 2),
        child: Text(
          sub,
          style: const TextStyle(color: _grey, fontSize: 12, height: 1.3),
        ),
      ),
      trailing: const Icon(Icons.chevron_right_rounded, color: _grey),
    );
  }

  Widget _requestRow(Map<String, dynamic> r) {
    final p = r['profiles'] as Map?;
    final name =
        (p?['display_name'] ?? p?['username'] ?? 'V user').toString();
    return ListTile(
      leading: ChatAvatar(url: p?['avatar_url']?.toString(), size: 40),
      title: Text(
        name,
        style: const TextStyle(
            color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600),
      ),
      subtitle: const Text(
        'wants to join',
        style: TextStyle(color: _grey, fontSize: 12),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            icon: const Icon(Icons.check_circle_outline, color: Colors.white),
            onPressed: () => _approveRequest(r),
          ),
          IconButton(
            icon: const Icon(Icons.cancel_outlined, color: _grey),
            onPressed: () => _rejectRequest(r),
          ),
        ],
      ),
    );
  }

  Widget _bannerOpacityCard() {
    return _card([
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Banner opacity',
                    style: TextStyle(color: Colors.white, fontSize: 15),
                  ),
                ),
                Text(
                  '${(_bannerOpacity * 100).round()}%',
                  style: const TextStyle(color: _soft, fontSize: 12.5),
                ),
              ],
            ),
            const SizedBox(height: 2),
            const Text(
              'Controls how strongly the group banner shows in Comms.',
              style: TextStyle(color: _grey, fontSize: 12, height: 1.3),
            ),
            Slider(
              value: _bannerOpacity.clamp(0.0, 1.0),
              min: 0,
              max: 1,
              divisions: 10,
              activeColor: Colors.white,
              inactiveColor: const Color(0xFF2A2F3A),
              onChanged: (v) {
                setState(() => _bannerOpacity = v);
                commBannerOpacity.value = v;
              },
              onChangeEnd: _saveBannerOpacity,
            ),
          ],
        ),
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        elevation: 0,
        scrolledUnderElevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text(
          'Settings',
          style: TextStyle(color: Colors.white, fontSize: 17),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: _line),
        ),
      ),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            )
          : _error != null
              ? Padding(
                  padding: const EdgeInsets.all(32),
                  child: Center(
                    child: Text(
                      'Could not load settings.\n\n$_error',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: _grey, fontSize: 12),
                    ),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.only(top: 8, bottom: 24),
                  children: [
                    if (_isAdmin) ...[
                      _sectionLabel('ACCESS'),
                      _card([
                        SwitchListTile(
                          value: _locked,
                          activeColor: Colors.white,
                          activeTrackColor: _track,
                          inactiveTrackColor: const Color(0xFF2A2A2A),
                          title: const Text(
                            'Lock group',
                            style: TextStyle(color: Colors.white, fontSize: 15),
                          ),
                          subtitle: const Padding(
                            padding: EdgeInsets.only(top: 3),
                            child: Text(
                              'Only admins and the members you allow can '
                              'send messages. Everyone else can read.',
                              style: TextStyle(
                                color: _grey,
                                fontSize: 12,
                                height: 1.3,
                              ),
                            ),
                          ),
                          onChanged: (v) => _call('group_set_locked', {
                            'p_cid': widget.conversationId,
                            'p_locked': v,
                          }),
                        ),
                        const Divider(color: _line, height: 1),
                        SwitchListTile(
                          value: _isPrivate,
                          activeColor: Colors.white,
                          activeTrackColor: _track,
                          inactiveTrackColor: const Color(0xFF2A2A2A),
                          title: const Text(
                            'Private group',
                            style: TextStyle(color: Colors.white, fontSize: 15),
                          ),
                          subtitle: const Padding(
                            padding: EdgeInsets.only(top: 3),
                            child: Text(
                              'People must request to join before they can enter.',
                              style: TextStyle(
                                color: _grey,
                                fontSize: 12,
                                height: 1.3,
                              ),
                            ),
                          ),
                          onChanged: _setPrivate,
                        ),
                      ]),
                      _sectionLabel('PERMISSIONS'),
                      _card([
                        SwitchListTile(
                          value: _canAdd,
                          activeColor: Colors.white,
                          activeTrackColor: _track,
                          inactiveTrackColor: const Color(0xFF2A2A2A),
                          title: const Text(
                            'Members can add members',
                            style: TextStyle(color: Colors.white, fontSize: 15),
                          ),
                          subtitle: const Padding(
                            padding: EdgeInsets.only(top: 3),
                            child: Text(
                              'Turn off so only admins can add people.',
                              style: TextStyle(
                                color: _grey,
                                fontSize: 12,
                                height: 1.3,
                              ),
                            ),
                          ),
                          onChanged: _setCanAdd,
                        ),
                        const Divider(color: _line, height: 1),
                        SwitchListTile(
                          value: _canPin,
                          activeColor: Colors.white,
                          activeTrackColor: _track,
                          inactiveTrackColor: const Color(0xFF2A2A2A),
                          title: const Text(
                            'Members can pin messages',
                            style: TextStyle(color: Colors.white, fontSize: 15),
                          ),
                          subtitle: const Padding(
                            padding: EdgeInsets.only(top: 3),
                            child: Text(
                              'Turn off so only admins can pin.',
                              style: TextStyle(
                                color: _grey,
                                fontSize: 12,
                                height: 1.3,
                              ),
                            ),
                          ),
                          onChanged: _setCanPin,
                        ),
                      ]),
                      _sectionLabel('APPEARANCE'),
                      _bannerOpacityCard(),
                      if (_joinRequests.isNotEmpty) ...[
                        _sectionLabel('JOIN REQUESTS'),
                        _card([
                          for (final r in _joinRequests) _requestRow(r),
                          const SizedBox(height: 6),
                        ]),
                      ],
                      _sectionLabel('GROUP MANAGEMENT'),
                      _card([
                        _tile(
                          Icons.swap_horiz_rounded,
                          'Pass ownership',
                          'Hand ownership of this group to another member',
                          _passOwnership,
                        ),
                      ]),
                      _card([
                        _tile(
                          Icons.delete_sweep_outlined,
                          'Delete all messages',
                          'Clear the whole chat for everyone',
                          _deleteAll,
                          color: _redSoft,
                        ),
                      ]),
                    ] else ...[
                      _sectionLabel('GROUP STATUS'),
                      _card([
                        ListTile(
                          leading: Icon(
                            _locked
                                ? Icons.lock_outline_rounded
                                : Icons.lock_open_rounded,
                            color: Colors.white,
                            size: 23,
                          ),
                          title: Text(
                            _locked ? 'Group is locked' : 'Group is open',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 15,
                            ),
                          ),
                          subtitle: Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              _locked
                                  ? 'Only admins and chosen members can send '
                                      'messages.'
                                  : 'Everyone in the group can send messages.',
                              style: const TextStyle(
                                color: _grey,
                                fontSize: 12,
                                height: 1.3,
                              ),
                            ),
                          ),
                        ),
                      ]),
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 20),
                        child: Text(
                          'Only admins can change the settings of this group.',
                          style: TextStyle(color: _grey, fontSize: 12.5),
                        ),
                      ),
                    ],
                  ],
                ),
    );
  }
}