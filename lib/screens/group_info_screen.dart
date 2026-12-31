import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../v_links.dart';
import 'chat_screen.dart' show ChatAvatar;
import 'group_edit_screen.dart';
import 'group_settings_screen.dart';
import 'home_widgets.dart' show vToast;
import 'profile_screen.dart';
import 'verified_badge.dart';

const _grey = Color(0xFF8A8A8A);
const _line = Color(0xFF1E1E1E);
const _menuBg = Color(0xFF1B1B1E);
const _menuBorder = Color(0xFF2E2E33);
const _danger = Color(0xFFE5484D);

class GroupInfoScreen extends StatefulWidget {
  const GroupInfoScreen({super.key, required this.conversationId});
  final String conversationId;

  @override
  State<GroupInfoScreen> createState() => _GroupInfoScreenState();
}

class _GroupInfoScreenState extends State<GroupInfoScreen> {
  final _sb = Supabase.instance.client;

  Map<String, dynamic>? _conv;
  Map<String, dynamic>? _state;
  List<Map<String, dynamic>> _members = [];
  bool _loading = true;

  String get _me => _sb.auth.currentUser?.id ?? '';

  String? get _ownerId {
    final fromConv =
        _conv?['owner_id']?.toString() ?? _state?['owner_id']?.toString();
    if (fromConv != null && fromConv.isNotEmpty) return fromConv;
    for (final m in _members) {
      if (m['role']?.toString() == 'owner') {
        return m['user_id']?.toString();
      }
    }
    return null;
  }

  String get _myRole {
    final r = _state?['my_role']?.toString();
    if (r != null && r.isNotEmpty) return r;
    final mine =
        _members.where((m) => m['user_id']?.toString() == _me).toList();
    if (mine.isNotEmpty) return (mine.first['role'] ?? 'member').toString();
    return 'member';
  }

  bool get _isOwner => _ownerId == _me || _myRole == 'owner';
  bool get _canManage => _isOwner || _myRole == 'admin';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    Map<String, dynamic>? state;
    try {
      final r = await _sb.rpc('group_state',
          params: {'p_cid': widget.conversationId});
      if (r is List && r.isNotEmpty) {
        state = Map<String, dynamic>.from(r.first as Map);
      }
    } catch (_) {}

    Map<String, dynamic>? c;
    try {
      final r = await _sb
          .from('conversations')
          .select()
          .eq('id', widget.conversationId)
          .maybeSingle();
      if (r != null) c = Map<String, dynamic>.from(r);
    } catch (_) {}

    List<Map<String, dynamic>> list = [];
    try {
      final m = await _sb.rpc('group_members',
          params: {'p_cid': widget.conversationId});
      if (m is List) {
        list = [for (final x in m) Map<String, dynamic>.from(x as Map)];
      }
    } catch (_) {}

    if (list.isEmpty) {
      try {
        final cm = await _sb
            .from('conversation_members')
            .select('user_id, role')
            .eq('conversation_id', widget.conversationId);
        list = [
          for (final r in cm)
            {'user_id': r['user_id'], 'role': r['role'] ?? 'member'}
        ];
      } catch (_) {}
    }

    final ids = [
      for (final x in list)
        if (x['user_id'] != null) x['user_id'].toString(),
    ];
    Map<String, Map<String, dynamic>> profs = {};
    if (ids.isNotEmpty) {
      try {
        final pr = await _sb
            .from('profiles')
            .select(
                'id, username, display_name, avatar_url, is_verified, account_type, paid_verified_until')
            .inFilter('id', ids);
        profs = {
          for (final p in pr)
            p['id'].toString(): Map<String, dynamic>.from(p as Map),
        };
      } catch (_) {}
    }

    final merged = [
      for (final m in list) {...m, ...?profs[m['user_id'].toString()]}
    ];

    if (!mounted) return;
    setState(() {
      _state = state;
      _conv = c;
      _members = merged;
      _loading = false;
    });
  }

  Future<void> _copyLink() async {
    await Clipboard.setData(
        ClipboardData(text: vGroupLink(widget.conversationId)));
    if (mounted) vToast(context, 'Group link copied');
  }

  Future<void> _openEdit() async {
    final c = _conv ?? const {};
    final s = _state ?? const {};
    final name = (s['name'] ?? c['name'] ?? 'Group').toString();
    final avatar = (s['avatar_url'] ?? c['avatar_url'])?.toString();
    final banner = c['banner_url']?.toString();

    final ok = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => GroupEditScreen(
          conversationId: widget.conversationId,
          name: name,
          avatarUrl: avatar,
          bannerUrl: banner,
        ),
      ),
    );
    if (ok == true && mounted) {
      vToast(context, 'Group updated');
      await _load();
    }
  }

  Future<void> _openSettings() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            GroupSettingsScreen(conversationId: widget.conversationId),
      ),
    );
    if (mounted) await _load();
  }

  Future<void> _openAddMembers() async {
    final me = _me;
    List<Map<String, dynamic>> people = [];
    try {
      final conns = await _sb
          .from('connections')
          .select('requester, addressee')
          .eq('status', 'accepted')
          .or('requester.eq.$me,addressee.eq.$me');
      final existing = {for (final m in _members) m['user_id'].toString()};
      final ids = [
        for (final c in conns)
          if (!existing.contains(
              (c['requester'] == me ? c['addressee'] : c['requester'])
                  .toString()))
            (c['requester'] == me ? c['addressee'] : c['requester'])
                .toString(),
      ];
      if (ids.isNotEmpty) {
        final pr = await _sb
            .from('profiles')
            .select('id, username, display_name, avatar_url')
            .inFilter('id', ids);
        people = [for (final p in pr) Map<String, dynamic>.from(p as Map)];
      }
    } catch (_) {}

    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF14151A),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Add members',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w700)),
            ),
            if (people.isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Text('No connections to add',
                    style: TextStyle(color: _grey)),
              )
            else
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: people.length,
                  itemBuilder: (_, i) {
                    final p = people[i];
                    final uid = p['id'].toString();
                    final name =
                        (p['display_name'] ?? p['username'] ?? 'User')
                            .toString();
                    return ListTile(
                      leading: ChatAvatar(
                          url: p['avatar_url']?.toString(), size: 40),
                      title: Text(name,
                          style: const TextStyle(color: Colors.white)),
                      trailing: TextButton(
                        child: const Text('Add'),
                        onPressed: () async {
                          Navigator.pop(sheet);
                          await _addMember(uid);
                        },
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _addMember(String uid) async {
    try {
      try {
        await _sb.rpc('group_add_member', params: {
          'p_cid': widget.conversationId,
          'p_user': uid,
        });
      } catch (_) {
        await _sb.from('conversation_members').insert({
          'conversation_id': widget.conversationId,
          'user_id': uid,
          'role': 'member',
        });
      }
      if (mounted) vToast(context, 'Member added');
      await _load();
    } catch (_) {
      if (mounted) vToast(context, 'Could not add member.');
    }
  }

  Future<void> _makeAdmin(Map<String, dynamic> m, bool make) async {
    final uid = m['user_id'].toString();
    try {
      await _sb.rpc('group_set_role', params: {
        'p_cid': widget.conversationId,
        'p_user': uid,
        'p_role': make ? 'admin' : 'member',
      });
      vToast(context, make ? 'Made admin' : 'Removed admin');
      _load();
    } catch (e) {
      vToast(context, e.toString());
    }
  }

  Future<void> _removeMember(Map<String, dynamic> m) async {
    try {
      await _sb.rpc('group_remove_member', params: {
        'p_cid': widget.conversationId,
        'p_user': m['user_id'],
      });
      vToast(context, 'Removed from group');
      _load();
    } catch (e) {
      vToast(context, e.toString());
    }
  }

  Future<void> _deleteGroup() async {
    final name =
        (_state?['name'] ?? _conv?['name'] ?? 'this group').toString();
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        backgroundColor: const Color(0xFF111111),
        title:
            const Text('Delete group?', style: TextStyle(color: Colors.white)),
        content: Text('This deletes "$name" and all messages for everyone.',
            style: const TextStyle(color: _grey)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(d, false),
              child:
                  const Text('Cancel', style: TextStyle(color: Colors.white))),
          TextButton(
              onPressed: () => Navigator.pop(d, true),
              child: const Text('Delete', style: TextStyle(color: _danger))),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _sb.rpc('leave_group_or_delete', params: {
        'p_cid': widget.conversationId,
        'p_delete': true,
      });
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      vToast(context, 'Could not delete group.');
    }
  }

  Future<void> _memberMenu(Map<String, dynamic> m) async {
    final uid = m['user_id'].toString();
    final isOwnerTarget = uid == _ownerId || m['role'] == 'owner';
    final isAdmin = m['role'] == 'admin';
    final canManage = _canManage && !isOwnerTarget;

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF14151A),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.person_outline, color: Colors.white),
              title: const Text('View profile',
                  style: TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.pop(sheet);
                Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => ProfileScreen(userId: uid),
                ));
              },
            ),
            if (_isOwner && !isOwnerTarget)
              ListTile(
                leading: Icon(
                    isAdmin ? Icons.remove_moderator : Icons.add_moderator,
                    color: Colors.white),
                title: Text(isAdmin ? 'Remove admin' : 'Make admin',
                    style: const TextStyle(color: Colors.white)),
                onTap: () {
                  Navigator.pop(sheet);
                  _makeAdmin(m, !isAdmin);
                },
              ),
            if (canManage)
              ListTile(
                leading: const Icon(Icons.person_remove_outlined, color: _danger),
                title: const Text('Remove from group',
                    style: TextStyle(color: _danger)),
                onTap: () {
                  Navigator.pop(sheet);
                  _removeMember(m);
                },
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  PopupMenuItem<String> _menuItem({
    required String value,
    required IconData icon,
    required String label,
    Color color = Colors.white,
  }) {
    return PopupMenuItem<String>(
      value: value,
      height: 46,
      child: Row(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 12),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 14.5,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = _conv ?? const {};
    final s = _state ?? const {};
    final rawName = (s['name'] ?? c['name'] ?? 'Group').toString().trim();
    final name = rawName.isEmpty ? 'Group' : rawName;
    final desc = (s['description'] ?? s['bio'] ?? c['description'] ?? '')
        .toString()
        .trim();
    final banner = (c['banner_url'] ?? '').toString();
    final avatar = (s['avatar_url'] ?? c['avatar_url'] ?? '').toString();

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text('Group info',
            style: TextStyle(color: Colors.white, fontSize: 17)),
        actions: [
          IconButton(
            onPressed: _copyLink,
            icon: const Icon(Icons.link_rounded, color: Colors.white),
          ),
          Theme(
            data: Theme.of(context).copyWith(
              dividerTheme: const DividerThemeData(
                color: _menuBorder,
                thickness: 1,
                space: 1,
              ),
            ),
            child: PopupMenuButton<String>(
              icon: const Icon(Icons.more_vert, color: Colors.white, size: 21),
              color: _menuBg,
              surfaceTintColor: Colors.transparent,
              elevation: 12,
              offset: const Offset(0, 44),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: const BorderSide(color: _menuBorder),
              ),
              onSelected: (v) {
                if (v == 'info') _load();
                if (v == 'edit') _openEdit();
                if (v == 'settings') _openSettings();
                if (v == 'delete') _deleteGroup();
              },
              itemBuilder: (_) => [
                _menuItem(
                  value: 'info',
                  icon: Icons.info_outline_rounded,
                  label: 'Group info',
                ),
                if (_canManage)
                  _menuItem(
                    value: 'edit',
                    icon: Icons.edit_outlined,
                    label: 'Edit group',
                  ),
                _menuItem(
                  value: 'settings',
                  icon: Icons.settings_outlined,
                  label: 'Settings',
                ),
                if (_canManage) const PopupMenuDivider(height: 1),
                if (_canManage)
                  _menuItem(
                    value: 'delete',
                    icon: Icons.delete_outline_rounded,
                    label: 'Delete group',
                    color: _danger,
                  ),
              ],
            ),
          ),
        ],
      ),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(
                  strokeWidth: 2, color: Colors.white))
          : ListView(
              padding: const EdgeInsets.only(bottom: 30),
              children: [
                if (banner.isNotEmpty)
                  Image.network(banner,
                      height: 160, width: double.infinity, fit: BoxFit.cover)
                else
                  Container(height: 160, color: const Color(0xFF111111)),
                Transform.translate(
                  offset: const Offset(0, -44),
                  child: Column(
                    children: [
                      ClipOval(
                        child: SizedBox(
                          width: 88,
                          height: 88,
                          child: avatar.isEmpty
                              ? Container(
                                  color: const Color(0xFF1C1C1C),
                                  child: const Icon(Icons.groups_rounded,
                                      color: _grey, size: 40),
                                )
                              : Image.network(avatar, fit: BoxFit.cover),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(name,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 20,
                              fontWeight: FontWeight.w700)),
                      const SizedBox(height: 4),
                      Text('${_members.length} members',
                          style: const TextStyle(color: _grey, fontSize: 13)),
                      if (desc.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 24),
                          child: Text(desc,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                  color: Colors.white70, fontSize: 13.5)),
                        ),
                      ],
                    ],
                  ),
                ),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _openAddMembers,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Container(
                      height: 46,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: const Color(0xFF14161C),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: _line),
                      ),
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.person_add_alt_1_rounded,
                              color: Colors.white, size: 18),
                          SizedBox(width: 8),
                          Text('Add members',
                              style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w600)),
                        ],
                      ),
                    ),
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 18, 16, 8),
                  child: Text('MEMBERS',
                      style: TextStyle(
                          color: _grey,
                          fontSize: 11.5,
                          letterSpacing: 1.0)),
                ),
                for (final m in _members)
                  ListTile(
                    onTap: () => _memberMenu(m),
                    leading: ChatAvatar(
                        url: m['avatar_url']?.toString(), size: 44),
                    title: Row(
                      children: [
                        Flexible(
                          child: Text(
                            '${(m['display_name'] ?? m['username'] ?? 'Member')}${m['user_id'].toString() == _me ? ' (You)' : ''}',
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 15,
                                fontWeight: FontWeight.w600),
                          ),
                        ),
                        if (verifiedBadgeFor(m, size: 14) != null) ...[
                          const SizedBox(width: 4),
                          verifiedBadgeFor(m, size: 14)!,
                        ],
                      ],
                    ),
                    subtitle: Text(
                      m['user_id'].toString() == _ownerId
                          ? 'Owner'
                          : (m['role'] == 'admin' ? 'Admin' : 'Member'),
                      style: const TextStyle(color: _grey, fontSize: 12),
                    ),
                    trailing: IconButton(
                      onPressed: () => _memberMenu(m),
                      icon: const Icon(Icons.more_vert,
                          color: Colors.white70, size: 19),
                    ),
                  ),
              ],
            ),
    );
  }
}
