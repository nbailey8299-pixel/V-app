import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'community_screen.dart';
import 'home_widgets.dart' show VAvatar;
import 'offline_cache.dart';
import 'post_view_screen.dart';
import 'profile_screen.dart';
import 'verified_badge.dart';

const _grey = Color(0xFF8A8A8A);
const _soft = Color(0xFFD5DAE3);
const _card = Color(0xFF111111);
const _line = Color(0xFF242424);
const _dot = Color(0xFF4DA3FF);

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
const _titleKeys = ['body', 'title', 'caption', 'content', 'text'];
const _commentKeys = ['body', 'content', 'text'];

bool _hasMedia(Map? post) {
  if (post == null) return false;
  if (_pick(post, _imgKeys) != null) return true;
  final video = post['video_url'];
  if (video is String && video.trim().isNotEmpty) return true;
  final audio = post['audio_url'];
  if (audio is String && audio.trim().isNotEmpty) return true;
  return false;
}

class NotificationsPage extends StatefulWidget {
  const NotificationsPage({super.key});

  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  final _sb = Supabase.instance.client;

  bool _loading = true;
  bool _failed = false;
  List<Map<String, dynamic>> _list = [];
  Map<String, Map<String, dynamic>> _posts = {};
  Map<String, String> _comments = {};
  int _tab = 0;
  final Set<String> _expanded = {};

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

  bool _isPostType(String type) =>
      type == 'like' ||
      type == 'comment' ||
      type == 'mention' ||
      type == 'repost';

  Future<void> _loadCache() async {
    try {
      final cachedList = await OfflineCache.loadList('notifications_list');
      final cachedPostsRaw = await OfflineCache.load('notifications_posts');
      final cachedCommentsRaw =
          await OfflineCache.load('notifications_comments');

      final posts = <String, Map<String, dynamic>>{};
      if (cachedPostsRaw is Map) {
        for (final e in cachedPostsRaw.entries) {
          final v = e.value;
          if (v is Map) {
            posts[e.key.toString()] = Map<String, dynamic>.from(v);
          }
        }
      }

      final comments = <String, String>{};
      if (cachedCommentsRaw is Map) {
        for (final e in cachedCommentsRaw.entries) {
          comments[e.key.toString()] = e.value.toString();
        }
      }

      if (!mounted) return;
      if (cachedList.isNotEmpty) {
        setState(() {
          _list = cachedList;
          _posts = posts;
          _comments = comments;
          _loading = false;
          _failed = false;
        });
      }
    } catch (_) {}
  }

  Future<List<Map<String, dynamic>>> _fetchRows(String uid) async {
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
          .limit(100);
      return [for (final r in rows) Map<String, dynamic>.from(r as Map)];
    } catch (_) {
      final rows = await _sb
          .from('notifications')
          .select('id, actor_id, type, post_id, read, created_at')
          .eq('user_id', uid)
          .order('created_at', ascending: false)
          .limit(100);
      final list = [for (final r in rows) Map<String, dynamic>.from(r as Map)];
      final actorIds = {
        for (final n in list)
          if (n['actor_id'] != null) n['actor_id'].toString()
      }.toList();
      if (actorIds.isNotEmpty) {
        try {
          final profs = await _sb
              .from('profiles')
              .select(
                  'id, username, display_name, avatar_url, is_verified, account_type, paid_verified_until')
              .inFilter('id', actorIds);
          final map = {
            for (final p in profs) p['id'].toString(): p,
          };
          for (final n in list) {
            final aid = n['actor_id']?.toString();
            if (aid != null && map.containsKey(aid)) {
              n['profiles'] = map[aid];
            }
          }
        } catch (_) {}
      }
      return list;
    }
  }

  Future<void> _load() async {
    final uid = _sb.auth.currentUser?.id;
    if (uid == null) {
      await _loadCache();
      if (mounted) {
        setState(() {
          _loading = false;
          _failed = false;
        });
      }
      return;
    }

    if (_list.isEmpty) {
      await _loadCache();
    }

    try {
      final list = await _fetchRows(uid);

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

      final postIds = <String>{
        for (final n in list)
          if (n['post_id'] != null &&
              _isPostType((n['type'] ?? '').toString()))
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

        if (list.any((n) {
          final t = (n['type'] ?? '').toString();
          return t == 'comment' || t == 'mention';
        })) {
          try {
            final cr = await _sb
                .from('comments')
                .select('*')
                .or(postIds.map((i) => 'post_id.eq.$i').join(','))
                .order('created_at', ascending: false)
                .limit(200);
            for (final n in list) {
              final t = (n['type'] ?? '').toString();
              if (t != 'comment' && t != 'mention') continue;
              for (final c in cr) {
                final m = Map<String, dynamic>.from(c as Map);
                final who = (m['author_id'] ??
                        m['user_id'] ??
                        m['profile_id'] ??
                        '')
                    .toString();
                if (m['post_id'].toString() == n['post_id'].toString() &&
                    who == n['actor_id'].toString()) {
                  final txt = _pick(m, _commentKeys);
                  if (txt != null) comments[n['id'].toString()] = txt;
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
        _failed = false;
        _loading = false;
      });

      await OfflineCache.save('notifications_list', list);
      await OfflineCache.save('notifications_posts', posts);
      await OfflineCache.save('notifications_comments', comments);
    } catch (_) {
      if (!mounted) return;
      if (_list.isNotEmpty) {
        setState(() {
          _failed = false;
          _loading = false;
        });
      } else {
        setState(() {
          _failed = true;
          _loading = false;
        });
      }
    }
  }

  Future<void> _markAllRead() async {
    final uid = _sb.auth.currentUser?.id;
    if (uid == null) return;
    setState(() {
      for (final n in _list) {
        n['_new'] = false;
        n['read'] = true;
      }
    });
    await OfflineCache.save('notifications_list', _list);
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

  Future<void> _deleteIds(List<String> ids) async {
    if (ids.isEmpty) return;
    final removed = <Map<String, dynamic>>[];
    setState(() {
      for (final id in ids) {
        final i = _list.indexWhere((x) => x['id'].toString() == id);
        if (i != -1) {
          removed.add(_list[i]);
          _list.removeAt(i);
        }
        _expanded.removeWhere((e) => e.contains(id));
      }
    });
    await OfflineCache.save('notifications_list', _list);
    try {
      await _sb.from('notifications').delete().inFilter('id', ids);
    } catch (_) {
      _toast('Could not delete. Try again.');
      if (mounted && removed.isNotEmpty) {
        setState(() => _list.addAll(removed));
        await OfflineCache.save('notifications_list', _list);
      }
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

    final backup = List<Map<String, dynamic>>.from(_list);
    setState(() {
      _list = [];
      _expanded.clear();
    });
    await OfflineCache.save('notifications_list', _list);
    try {
      await _sb.from('notifications').delete().eq('user_id', uid);
    } catch (_) {
      _toast('Could not delete. Try again.');
      if (mounted) {
        setState(() {
          _list = backup;
        });
        await OfflineCache.save('notifications_list', _list);
      }
    }
  }

  void _openProfile(String id) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => ProfileScreen(userId: id),
    ));
  }

  void _open(Map<String, dynamic> n) {
    final type = (n['type'] ?? '').toString();
    if (type == 'admin_broadcast') return;

    final postId = n['post_id']?.toString();

    if (type == 'community' && postId != null && postId.isNotEmpty) {
      Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => CommunityScreen(communityId: postId),
      ));
      return;
    }

    if (_isPostType(type) && postId != null && postId.isNotEmpty) {
      Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => PostViewScreen(postId: postId),
      ));
      return;
    }

    final actor = n['actor_id']?.toString();
    if (actor != null && actor.isNotEmpty) {
      _openProfile(actor);
    }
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

  String? _postPreview(Map<String, dynamic> n, {int max = 42}) {
    final t = _pick(_post(n), _titleKeys);
    if (t == null) return null;
    final one = t.replaceAll('\n', ' ').trim();
    if (one.isEmpty) return null;
    return one.length > max ? '${one.substring(0, max)}...' : one;
  }

  Widget _mediaThumb(Map<String, dynamic>? post, double size) {
    if (!_hasMedia(post)) return const SizedBox.shrink();
    final img = _pick(post, _imgKeys);
    final video = post?['video_url'];
    final audio = post?['audio_url'];

    Widget child;
    if (img != null) {
      child = Image.network(
        img,
        fit: BoxFit.cover,
        errorBuilder: (c, e, s) =>
            Icon(Icons.image_outlined, color: _grey, size: size * 0.42),
      );
    } else if (video is String && video.trim().isNotEmpty) {
      child = Icon(Icons.play_circle_outline,
          color: Colors.white, size: size * 0.48);
    } else if (audio is String && audio.trim().isNotEmpty) {
      child = Icon(Icons.mic_none_rounded,
          color: Colors.white, size: size * 0.48);
    } else {
      return const SizedBox.shrink();
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.24),
      child: Container(
        width: size,
        height: size,
        color: const Color(0xFF1C1C1C),
        child: child,
      ),
    );
  }

  Widget _avatarBadge(Map<String, dynamic> n) {
    final p = n['profiles'] as Map?;
    final type = (n['type'] ?? '').toString();
    IconData icon;
    switch (type) {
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
      case 'connect_accepted':
        icon = Icons.how_to_reg;
        break;
      case 'connect_rejected':
        icon = Icons.person_remove;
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
      width: 50,
      height: 50,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          VAvatar(url: p?['avatar_url']?.toString(), size: 46),
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                color: const Color(0xFF2A2F3A),
                shape: BoxShape.circle,
                border: Border.all(color: _card, width: 2),
              ),
              child: Icon(icon, size: 11, color: Colors.white),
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
            child: Padding(padding: const EdgeInsets.all(13), child: child),
          ),
        ),
      );

  Widget _sectionTitle(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 10),
        child: Text(t,
            style: const TextStyle(
                color: Colors.white, fontSize: 18, fontWeight: FontWeight.w600)),
      );

  Widget _dismissible({
    required String key,
    required List<String> ids,
    required Widget child,
  }) {
    return Dismissible(
      key: ValueKey(key),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 22),
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
        decoration: BoxDecoration(
          color: const Color(0xFF3A1C1C),
          borderRadius: BorderRadius.circular(18),
        ),
        child: const Icon(Icons.delete_outline, color: Colors.white),
      ),
      onDismissed: (_) => _deleteIds(ids),
      child: child,
    );
  }

  Widget _broadcastCard(Map<String, dynamic> n) {
    final message = (n['post_id'] ?? '').toString();
    final ago = _ago((n['created_at'] ?? '').toString());

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Container(
        width: double.infinity,
        decoration: const BoxDecoration(
          color: Color(0xFF161616),
          border: Border(
            top: BorderSide(color: Color(0x88FFFFFF), width: 1),
            bottom: BorderSide(color: Color(0x88FFFFFF), width: 1),
          ),
        ),
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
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
                    border: Border.all(color: Colors.white.withOpacity(0.28)),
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
                        style: const TextStyle(color: _grey, fontSize: 12.5),
                      ),
                    ],
                  ),
                ),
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

  Widget _single(Map<String, dynamic> n) {
    final type = (n['type'] ?? '').toString();
    if (type == 'admin_broadcast') {
      return _dismissible(
        key: 'b_${n['id']}',
        ids: [n['id'].toString()],
        child: _broadcastCard(n),
      );
    }

    final ago = _ago((n['created_at'] ?? '').toString());
    final post = _post(n);
    final preview = _postPreview(n);

    String action;
    String? sub;
    switch (type) {
      case 'like':
        action = ' liked your post';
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
        action = ' started following you';
        break;
      case 'connect':
        action = ' sent you a connection request';
        break;
      case 'connect_accepted':
        action = ' accepted your connection request';
        break;
      case 'connect_rejected':
        action = ' declined your connection request';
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

    if (sub == null &&
        preview != null &&
        (type == 'like' || type == 'repost' || type == 'comment')) {
      sub = '"$preview"';
    }

    final timeSpan = TextSpan(
      text: ' • $ago',
      style: const TextStyle(
          color: _grey, fontSize: 12.5, fontWeight: FontWeight.w400),
    );

    final row = _shell(
      onTap: () => _open(n),
      child: Row(
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              final actor = n['actor_id']?.toString();
              if (actor != null && actor.isNotEmpty) _openProfile(actor);
            },
            child: _avatarBadge(n),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    final actor = n['actor_id']?.toString();
                    if (actor != null && actor.isNotEmpty) {
                      _openProfile(actor);
                    }
                  },
                  child: Text.rich(
                    TextSpan(children: [
                      TextSpan(
                        text: _name(n),
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      ..._badgeSpan(n),
                    ]),
                    style: const TextStyle(
                        color: Colors.white, fontSize: 14.8, height: 1.3),
                  ),
                ),
                Text.rich(
                  TextSpan(children: [
                    TextSpan(text: action),
                    if (sub == null) timeSpan,
                  ]),
                  style: const TextStyle(
                      color: Colors.white, fontSize: 14.8, height: 1.3),
                ),
                if (sub != null) ...[
                  const SizedBox(height: 3),
                  Text.rich(
                    TextSpan(children: [
                      TextSpan(text: sub),
                      timeSpan,
                    ]),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: _grey, fontSize: 13.2),
                  ),
                ],
              ],
            ),
          ),
          if (_hasMedia(post)) ...[
            const SizedBox(width: 10),
            _mediaThumb(post, 50),
          ],
          if (n['_new'] == true) ...[
            const SizedBox(width: 8),
            Container(
              width: 7,
              height: 7,
              decoration: const BoxDecoration(
                color: _dot,
                shape: BoxShape.circle,
              ),
            ),
          ],
        ],
      ),
    );

    return _dismissible(
      key: 'n_${n['id']}',
      ids: [n['id'].toString()],
      child: row,
    );
  }

  Widget _stackedThumbs(List<Map<String, dynamic>> g) {
    final seen = <String>{};
    final posts = <Map<String, dynamic>>[];
    for (final n in g) {
      final id = n['post_id']?.toString();
      final p = _post(n);
      if (id == null || p == null || !_hasMedia(p) || !seen.add(id)) continue;
      posts.add(p);
      if (posts.length == 4) break;
    }
    if (posts.isEmpty) return const SizedBox.shrink();
    const size = 34.0;
    const step = 20.0;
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
                child: _mediaThumb(posts[i], size - 4),
              ),
            ),
        ],
      ),
    );
  }

  Widget _groupCard(List<Map<String, dynamic>> g, String kind) {
    final first = g.first;
    final actor = first['actor_id'].toString();
    final open = _expanded.contains(actor);
    final ago = _ago((first['created_at'] ?? '').toString());
    final verb = kind == 'like' ? 'liked' : 'commented on';
    final noun = g.length == 1 ? 'post' : 'posts';

    final row = _shell(
      onTap: () => _open(first),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _openProfile(actor),
                child: _avatarBadge(first),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _openProfile(actor),
                      child: Text.rich(
                        TextSpan(children: [
                          TextSpan(
                            text: _name(first),
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          ..._badgeSpan(first),
                        ]),
                        style: const TextStyle(
                            color: Colors.white, fontSize: 14.8, height: 1.3),
                      ),
                    ),
                    Text.rich(
                      TextSpan(children: [
                        TextSpan(text: ' $verb ${g.length} of your $noun'),
                      ]),
                      style: const TextStyle(
                          color: Colors.white, fontSize: 14.8, height: 1.3),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      ago,
                      style: const TextStyle(color: _grey, fontSize: 12.5),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _stackedThumbs(g),
            ],
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: GestureDetector(
              onTap: () => setState(() {
                final k = '$actor|$kind|${g.first['id']}';
                open ? _expanded.remove(k) : _expanded.add(k);
              }),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFF3A3A3A)),
                ),
                child: Text(open ? 'Hide' : 'View all',
                    style: const TextStyle(color: Colors.white, fontSize: 13.5)),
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
                    if (_hasMedia(_post(n)))
                      _mediaThumb(_post(n), 38)
                    else
                      const SizedBox(width: 0),
                    if (_hasMedia(_post(n))) const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _postPreview(n) ?? 'Your post',
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white, fontSize: 14),
                      ),
                    ),
                    Text(_ago((n['created_at'] ?? '').toString()),
                        style: const TextStyle(color: _grey, fontSize: 12)),
                  ]),
                ),
              ),
        ],
      ),
    );

    return _dismissible(
      key: 'g_${actor}_${kind}_${first['id']}',
      ids: [for (final n in g) n['id'].toString()],
      child: row,
    );
  }

  List<Widget> _grouped24h(List<Map<String, dynamic>> items) {
    final out = <Widget>[];
    final buckets = <String, List<Map<String, dynamic>>>{};

    for (final n in items) {
      final type = (n['type'] ?? '').toString();
      if (type != 'like' && type != 'repost' && type != 'comment') {
        out.add(_single(n));
        continue;
      }
      final actor = n['actor_id'].toString();
      final created = DateTime.tryParse((n['created_at'] ?? '').toString());
      if (created == null) {
        out.add(_single(n));
        continue;
      }
      String? foundKey;
      for (final k in buckets.keys) {
        if (!k.startsWith('$type|$actor|')) continue;
        final parts = k.split('|');
        final start = DateTime.tryParse(parts.length > 2 ? parts[2] : '');
        if (start != null &&
            created.difference(start).abs() < const Duration(hours: 24)) {
          foundKey = k;
          break;
        }
      }
      if (foundKey == null) {
        final key =
            '$type|$actor|${n['created_at'].toString()}';
        buckets[key] = [n];
      } else {
        buckets[foundKey]!.add(n);
      }
    }

    for (final g in buckets.values) {
      final type = (g.first['type'] ?? '').toString();
      if (g.length > 1 && (type == 'like' || type == 'repost')) {
        out.add(_groupCard(g, type));
      } else {
        for (final n in g) {
          out.add(_single(n));
        }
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
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
          decoration: BoxDecoration(
            color: on ? const Color(0xFF2A2A2A) : Colors.transparent,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(label,
              style: TextStyle(
                  color: on ? Colors.white : _grey,
                  fontSize: 14,
                  fontWeight: FontWeight.w500)),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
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

    if (_failed) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off_rounded, color: _grey, size: 38),
              const SizedBox(height: 12),
              const Text(
                'Could not load notifications.',
                style: TextStyle(color: _grey, fontSize: 14),
              ),
              const SizedBox(height: 14),
              OutlinedButton(
                onPressed: () {
                  setState(() {
                    _loading = true;
                    _failed = false;
                  });
                  _load();
                },
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: _line),
                  foregroundColor: Colors.white,
                ),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    final shown = _tab == 0
        ? _list
        : _list.where((n) => (n['type'] ?? '').toString() == 'mention').toList();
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
        ..._grouped24h(fresh),
      ],
      if (older.isNotEmpty) ...[
        _sectionTitle('Earlier'),
        ..._grouped24h(older),
      ],
    ];

    return RefreshIndicator(
      onRefresh: _load,
      color: Colors.white,
      backgroundColor: const Color(0xFF1A1A1A),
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
        centerTitle: true,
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