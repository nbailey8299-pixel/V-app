import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../offline_cache.dart';
import '../v_media_fast.dart';
import 'chat_screen.dart';
import 'community_tab.dart';
import 'group_chat_screen.dart';

const _grey = Color(0xFF8A8A8A);
const _dark = Color(0xFF111111);
const _line = Color(0xFF1E1E1E);
const _ringCyan = Color(0xFF3FC1E8);
const _ringViolet = Color(0xFF8E6BE8);

class CommsScreen extends StatefulWidget {
  const CommsScreen({super.key});

  @override
  State<CommsScreen> createState() => _CommsScreenState();
}

class _CommsScreenState extends State<CommsScreen> {
  final _sb = Supabase.instance.client;
  static const _tabs = ['Chat', 'Group', 'Community', 'Huddle'];
  int _tab = 0;
  late Future<List<Map<String, dynamic>>> _chats = _loadChats();
  late Future<List<Map<String, dynamic>>> _groups = _loadGroups();

  String get _me => _sb.auth.currentUser?.id ?? '';

  List<Map<String, dynamic>>? _cachedChats;
  List<Map<String, dynamic>>? _cachedGroups;
  bool _offline = false;
  bool _groupsOffline = false;
  Set<String> _groupMuted = {};

  @override
  void initState() {
    super.initState();
    unawaited(_warmOffline());
    _loadGroupMutes();
    initCommBannerOpacity();
  }

  Future<void> _loadGroupMutes() async {
    try {
      final rows = await _sb
          .from('chat_mutes')
          .select('conversation_id')
          .eq('user_id', _me);
      final set = {for (final r in rows) r['conversation_id'].toString()};
      if (mounted) setState(() => _groupMuted = set);
    } catch (_) {}
  }

  Future<void> _toggleGroupMute(String cid) async {
    final muted = _groupMuted.contains(cid);
    try {
      await _sb.rpc('mute_chat', params: {'p_cid': cid, 'p_muted': !muted});
      if (!mounted) return;
      setState(() {
        if (muted) {
          _groupMuted.remove(cid);
        } else {
          _groupMuted.add(cid);
        }
      });
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Could not update mute'),
          backgroundColor: Color(0xFF1A1A1A),
          duration: Duration(seconds: 2),
        ));
      }
    }
  }

  Future<void> _warmOffline() async {
    try {
      await _fetchChatsNetwork();
    } catch (_) {}
    try {
      await _fetchGroupsNetwork();
    } catch (_) {}
    try {
      await _prefetchCommunities();
    } catch (_) {}
  }

  Future<void> _prefetchCommunities() async {
    final uid = _sb.auth.currentUser?.id;
    if (uid == null) return;
    final mem = await _sb
        .from('community_members')
        .select('community_id, muted, role')
        .eq('user_id', uid)
        .eq('status', 'active');
    final ids = <String>{};
    final muted = <String, bool>{};
    final roles = <String, String>{};
    for (final r in mem) {
      final id = r['community_id'].toString();
      ids.add(id);
      muted[id] = r['muted'] == true;
      roles[id] = r['role'].toString();
    }
    final all = await _sb
        .from('community_overview')
        .select()
        .order('is_verified', ascending: false)
        .order('member_count', ascending: false)
        .limit(120);
    final allList = [for (final r in all) Map<String, dynamic>.from(r as Map)];
    final mine =
        allList.where((c) => ids.contains(c['id'].toString())).toList();
    final discover =
        allList.where((c) => !ids.contains(c['id'].toString())).toList();
    await OfflineCache.save('comm_mine', mine);
    await OfflineCache.save('comm_discover', discover);
    await OfflineCache.save('comm_muted', muted);
    await OfflineCache.save('comm_roles', roles);
    VMediaCache.prefetch([
      for (final c in mine) ...[
        c['avatar_url']?.toString(),
        c['banner_url']?.toString(),
      ],
      for (final c in discover.take(20)) ...[
        c['avatar_url']?.toString(),
        c['banner_url']?.toString(),
      ],
    ]);
  }

  Future<List<Map<String, dynamic>>> _fetchChatsNetwork() async {
    try {
      final rows = await _sb.rpc('my_chats');
      final list = [
        for (final r in (rows as List)) Map<String, dynamic>.from(r as Map),
      ];
      _cachedChats = list;
      _offline = false;
      await OfflineCache.save('comms_chats', list);
      VMediaCache.prefetch(list.map((c) => c['other_avatar']?.toString()));
      return list;
    } catch (e) {
      final cached =
          _cachedChats ?? await OfflineCache.loadList('comms_chats');
      if (cached.isNotEmpty) {
        _cachedChats = cached;
        _offline = true;
        return cached;
      }
      rethrow;
    }
  }

  Future<void> _refreshChatsInBackground() async {
    try {
      final fresh = await _fetchChatsNetwork();
      if (mounted) {
        setState(() {
          _cachedChats = fresh;
          _chats = Future.value(fresh);
          _offline = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _offline = true);
    }
  }

  Future<List<Map<String, dynamic>>> _loadChats() async {
    final cached = await OfflineCache.loadList('comms_chats');
    if (cached.isNotEmpty) {
      _cachedChats = cached;
      unawaited(_refreshChatsInBackground());
      return cached;
    }
    return await _fetchChatsNetwork();
  }

  Future<void> _reload() async {
    final cached = await OfflineCache.loadList('comms_chats');
    if (mounted && cached.isNotEmpty) {
      setState(() {
        _cachedChats = cached;
        _chats = Future.value(cached);
      });
    }
    setState(() => _chats = _fetchChatsNetwork());
    try {
      await _chats;
    } catch (_) {}
  }

  Future<List<Map<String, dynamic>>> _fetchGroupsNetwork() async {
    try {
      try {
        await _sb.rpc('process_due_removals');
      } catch (_) {}

      final rows = await _sb.rpc('my_groups');
      final list = [
        for (final r in (rows as List)) Map<String, dynamic>.from(r as Map),
      ];

      // Enrich missing banner_url from conversations table (safe fallback)
      final missing = [
        for (final g in list)
          if ((g['banner_url'] ?? '').toString().isEmpty &&
              g['conversation_id'] != null)
            g['conversation_id'].toString()
      ];
      if (missing.isNotEmpty) {
        try {
          final convs = await _sb
              .from('conversations')
              .select()
              .inFilter('id', missing);
          final map = {
            for (final c in convs) c['id'].toString(): c,
          };
          for (final g in list) {
            final cid = g['conversation_id']?.toString();
            if ((g['banner_url'] ?? '').toString().isEmpty &&
                cid != null &&
                map[cid] != null) {
              final c = map[cid]!;
              final b = (c['banner_url'] ??
                      c['group_banner_url'] ??
                      c['cover_url'] ??
                      '')
                  .toString();
              if (b.isNotEmpty) g['banner_url'] = b;
            }
          }
        } catch (_) {}
      }

      _cachedGroups = list;
      _groupsOffline = false;
      await OfflineCache.save('comms_groups', list);
      VMediaCache.prefetch([
        for (final g in list) ...[
          g['avatar_url']?.toString(),
          g['banner_url']?.toString(),
        ],
      ]);
      await _loadGroupMutes();
      return list;
    } catch (e) {
      final cached =
          _cachedGroups ?? await OfflineCache.loadList('comms_groups');
      if (cached.isNotEmpty) {
        _cachedGroups = cached;
        _groupsOffline = true;
        return cached;
      }
      rethrow;
    }
  }

  Future<void> _refreshGroupsInBackground() async {
    try {
      final fresh = await _fetchGroupsNetwork();
      if (mounted) {
        setState(() {
          _cachedGroups = fresh;
          _groups = Future.value(fresh);
          _groupsOffline = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _groupsOffline = true);
    }
  }

  Future<List<Map<String, dynamic>>> _loadGroups() async {
    final cached = await OfflineCache.loadList('comms_groups');
    if (cached.isNotEmpty) {
      _cachedGroups = cached;
      unawaited(_refreshGroupsInBackground());
      return cached;
    }
    return await _fetchGroupsNetwork();
  }

  Future<void> _reloadGroups() async {
    final cached = await OfflineCache.loadList('comms_groups');
    if (mounted && cached.isNotEmpty) {
      setState(() {
        _cachedGroups = cached;
        _groups = Future.value(cached);
      });
    }
    setState(() => _groups = _fetchGroupsNetwork());
    try {
      await _groups;
    } catch (_) {}
  }

  void _toast(String msg) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(msg),
        backgroundColor: const Color(0xFF1A1A1A),
        duration: const Duration(seconds: 2),
      ));
  }

  Future<void> _showCommsMenu() async {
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
            const SizedBox(height: 10),
            const Text(
              'Comms settings',
              style: TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            ListTile(
              leading: const Icon(Icons.image_outlined, color: Colors.white),
              title: const Text('Banner visibility',
                  style: TextStyle(color: Colors.white)),
              subtitle: Text(
                '${(commBannerOpacity.value * 100).round()}% visible',
                style: const TextStyle(color: _grey, fontSize: 12),
              ),
              onTap: () {
                Navigator.pop(sheet);
                _showBannerOpacitySheet();
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Future<void> _showBannerOpacitySheet() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF14151A),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheet) => StatefulBuilder(
        builder: (ctx, set) {
          final cur = commBannerOpacity.value;
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Banner visibility (Groups & Communities)',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${(cur * 100).round()}% visible',
                    style: const TextStyle(
                      color: Color(0xFF4ADE80),
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Slider(
                    value: cur,
                    min: 0,
                    max: 1,
                    divisions: 10,
                    activeColor: const Color(0xFF4ADE80),
                    inactiveColor: const Color(0xFF272C3B),
                    label: '${(cur * 100).round()}%',
                    onChanged: (v) async {
                      await setCommBannerOpacity(v);
                      set(() {});
                    },
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      TextButton(
                        onPressed: () async {
                          await setCommBannerOpacity(0);
                          set(() {});
                        },
                        child: const Text('0% Hidden',
                            style: TextStyle(color: _grey)),
                      ),
                      TextButton(
                        onPressed: () async {
                          await setCommBannerOpacity(1);
                          set(() {});
                        },
                        child: const Text('100% Visible',
                            style: TextStyle(color: Color(0xFF4ADE80))),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF6D5DF6),
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Done'),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _chatLongPress(Map<String, dynamic> r) async {
    final cid = r['conversation_id'].toString();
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
              leading: const Icon(Icons.notifications_off_outlined,
                  color: Colors.white),
              title: const Text('Mute notifications',
                  style: TextStyle(color: Colors.white)),
              onTap: () async {
                Navigator.pop(sheet);
                try {
                  await _sb.rpc('mute_chat',
                      params: {'p_cid': cid, 'p_muted': true});
                  _toast('Chat muted');
                } catch (_) {}
              },
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline,
                  color: Color(0xFFFF5A67)),
              title: const Text('Delete chat',
                  style: TextStyle(color: Color(0xFFFF5A67))),
              onTap: () async {
                Navigator.pop(sheet);
                try {
                  await _sb.rpc('delete_chat_for_me', params: {'p_cid': cid});
                  _reload();
                } catch (_) {}
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Future<void> _groupLongPress(Map<String, dynamic> g) async {
    final cid = g['conversation_id'].toString();
    final muted = _groupMuted.contains(cid);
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
              leading: Icon(
                muted
                    ? Icons.notifications_active_outlined
                    : Icons.notifications_off_outlined,
                color: Colors.white,
              ),
              title: Text(muted ? 'Unmute group' : 'Mute group',
                  style: const TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.pop(sheet);
                _toggleGroupMute(cid);
              },
            ),
            ListTile(
              leading: const Icon(Icons.exit_to_app, color: Color(0xFFFF5A67)),
              title: const Text('Leave group',
                  style: TextStyle(color: Color(0xFFFF5A67))),
              onTap: () async {
                Navigator.pop(sheet);
                try {
                  await _sb.rpc('leave_group_or_delete',
                      params: {'p_cid': cid, 'p_delete': false});
                  _reloadGroups();
                } catch (_) {}
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Future<List<Map<String, dynamic>>> _loadConnected() async {
    final rows = await _sb
        .from('connections')
        .select('requester, addressee')
        .eq('status', 'accepted')
        .or('requester.eq.$_me,addressee.eq.$_me');

    final ids = <String>[
      for (final r in rows)
        (r['requester'] == _me ? r['addressee'] : r['requester']).toString(),
    ];

    if (ids.isEmpty) return [];

    final ps = await _sb
        .from('profiles')
        .select('id, username, display_name, avatar_url')
        .or(ids.map((i) => 'id.eq.$i').join(','));

    return List<Map<String, dynamic>>.from(ps);
  }

  Future<void> _newChat() async {
    final picked = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      backgroundColor: _dark,
      isScrollControlled: true,
      builder: (sheet) => SizedBox(
        height: MediaQuery.of(context).size.height * 0.6,
        child: Column(children: [
          const SizedBox(height: 16),
          const Text('New chat',
              style: TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          Expanded(
            child: FutureBuilder<List<Map<String, dynamic>>>(
              future: _loadConnected(),
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return const Center(
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white),
                  );
                }
                if (snap.hasError) {
                  return Center(
                    child: Text(
                      vIsNetworkError(snap.error)
                          ? "You're offline.\nConnect to start a new chat."
                          : 'Could not load your connections.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: _grey),
                    ),
                  );
                }
                final people = snap.data ?? [];
                if (people.isEmpty) {
                  return const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(
                      child: Text(
                        'Connect with people first, then you can message them.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: _grey, fontSize: 15),
                      ),
                    ),
                  );
                }
                return ListView.builder(
                  itemCount: people.length,
                  itemBuilder: (context, i) {
                    final p = people[i];
                    final name =
                        (p['display_name'] ?? p['username'] ?? 'V user')
                            .toString();
                    return ListTile(
                      leading: ChatAvatar(
                          url: p['avatar_url']?.toString(), size: 44),
                      title: Text(name,
                          style: const TextStyle(color: Colors.white)),
                      subtitle: Text('@${p['username'] ?? ''}',
                          style: const TextStyle(color: _grey)),
                      onTap: () => Navigator.of(sheet).pop(p),
                    );
                  },
                );
              },
            ),
          ),
        ]),
      ),
    );

    if (picked != null) await _startWith(picked);
  }

  Future<void> _startWith(Map<String, dynamic> p) async {
    try {
      final cid = await _sb.rpc('start_chat', params: {'other': p['id']});
      if (!mounted) return;
      await _open(
        cid.toString(),
        p['id'].toString(),
        (p['display_name'] ?? p['username'] ?? 'V user').toString(),
        p['avatar_url']?.toString(),
      );
    } on PostgrestException catch (e) {
      _toast(e.message);
    } catch (_) {
      _toast('Could not open the chat. Try again.');
    }
  }

  Future<void> _open(
      String cid, String otherId, String name, String? avatar) async {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => ChatScreen(
        conversationId: cid,
        otherId: otherId,
        name: name,
        avatarUrl: avatar,
      ),
    ));
    if (mounted) _reload();
  }

  Future<void> _newGroup() async {
    final res = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      backgroundColor: _dark,
      isScrollControlled: true,
      builder: (_) => _NewGroupSheet(people: _loadConnected()),
    );
    if (res == null) return;

    try {
      final cid = await _sb.rpc('create_group', params: {
        'p_name': res['name'],
        'p_members': res['ids'],
      });
      if (!mounted) return;
      await _openGroup(cid.toString(), res['name'].toString());
    } on PostgrestException catch (e) {
      _toast(e.message);
    } catch (_) {
      _toast('Could not create the group. Try again.');
    }
  }

  Future<void> _openGroup(String cid, String name) async {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => GroupChatScreen(conversationId: cid, name: name),
    ));
    if (mounted) _reloadGroups();
  }

  Widget _plusFab() {
    return GestureDetector(
      onTap: _tab == 0 ? _newChat : _newGroup,
      child: Container(
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF2A3252), Color(0xFF151928)],
          ),
          border: Border.all(color: const Color(0xFF48527A), width: 1.2),
          boxShadow: const [
            BoxShadow(
              color: Color(0x55000000),
              blurRadius: 12,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: const Icon(Icons.add_rounded, color: Colors.white, size: 26),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      floatingActionButton: (_tab == 0 || _tab == 1) ? _plusFab() : null,
      body: SafeArea(
        bottom: false,
        child: Column(children: [
          _header(),
          _tabBar(),
          const SizedBox(height: 4),
          Expanded(child: _content()),
        ]),
      ),
    );
  }

  Widget _header() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 2, 8, 6),
      child: Row(children: [
        IconButton(
          onPressed: () => _toast('Search is coming soon'),
          icon: const Icon(Icons.search, color: Colors.white, size: 20),
        ),
        const Expanded(
          child: Center(
            child: Text('Comms',
                style: TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w600)),
          ),
        ),
        IconButton(
          onPressed: _showCommsMenu,
          icon: const Icon(Icons.more_vert, color: Colors.white, size: 20),
        ),
      ]),
    );
  }

  Widget _tabBar() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: const Color(0xFF0C0C0C),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _line),
      ),
      child: Row(children: [
        for (var i = 0; i < _tabs.length; i++)
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => _tab = i),
              child: Container(
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: _tab == i
                      ? const Color(0xFF1C1C1C)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(17),
                ),
                child: Text(_tabs[i],
                    style: TextStyle(
                        color: _tab == i ? Colors.white : _grey,
                        fontSize: 12.5,
                        fontWeight:
                            _tab == i ? FontWeight.w600 : FontWeight.w500)),
              ),
            ),
          ),
      ]),
    );
  }

  Widget _content() {
    switch (_tab) {
      case 0:
        return _chatList();
      case 1:
        return ValueListenableBuilder<double>(
          valueListenable: commBannerOpacity,
          builder: (context, bannerOpacity, _) => _groupList(bannerOpacity),
        );
      case 2:
        return const CommunityTab();
      default:
        return const Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.lock_outline, color: _grey, size: 40),
              SizedBox(height: 14),
              Text('Huddle',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w600)),
              SizedBox(height: 6),
              Text('Unlock soon.',
                  style: TextStyle(color: _grey, fontSize: 15)),
            ],
          ),
        );
    }
  }

  Widget _groupList(double bannerOpacity) {
    return RefreshIndicator(
      color: Colors.black,
      backgroundColor: Colors.white,
      onRefresh: _reloadGroups,
      child: FutureBuilder<List<Map<String, dynamic>>>(
        future: _groups,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(
              child: CircularProgressIndicator(
                  strokeWidth: 2, color: Colors.white),
            );
          }
          if (snap.hasError) {
            final cached = _cachedGroups;
            if (cached != null && cached.isNotEmpty) {
              return _groupRows(cached, bannerOpacity);
            }
            final off = vIsNetworkError(snap.error);
            return ListView(children: [
              const SizedBox(height: 120),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 40),
                child: Text(
                  off
                      ? "You're offline.\nConnect once to load your groups. They'll stay saved after that."
                      : "Could not load groups.\nPull down to try again.",
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: _grey, height: 1.45),
                ),
              ),
            ]);
          }
          final groups = snap.data ?? [];
          if (groups.isEmpty) {
            return ListView(children: const [
              SizedBox(height: 120),
              Center(
                child: Text('No groups yet.',
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w600)),
              ),
              SizedBox(height: 8),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 40),
                child: Text(
                  'Tap + to start a group with the people you are connected with.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: _grey, fontSize: 14),
                ),
              ),
            ]);
          }
          return _groupRows(groups, bannerOpacity);
        },
      ),
    );
  }

  Widget _groupRows(
      List<Map<String, dynamic>> groups, double bannerOpacity) {
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 76),
      itemCount: groups.length + (_groupsOffline ? 1 : 0),
      itemBuilder: (context, i) {
        if (_groupsOffline && i == 0) {
          return const Padding(
            padding: EdgeInsets.only(bottom: 10),
            child: Row(children: [
              Icon(Icons.wifi_off_rounded, size: 16, color: _grey),
              SizedBox(width: 8),
              Text("You're offline. Showing saved groups.",
                  style: TextStyle(color: _grey, fontSize: 13)),
            ]),
          );
        }
        return _groupCard(groups[_groupsOffline ? i - 1 : i], bannerOpacity);
      },
    );
  }

  Widget _groupAvatar(String? url, double size) {
    final inner = (url != null && url.isNotEmpty)
        ? ChatAvatar(url: url, size: size - 5)
        : Container(
            width: size - 5,
            height: size - 5,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: Color(0xFF1C1C1C),
            ),
            child: Icon(Icons.groups_rounded, color: _grey, size: size * 0.45),
          );
    return Container(
      padding: const EdgeInsets.all(2.5),
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [_ringCyan, _ringViolet],
        ),
      ),
      child: inner,
    );
  }

  Widget _groupCard(Map<String, dynamic> g, double bannerOpacity) {
    final name = (g['name'] ?? 'Group').toString();
    final members = int.tryParse('${g['member_count']}') ?? 0;
    final rawOnline = int.tryParse(
            '${g['online_count'] ?? g['online'] ?? g['active_count'] ?? 1}') ??
        1;
    final online = math.max(1, rawOnline);
    final unread = int.tryParse('${g['unread']}') ?? 0;
    final locked = g['locked'] == true;
    final cid = g['conversation_id'].toString();
    final muted = _groupMuted.contains(cid);
    final at = g['last_at'] == null
        ? null
        : DateTime.tryParse(g['last_at'].toString())?.toLocal();
    final banner = (g['banner_url'] ??
            g['group_banner_url'] ??
            g['cover_url'] ??
            '')
        .toString();
    final showBanner = banner.isNotEmpty && bannerOpacity > 0.01;

    String preview;
    if (g['last_at'] == null) {
      preview = 'No messages yet';
    } else if (g['last_deleted'] == true) {
      preview = 'Message deleted';
    } else {
      final who = (g['last_sender_name'] ?? '').toString();
      final body = (g['last_body'] ?? '').toString().replaceAll('\n', ' ');
      preview = who.isEmpty ? body : '$who: $body';
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _openGroup(cid, name),
      onLongPress: () => _groupLongPress(g),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: _line),
              color: const Color(0xFF101218),
            ),
            child: Stack(
              children: [
                if (showBanner)
                  Positioned.fill(
                    child: Opacity(
                      opacity: bannerOpacity,
                      child: VMediaImage(
                        banner,
                        fit: BoxFit.cover,
                        backgroundColor: const Color(0xFF101218),
                      ),
                    ),
                  ),
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: showBanner
                            ? [
                                Color.fromRGBO(11, 13, 18,
                                    bannerOpacity > 0.75 ? 0.15 : 0.45),
                                Color.fromRGBO(11, 13, 18,
                                    bannerOpacity > 0.75 ? 0.55 : 0.82),
                                const Color.fromRGBO(11, 13, 18, 0.96),
                              ]
                            : const [
                                Color(0xFF151720),
                                Color(0xFF0D0E13),
                              ],
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          _groupAvatar(g['avatar_url']?.toString(), 48),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 15.5,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    if (locked) ...[
                                      const SizedBox(width: 6),
                                      const Icon(Icons.lock_outline_rounded,
                                          size: 13, color: _grey),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 3),
                                Text.rich(
                                  TextSpan(
                                    children: [
                                      TextSpan(
                                        text:
                                            '$members ${members == 1 ? 'Member' : 'Members'}',
                                      ),
                                      const TextSpan(text: ' • '),
                                      TextSpan(
                                        text: '$online Online',
                                        style: TextStyle(
                                          color: online > 0
                                              ? const Color(0xFF4ADE80)
                                              : _grey,
                                        ),
                                      ),
                                    ],
                                  ),
                                  style: const TextStyle(
                                      color: _grey, fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                at == null ? '' : chatAgo(at),
                                style: const TextStyle(
                                    color: _grey, fontSize: 11.5),
                              ),
                              const SizedBox(height: 6),
                              if (unread > 0)
                                Container(
                                  constraints:
                                      const BoxConstraints(minWidth: 19),
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 5.5, vertical: 2.5),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(11),
                                  ),
                                  child: Text(
                                    unread > 99 ? '99+' : '$unread',
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      color: Colors.black,
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                )
                              else
                                const SizedBox(height: 18),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              preview,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: unread > 0 ? Colors.white : _grey,
                                fontSize: 12.5,
                              ),
                            ),
                          ),
                          GestureDetector(
                            onTap: () => _toggleGroupMute(cid),
                            child: Padding(
                              padding: const EdgeInsets.all(4),
                              child: Icon(
                                muted
                                    ? Icons.notifications_off_outlined
                                    : Icons.notifications_none,
                                color: _grey,
                                size: 18,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _chatList() {
    return RefreshIndicator(
      color: Colors.black,
      backgroundColor: Colors.white,
      onRefresh: _reload,
      child: FutureBuilder<List<Map<String, dynamic>>>(
        future: _chats,
        builder: (context, snap) {
          final cached = _cachedChats;
          if (snap.connectionState != ConnectionState.done) {
            if (cached != null && cached.isNotEmpty) return _chatRows(cached);
            return const Center(
              child: CircularProgressIndicator(
                  strokeWidth: 2, color: Colors.white),
            );
          }
          if (snap.hasError) {
            if (cached != null && cached.isNotEmpty) return _chatRows(cached);
            final off = vIsNetworkError(snap.error);
            return ListView(children: [
              const SizedBox(height: 120),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 40),
                child: Text(
                  off
                      ? "You're offline.\nConnect once to load your chats. They'll stay saved after that."
                      : "Can't reach V right now.\nCheck your internet, then pull down to try again.",
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: _grey, height: 1.45),
                ),
              ),
            ]);
          }
          final chats = snap.data ?? [];
          if (chats.isEmpty) {
            return ListView(children: const [
              SizedBox(height: 120),
              Center(
                child: Text('No chats yet.',
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w600)),
              ),
              SizedBox(height: 8),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 40),
                child: Text(
                  'Tap + to message someone you are connected with.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: _grey, fontSize: 15),
                ),
              ),
            ]);
          }
          return _chatRows(chats);
        },
      ),
    );
  }

  Widget _chatRows(List<Map<String, dynamic>> chats) {
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 76),
      itemCount: chats.length + (_offline ? 1 : 0),
      itemBuilder: (context, i) {
        if (_offline && i == 0) {
          return const Padding(
            padding: EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: Row(children: [
              Icon(Icons.wifi_off_rounded, size: 16, color: _grey),
              SizedBox(width: 8),
              Text("You're offline. Showing saved chats.",
                  style: TextStyle(color: _grey, fontSize: 13)),
            ]),
          );
        }
        return _row(chats[_offline ? i - 1 : i]);
      },
    );
  }

  String _preview(Map<String, dynamic> r) {
    if (r['last_at'] == null) return 'Say hi';
    if (r['last_deleted'] == true) return 'Message deleted';
    final b = (r['last_body'] ?? '').toString().replaceAll('\n', ' ');
    final text = b.startsWith('Shared a post vpost:') ? 'Shared a post' : b;
    return r['last_sender'] == _me ? 'You: $text' : text;
  }

  Widget _row(Map<String, dynamic> r) {
    final name =
        (r['other_name'] ?? r['other_username'] ?? 'V user').toString();
    final avatar = r['other_avatar']?.toString();
    final unread = int.tryParse('${r['unread']}') ?? 0;
    final at = r['last_at'] == null
        ? null
        : DateTime.parse(r['last_at'].toString()).toLocal();

    return InkWell(
      onTap: () => _open(
        r['conversation_id'].toString(),
        r['other_id'].toString(),
        name,
        avatar,
      ),
      onLongPress: () => _chatLongPress(r),
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
          child: Row(children: [
            ChatAvatar(url: avatar, size: 48),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w600)),
                  const SizedBox(height: 3),
                  Text(_preview(r),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          color: unread > 0 ? Colors.white : _grey,
                          fontSize: 14)),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(at == null ? '' : chatAgo(at),
                    style: const TextStyle(color: _grey, fontSize: 12)),
                const SizedBox(height: 6),
                if (unread > 0)
                  Container(
                    constraints: const BoxConstraints(minWidth: 21),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(unread > 99 ? '99+' : '$unread',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            color: Colors.black,
                            fontSize: 11,
                            fontWeight: FontWeight.w700)),
                  )
                else
                  const SizedBox(height: 21),
              ],
            ),
          ]),
        ),
        Container(
          height: 1,
          margin: const EdgeInsets.only(left: 76),
          color: _line,
        ),
      ]),
    );
  }
}

class _NewGroupSheet extends StatefulWidget {
  const _NewGroupSheet({required this.people});
  final Future<List<Map<String, dynamic>>> people;

  @override
  State<_NewGroupSheet> createState() => _NewGroupSheetState();
}

class _NewGroupSheetState extends State<_NewGroupSheet> {
  final _name = TextEditingController();
  final _picked = <String>{};

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  bool get _ready => _name.text.trim().isNotEmpty && _picked.isNotEmpty;

  void _create() {
    Navigator.of(context).pop({
      'name': _name.text.trim(),
      'ids': _picked.toList(),
    });
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.8,
        child: Column(children: [
          const SizedBox(height: 16),
          const Text('New group',
              style: TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.w600)),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              controller: _name,
              maxLength: 40,
              onChanged: (_) => setState(() {}),
              style: const TextStyle(color: Colors.white, fontSize: 15),
              decoration: InputDecoration(
                hintText: 'Group name',
                hintStyle: const TextStyle(color: _grey),
                counterText: '',
                filled: true,
                fillColor: const Color(0xFF1A1A1A),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                _picked.isEmpty
                    ? 'ADD PEOPLE'
                    : 'ADD PEOPLE  (${_picked.length} selected)',
                style: const TextStyle(
                    color: _grey, fontSize: 12, letterSpacing: 1),
              ),
            ),
          ),
          Expanded(
            child: FutureBuilder<List<Map<String, dynamic>>>(
              future: widget.people,
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return const Center(
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white),
                  );
                }
                if (snap.hasError) {
                  return Center(
                    child: Text(
                      vIsNetworkError(snap.error)
                          ? "You're offline.\nConnect to create a group."
                          : 'Could not load your connections.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: _grey),
                    ),
                  );
                }
                final people = snap.data ?? [];
                if (people.isEmpty) {
                  return const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(
                      child: Text(
                        'Connect with people first, then you can add them to a group.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: _grey, fontSize: 15),
                      ),
                    ),
                  );
                }
                return ListView.builder(
                  itemCount: people.length,
                  itemBuilder: (context, i) {
                    final p = people[i];
                    final id = p['id'].toString();
                    final name =
                        (p['display_name'] ?? p['username'] ?? 'V user')
                            .toString();
                    return CheckboxListTile(
                      value: _picked.contains(id),
                      activeColor: Colors.white,
                      checkColor: Colors.black,
                      controlAffinity: ListTileControlAffinity.trailing,
                      secondary: ChatAvatar(
                          url: p['avatar_url']?.toString(), size: 42),
                      title: Text(name,
                          style: const TextStyle(color: Colors.white)),
                      subtitle: Text('@${p['username'] ?? ''}',
                          style: const TextStyle(color: _grey)),
                      onChanged: (v) => setState(() {
                        if (v == true) {
                          _picked.add(id);
                        } else {
                          _picked.remove(id);
                        }
                      }),
                    );
                  },
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: SizedBox(
              width: double.infinity,
              height: 46,
              child: ElevatedButton(
                onPressed: _ready ? _create : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: Colors.black,
                  disabledBackgroundColor: const Color(0xFF2A2A2A),
                  disabledForegroundColor: _grey,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                ),
                child: const Text('Create group',
                    style: TextStyle(fontWeight: FontWeight.w600)),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}