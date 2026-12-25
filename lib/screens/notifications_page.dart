import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'home_widgets.dart' show VAvatar;
import 'post_view_screen.dart';
import 'profile_screen.dart';
import 'verified_badge.dart';

const _grey = Color(0xFF8A8A8A);
const _soft = Color(0xFFD5DAE3);
const _card = Color(0xFF111111);
const _line = Color(0xFF242424);

String _ago(String iso) {
  final t = DateTime.tryParse(iso)?.toLocal();
  if (t == null) return '';

  final d = DateTime.now().difference(t);
  if (d.inMinutes < 1) return 'now';
  if (d.inMinutes < 60) return '${d.inMinutes}m';
  if (d.inHours < 24) return '${d.inHours}h';
  return '${d.inDays}d';
}

String? _pick(Map? m, List<String> keys) {
  if (m == null) return null;
  for (final k in keys) {
    final v = m[k];
    if (v is String && v.trim().isNotEmpty) return v.trim();
    if (v is List && v.isNotEmpty && v.first is String) {
      final s = (v.first as String).trim();
      if (s.isNotEmpty) return s;
    }
  }
  return null;
}

const _imgKeys = [
  'image_urls',
  'image_url',
  'media_url',
  'thumbnail_url',
  'thumbnail',
  'image',
  'media',
  'cover_url',
  'images',
  'media_urls',
];
const _titleKeys = ['title', 'caption', 'content', 'text', 'body'];
const _commentKeys = ['content', 'text', 'body', 'comment'];

class NotificationsPage extends StatefulWidget {
  const NotificationsPage({super.key});

  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  final _sb = Supabase.instance.client;

  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _list = [];
  Map<String, Map<String, dynamic>> _posts = {};
  Map<String, String> _comments = {};
  int _tab = 0; // 0 = All, 1 = Mentions
  final Set<String> _expanded = {};

  @override
  void initState() {
    super.initState();
    _load();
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

  Future<void> _load() async {
    final uid = _sb.auth.currentUser?.id;
    if (uid == null) {
      if (mounted) setState(() => _loading = false);
      return;
    }

    try {
      final rows = await _sb
          .from('notifications')
          .select(
            'id, actor_id, type, post_id, read, created_at, '
            'profiles!actor_id(username, display_name, avatar_url, '
            'is_verified, account_type, paid_verified_until)',
          )
          .eq('user_id', uid)
          .order('created_at', ascending: false)
          .limit(80);

      final list = [
        for (final r in rows) Map<String, dynamic>.from(r as Map),
      ];

      for (final n in list) {
        n['_new'] = n['read'] != true;
      }
      if (list.any((n) => n['_new'] == true)) {
        try {
          await _sb
              .from('notifications')
              .update({'read': true})
              .eq('user_id', uid)
              .eq('read', false);
        } catch (_) {}
      }

      // Important: do not treat admin_broadcast message text as a post UUID.
      final postIds = <String>{
        for (final n in list)
          if (n['post_id'] != null && n['type'] != 'admin_broadcast')
            n['post_id'].toString(),
      }.toList();

      final posts = <String, Map<String, dynamic>>{};
      final comments = <String, String>{};

      if (postIds.isNotEmpty) {
        try {
          final pr = await _sb
              .from('posts')
              .select('*')
              .or(postIds.map((i) => 'id.eq.$i').join(','));
          for (final p in pr) {
            final m = Map<String, dynamic>.from(p as Map);
            posts[m['id'].toString()] = m;
          }
        } catch (_) {}

        if (list.any((n) =>
            n['type'] == 'comment' || n['type'] == 'mention')) {
          try {
            final cr = await _sb
                .from('comments')
                .select('*')
                .or(postIds.map((i) => 'post_id.eq.$i').join(','))
                .order('created_at', ascending: false)
                .limit(200);
            for (final n in list) {
              if (n['type'] != 'comment' && n['type'] != 'mention') continue;
              for (final c in cr) {
                final m = Map<String, dynamic>.from(c as Map);
                final who =
                    (m['user_id'] ?? m['author_id'] ?? m['profile_id'])
                        .toString();
                if (m['post_id'].toString() == n['post_id'].toString() &&
                    who == n['actor_id'].toString()) {
                  final t = _pick(m, _commentKeys);
                  if (t != null) comments[n['id'].toString()] = t;
                  break;
                }
              }
            }
          } catch (_) {}
        }
      }

      if (!mounted) return;
      setState(() {
        _list = list;
        _posts = posts;
        _comments = comments;
        _error = null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _refresh() => _load();

  Future<void> _markAllRead() async {
    final uid = _sb.auth.currentUser?.id;
    if (uid == null) return;
    setState(() {
      for (final n in _list) {
        n['_new'] = false;
        n['read'] = true;
      }
    });
    try {
      await _sb
          .from('notifications')
          .update({'read': true})
          .eq('user_id', uid)
          .eq('read', false);
    } catch (_) {
      _toast('Could not update. Try again.');
    }
  }

  Future<void> _deleteAll() async {
    final uid = _sb.auth.currentUser?.id;
    if (uid == null || _list.isEmpty) return;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A1A),
        title: const Text('Delete all notifications?',
            style: TextStyle(color: Colors.white, fontSize: 18)),
        content: const Text('This can\'t be undone.',
            style: TextStyle(color: _grey)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel', style: TextStyle(color: Colors.white)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete', style: TextStyle(color: _soft)),
          ),
        ],
      ),
    );
    if (ok != true) return;

    try {
      await _sb.from('notifications').delete().eq('user_id', uid);
      if (!mounted) return;
      setState(() {
        _list = [];
        _expanded.clear();
      });
    } catch (_) {
      _toast('Could not delete. Try again.');
    }
  }

  Future<void> _deleteOne(Map<String, dynamic> n) async {
    final id = n['id'];
    setState(() => _list.removeWhere((x) => x['id'] == id));
    try {
      await _sb.from('notifications').delete().eq('id', id);
    } catch (_) {
      _toast('Could not delete. Try again.');
      _load();
    }
  }

  void _openProfile(String id) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => ProfileScreen(userId: id),
    ));
  }

  void _open(Map<String, dynamic> n) {
    // Admin broadcasts are read-only and must never be clickable.
    if (n['type'] == 'admin_broadcast') return;

    final postId = n['post_id'];
    if (postId != null && n['type'] != 'follow' && n['type'] != 'connect') {
      Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => PostViewScreen(postId: postId.toString()),
      ));
      return;
    }
    _openProfile(n['actor_id'].toString());
  }

  String _name(Map<String, dynamic> n) {
    final p = n['profiles'] as Map?;
    return (p?['display_name'] ?? p?['username'] ?? 'V user').toString();
  }

  List<InlineSpan> _badgeSpan(Map<String, dynamic> n, {double size = 15}) {
    final b = verifiedBadgeFor(n['profiles'] as Map?, size: size);
    if (b == null) return const [];

    return [
      WidgetSpan(
        alignment: PlaceholderAlignment.middle,
        child: Padding(
          padding: const EdgeInsets.only(left: 4),
          child: b,
        ),
      ),
    ];
  }

  Map<String, dynamic>? _post(Map<String, dynamic> n) =>
      n['post_id'] == null ? null : _posts[n['post_id'].toString()];

  String? _postTitle(Map<String, dynamic> n) {
    final t = _pick(_post(n), _titleKeys);
    if (t == null) return null;
    final one = t.replaceAll('\n', ' ');
    return one.length > 28 ? '${one.substring(0, 28)}...' : one;
  }

  Widget _thumb(Map<String, dynamic>? post, double size) {
    if (post == null) return const SizedBox.shrink();
    final img = _pick(post, _imgKeys);
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.24),
      child: Container(
        width: size,
        height: size,
        color: const Color(0xFF1C1C1C),
        child: img == null
            ? Icon(Icons.image_outlined, color: _grey, size: size * 0.45)
            : Image.network(
                img,
                fit: BoxFit.cover,
                errorBuilder: (c, e, s) =>
                    Icon(Icons.image_outlined, color: _grey, size: size * 0.45),
              ),
      ),
    );
  }

  Widget _avatarBadge(Map<String, dynamic> n) {
    final p = n['profiles'] as Map?;
    IconData icon;
    switch (n['type']) {
      case 'like':
        icon = Icons.favorite;
        break;
      case 'comment':
        icon = Icons.chat_bubble;
        break;
      case 'follow':
      case 'connect':
        icon = Icons.person_add;
        break;
      case 'mention':
        icon = Icons.alternate_email;
        break;
      case 'message':
        icon = Icons.mail;
        break;
      case 'repost':
        icon = Icons.sync;
        break;
      case 'community':
        icon = Icons.hub;
        break;
      default:
        icon = Icons.notifications;
    }
    return SizedBox(
      width: 52,
      height: 52,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          VAvatar(url: p?['avatar_url']?.toString(), size: 48),
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                color: const Color(0xFF2A2F3A),
                shape: BoxShape.circle,
                border: Border.all(color: _card, width: 2),
              ),
              child: Icon(icon, size: 12, color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }

  Widget _shell({required Widget child, VoidCallback? onTap}) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
        child: Material(
          color: _card,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: _line),
          ),
          child: InkWell(
            onTap: onTap,
            child: Padding(padding: const EdgeInsets.all(14), child: child),
          ),
        ),
      );

  Widget _sectionTitle(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 12),
        child: Text(t,
            style: const TextStyle(
                color: Colors.white, fontSize: 19, fontWeight: FontWeight.w600)),
      );

  Widget _menu(Map<String, dynamic> n) => PopupMenuButton<String>(
        icon: const Icon(Icons.more_horiz, color: _grey),
        padding: EdgeInsets.zero,
        color: const Color(0xFF1A1A1A),
        onSelected: (_) => _deleteOne(n),
        itemBuilder: (_) => const [
          PopupMenuItem(
            value: 'delete',
            child: Text('Delete', style: TextStyle(color: Colors.white)),
          ),
        ],
      );

  // Special, taller, non-clickable broadcast card
  Widget _broadcastCard(Map<String, dynamic> n, {bool menu = true}) {
    final message = (n['post_id'] ?? '').toString();
    final ago = _ago((n['created_at'] ?? '').toString());

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 14),
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFF161616),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: Colors.white.withOpacity(0.45),
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.white.withOpacity(0.06),
              blurRadius: 14,
              spreadRadius: 1,
            ),
          ],
        ),
        padding: const EdgeInsets.fromLTRB(18, 16, 12, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: Colors.white.withOpacity(0.28),
                    ),
                  ),
                  child: const Icon(
                    Icons.campaign_rounded,
                    color: Colors.white,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'OFFICIAL ANNOUNCEMENT',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.1,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'V Admin • $ago',
                        style: const TextStyle(
                          color: _grey,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ),
                ),
                if (menu) _menu(n),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              message.isEmpty ? '(No message)' : message,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 16.5,
                fontWeight: FontWeight.w500,
                height: 1.45,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _single(Map<String, dynamic> n, {bool menu = true}) {
    final type = n['type'].toString();

    // Special non-clickable broadcast layout
    if (type == 'admin_broadcast') {
      return _broadcastCard(n, menu: menu);
    }

    final ago = _ago((n['created_at'] ?? '').toString());
    final title = _postTitle(n);
    final post = _post(n);

    String action;
    String? sub;
    switch (type) {
      case 'like':
        action = title != null
            ? ' liked your post "$title"'
            : ' liked your post';
        break;
      case 'comment':
        action = ' commented on your post';
        final c = _comments[n['id'].toString()];
        if (c != null) {
          sub = '"${c.length > 60 ? '${c.substring(0, 60)}...' : c}"';
        }
        break;
      case 'mention':
        action = ' mentioned you';
        final c = _comments[n['id'].toString()];
        if (c != null) {
          sub = '"${c.length > 60 ? '${c.substring(0, 60)}...' : c}"';
        }
        break;
      case 'follow':
      case 'connect':
        action = ' connected with you';
        break;
      case 'repost':
        action = ' reposted your post';
        break;
      case 'message':
        action = ' sent you a message';
        break;
      case 'community':
        action = ' invited you to a community';
        break;
      default:
        action = ' sent you a notification';
    }

    final timeSpan = TextSpan(
      text: ' \u2022 $ago',
      style: const TextStyle(
          color: _grey, fontSize: 13, fontWeight: FontWeight.w400),
    );

    return _shell(
      onTap: () => _open(n),
      child: Row(
        children: [
          _avatarBadge(n),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(children: [
                    TextSpan(
                      text: _name(n),
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    ..._badgeSpan(n),
                    TextSpan(text: action),
                    if (sub == null) timeSpan,
                  ]),
                  style: const TextStyle(
                      color: Colors.white, fontSize: 15, height: 1.3),
                ),
                if (sub != null) ...[
                  const SizedBox(height: 3),
                  Text.rich(
                    TextSpan(children: [
                      TextSpan(text: sub),
                      timeSpan,
                    ]),
                    style: const TextStyle(color: _grey, fontSize: 13.5),
                  ),
                ],
              ],
            ),
          ),
          if (post != null) ...[
            const SizedBox(width: 10),
            _thumb(post, 54),
          ],
          if (menu) ...[
            const SizedBox(width: 2),
            _menu(n),
          ],
        ],
      ),
    );
  }

  Widget _stackedThumbs(List<Map<String, dynamic>> g) {
    final seen = <String>{};
    final posts = <Map<String, dynamic>>[];
    for (final n in g) {
      final id = n['post_id']?.toString();
      final p = _post(n);
      if (id == null || p == null || !seen.add(id)) continue;
      posts.add(p);
      if (posts.length == 4) break;
    }
    if (posts.isEmpty) return const SizedBox.shrink();
    const size = 36.0;
    const step = 22.0;
    return SizedBox(
      width: size + step * (posts.length - 1),
      height: size,
      child: Stack(
        children: [
          for (var i = 0; i < posts.length; i++)
            Positioned(
              left: i * step,
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: _card, width: 2),
                ),
                child: _thumb(posts[i], size - 4),
              ),
            ),
        ],
      ),
    );
  }

  Widget _groupCard(List<Map<String, dynamic>> g) {
    final first = g.first;
    final actor = first['actor_id'].toString();
    final open = _expanded.contains(actor);
    final ago = _ago((first['created_at'] ?? '').toString());
    final others = g.length - 1;

    return _shell(
      onTap: () => _open(first),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _avatarBadge(first),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text.rich(
                      TextSpan(children: [
                        TextSpan(
                          text: _name(first),
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        ..._badgeSpan(first),
                        TextSpan(text: ' liked ${g.length} of your posts'),
                      ]),
                      style: const TextStyle(
                          color: Colors.white, fontSize: 15, height: 1.3),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'your latest post and $others other '
                      '${others == 1 ? 'post' : 'posts'} \u2022 $ago ago',
                      style: const TextStyle(color: _grey, fontSize: 13.5),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _stackedThumbs(g),
            ],
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: GestureDetector(
              onTap: () => setState(() {
                open ? _expanded.remove(actor) : _expanded.add(actor);
              }),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFF3A3A3A)),
                ),
                child: Text(open ? 'Hide' : 'View all',
                    style: const TextStyle(color: Colors.white, fontSize: 14)),
              ),
            ),
          ),
          if (open)
            for (final n in g)
              InkWell(
                onTap: () => _open(n),
                child: Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Row(children: [
                    _thumb(_post(n), 40),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        _postTitle(n) ?? 'Your post',
                        overflow: TextOverflow.ellipsis,
                        style:
                            const TextStyle(color: Colors.white, fontSize: 14.5),
                      ),
                    ),
                    Text(_ago((n['created_at'] ?? '').toString()),
                        style: const TextStyle(color: _grey, fontSize: 12.5)),
                  ]),
                ),
              ),
        ],
      ),
    );
  }

  List<Widget> _newSection(List<Map<String, dynamic>> items) {
    final out = <Widget>[];
    final seen = <String>{};
    for (final n in items) {
      if (n['type'] == 'like') {
        final a = n['actor_id'].toString();
        if (!seen.add(a)) continue;
        final g = items
            .where((x) =>
                x['type'] == 'like' && x['actor_id'].toString() == a)
            .toList();
        out.add(g.length > 1 ? _groupCard(g) : _single(g.first, menu: false));
      } else {
        out.add(_single(n, menu: false));
      }
    }
    return out;
  }

  Widget _tabs() {
    Widget chip(String label, int i) {
      final on = _tab == i;
      return GestureDetector(
        onTap: () => setState(() => _tab = i),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
          decoration: BoxDecoration(
            color: on ? const Color(0xFF2A2A2A) : Colors.transparent,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(label,
              style: TextStyle(
                  color: on ? Colors.white : _grey,
                  fontSize: 14.5,
                  fontWeight: FontWeight.w500)),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: _card,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: _line),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [chip('All', 0), chip('Mentions', 1)],
          ),
        ),
      ),
    );
  }

  Widget _body() {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
      );
    }

    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.all(32),
        child: Center(
          child: Text(
            'Could not load notifications.\n\n$_error',
            textAlign: TextAlign.center,
            style: const TextStyle(color: _grey, fontSize: 12),
          ),
        ),
      );
    }

    final shown = _tab == 0
        ? _list
        : _list.where((n) => n['type'] == 'mention').toList();
    final fresh = shown.where((n) => n['_new'] == true).toList();
    final older = shown.where((n) => n['_new'] != true).toList();

    final children = <Widget>[
      if (shown.isEmpty)
        Padding(
          padding: const EdgeInsets.all(48),
          child: Center(
            child: Text(
              _tab == 0 ? 'No notifications yet.' : 'No mentions yet.',
              style: const TextStyle(color: _grey),
            ),
          ),
        ),
      if (fresh.isNotEmpty) ...[
        _sectionTitle('New'),
        ..._newSection(fresh),
      ],
      if (older.isNotEmpty) ...[
        _sectionTitle('Earlier'),
        for (final n in older) _single(n),
      ],
    ];

    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 30),
        children: children,
      ),
    );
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
          'Notifications',
          style: TextStyle(color: Colors.white, fontSize: 17),
        ),
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert, color: Colors.white),
            color: const Color(0xFF1A1A1A),
            onSelected: (v) {
              if (v == 'read') _markAllRead();
              if (v == 'delete') _deleteAll();
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'read',
                child: Text('Mark all as read',
                    style: TextStyle(color: Colors.white)),
              ),
              PopupMenuItem(
                value: 'delete',
                child: Text('Delete all', style: TextStyle(color: _soft)),
              ),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          _tabs(),
          const Divider(height: 1, color: _line),
          Expanded(child: _body()),
        ],
      ),
    );
  }
}