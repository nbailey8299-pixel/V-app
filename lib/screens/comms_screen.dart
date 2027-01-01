// comms_screen.dart
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../offline_cache.dart';
import '../v_media_fast.dart';
import 'chat_screen.dart';
import 'community_screen.dart';
import 'community_tab.dart';
import 'community_widgets.dart' show CommunityAvatar, fmtCount;
import 'group_chat_screen.dart';
import 'verified_badge.dart';

const _grey = Color(0xFF8A8A8A);
const _soft = Color(0xFFD5DAE3);
const _dark = Color(0xFF111111);
const _line = Color(0xFF1E1E1E);
const _ringA = Color(0xFF2E323C);
const _ringB = Color(0xFF9BA3B0);
const _onlineGreen = Color(0xFF4ADE80);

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
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    unawaited(_warmOffline());
    _loadGroupMutes();
    initCommBannerOpacity();
    _poll = Timer.periodic(const Duration(seconds: 10), (_) {
      if (!mounted) return;
      if (_tab == 0) {
        unawaited(_reload());
      } else if (_tab == 1) {
        unawaited(_reloadGroups());
      }
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  bool _isOnlineMap(Map<String, dynamic> r, Map<String, DateTime> presence) {
    if (r['other_online'] == true ||
        r['is_online'] == true ||
        r['online'] == true) {
      return true;
    }
    final oid = r['other_id']?.toString() ?? '';
    final seen = presence[oid] ??
        DateTime.tryParse('${r['other_last_seen'] ?? r['last_seen'] ?? ''}')
            ?.toLocal();
    if (seen == null) return false;
    return DateTime.now().difference(seen).inMinutes <= 5;
  }

  List<Map<String, dynamic>> _dedupeChats(List<Map<String, dynamic>> input) {
    final byOther = <String, Map<String, dynamic>>{};
    for (final r in input) {
      final other = r['other_id']?.toString() ?? '';
      final key = other.isEmpty ? r['conversation_id'].toString() : other;
      final cur = byOther[key];
      if (cur == null) {
        byOther[key] = r;
      } else {
        final a = DateTime.tryParse('${cur['last_at'] ?? ''}');
        final b = DateTime.tryParse('${r['last_at'] ?? ''}');
        if (b != null && (a == null || b.isAfter(a))) {
          byOther[key] = r;
        }
      }
    }
    final out = byOther.values.toList();
    out.sort((a, b) {
      final da = DateTime.tryParse('${a['last_at'] ?? ''}');
      final db = DateTime.tryParse('${b['last_at'] ?? ''}');
      if (da == null && db == null) return 0;
      if (da == null) return 1;
      if (db == null) return -1;
      return db.compareTo(da);
    });
    return out;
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
      final rawList = [
        for (final r in (rows as List)) Map<String, dynamic>.from(r as Map),
      ];

      final ids = {
        for (final r in rawList)
          if (r['other_id'] != null) r['other_id'].toString()
      }.toList();

      final presence = <String, DateTime>{};
      final verifyMap = <String, Map<String, dynamic>>{};
      if (ids.isNotEmpty) {
        try {
          final pr = await _sb
              .from('user_presence')
              .select('user_id, last_seen')
              .inFilter('user_id', ids);
          for (final p in pr) {
            final t = DateTime.tryParse('${p['last_seen'] ?? ''}')?.toLocal();
            if (t != null) presence[p['user_id'].toString()] = t;
          }
        } catch (_) {}
        try {
          final vr = await _sb
              .from('profiles')
              .select('id, is_verified, account_type, paid_verified_until')
              .inFilter('id', ids);
          for (final p in vr) {
            verifyMap[p['id'].toString()] = Map<String, dynamic>.from(p);
          }
        } catch (_) {}
      }

      for (final r in rawList) {
        r['_online'] = _isOnlineMap(r, presence);
        final oid = r['other_id']?.toString();
        final v = oid == null ? null : verifyMap[oid];
        if (v != null) {
          r['is_verified'] = v['is_verified'];
          r['account_type'] = v['account_type'];
          r['paid_verified_until'] = v['paid_verified_until'];
        }
      }

      final list = _dedupeChats(rawList);
      _cachedChats = list;
      _offline = false;
      await OfflineCache.save('comms_chats', list);
      VMediaCache.prefetch(list.map((c) => c['other_avatar']?.toString()));
      return list;
    } catch (e) {
      final cached =
          _cachedChats ?? await OfflineCache.loadList('comms_chats');
      final deduped = _dedupeChats(cached);
      if (deduped.isNotEmpty) {
        _cachedChats = deduped;
        _offline = true;
        return deduped;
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
    final cached = _dedupeChats(await OfflineCache.loadList('comms_chats'));
    if (cached.isNotEmpty) {
      _cachedChats = cached;
      unawaited(_refreshChatsInBackground());
      return cached;
    }
    return await _fetchChatsNetwork();
  }

  Future<void> _reload() async {
    final cached = _dedupeChats(await OfflineCache.loadList('comms_chats'));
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
      unawaited(
        _sb.rpc('process_due_removals').catchError((_) => null),
      );

      final rows = await _sb.rpc('my_groups');
      final list = [
        for (final r in (rows as List)) Map<String, dynamic>.from(r as Map),
      ];

      final allIds = [
        for (final g in list)
          if (g['conversation_id'] != null)
            g['conversation_id'].toString()
      ];

      if (allIds.isNotEmpty) {
        try {
          final convs = await _sb
              .from('conversations')
              .select(
                  'id, banner_url, group_banner_url, cover_url, banner_opacity, description, is_private, locked')
              .inFilter('id', allIds);
          final map = {
            for (final c in convs) c['id'].toString(): c,
          };
          for (final g in list) {
            final cid = g['conversation_id']?.toString();
            final c = cid == null ? null : map[cid];
            if (c == null) continue;

            final b = (c['banner_url'] ??
                    c['group_banner_url'] ??
                    c['cover_url'] ??
                    '')
                .toString();
            if ((g['banner_url'] ?? '').toString().isEmpty && b.isNotEmpty) {
              g['banner_url'] = b;
            }

            if (c['banner_opacity'] != null) {
              g['banner_opacity'] = c['banner_opacity'];
            }

            if ((g['description'] ?? '').toString().isEmpty &&
                (c['description'] ?? '').toString().isNotEmpty) {
              g['description'] = c['description'];
            }
            if (g['is_private'] == null) {
              g['is_private'] = c['is_private'] == true;
            }
            if (g['locked'] == null && c['locked'] != null) {
              g['locked'] = c['locked'] == true;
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
      unawaited(_loadGroupMutes());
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

  Future<void> _openSearch() async {
    try {
      final c = await _chats;
      _cachedChats = c;
    } catch (_) {}
    try {
      final g = await _groups;
      _cachedGroups = g;
    } catch (_) {}
    if (!mounted) return;
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => _CommsSearchPage(
        chats: _cachedChats ?? const [],
        groups: _cachedGroups ?? const [],
        onChanged: () {
          _reload();
          _reloadGroups();
        },
      ),
    ));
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
              leading: const Icon(Icons.delete_outline, color: _soft),
              title: const Text('Delete chat',
                  style: TextStyle(color: _soft)),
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
              leading: const Icon(Icons.exit_to_app, color: _soft),
              title: const Text('Leave group',
                  style: TextStyle(color: _soft)),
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
        .select(
            'id, username, display_name, avatar_url, is_verified, account_type, paid_verified_until')
        .or(ids.map((i) => 'id.eq.$i').join(','));

    return List<Map<String, dynamic>>.from(ps);
  }

  Future<void> _newChat() async {
    final connFuture = _loadConnected();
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
              future: connFuture,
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
                    final badge = verifiedBadgeFor(p, size: 14);
                    return ListTile(
                      leading: ChatAvatar(
                          url: p['avatar_url']?.toString(), size: 44),
                      title: Row(children: [
                        Flexible(
                          child: Text(name,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Colors.white)),
                        ),
                        if (badge != null) ...[
                          const SizedBox(width: 5),
                          badge,
                        ],
                      ]),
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
          color: const Color(0xFF15171D),
          border: Border.all(color: const Color(0xFF3A4150), width: 1.2),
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
          onPressed: _openSearch,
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
        const SizedBox(width: 48),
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
              onTap: () {
                setState(() => _tab = i);
                if (i == 0) _reload();
                if (i == 1) _reloadGroups();
              },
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
          final cached = _cachedGroups;
          if (snap.connectionState != ConnectionState.done) {
            if (cached != null && cached.isNotEmpty) {
              return _groupRows(cached, bannerOpacity);
            }
            return const Center(
              child: CircularProgressIndicator(
                  strokeWidth: 2, color: Colors.white),
            );
          }
          if (snap.hasError) {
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
          colors: [_ringA, _ringB],
        ),
      ),
      child: inner,
    );
  }

  double _opacityForGroup(Map<String, dynamic> g, double fallback) {
    final raw = g['banner_opacity'];
    final parsed =
        raw is num ? raw.toDouble() : double.tryParse('${raw ?? ''}');
    return (parsed ?? fallback).clamp(0.0, 1.0);
  }

  Widget _groupCard(Map<String, dynamic> g, double fallbackOpacity) {
    final name = (g['name'] ?? 'Group').toString();
    final desc = (g['description'] ?? '').toString().trim();
    final members = int.tryParse('${g['member_count']}') ?? 0;
    final rawOnline = int.tryParse(
            '${g['online_count'] ?? g['online'] ?? g['active_count'] ?? 1}') ??
        1;
    final online = math.max(1, rawOnline);
    final unread = int.tryParse('${g['unread']}') ?? 0;
    final locked = g['locked'] == true;
    final isPrivate = g['is_private'] == true;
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
    final bannerOpacity = _opacityForGroup(g, fallbackOpacity);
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
                                    if (locked || isPrivate) ...[
                                      const SizedBox(width: 6),
                                      const Icon(Icons.lock_outline_rounded,
                                          size: 13, color: _grey),
                                    ],
                                  ],
                                ),
                                if (desc.isNotEmpty) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    desc,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: _soft,
                                      fontSize: 11.5,
                                    ),
                                  ),
                                ],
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
                                              ? _onlineGreen
                                              : _grey,
                                          fontWeight: online > 0
                                              ? FontWeight.w600
                                              : FontWeight.w400,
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

  Widget _avatarWithDot(String? avatar, {required bool online}) {
    const size = 48.0;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          ChatAvatar(url: avatar, size: size),
          if (online)
            Positioned(
              right: 0,
              bottom: 0,
              child: Container(
                width: 13,
                height: 13,
                decoration: BoxDecoration(
                  color: _onlineGreen,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.black, width: 2),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _row(Map<String, dynamic> r) {
    final name =
        (r['other_name'] ?? r['other_username'] ?? 'V user').toString();
    final avatar = r['other_avatar']?.toString();
    final unread = int.tryParse('${r['unread']}') ?? 0;
    final at = r['last_at'] == null
        ? null
        : DateTime.parse(r['last_at'].toString()).toLocal();
    final online = r['_online'] == true;
    final badge = verifiedBadgeFor(r, size: 14);

    return InkWell(
      onTap: () => _open(
        r['conversation_id'].toString(),
        r['other_id'].toString(),
        name,
        avatar,
      ),
      onLongPress: () => _chatLongPress(r),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(children: [
          _avatarWithDot(avatar, online: online),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Flexible(
                    child: Text(name,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w600)),
                  ),
                  if (badge != null) ...[
                    const SizedBox(width: 5),
                    badge,
                  ],
                ]),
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
                    final badge = verifiedBadgeFor(p, size: 14);
                    return CheckboxListTile(
                      value: _picked.contains(id),
                      activeColor: Colors.white,
                      checkColor: Colors.black,
                      controlAffinity: ListTileControlAffinity.trailing,
                      secondary: ChatAvatar(
                          url: p['avatar_url']?.toString(), size: 42),
                      title: Row(children: [
                        Flexible(
                          child: Text(name,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Colors.white)),
                        ),
                        if (badge != null) ...[
                          const SizedBox(width: 5),
                          badge,
                        ],
                      ]),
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

class _CommsSearchPage extends StatefulWidget {
  const _CommsSearchPage({
    required this.chats,
    required this.groups,
    this.onChanged,
  });

  final List<Map<String, dynamic>> chats;
  final List<Map<String, dynamic>> groups;
  final VoidCallback? onChanged;

  @override
  State<_CommsSearchPage> createState() => _CommsSearchPageState();
}

class _CommsSearchPageState extends State<_CommsSearchPage> {
  final _sb = Supabase.instance.client;
  final _q = TextEditingController();
  Timer? _debounce;
  int _tab = 0;
  bool _loading = false;
  List<Map<String, dynamic>> _communities = [];
  List<Map<String, dynamic>> _users = [];
  Set<String> _myCommunityIds = {};
  final Set<String> _joining = {};

  @override
  void dispose() {
    _debounce?.cancel();
    _q.dispose();
    super.dispose();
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

  void _onChanged(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 280), () => _search(v));
    setState(() {});
  }

  void _selectTab(int t) {
    setState(() => _tab = t);
    _search(_q.text);
  }

  Future<void> _search(String raw) async {
    final q = raw.trim();
    if (q.isEmpty) {
      if (mounted) {
        setState(() {
          _communities = [];
          _users = [];
          _loading = false;
        });
      }
      return;
    }
    setState(() => _loading = true);
    try {
      if (_tab == 2) {
        final rows = await _sb
            .from('community_overview')
            .select()
            .ilike('name', '%$q%')
            .order('is_verified', ascending: false)
            .order('member_count', ascending: false)
            .limit(40);
        final list = [for (final r in rows) Map<String, dynamic>.from(r as Map)];
        final ids = [for (final c in list) c['id'].toString()];
        if (ids.isNotEmpty) {
          try {
            final extra = await _sb
                .from('communities')
                .select('id, banner_opacity, is_private')
                .inFilter('id', ids);
            final map = {
              for (final e in extra) e['id'].toString(): e,
            };
            for (final c in list) {
              final e = map[c['id'].toString()];
              if (e != null) {
                c['banner_opacity'] = e['banner_opacity'];
                c['is_private'] = e['is_private'] == true;
              }
            }
          } catch (_) {}
        }
        Set<String> mine = {};
        final uid = _sb.auth.currentUser?.id;
        if (uid != null && ids.isNotEmpty) {
          try {
            final mem = await _sb
                .from('community_members')
                .select('community_id')
                .eq('user_id', uid)
                .eq('status', 'active')
                .inFilter('community_id', ids);
            mine = {for (final r in mem) r['community_id'].toString()};
          } catch (_) {}
        }
        if (!mounted) return;
        setState(() {
          _communities = list;
          _myCommunityIds = mine;
          _loading = false;
        });
      } else if (_tab == 3) {
        final rows = await _sb
            .from('profiles')
            .select(
                'id, username, display_name, avatar_url, is_verified, account_type, paid_verified_until')
            .or('username.ilike.%$q%,display_name.ilike.%$q%')
            .limit(40);
        if (!mounted) return;
        setState(() {
          _users = [for (final r in rows) Map<String, dynamic>.from(r as Map)];
          _loading = false;
        });
      } else {
        if (mounted) setState(() => _loading = false);
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<Map<String, dynamic>> get _filteredChats {
    final q = _q.text.trim().toLowerCase();
    if (q.isEmpty) return widget.chats;
    return widget.chats.where((r) {
      final s =
          '${r['other_name'] ?? ''} ${r['other_username'] ?? ''} ${r['last_body'] ?? ''}'
              .toLowerCase();
      return s.contains(q);
    }).toList();
  }

  List<Map<String, dynamic>> get _filteredGroups {
    final q = _q.text.trim().toLowerCase();
    if (q.isEmpty) return widget.groups;
    return widget.groups.where((g) {
      final s =
          '${g['name'] ?? ''} ${g['description'] ?? ''} ${g['last_body'] ?? ''}'
              .toLowerCase();
      return s.contains(q);
    }).toList();
  }

  Future<void> _openChatRow(Map<String, dynamic> r) async {
    final name =
        (r['other_name'] ?? r['other_username'] ?? 'V user').toString();
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => ChatScreen(
        conversationId: r['conversation_id'].toString(),
        otherId: r['other_id'].toString(),
        name: name,
        avatarUrl: r['other_avatar']?.toString(),
      ),
    ));
    widget.onChanged?.call();
  }

  Future<void> _openGroupRow(Map<String, dynamic> g) async {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => GroupChatScreen(
        conversationId: g['conversation_id'].toString(),
        name: (g['name'] ?? 'Group').toString(),
      ),
    ));
    widget.onChanged?.call();
  }

  Future<void> _joinOrOpenCommunity(Map<String, dynamic> c) async {
    final id = c['id'].toString();
    if (_myCommunityIds.contains(id)) {
      await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => CommunityScreen(communityId: id),
      ));
      widget.onChanged?.call();
      return;
    }
    if (_joining.contains(id)) return;
    setState(() => _joining.add(id));
    try {
      final isPrivate = c['is_private'] == true;
      if (isPrivate) {
        final ok = await showModalBottomSheet<bool>(
          context: context,
          backgroundColor: const Color(0xFF14151A),
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
          ),
          builder: (sheet) => SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    c['name'].toString(),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'This community is private. Send a request to join?',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: _grey, fontSize: 14),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.pop(sheet, false),
                          style: OutlinedButton.styleFrom(
                            side: const BorderSide(color: Color(0xFF2A2F3D)),
                          ),
                          child: const Text('Cancel',
                              style: TextStyle(color: Colors.white)),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton(
                          onPressed: () => Navigator.pop(sheet, true),
                          style: FilledButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: Colors.black,
                          ),
                          child: const Text('Request'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
        if (ok != true) {
          if (mounted) setState(() => _joining.remove(id));
          return;
        }
        await _sb.from('community_join_requests').upsert({
          'community_id': id,
          'user_id': _sb.auth.currentUser!.id,
          'status': 'pending',
        }, onConflict: 'community_id,user_id');
        if (!mounted) return;
        setState(() => _joining.remove(id));
        _toast('Request sent.');
      } else {
        final res = await _sb.rpc('join_community', params: {'cid': id});
        if (!mounted) return;
        setState(() => _joining.remove(id));
        if (res == 'pending') {
          _toast('Request sent.');
        } else {
          setState(() => _myCommunityIds.add(id));
          await Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => CommunityScreen(communityId: id),
          ));
          widget.onChanged?.call();
        }
      }
    } catch (_) {
      if (mounted) setState(() => _joining.remove(id));
      _toast('Could not join.');
    }
  }

  Future<void> _startWithUser(Map<String, dynamic> p) async {
    try {
      final cid = await _sb.rpc('start_chat', params: {'other': p['id']});
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => ChatScreen(
          conversationId: cid.toString(),
          otherId: p['id'].toString(),
          name: (p['display_name'] ?? p['username'] ?? 'V user').toString(),
          avatarUrl: p['avatar_url']?.toString(),
        ),
      ));
      widget.onChanged?.call();
    } on PostgrestException catch (e) {
      _toast(e.message);
    } catch (_) {
      _toast('Could not open chat.');
    }
  }

  Widget _chips() {
    const labels = ['Chats', 'Groups', 'Communities', 'Users'];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
      child: Wrap(
        spacing: 8,
        children: [
          for (var i = 0; i < labels.length; i++)
            GestureDetector(
              onTap: () => _selectTab(i),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                decoration: BoxDecoration(
                  color: _tab == i
                      ? const Color(0xFF222226)
                      : const Color(0xFF111114),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                      color: _tab == i ? Colors.white : const Color(0xFF26262B)),
                ),
                child: Text(
                  labels[i],
                  style: TextStyle(
                    color: _tab == i ? Colors.white : _grey,
                    fontSize: 12.5,
                    fontWeight:
                        _tab == i ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _chatResults() {
    final list = _filteredChats;
    if (list.isEmpty) {
      return const Center(
        child: Text('No chats match your search.',
            style: TextStyle(color: _grey)),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 30),
      itemCount: list.length,
      itemBuilder: (_, i) {
        final r = list[i];
        final name =
            (r['other_name'] ?? r['other_username'] ?? 'V user').toString();
        final badge = verifiedBadgeFor(r, size: 14);
        return ListTile(
          leading: ChatAvatar(url: r['other_avatar']?.toString(), size: 44),
          title: Row(children: [
            Flexible(
              child: Text(name,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontSize: 15)),
            ),
            if (badge != null) ...[
              const SizedBox(width: 5),
              badge,
            ],
          ]),
          subtitle: Text(
            (r['last_body'] ?? 'Say hi').toString().replaceAll('\n', ' '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: _grey, fontSize: 12.5),
          ),
          onTap: () => _openChatRow(r),
        );
      },
    );
  }

  Widget _groupResults() {
    final list = _filteredGroups;
    if (list.isEmpty) {
      return const Center(
        child: Text('No groups match your search.',
            style: TextStyle(color: _grey)),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 30),
      itemCount: list.length,
      itemBuilder: (_, i) {
        final g = list[i];
        final members = int.tryParse('${g['member_count']}') ?? 0;
        final desc = (g['description'] ?? '').toString().trim();
        return ListTile(
          leading: ChatAvatar(url: g['avatar_url']?.toString(), size: 44),
          title: Row(
            children: [
              Flexible(
                child: Text(
                  (g['name'] ?? 'Group').toString(),
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontSize: 15),
                ),
              ),
              if (g['is_private'] == true || g['locked'] == true) ...[
                const SizedBox(width: 5),
                const Icon(Icons.lock_outline_rounded,
                    size: 13, color: _grey),
              ],
            ],
          ),
          subtitle: Text(
            desc.isNotEmpty
                ? '$desc • $members ${members == 1 ? 'member' : 'members'}'
                : '$members ${members == 1 ? 'member' : 'members'}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: _grey, fontSize: 12.5),
          ),
          onTap: () => _openGroupRow(g),
        );
      },
    );
  }

  Widget _communityResults() {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
      );
    }
    if (_communities.isEmpty) {
      return const Center(
        child: Text('No communities match your search.',
            style: TextStyle(color: _grey)),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 30),
      itemCount: _communities.length,
      itemBuilder: (_, i) {
        final c = _communities[i];
        final id = c['id'].toString();
        final member = _myCommunityIds.contains(id);
        final isPrivate = c['is_private'] == true;
        final busy = _joining.contains(id);
        final members = (c['member_count'] as num?)?.toInt() ?? 0;
        final label =
            busy ? '...' : (member ? 'Enter' : (isPrivate ? 'Request' : 'Join'));
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: busy ? null : () => _joinOrOpenCommunity(c),
          child: Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFF111216),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFF262A33)),
            ),
            child: Row(
              children: [
                CommunityAvatar(url: c['avatar_url']?.toString(), size: 44),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              c['name'].toString(),
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w600),
                            ),
                          ),
                          if (c['is_verified'] == true) ...[
                            const SizedBox(width: 5),
                            const VerifiedBadge(size: 14),
                          ],
                          if (isPrivate) ...[
                            const SizedBox(width: 5),
                            const Icon(Icons.lock_outline,
                                size: 13, color: _grey),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '• ${fmtCount(members)} members',
                        style: const TextStyle(color: _grey, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: member ? const Color(0xFF1B1F27) : Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                        color: member ? const Color(0xFF2E3440) : Colors.white),
                  ),
                  child: Text(
                    label,
                    style: TextStyle(
                      color: member ? _soft : Colors.black,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _userResults() {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
      );
    }
    if (_users.isEmpty) {
      return const Center(
        child: Text('No users match your search.',
            style: TextStyle(color: _grey)),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 30),
      itemCount: _users.length,
      itemBuilder: (_, i) {
        final p = _users[i];
        final name =
            (p['display_name'] ?? p['username'] ?? 'V user').toString();
        return ListTile(
          leading: ChatAvatar(url: p['avatar_url']?.toString(), size: 44),
          title: Row(
            children: [
              Flexible(
                child: Text(name,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontSize: 15)),
              ),
              if (verifiedBadgeFor(p, size: 14) != null) ...[
                const SizedBox(width: 5),
                verifiedBadgeFor(p, size: 14)!,
              ],
            ],
          ),
          subtitle: Text('@${p['username'] ?? ''}',
              style: const TextStyle(color: _grey, fontSize: 12.5)),
          trailing: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Text('Message',
                style: TextStyle(
                    color: Colors.black,
                    fontSize: 12,
                    fontWeight: FontWeight.w700)),
          ),
          onTap: () => _startWithUser(p),
        );
      },
    );
  }

  Widget _body() {
    switch (_tab) {
      case 0:
        return _chatResults();
      case 1:
        return _groupResults();
      case 2:
        return _communityResults();
      default:
        return _userResults();
    }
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
        titleSpacing: 0,
        title: TextField(
          controller: _q,
          autofocus: true,
          onChanged: _onChanged,
          cursorColor: Colors.white,
          style: const TextStyle(color: Colors.white, fontSize: 15.5),
          decoration: const InputDecoration(
            hintText: 'Search Comms...',
            hintStyle: TextStyle(color: _grey, fontSize: 15),
            border: InputBorder.none,
          ),
        ),
        actions: [
          if (_q.text.isNotEmpty)
            IconButton(
              onPressed: () {
                _q.clear();
                _onChanged('');
              },
              icon: const Icon(Icons.close, color: Colors.white),
            ),
        ],
      ),
      body: Column(
        children: [
          _chips(),
          Expanded(child: _body()),
        ],
      ),
    );
  }
}