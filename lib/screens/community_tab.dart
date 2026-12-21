import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../offline_cache.dart';
import '../v_media_fast.dart';
import 'community_screen.dart';
import 'community_widgets.dart';

const _grey = Color(0xFF8E96A5);
const _soft = Color(0xFFD5DAE3);
const _green = Color(0xFF4ADE80);
const _line = Color(0xFF262A33);

class CommunityTab extends StatefulWidget {
  const CommunityTab({super.key});

  @override
  State<CommunityTab> createState() => _CommunityTabState();
}

class _CommunityTabState extends State<CommunityTab> {
  final _sb = Supabase.instance.client;
  final _searchCtrl = TextEditingController();

  bool _loading = true;
  bool _offline = false;
  String _query = '';
  List<Map<String, dynamic>> _mine = [];
  List<Map<String, dynamic>> _discover = [];
  final Map<String, bool> _muted = {};
  final Map<String, String> _roles = {};
  bool _suppress = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _toast(String msg, {int secs = 2}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(msg),
        backgroundColor: const Color(0xFF1A1A1A),
        duration: Duration(seconds: secs),
      ));
  }

  Future<void> _hydrateFromCache() async {
    final cachedMine = await OfflineCache.loadList('comm_mine');
    final cachedDiscover = await OfflineCache.loadList('comm_discover');
    final cachedMuted = await OfflineCache.load('comm_muted');
    final cachedRoles = await OfflineCache.load('comm_roles');

    if (!mounted) return;
    if (cachedMuted is Map) {
      _muted
        ..clear()
        ..addAll({
          for (final e in cachedMuted.entries)
            e.key.toString(): e.value == true,
        });
    }
    if (cachedRoles is Map) {
      _roles
        ..clear()
        ..addAll({
          for (final e in cachedRoles.entries) e.key.toString(): '${e.value}',
        });
    }
    if (cachedMine.isNotEmpty || cachedDiscover.isNotEmpty) {
      setState(() {
        _mine = cachedMine;
        _discover = cachedDiscover;
        _loading = false;
      });
      VMediaCache.prefetch([
        for (final c in _mine) c['avatar_url']?.toString(),
        for (final c in _discover.take(20)) c['avatar_url']?.toString(),
      ]);
    }
  }

  Future<void> _load() async {
    await _hydrateFromCache();
    final uid = _sb.auth.currentUser?.id;
    if (uid == null) {
      if (mounted) {
        setState(() {
          _loading = false;
          if (_mine.isEmpty && _discover.isEmpty) _offline = true;
        });
      }
      return;
    }

    if (mounted && (_mine.isNotEmpty || _discover.isNotEmpty)) {
      _loading = false;
    }

    try {
      final mem = await _sb
          .from('community_members')
          .select('community_id, muted, role')
          .eq('user_id', uid)
          .eq('status', 'active');
      final ids = <String>{};
      _muted.clear();
      _roles.clear();
      for (final r in mem) {
        final id = r['community_id'].toString();
        ids.add(id);
        _muted[id] = r['muted'] == true;
        _roles[id] = r['role'].toString();
      }

      final all = await _sb
          .from('community_overview')
          .select()
          .order('is_verified', ascending: false)
          .order('member_count', ascending: false)
          .limit(120);

      final list = [for (final r in all) Map<String, dynamic>.from(r as Map)];
      final mine = list.where((c) => ids.contains(c['id'].toString())).toList();
      final other =
          list.where((c) => !ids.contains(c['id'].toString())).toList();

      await OfflineCache.save('comm_mine', mine);
      await OfflineCache.save('comm_discover', other);
      await OfflineCache.save('comm_muted', _muted);
      await OfflineCache.save('comm_roles', _roles);

      if (!mounted) return;
      setState(() {
        _mine = mine;
        _discover = other;
        _loading = false;
        _offline = false;
      });
      VMediaCache.prefetch([
        for (final c in mine) c['avatar_url']?.toString(),
        for (final c in other.take(20)) c['avatar_url']?.toString(),
      ]);
    } catch (e) {
      if (!mounted) return;
      if (_mine.isNotEmpty || _discover.isNotEmpty) {
        setState(() {
          _loading = false;
          _offline = true;
        });
      } else {
        setState(() {
          _loading = false;
          _offline = vIsNetworkError(e);
        });
        if (!vIsNetworkError(e)) {
          _toast('Could not load communities.');
        }
      }
    }
  }

  List<Map<String, dynamic>> _filter(List<Map<String, dynamic>> list) {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return list;
    return list.where((c) {
      final name = (c['name'] ?? '').toString().toLowerCase();
      final desc = (c['description'] ?? '').toString().toLowerCase();
      final tags = (c['tags'] as List? ?? const []).join(' ').toLowerCase();
      return name.contains(q) || desc.contains(q) || tags.contains(q);
    }).toList();
  }

  Future<void> _open(String id) async {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => CommunityScreen(communityId: id),
    ));
    if (mounted) _load();
  }

  Future<void> _join(Map<String, dynamic> c) async {
    final id = c['id'].toString();
    if (c['is_private'] == true) {
      _toast('This community is private. You need to be added.');
      return;
    }
    try {
      try {
        await _sb.rpc('join_community', params: {'cid': id});
      } catch (_) {
        await _sb.from('community_members').insert({
          'community_id': id,
          'user_id': _sb.auth.currentUser!.id,
          'role': 'member',
          'status': 'active',
        });
      }
      if (mounted) _open(id);
    } on PostgrestException catch (e) {
      if (e.code == '23505') {
        if (mounted) _open(id);
      } else {
        _toast('Could not join: ${e.message}');
      }
    } catch (e) {
      if (vIsNetworkError(e)) {
        _toast('No connection. Try again when online.');
      } else {
        final t = e.toString();
        _toast(t.contains('removed')
            ? "You can't join this community."
            : 'Could not join. Try again.');
      }
    }
  }

  Future<void> _toggleMute(String id) async {
    final next = !(_muted[id] ?? false);
    setState(() => _muted[id] = next);
    try {
      await _sb.rpc('set_community_muted', params: {'cid': id, 'p_muted': next});
      await OfflineCache.save('comm_muted', _muted);
    } catch (_) {
      if (mounted) setState(() => _muted[id] = !next);
      _toast('Could not update.');
    }
  }

  Future<void> _create() async {
    final ctrl = TextEditingController();
    var private = false;
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          backgroundColor: const Color(0xFF1A1A1A),
          title: const Text('New community',
              style: TextStyle(color: Colors.white, fontSize: 16)),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
              controller: ctrl,
              maxLength: 40,
              autofocus: true,
              style: const TextStyle(color: Colors.white, fontSize: 14.5),
              decoration: const InputDecoration(
                hintText: 'Community name',
                hintStyle: TextStyle(color: _grey),
                counterStyle: TextStyle(color: _grey),
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              activeColor: kCommAccent,
              title: const Text('Private',
                  style: TextStyle(color: Colors.white, fontSize: 14)),
              subtitle: const Text('Hidden from discovery',
                  style: TextStyle(color: _grey, fontSize: 12)),
              value: private,
              onChanged: (v) => set(() => private = v),
            ),
          ]),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child:
                  const Text('Cancel', style: TextStyle(color: Colors.white)),
            ),
            TextButton(
              onPressed: () => Navigator.pop(
                  ctx, {'name': ctrl.text.trim(), 'private': private}),
              child: const Text('Create', style: TextStyle(color: kCommAccent)),
            ),
          ],
        ),
      ),
    );
    ctrl.dispose();
    final name = (result?['name'] ?? '').toString();
    if (result == null || name.isEmpty) return;

    try {
      final id = (await _sb.rpc('create_community', params: {'p_name': name}))
          .toString();
      if (result['private'] == true) {
        try {
          await _sb.from('communities').update({'is_private': true}).eq('id', id);
        } catch (_) {}
      }
      if (mounted) _open(id);
    } catch (_) {
      _toast('Could not create community.');
    }
  }

  Future<bool> _confirm(String title, String body, String action) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A1A),
        title: Text(title,
            style: const TextStyle(color: Colors.white, fontSize: 16)),
        content: Text(body, style: const TextStyle(color: _grey, fontSize: 13.5)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel', style: TextStyle(color: Colors.white)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(action,
                style: const TextStyle(color: Color(0xFFF43F5E))),
          ),
        ],
      ),
    );
    return ok == true;
  }

  void _manage(Map<String, dynamic> c) {
    _suppress = true;
    final id = c['id'].toString();
    final owner = _roles[id] == 'owner';
    final muted = _muted[id] ?? false;

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF14171B),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 14),
            Text(c['name'].toString(),
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            ListTile(
              leading: Icon(
                  muted
                      ? Icons.notifications_none
                      : Icons.notifications_off_outlined,
                  color: Colors.white),
              title: Text(muted ? 'Unmute' : 'Mute',
                  style: const TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.pop(ctx);
                _toggleMute(id);
              },
            ),
            if (!owner)
              ListTile(
                leading: const Icon(Icons.logout, color: Color(0xFFF43F5E)),
                title: const Text('Exit community',
                    style: TextStyle(color: Color(0xFFF43F5E))),
                onTap: () async {
                  Navigator.pop(ctx);
                  if (!await _confirm('Exit community?',
                      'You will stop receiving messages from ${c['name']}.',
                      'Exit')) {
                    return;
                  }
                  try {
                    await _sb.rpc('leave_community', params: {'cid': id});
                    _load();
                  } catch (_) {
                    _toast('Could not exit.');
                  }
                },
              ),
            if (owner)
              ListTile(
                leading: const Icon(Icons.delete_outline,
                    color: Color(0xFFF43F5E)),
                title: const Text('Delete community',
                    style: TextStyle(color: Color(0xFFF43F5E))),
                onTap: () async {
                  Navigator.pop(ctx);
                  if (!await _confirm('Delete community?',
                      'This removes ${c['name']} and all its messages for everyone.',
                      'Delete')) {
                    return;
                  }
                  try {
                    final res = await _sb.rpc('request_delete_community',
                        params: {'p_cid': id});
                    if (res == 'scheduled') {
                      _toast('Community will delete in 24h (>50 members).');
                    }
                    _load();
                  } catch (_) {
                    _toast('Could not delete.');
                  }
                },
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Widget _label(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 16, 10),
        child: Text(t,
            style: const TextStyle(
                color: _grey,
                fontSize: 11.5,
                letterSpacing: 0.8,
                fontWeight: FontWeight.w600)),
      );

  Widget _pill(String label, VoidCallback onTap) => GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: const Color(0xFF1B1F27),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFF2E3440)),
          ),
          child: Text(label,
              style: const TextStyle(color: Colors.white, fontSize: 12.5)),
        ),
      );

  Widget _card(Map<String, dynamic> c, {required bool joined}) {
    final id = c['id'].toString();
    final members = (c['member_count'] ?? 0) as int;
    final online = (c['online_count'] ?? 0) as int;
    final bio = (c['description'] ?? '').toString().trim();
    final tags = [for (final t in (c['tags'] as List? ?? const [])) t.toString()]
        .take(3)
        .toList();

    final ann = (c['last_announcement'] ?? '').toString().trim();
    final pinned = (c['pinned_body'] ?? '').toString().trim();
    final last = (c['last_body'] ?? '').toString().trim();
    final lastSender = (c['last_sender'] ?? '').toString();

    String? line2;
    if (pinned.isNotEmpty) {
      line2 = '\u{1F4CC} Pinned: $pinned';
    } else if (last.isNotEmpty) {
      line2 = '\u{1F4AC} $lastSender: $last';
    }

    final showPreview = joined || ann.isNotEmpty || line2 != null;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: _line),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF14161D), Color(0xFF0D0E13)],
          ),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () {
              if (_suppress) {
                _suppress = false;
                return;
              }
              joined ? _open(id) : _join(c);
            },
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    CommunityAvatar(url: c['avatar_url']?.toString(), size: 50),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(children: [
                            Flexible(
                              child: Text(c['name'].toString(),
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600)),
                            ),
                            if (c['is_verified'] == true) ...[
                              const SizedBox(width: 5),
                              const VerifiedBadge(size: 14),
                            ],
                            if (c['is_private'] == true) ...[
                              const SizedBox(width: 5),
                              const Icon(Icons.lock_outline,
                                  size: 13, color: _grey),
                            ],
                          ]),
                          const SizedBox(height: 2),
                          Text(bio.isEmpty ? 'Community' : bio,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style:
                                  const TextStyle(color: _grey, fontSize: 12.5)),
                          const SizedBox(height: 2),
                          Text.rich(
                            TextSpan(children: [
                              TextSpan(text: '${fmtCount(members)} Members'),
                              const TextSpan(text: ' \u2022 '),
                              TextSpan(
                                text: '${fmtCount(online)} Online',
                                style: TextStyle(
                                    color: online > 0 ? _green : _grey),
                              ),
                            ]),
                            style: const TextStyle(color: _grey, fontSize: 12.5),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Column(children: [
                      _pill(joined ? 'Enter' : 'Join',
                          () => joined ? _open(id) : _join(c)),
                      if (joined) ...[
                        const SizedBox(height: 6),
                        const Text('Joined',
                            style: TextStyle(color: _grey, fontSize: 11.5)),
                      ],
                    ]),
                  ]),
                  if (showPreview) ...[
                    const SizedBox(height: 12),
                    Container(height: 1, color: const Color(0xFF22262E)),
                    const SizedBox(height: 10),
                    Text(
                      ann.isNotEmpty
                          ? '\u{1F4E2} Announcement: $ann'
                          : 'No announcements yet.',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          color: ann.isNotEmpty ? _soft : _grey,
                          fontSize: 12.5,
                          height: 1.3),
                    ),
                    if (line2 != null) ...[
                      const SizedBox(height: 6),
                      Text(line2,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: _grey, fontSize: 12.5)),
                    ],
                  ],
                  if (tags.isNotEmpty || joined) ...[
                    const SizedBox(height: 10),
                    Row(children: [
                      Expanded(
                        child: Wrap(spacing: 6, runSpacing: 6, children: [
                          for (final t in tags)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: const Color(0xFF1B1F27),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Text(t,
                                  style: const TextStyle(
                                      color: _soft, fontSize: 11.5)),
                            ),
                        ]),
                      ),
                      if (joined)
                        GestureDetector(
                          onTap: () => _toggleMute(id),
                          child: Padding(
                            padding: const EdgeInsets.all(4),
                            child: Icon(
                              (_muted[id] ?? false)
                                  ? Icons.notifications_off_outlined
                                  : Icons.notifications_none,
                              color: _grey,
                              size: 19,
                            ),
                          ),
                        ),
                    ]),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
      );
    }

    final mineFiltered = _filter(_mine);
    final discoverFiltered = _filter(_discover);
    final nothing = mineFiltered.isEmpty && discoverFiltered.isEmpty;

    return Stack(
      children: [
        RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.only(bottom: 96),
            children: [
              if (_offline)
                const Padding(
                  padding: EdgeInsets.fromLTRB(18, 8, 18, 0),
                  child: Row(children: [
                    Icon(Icons.cloud_off_rounded, size: 15, color: _grey),
                    SizedBox(width: 8),
                    Text("You're offline. Showing saved communities.",
                        style: TextStyle(color: _grey, fontSize: 12.5)),
                  ]),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Container(
                  height: 44,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: const Color(0xFF14161D),
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(color: _line),
                  ),
                  child: Row(children: [
                    const Icon(Icons.search, color: _grey, size: 19),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _searchCtrl,
                        onChanged: (v) => setState(() => _query = v),
                        style:
                            const TextStyle(color: Colors.white, fontSize: 14),
                        decoration: const InputDecoration(
                          border: InputBorder.none,
                          hintText: 'Search communities',
                          hintStyle: TextStyle(color: _grey, fontSize: 14),
                        ),
                      ),
                    ),
                    if (_query.isNotEmpty)
                      GestureDetector(
                        onTap: () {
                          _searchCtrl.clear();
                          setState(() => _query = '');
                        },
                        child: const Icon(Icons.close, color: _grey, size: 18),
                      ),
                  ]),
                ),
              ),
              if (_mine.isEmpty && _discover.isNotEmpty && _query.isEmpty)
                const Padding(
                  padding: EdgeInsets.fromLTRB(18, 10, 18, 4),
                  child: Text(
                    "You haven't joined any community yet. Search or join a public community below.",
                    style:
                        TextStyle(color: _grey, fontSize: 12.5, height: 1.35),
                  ),
                ),
              if (mineFiltered.isNotEmpty) ...[
                _label('YOUR COMMUNITIES'),
                for (final c in mineFiltered)
                  HoldDetector(
                    onDown: () => _suppress = false,
                    onHold: () => _manage(c),
                    child: _card(c, joined: true),
                  ),
              ],
              if (discoverFiltered.isNotEmpty) ...[
                _label(_mine.isEmpty ? 'SUGGESTED COMMUNITIES' : 'DISCOVER'),
                for (final c in discoverFiltered) _card(c, joined: false),
              ],
              if (nothing)
                Padding(
                  padding: const EdgeInsets.all(48),
                  child: Center(
                    child: Text(
                      _query.isNotEmpty
                          ? 'No communities match "$_query".'
                          : (_offline
                              ? "You're offline.\nConnect once to load communities."
                              : 'No communities yet.'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          color: _grey, fontSize: 13, height: 1.4),
                    ),
                  ),
                ),
            ],
          ),
        ),
        Positioned(
          right: 16,
          bottom: 16,
          child: FloatingActionButton(
            mini: true,
            backgroundColor: const Color(0xFF1A1A1A),
            foregroundColor: Colors.white,
            elevation: 0,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(15)),
            onPressed: _create,
            child: const Icon(Icons.add, size: 22),
          ),
        ),
      ],
    );
  }
}