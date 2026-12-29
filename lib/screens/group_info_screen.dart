import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'chat_screen.dart' show ChatAvatar;
import 'home_widgets.dart' show vToast;
import 'profile_screen.dart';
import 'verified_badge.dart';

const _grey = Color(0xFF8A8A8A);
const _line = Color(0xFF1E1E1E);

class GroupInfoScreen extends StatefulWidget {
  const GroupInfoScreen({super.key, required this.conversationId});
  final String conversationId;

  @override
  State<GroupInfoScreen> createState() => _GroupInfoScreenState();
}

class _GroupInfoScreenState extends State<GroupInfoScreen> {
  final _sb = Supabase.instance.client;

  Map<String, dynamic>? _conv;
  List<Map<String, dynamic>> _members = [];
  bool _loading = true;

  String get _me => _sb.auth.currentUser?.id ?? '';
  bool get _isOwner => _conv?['owner_id']?.toString() == _me;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    // 1) Conversation row — star select so a missing column can't kill it.
    Map<String, dynamic>? c;
    try {
      final r = await _sb
          .from('conversations')
          .select()
          .eq('id', widget.conversationId)
          .maybeSingle();
      if (r != null) c = Map<String, dynamic>.from(r);
    } catch (_) {}

    // 2) Members via RPC.
    List<Map<String, dynamic>> list = [];
    try {
      final m = await _sb.rpc('group_members',
          params: {'p_cid': widget.conversationId});
      if (m is List) {
        list = [for (final x in m) Map<String, dynamic>.from(x as Map)];
      }
    } catch (_) {}

    // 3) Fallback if RPC returned nothing.
    if (list.isEmpty) {
      try {
        final cm = await _sb
            .from('conversation_members')
            .select('user_id, role')
            .eq('conversation_id', widget.conversationId);
        list = [
          for (final r in cm)
            {
              'user_id': r['user_id'],
              'role': r['role'] ?? 'member',
            }
        ];
      } catch (_) {}
    }

    // 4) Profiles.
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
      for (final m in list)
        {
          ...m,
          ...?profs[m['user_id'].toString()],
        }
    ];

    if (!mounted) return;
    setState(() {
      _conv = c;
      _members = merged;
      _loading = false;
    });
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
    final name = (_conv?['name'] ?? 'this group').toString();
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        backgroundColor: const Color(0xFF111111),
        title: const Text('Delete group?',
            style: TextStyle(color: Colors.white)),
        content: Text(
          'This deletes "$name" and all messages for everyone.',
          style: const TextStyle(color: _grey),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(d).pop(false),
            child: const Text('Cancel', style: TextStyle(color: Colors.white)),
          ),
          TextButton(
            onPressed: () => Navigator.of(d).pop(true),
            child: const Text('Delete',
                style: TextStyle(color: Color(0xFFFF6B6B))),
          ),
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
    final isOwnerTarget = _conv?['owner_id']?.toString() == uid;
    final isAdmin = m['role'] == 'admin';
    final canManage = _isOwner && !isOwnerTarget;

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
            if (canManage)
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
                leading: const Icon(Icons.person_remove_outlined,
                    color: Color(0xFFE5484D)),
                title: const Text('Remove from group',
                    style: TextStyle(color: Color(0xFFE5484D))),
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

  @override
  Widget build(BuildContext context) {
    final c = _conv ?? const {};
    final name = (c['name'] ?? 'Group').toString();
    final desc = (c['description'] ?? '').toString().trim();
    final banner = (c['banner_url'] ?? '').toString();
    final avatar = (c['avatar_url'] ?? '').toString();

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        elevation: 0,
        scrolledUnderElevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text('Group info',
            style: TextStyle(color: Colors.white, fontSize: 17)),
        actions: [
          IconButton(
            onPressed: () => vToast(context, 'Link copied'),
            icon: const Icon(Icons.link_rounded, color: Colors.white),
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert, color: Colors.white),
            color: const Color(0xFF14151A),
            onSelected: (v) {
              if (v == 'refresh') _load();
              if (v == 'delete') _deleteGroup();
            },
            itemBuilder: (_) => [
              const PopupMenuItem(
                value: 'refresh',
                child: Text('Refresh', style: TextStyle(color: Colors.white)),
              ),
              if (_isOwner)
                const PopupMenuItem(
                  value: 'delete',
                  child: Text('Delete group',
                      style: TextStyle(color: Color(0xFFFF6B6B))),
                ),
            ],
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
                      height: 160,
                      width: double.infinity,
                      fit: BoxFit.cover)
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
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 20,
                              fontWeight: FontWeight.w700)),
                      const SizedBox(height: 4),
                      Text('${_members.length} members',
                          style: const TextStyle(
                              color: _grey, fontSize: 13)),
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
                Padding(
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
                      m['user_id'].toString() == c['owner_id']?.toString()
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