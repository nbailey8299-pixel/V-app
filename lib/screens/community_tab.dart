import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'community_screen.dart';
import 'community_widgets.dart';

const _grey = Color(0xFF8E96A5);
const _soft = Color(0xFFD5DAE3);
const _green = Color(0xFF4ADE80);
const _line = Color(0xFF262A33);

/// The "Community" tab of Comms.
class CommunityTab extends StatefulWidget {
  const CommunityTab({super.key});

  @override
  State<CommunityTab> createState() => _CommunityTabState();
}

class _CommunityTabState extends State<CommunityTab> {
  final _sb = Supabase.instance.client;

  bool _loading = true;
  List<Map<String, dynamic>> _mine = [];
  List<Map<String, dynamic>> _discover = [];
  List<Map<String, dynamic>> _featured = [];
  final Map<String, bool> _muted = {};
  final Map<String, String> _roles = {};
  bool _suppress = false;

  @override
  void initState() {
    super.initState();
    _load();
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

  Future<void> _load() async {
    final uid = _sb.auth.currentUser?.id;
    if (uid == null) {
      if (mounted) setState(() => _loading = false);
      return;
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
          .order('member_count', ascending: false)
          .limit(80);

      final list = [for (final r in all) Map<String, dynamic>.from(r as Map)];
      final mine = list.where((c) => ids.contains(c['id'].toString())).toList();
      final other =
          list.where((c) => !ids.contains(c['id'].toString())).toList();

      if (!mounted) return;
      setState(() {
        _mine = mine;
        _discover = other;
        _featured = other.where((c) => c['is_featured'] == true).toList();
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        _toast('Could not load communities: $e', secs: 8);
      }
    }
  }

  Future<void> _open(String id) async {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => CommunityScreen(communityId: id),
    ));
    if (mounted) _load();
  }

  Future<void> _join(Map<String, dynamic> c) async {
    try {
      await _sb.rpc('join_community', params: {'cid': c['id']});
      _open(c['id'].toString());
    } catch (e) {
      final t = e.toString();
      _toast(t.contains('removed')
          ? 'You can\'t join this community.'
          : t.contains('private')
              ? 'This community is private. You need to be added.'
              : 'Could not join. Try again.');
    }
  }

  Future<void> _toggleMute(String id) async {
    final next = !(_muted[id] ?? false);
    setState(() => _muted[id] = next);
    try {
      await _sb.rpc('set_community_muted', params: {'cid': id, 'p_muted': next});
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
      final id =
          (await _sb.rpc('create_community', params: {'p_name': name})).toString();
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

  /// Opens after holding a community card for 2 seconds.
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
                leading:
                    const Icon(Icons.logout, color: Color(0xFFF43F5E)),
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
                    await _sb.rpc('delete_community', params: {'cid': id});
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

  // ----------------------------------------------------------- pieces

  Widget _label(String t, {Widget? trailing}) => Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 16, 10),
        child: Row(children: [
          Expanded(
            child: Text(t,
                style: const TextStyle(
                    color: _grey,
                    fontSize: 11.5,
                    letterSpacing: 0.8,
                    fontWeight: FontWeight.w600)),
          ),
          if (trailing != null) trailing,
        ]),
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

  Widget _featuredCard(Map<String, dynamic> c, bool first) {
    final members = (c['member_count'] ?? 0) as int;
    final online = (c['online_count'] ?? 0) as int;
    return SizedBox(
      width: 148,
      child: Container(
        padding: const EdgeInsets.all(1.2),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          color: first ? null : _line,
          gradient: first
              ? const LinearGradient(
                  colors: [Color(0xFF4F8FE8), Color(0xFF8B5CF6)])
              : null,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(17),
          child: Container(
            color: const Color(0xFF0F1116),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  height: 74,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      CommunityBanner(
                          url: c['banner_url']?.toString(), height: 74),
                      Positioned(
                        left: 10,
                        bottom: 6,
                        child: CommunityAvatar(
                            url: c['avatar_url']?.toString(), size: 34),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
                  child: Row(children: [
                    Flexible(
                      child: Text(c['name'].toString(),
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700)),
                    ),
                    if (c['is_verified'] == true) ...[
                      const SizedBox(width: 4),
                      const VerifiedBadge(size: 12),
                    ],
                  ]),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 2, 10, 0),
                  child: Text(
                    '${fmtCount(members)} members \u2022 ${fmtCount(online)} online',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: _grey, fontSize: 10.5),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
                  child: GestureDetector(
                    onTap: () => _join(c),
                    child: Container(
                      height: 28,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: const Color(0xFF1B1F27),
                        borderRadius: BorderRadius.circular(9),
                        border: Border.all(color: const Color(0xFF2E3440)),
                      ),
                      child: const Text('Join',
                          style: TextStyle(color: Colors.white, fontSize: 12)),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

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

    final nothing = _mine.isEmpty && _discover.isEmpty;

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 90),
        children: [
          if (_featured.isNotEmpty) ...[
            _label('FEATURED COMMUNITIES'),
            SizedBox(
              height: 172,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: _featured.length,
                separatorBuilder: (_, __) => const SizedBox(width: 10),
                itemBuilder: (_, i) => _featuredCard(_featured[i], i == 0),
              ),
            ),
          ],
          _label(
            'YOUR COMMUNITIES & DISCOVERIES',
            trailing: GestureDetector(
              onTap: _create,
              child: const Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.add, color: kCommAccent, size: 16),
                SizedBox(width: 3),
                Text('Create',
                    style: TextStyle(
                        color: kCommAccent,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600)),
              ]),
            ),
          ),
          for (final c in _mine)
            HoldDetector(
              onDown: () => _suppress = false,
              onHold: () => _manage(c),
              child: _card(c, joined: true),
            ),
          for (final c in _discover) _card(c, joined: false),
          if (nothing)
            const Padding(
              padding: EdgeInsets.all(48),
              child: Center(
                child: Text('No communities yet.',
                    style: TextStyle(color: _grey, fontSize: 13)),
              ),
            ),
        ],
      ),
    );
  }
}
