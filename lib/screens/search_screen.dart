import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'community_screen.dart';
import 'community_widgets.dart' show CommunityAvatar, fmtCount;
import 'post_view_screen.dart';
import 'profile_screen.dart';
import 'verified_badge.dart';

const _grey = Color(0xFF8A8A8A);
const _dark = Color(0xFF111111);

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
  List<Map<String, dynamic>> _suggested = [];

  bool _loading = false;
  List<Map<String, dynamic>> _people = [];
  List<Map<String, dynamic>> _posts = [];
  List<Map<String, dynamic>> _communities = [];

  @override
  void initState() {
    super.initState();
    _loadHome();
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
      final me = _sb.auth.currentUser?.id;
      final rows = await _sb
          .from('profiles')
          .select(
              'id, username, display_name, avatar_url, is_verified, account_type, paid_verified_until, game_tags')
          .limit(120);
      final all = List<Map<String, dynamic>>.from(rows)
          .where((p) =>
              p['id'] != me && (p['username'] ?? '').toString().isNotEmpty)
          .toList();
      final verified = all.where((p) => p['is_verified'] == true).toList();
      final suggested = (verified.isNotEmpty ? verified : all).take(5).toList();
      if (!mounted) return;
      setState(() {
        _suggested = suggested;
        _homeLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _homeLoading = false);
    }
  }

  void _onChanged(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () => _run(v));
  }

  Future<List<Map<String, dynamic>>> _searchPeople(String q) async {
    try {
      final rows = await _sb
          .from('profiles')
          .select(
              'id, username, display_name, avatar_url, is_verified, account_type, paid_verified_until')
          .or('username.ilike.%$q%,display_name.ilike.%$q%')
          .limit(20);
      return [for (final r in rows) Map<String, dynamic>.from(r as Map)];
    } catch (_) {
      return [];
    }
  }

  Future<List<Map<String, dynamic>>> _searchPosts(String q) async {
    try {
      final rows = await _sb
          .from('posts')
          .select(
              'id, author_id, body, image_urls, created_at, profiles!author_id(username, display_name, avatar_url, is_verified, account_type, paid_verified_until)')
          .ilike('body', '%$q%')
          .order('created_at', ascending: false)
          .limit(20);
      return [for (final r in rows) Map<String, dynamic>.from(r as Map)];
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

  Future<void> _run(String raw) async {
    final q = _clean(raw);
    final id = ++_reqId;
    if (q.isEmpty) {
      if (mounted) {
        setState(() {
          _people = [];
          _posts = [];
          _communities = [];
          _loading = false;
        });
      }
      return;
    }
    setState(() => _loading = true);
    final results = await Future.wait([
      _searchPeople(q),
      _searchPosts(q),
      _searchCommunities(q),
    ]);
    if (!mounted || id != _reqId) return;
    setState(() {
      _people = results[0];
      _posts = results[1];
      _communities = results[2];
      _loading = false;
    });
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

  Widget _title(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 22, 16, 8),
        child: Text(t,
            style: const TextStyle(
                color: Colors.white, fontSize: 20, fontWeight: FontWeight.w600)),
      );

  Widget _personTile(Map<String, dynamic> p) {
    final name = (p['display_name'] ?? p['username'] ?? 'V user').toString();
    final username = (p['username'] ?? '').toString();
    final badge = verifiedBadgeFor(p, size: 16);
    return InkWell(
      onTap: () => _openProfile(p['id'].toString()),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(children: [
          _avatar(p['avatar_url']?.toString(), 52),
          const SizedBox(width: 14),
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
                            fontSize: 17,
                            fontWeight: FontWeight.w600)),
                  ),
                  if (badge != null) ...[
                    const SizedBox(width: 5),
                    badge,
                  ],
                ]),
                if (username.isNotEmpty)
                  Text('@$username',
                      style: const TextStyle(color: _grey, fontSize: 14)),
              ],
            ),
          ),
        ]),
      ),
    );
  }

  Widget _postTile(Map<String, dynamic> p) {
    final prof = p['profiles'] as Map?;
    final name =
        (prof?['display_name'] ?? prof?['username'] ?? 'V user').toString();
    final body = (p['body'] ?? '').toString().trim();
    final imgs = List<String>.from(p['image_urls'] ?? const []);
    final badge = verifiedBadgeFor(prof, size: 15);
    return InkWell(
      onTap: () => _openPost(p['id'].toString()),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _avatar(prof?['avatar_url']?.toString(), 42),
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
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600)),
                  ),
                  if (badge != null) ...[
                    const SizedBox(width: 4),
                    badge,
                  ],
                ]),
                if (body.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    body.replaceAll('\n', ' '),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: Colors.white70, fontSize: 14, height: 1.3),
                  ),
                ],
              ],
            ),
          ),
          if (imgs.isNotEmpty) ...[
            const SizedBox(width: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.network(
                imgs.first,
                width: 52,
                height: 52,
                fit: BoxFit.cover,
                errorBuilder: (c, e, s) => Container(
                  width: 52,
                  height: 52,
                  color: const Color(0xFF1C1C1C),
                  child: const Icon(Icons.image_outlined,
                      color: _grey, size: 22),
                ),
              ),
            ),
          ],
        ]),
      ),
    );
  }

  Widget _communityTile(Map<String, dynamic> c) {
    final members = (c['member_count'] as num?)?.toInt() ?? 0;
    return InkWell(
      onTap: () => _openCommunity(c['id'].toString()),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(children: [
          CommunityAvatar(url: c['avatar_url']?.toString(), size: 48),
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
                            fontSize: 15.5,
                            fontWeight: FontWeight.w600)),
                  ),
                  if (c['is_verified'] == true) ...[
                    const SizedBox(width: 4),
                    const VerifiedBadge(size: 15),
                  ],
                ]),
                const SizedBox(height: 2),
                Text('• ${fmtCount(members)} members',
                    style: const TextStyle(color: _grey, fontSize: 12.5)),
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

  List<Widget> _content() {
    if (_clean(_q.text).isEmpty) {
      if (_homeLoading) return [_spinner()];
      if (_suggested.isEmpty) {
        return [
          _empty('Search for people, posts, or public communities.')
        ];
      }
      return [
        _title('Suggested accounts'),
        for (final p in _suggested) _personTile(p),
      ];
    }

    if (_loading && _people.isEmpty && _posts.isEmpty && _communities.isEmpty) {
      return [_spinner()];
    }
    if (_people.isEmpty && _posts.isEmpty && _communities.isEmpty) {
      return [_empty('No results for "${_q.text.trim()}".')];
    }
    return [
      if (_people.isNotEmpty) _title('People'),
      for (final p in _people) _personTile(p),
      if (_posts.isNotEmpty) _title('Posts'),
      for (final p in _posts) _postTile(p),
      if (_communities.isNotEmpty) _title('Public communities'),
      for (final c in _communities) _communityTile(c),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black,
      child: SafeArea(
        bottom: false,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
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
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => FocusScope.of(context).unfocus(),
              child: ListView(
                padding: const EdgeInsets.only(bottom: 30),
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                children: _content(),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}