// search_screen.dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'chat_screen.dart';
import 'community_screen.dart';
import 'community_widgets.dart' show CommunityAvatar, fmtCount;
import 'post_view_screen.dart';
import 'profile_screen.dart';
import 'verified_badge.dart';

const _grey = Color(0xFF8A8A8A);
const _dark = Color(0xFF111111);
const _officialGreen = Color(0xFF6FCB97);

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key, this.initialQuery});

  final String? initialQuery;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _sb = Supabase.instance.client;
  final _q = TextEditingController();
  final _focus = FocusNode();
  Timer? _debounce;
  int _reqId = 0;

  bool _homeLoading = true;
  List<Map<String, dynamic>> _suggestions = [];

  int _tab = 0; // 0 People, 1 Posts, 2 Communities, 3 Events
  bool _loading = false;
  List<Map<String, dynamic>> _people = [];
  List<Map<String, dynamic>> _posts = [];
  List<Map<String, dynamic>> _communities = [];
  List<Map<String, dynamic>> _events = [];

  final Map<String, Map<String, dynamic>> _conns = {};
  final Set<String> _following = {};
  final Set<String> _busy = {};

  String get _me => _sb.auth.currentUser?.id ?? '';

  @override
  void initState() {
    super.initState();
    _loadHome();
    // opened from the top-left icon: start typing straight away
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && Navigator.of(context).canPop()) _focus.requestFocus();
    });
    final init = widget.initialQuery?.trim();
    if (init != null && init.isNotEmpty) {
      _q.text = init;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _run(init);
      });
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _q.dispose();
    _focus.dispose();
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

  String _clean(String s) => s.trim().replaceAll(RegExp(r'[%,()*\\]'), '');

  Future<void> _loadHome() async {
    try {
      dynamic raw;
      try {
        raw = await _sb.rpc('get_search_suggestions', params: {'p_limit': 6});
      } catch (_) {
        raw = null;
      }
      final list = <Map<String, dynamic>>[];
      if (raw is List) {
        for (final r in raw) {
          if (r is Map) list.add(Map<String, dynamic>.from(r));
        }
      }
      if (!mounted) return;
      setState(() {
        _suggestions = list;
        _homeLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _homeLoading = false);
    }
  }

  void _onChanged(String v) {
    if (mounted) setState(() {});
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () => _run(v));
  }

  Future<void> _logSearch(String q) async {
    try {
      await _sb.rpc('log_search', params: {'p_query': q});
    } catch (_) {}
  }

  Future<List<Map<String, dynamic>>> _searchPeople(String q) async {
    try {
      final rows = await _sb
          .from('profiles')
          .select(
              'id, username, display_name, avatar_url, is_verified, account_type, paid_verified_until')
          .or('username.ilike.%$q%,display_name.ilike.%$q%')
          .limit(20);
      final list = [for (final r in rows) Map<String, dynamic>.from(r as Map)];
      list.sort((a, b) {
        final av = (a['is_verified'] == true ||
                (a['account_type'] ?? '').toString() == 'official')
            ? 1
            : 0;
        final bv = (b['is_verified'] == true ||
                (b['account_type'] ?? '').toString() == 'official')
            ? 1
            : 0;
        if (av != bv) return bv - av;
        return (a['username'] ?? '')
            .toString()
            .compareTo((b['username'] ?? '').toString());
      });
      return list;
    } catch (_) {
      return [];
    }
  }

  Future<List<Map<String, dynamic>>> _searchPosts(String q) async {
    try {
      final rows = await _sb
          .from('posts')
          .select(
              'id, author_id, body, image_urls, image_ratios, created_at, profiles!author_id(username, display_name, avatar_url, is_verified, account_type, paid_verified_until)')
          .ilike('body', '%$q%')
          .order('created_at', ascending: false)
          .limit(20);
      final list = [for (final r in rows) Map<String, dynamic>.from(r as Map)];
      if (list.isEmpty) return list;

      final ids = [for (final p in list) p['id'].toString()];
      final stats = <String, Map<String, dynamic>>{};
      try {
        final sr = await _sb
            .from('post_stats')
            .select('post_id, like_count')
            .inFilter('post_id', ids);
        for (final s in sr) {
          stats[s['post_id'].toString()] = Map<String, dynamic>.from(s as Map);
        }
      } catch (_) {}

      for (final p in list) {
        final s = stats[p['id'].toString()];
        p['like_count'] = (s?['like_count'] as num?)?.toInt() ?? 0;
      }

      list.sort((a, b) {
        final la = (a['like_count'] as num?)?.toInt() ?? 0;
        final lb = (b['like_count'] as num?)?.toInt() ?? 0;
        if (la != lb) return lb - la;
        return (b['created_at'] ?? '')
            .toString()
            .compareTo((a['created_at'] ?? '').toString());
      });
      return list;
    } catch (_) {
      return [];
    }
  }

  Future<List<Map<String, dynamic>>> _searchCommunities(String q) async {
    try {
      final rows = await _sb
          .from('communities')
          .select('id, name, avatar_url, is_verified, is_private')
          .eq('is_private', false)
          .ilike('name', '%$q%')
          .limit(20);
      final list = [for (final r in rows) Map<String, dynamic>.from(r as Map)];
      final ids = [for (final c in list) c['id'].toString()];
      if (ids.isNotEmpty) {
        try {
          final ov = await _sb
              .from('community_overview')
              .select('id, member_count')
              .inFilter('id', ids);
          final map = {
            for (final o in ov) o['id'].toString(): o['member_count']
          };
          for (final c in list) {
            c['member_count'] = map[c['id'].toString()] ?? 0;
          }
        } catch (_) {}
      }
      return list;
    } catch (_) {
      return [];
    }
  }

  Future<List<Map<String, dynamic>>> _searchEvents(String q) async {
    try {
      final rows = await _sb
          .from('events')
          .select('id, title, starts_at, location, cover_url')
          .ilike('title', '%$q%')
          .limit(20);
      return [for (final r in rows) Map<String, dynamic>.from(r as Map)];
    } catch (_) {
      return [];
    }
  }

  Future<void> _run(String raw) async {
    final q = _clean(raw);
    final id = ++_reqId;
    if (q.isEmpty) {
      if (mounted) {
        setState(() {
          _people = [];
          _posts = [];
          _communities = [];
          _events = [];
          _loading = false;
        });
      }
      return;
    }
    setState(() => _loading = true);
    if (q.length >= 2) unawaited(_logSearch(q));
    final results = await Future.wait([
      _searchPeople(q),
      _searchPosts(q),
      _searchCommunities(q),
      _searchEvents(q),
    ]);
    if (!mounted || id != _reqId) return;
    setState(() {
      _people = results[0];
      _posts = results[1];
      _communities = results[2];
      _events = results[3];
      _loading = false;
    });
    unawaited(_loadRelations(_people));
  }

  Future<void> _loadRelations(List<Map<String, dynamic>> people) async {
    final me = _me;
    if (people.isEmpty || me.isEmpty) return;
    final ids = [for (final p in people) p['id'].toString()];
    final officialIds = [
      for (final p in people)
        if ((p['account_type'] ?? '').toString() == 'official')
          p['id'].toString()
    ];

    final conns = Map<String, Map<String, dynamic>>.from(_conns);
    final follow = Set<String>.from(_following);

    try {
      final rows = await _sb
          .from('connections')
          .select('id, requester, addressee, status')
          .or('requester.eq.$me,addressee.eq.$me');
      for (final r in rows) {
        final other = r['requester'].toString() == me
            ? r['addressee'].toString()
            : r['requester'].toString();
        if (ids.contains(other)) {
          conns[other] = Map<String, dynamic>.from(r as Map);
        }
      }
    } catch (_) {}

    if (officialIds.isNotEmpty) {
      try {
        final rows = await _sb
            .from('follows')
            .select('following_id')
            .eq('follower_id', me)
            .inFilter('following_id', officialIds);
        follow.addAll({for (final r in rows) r['following_id'].toString()});
      } catch (_) {}
    }

    if (mounted) {
      setState(() {
        _conns
          ..clear()
          ..addAll(conns);
        _following
          ..clear()
          ..addAll(follow);
      });
    }
  }

  Future<void> _refreshConn(String id) async {
    try {
      final row = await _sb
          .from('connections')
          .select('id, requester, addressee, status')
          .or('and(requester.eq.$_me,addressee.eq.$id),and(requester.eq.$id,addressee.eq.$_me)')
          .maybeSingle();
      if (!mounted) return;
      setState(() {
        if (row != null) {
          _conns[id] = Map<String, dynamic>.from(row);
        } else {
          _conns.remove(id);
        }
      });
    } catch (_) {}
  }

  Future<void> _connTap(Map<String, dynamic> p) async {
    final id = p['id'].toString();
    if (_busy.contains(id) || _me.isEmpty) return;
    setState(() => _busy.add(id));
    try {
      final c = _conns[id];
      if (c == null) {
        await _sb
            .from('connections')
            .insert({'requester': _me, 'addressee': id});
        _toast('Request sent');
      } else if (c['status'] == 'pending' && c['addressee'] == _me) {
        await _sb
            .from('connections')
            .update({'status': 'accepted'}).eq('id', c['id']);
        _toast('Connected');
      } else if (c['status'] == 'pending') {
        await _sb.from('connections').delete().eq('id', c['id']);
        _toast('Request cancelled');
      }
      await _refreshConn(id);
    } on PostgrestException catch (e) {
      _toast(e.message);
    } catch (_) {
      _toast('Something went wrong. Try again.');
    } finally {
      if (mounted) setState(() => _busy.remove(id));
    }
  }

  Future<void> _openMessage(Map<String, dynamic> p) async {
    final id = p['id'].toString();
    if (_busy.contains(id)) return;
    setState(() => _busy.add(id));
    try {
      final cid = await _sb.rpc('start_chat', params: {'other': id});
      if (!mounted) return;
      final name =
          (p['display_name'] ?? p['username'] ?? 'V user').toString();
      await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => ChatScreen(
          conversationId: cid.toString(),
          otherId: id,
          name: name,
          avatarUrl: p['avatar_url']?.toString(),
        ),
      ));
    } catch (_) {
      _toast('Could not open chat.');
    } finally {
      if (mounted) setState(() => _busy.remove(id));
    }
  }

  Future<void> _toggleFollow(String id) async {
    if (_busy.contains(id) || _me.isEmpty) return;
    setState(() => _busy.add(id));
    final was = _following.contains(id);
    try {
      if (was) {
        await _sb
            .from('follows')
            .delete()
            .eq('follower_id', _me)
            .eq('following_id', id);
        if (mounted) setState(() => _following.remove(id));
      } else {
        await _sb.from('follows').insert({
          'follower_id': _me,
          'following_id': id,
        });
        if (mounted) setState(() => _following.add(id));
      }
    } catch (_) {
      _toast('Could not update follow.');
    } finally {
      if (mounted) setState(() => _busy.remove(id));
    }
  }

  void _openProfile(String id) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => ProfileScreen(userId: id),
    ));
  }

  void _openPost(String id) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => PostViewScreen(postId: id),
    ));
  }

  void _openCommunity(String id) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => CommunityScreen(communityId: id),
    ));
  }

  Widget _avatar(String? url, double size) {
    final has = url != null && url.isNotEmpty;
    return ClipOval(
      child: Container(
        width: size,
        height: size,
        color: const Color(0xFF1C1C1C),
        child: has
            ? Image.network(url,
                fit: BoxFit.cover,
                errorBuilder: (c, e, s) =>
                    Icon(Icons.person, color: _grey, size: size * 0.55))
            : Icon(Icons.person, color: _grey, size: size * 0.55),
      ),
    );
  }

  Widget _pill(
    String label,
    VoidCallback? onTap, {
    bool primary = false,
    bool dim = false,
  }) {
    final bg = primary ? Colors.white : const Color(0xFF141414);
    final fg = primary ? Colors.black : (dim ? _grey : Colors.white);
    final border = primary ? Colors.white : const Color(0xFF2E2E2E);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        height: 30,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(15),
          border: Border.all(color: border),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: fg,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  Widget _officialPill() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
      decoration: BoxDecoration(
        color: const Color(0x1A4CAF7A),
        borderRadius: BorderRadius.circular(6),
      ),
      child: const Text(
        'Official account',
        style: TextStyle(
          color: _officialGreen,
          fontSize: 8.5,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget? _personAction(Map<String, dynamic> p) {
    final id = p['id'].toString();
    final busy = _busy.contains(id);
    final official = (p['account_type'] ?? '').toString() == 'official';

    if (official) {
      final following = _following.contains(id);
      return _pill(
        following ? 'Following' : 'Follow',
        busy ? null : () => _toggleFollow(id),
        primary: !following,
        dim: following,
      );
    }

    final c = _conns[id];
    if (c == null) {
      return _pill('Connect', busy ? null : () => _connTap(p));
    }
    if (c['status'] == 'accepted') {
      return _pill('Message', busy ? null : () => _openMessage(p));
    }
    if (c['addressee'] == _me) {
      return _pill('Accept', busy ? null : () => _connTap(p), primary: true);
    }
    return _pill('Pending', busy ? null : () => _connTap(p), dim: true);
  }

  Widget _personTile(Map<String, dynamic> p) {
    final name = (p['display_name'] ?? p['username'] ?? 'V user').toString();
    final username = (p['username'] ?? '').toString();
    final badge = verifiedBadgeFor(p, size: 14);
    final official = (p['account_type'] ?? '').toString() == 'official';
    final action = _personAction(p);

    return InkWell(
      onTap: () => _openProfile(p['id'].toString()),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
        child: Row(children: [
          _avatar(p['avatar_url']?.toString(), 44),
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
                            fontSize: 15.5,
                            fontWeight: FontWeight.w600)),
                  ),
                  if (badge != null) ...[
                    const SizedBox(width: 4),
                    badge,
                  ],
                ]),
                if (username.isNotEmpty)
                  Text('@$username',
                      style: const TextStyle(color: _grey, fontSize: 12.5)),
                if (official)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: _officialPill(),
                  ),
              ],
            ),
          ),
          if (action != null) ...[
            const SizedBox(width: 8),
            action,
          ],
        ]),
      ),
    );
  }

  String _timeAgo(String iso) {
    final t = DateTime.tryParse(iso)?.toLocal();
    if (t == null) return '';
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return 'now';
    if (d.inMinutes < 60) return '${d.inMinutes}m';
    if (d.inHours < 24) return '${d.inHours}h';
    return '${d.inDays}d';
  }

  Widget _postTileFull(Map<String, dynamic> p) {
    final prof = p['profiles'] as Map?;
    final name =
        (prof?['display_name'] ?? prof?['username'] ?? 'V user').toString();
    final username = (prof?['username'] ?? '').toString();
    final badge = verifiedBadgeFor(prof, size: 13);
    final body = (p['body'] ?? '').toString().trim();
    final imgs = List<String>.from(p['image_urls'] ?? const []);
    final time = _timeAgo((p['created_at'] ?? '').toString());

    return InkWell(
      onTap: () => _openPost(p['id'].toString()),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            _avatar(prof?['avatar_url']?.toString(), 34),
            const SizedBox(width: 10),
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
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600)),
                    ),
                    if (badge != null) ...[
                      const SizedBox(width: 4),
                      badge,
                    ],
                  ]),
                  Row(children: [
                    if (username.isNotEmpty)
                      Text('@$username',
                          style:
                              const TextStyle(color: _grey, fontSize: 11.5)),
                    if (username.isNotEmpty && time.isNotEmpty)
                      const SizedBox(width: 6),
                    if (time.isNotEmpty)
                      Text(time,
                          style:
                              const TextStyle(color: _grey, fontSize: 11.5)),
                  ]),
                ],
              ),
            ),
          ]),
          if (body.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                body,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    color: Colors.white, fontSize: 13.5, height: 1.35),
              ),
            ),
          if (imgs.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                  width: double.infinity,
                  height: 220,
                  child: Image.network(
                    imgs.first,
                    fit: BoxFit.cover,
                    errorBuilder: (c, e, s) => Container(
                      color: const Color(0xFF1C1C1C),
                      child: const Icon(Icons.image_outlined,
                          color: _grey, size: 26),
                    ),
                  ),
                ),
              ),
            ),
        ]),
      ),
    );
  }

  Widget _communityTile(Map<String, dynamic> c) {
    final members = (c['member_count'] as num?)?.toInt() ?? 0;
    return InkWell(
      onTap: () => _openCommunity(c['id'].toString()),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
        child: Row(children: [
          CommunityAvatar(url: c['avatar_url']?.toString(), size: 40),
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
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600)),
                  ),
                  if (c['is_verified'] == true) ...[
                    const SizedBox(width: 4),
                    const VerifiedBadge(size: 13),
                  ],
                ]),
                const SizedBox(height: 2),
                Text('• ${fmtCount(members)} members',
                    style: const TextStyle(color: _grey, fontSize: 11.5)),
              ],
            ),
          ),
        ]),
      ),
    );
  }

  String _eventDate(String? iso) {
    final t = DateTime.tryParse(iso ?? '')?.toLocal();
    if (t == null) return '';
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
    ];
    final h = t.hour.toString().padLeft(2, '0');
    final m = t.minute.toString().padLeft(2, '0');
    return '${months[t.month - 1]} ${t.day} · $h:$m';
  }

  Widget _eventTile(Map<String, dynamic> e) {
    final title = (e['title'] ?? 'Event').toString();
    final date = _eventDate(e['starts_at']?.toString());
    final loc = (e['location'] ?? '').toString();
    final cover = (e['cover_url'] ?? '').toString();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
      child: Row(children: [
        cover.isNotEmpty
            ? ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Image.network(cover,
                    width: 40,
                    height: 40,
                    fit: BoxFit.cover,
                    errorBuilder: (c, e2, s) => _eventIconBox()),
              )
            : _eventIconBox(),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600)),
              if (date.isNotEmpty || loc.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  [if (date.isNotEmpty) date, if (loc.isNotEmpty) loc]
                      .join(' · '),
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: _grey, fontSize: 11.5),
                ),
              ],
            ],
          ),
        ),
      ]),
    );
  }

  Widget _eventIconBox() {
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: const Color(0xFF1C1C1C),
        borderRadius: BorderRadius.circular(10),
      ),
      child: const Icon(Icons.event_rounded, color: Colors.white70, size: 20),
    );
  }

  void _openSuggestion(Map<String, dynamic> s) {
    final kind = (s['kind'] ?? '').toString();
    final id = s['id']?.toString() ?? '';
    if (id.isEmpty) return;
    if (kind == 'person') {
      _openProfile(id);
    } else if (kind == 'post') {
      _openPost(id);
    } else if (kind == 'community') {
      _openCommunity(id);
    }
  }

  Widget _suggestionTile(Map<String, dynamic> s) {
    final kind = (s['kind'] ?? '').toString();
    final title = (s['title'] ?? '').toString();
    final subtitle = (s['subtitle'] ?? '').toString();
    final avatar = (s['avatar_url'] ?? '').toString();
    final verified = s['is_verified'] == true;

    final leading = kind == 'community'
        ? CommunityAvatar(url: avatar, size: 38)
        : kind == 'post'
            ? Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: const Color(0xFF1C1C1C),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.article_outlined,
                    color: Colors.white70, size: 19),
              )
            : _avatar(avatar, 38);

    return InkWell(
      onTap: () => _openSuggestion(s),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: Row(children: [
          leading,
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Flexible(
                    child: Text(
                      kind == 'post'
                          ? (title.isEmpty ? 'Post' : title)
                          : (title.isEmpty ? 'V user' : title),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w600),
                    ),
                  ),
                  if (verified && kind != 'post') ...[
                    const SizedBox(width: 4),
                    const VerifiedBadge(size: 12),
                  ],
                ]),
                if (subtitle.isNotEmpty)
                  Text(subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: _grey, fontSize: 11.5)),
              ],
            ),
          ),
        ]),
      ),
    );
  }

  Widget _empty(String msg) => Padding(
        padding: const EdgeInsets.all(40),
        child: Center(
          child: Text(msg,
              textAlign: TextAlign.center,
              style: const TextStyle(color: _grey)),
        ),
      );

  Widget _spinner() => const Padding(
        padding: EdgeInsets.all(40),
        child: Center(
          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
        ),
      );

  Widget _tabs() {
    const labels = ['People', 'Posts', 'Communities', 'Events'];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => setState(() => _tab = i),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Text(
                    labels[i],
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: _tab == i ? Colors.white : _grey,
                      fontSize: 14.5,
                      fontWeight:
                          _tab == i ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  List<Widget> _homeView() {
    if (_homeLoading) return [_spinner()];
    if (_suggestions.isEmpty) {
      return [_empty('Search for people, posts, or public communities.')];
    }
    return [
      const Padding(
        padding: EdgeInsets.fromLTRB(16, 14, 16, 4),
        child: Text('Suggested',
            style: TextStyle(
                color: Colors.white,
                fontSize: 14.5,
                fontWeight: FontWeight.w600)),
      ),
      for (final s in _suggestions) _suggestionTile(s),
    ];
  }

  List<Widget> _tabView() {
    final q = _q.text.trim();
    if (_loading &&
        _people.isEmpty &&
        _posts.isEmpty &&
        _communities.isEmpty &&
        _events.isEmpty) {
      return [_spinner()];
    }

    switch (_tab) {
      case 0:
        if (_people.isEmpty) return [_empty('No people for "$q".')];
        return [for (final p in _people) _personTile(p)];
      case 1:
        if (_posts.isEmpty) return [_empty('No posts for "$q".')];
        return [for (final p in _posts) _postTileFull(p)];
      case 2:
        if (_communities.isEmpty) {
          return [_empty('No public communities for "$q".')];
        }
        return [for (final c in _communities) _communityTile(c)];
      default:
        if (_events.isEmpty) return [_empty('No events for "$q".')];
        return [for (final e in _events) _eventTile(e)];
    }
  }

  @override
  Widget build(BuildContext context) {
    final searching = _clean(_q.text).isNotEmpty;
    return Material(
      color: Colors.black,
      child: SafeArea(
        bottom: false,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 12, 16, 4),
            child: Row(children: [
              if (Navigator.of(context).canPop())
                IconButton(
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const Icon(Icons.arrow_back, color: Colors.white),
                )
              else
                const SizedBox(width: 8),
              Expanded(
            child: Container(
              height: 52,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                color: _dark,
                borderRadius: BorderRadius.circular(28),
              ),
              child: Row(children: [
                const Icon(Icons.search, color: _grey, size: 26),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _q,
                    focusNode: _focus,
                    onChanged: _onChanged,
                    cursorColor: Colors.white,
                    style: const TextStyle(color: Colors.white, fontSize: 17),
                    decoration: const InputDecoration(
                      border: InputBorder.none,
                      hintText: 'Search on V...',
                      hintStyle: TextStyle(color: _grey, fontSize: 17),
                    ),
                  ),
                ),
                if (_q.text.isNotEmpty)
                  GestureDetector(
                    onTap: () {
                      _q.clear();
                      _onChanged('');
                    },
                    child: const Icon(Icons.close, color: _grey, size: 22),
                  ),
              ]),
            ),
            ),
            ]),
          ),
          if (searching) _tabs(),
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => FocusScope.of(context).unfocus(),
              child: ListView(
                padding: const EdgeInsets.only(bottom: 30),
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                children: searching ? _tabView() : _homeView(),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}