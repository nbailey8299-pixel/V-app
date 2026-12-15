import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../v_links.dart';
import '../widgets/v_icons.dart';
import 'comments_sheet.dart';
import 'photo_viewer_screen.dart';
import 'profile_screen.dart';

/// Wraps one photo tile so it reacts to tap and double tap.
typedef TileWrap = Widget Function(int index, Widget tile);

const _red = Color(0xFFFF3B4F);

/// The photos of a post plus the row under them:
/// heart, comment bubble and share (no numbers on the icons).
/// The like and comment numbers sit inside the picture, bottom left.
/// Text-only posts show the numbers as a line above the icons.
/// - tap a photo: it opens full screen
/// - double tap a photo: likes the post, and a heart pops up right where
///   you tapped, tilted a little
class PostEngagement extends StatefulWidget {
  const PostEngagement({
    super.key,
    required this.postId,
    required this.urls,
    required this.mediaBuilder,
    this.initialLiked,
    this.initialLikes,
    this.initialComments,
    this.overlayHeader,
  });

  final String postId;
  final List<String> urls;

  /// Builds the photo layout. Call `wrap(index, tile)` around every photo tile.
  final Widget Function(TileWrap wrap) mediaBuilder;

  /// Filled in by the feed. When missing, this widget loads them itself.
  final bool? initialLiked;
  final int? initialLikes;
  final int? initialComments;

  /// Shown inside the picture, above the like and comment numbers.
  final Widget? overlayHeader;

  @override
  State<PostEngagement> createState() => _PostEngagementState();
}

class _Burst {
  const _Burst(this.id, this.pos, this.tilt);

  final int id;
  final Offset pos;
  final double tilt;
}

class _PostEngagementState extends State<PostEngagement> {
  final _sb = Supabase.instance.client;

  late bool _liked = widget.initialLiked ?? false;
  late int _likes = widget.initialLikes ?? 0;
  late int _comments = widget.initialComments ?? 0;

  bool _busy = false;

  final _mediaKey = GlobalKey();
  final _rng = math.Random();
  final List<_Burst> _bursts = [];

  int _burstId = 0;
  Offset? _lastTap;

  @override
  void initState() {
    super.initState();

    if (widget.initialLiked == null) _loadLiked();

    if (widget.initialLikes == null || widget.initialComments == null) {
      _loadCounts();
    }
  }

  int _bump(int by) {
    final n = _likes + by;
    return n < 0 ? 0 : n;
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

  Future<void> _loadLiked() async {
    try {
      final uid = _sb.auth.currentUser?.id;
      if (uid == null) return;

      final r = await _sb
          .from('post_likes')
          .select('post_id')
          .eq('post_id', widget.postId)
          .eq('user_id', uid)
          .maybeSingle();

      if (mounted) setState(() => _liked = r != null);
    } catch (_) {}
  }

  Future<void> _loadCounts() async {
    try {
      final r = await _sb
          .from('post_stats')
          .select('like_count, comment_count')
          .eq('post_id', widget.postId)
          .maybeSingle();

      if (r == null || !mounted) return;

      setState(() {
        _likes = (r['like_count'] as num?)?.toInt() ?? _likes;
        _comments = (r['comment_count'] as num?)?.toInt() ?? _comments;
      });
    } catch (_) {}
  }

  Future<void> _setLiked(bool want) async {
    if (_busy || want == _liked) return;

    final uid = _sb.auth.currentUser?.id;

    if (uid == null) {
      _toast('Sign in to like posts.');
      return;
    }

    _busy = true;

    setState(() {
      _liked = want;
      _likes = _bump(want ? 1 : -1);
    });

    try {
      if (want) {
        await _sb.from('post_likes').insert({
          'post_id': widget.postId,
          'user_id': uid,
        });
      } else {
        await _sb
            .from('post_likes')
            .delete()
            .eq('post_id', widget.postId)
            .eq('user_id', uid);
      }
    } on PostgrestException catch (e) {
      if (e.code == '23505') {
        // Already liked before: just sync the real numbers.
        _loadCounts();
      } else if (mounted) {
        setState(() {
          _liked = !want;
          _likes = _bump(want ? -1 : 1);
        });
        _toast('Could not update your like.');
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _liked = !want;
          _likes = _bump(want ? -1 : 1);
        });
        _toast('Could not update your like.');
      }
    } finally {
      _busy = false;
    }
  }

  /// Double tap: like the post and pop a heart where the finger landed.
  void _doubleTap() {
    _setLiked(true);

    final box = _mediaKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return;

    final global = _lastTap;
    final pos = global == null
        ? box.size.center(Offset.zero)
        : box.globalToLocal(global);

    // A small random tilt, to the left or to the right.
    final tilt = (_rng.nextDouble() - 0.5) * 0.6;

    setState(() => _bursts.add(_Burst(_burstId++, pos, tilt)));
  }

  void _removeBurst(int id) {
    if (mounted) {
      setState(() => _bursts.removeWhere((b) => b.id == id));
    }
  }

  Future<void> _openComments() async {
    await showCommentsSheet(context, widget.postId);
    if (mounted) _loadCounts();
  }

  Future<void> _share() async {
    final uid = _sb.auth.currentUser?.id;
    var reposted = false;
    try {
      if (uid != null) {
        final r = await _sb
            .from('reposts')
            .select('post_id')
            .eq('post_id', widget.postId)
            .eq('user_id', uid)
            .maybeSingle();
        reposted = r != null;
      }
    } catch (_) {}
    if (!mounted) return;
    void soon(String what) => _toast('$what is coming soon');
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF111111),
      builder: (sheet) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          _shareTile(sheet, Icons.sync, reposted ? 'Undo repost' : 'Repost',
              () => _setReposted(!reposted)),
          _shareTile(sheet, Icons.send_outlined, 'Send to a friend',
              _sendToFriend),
          _shareTile(
            sheet,
            Icons.link,
            'Copy link',
            () => vCopyLink(context, vPostLink(widget.postId)),
          ),
        ]),
      ),
    );
  }

  Future<List<Map<String, dynamic>>> _friends() async {
    final me = _sb.auth.currentUser!.id;
    final rows = await _sb
        .from('connections')
        .select('requester, addressee')
        .eq('status', 'accepted')
        .or('requester.eq.$me,addressee.eq.$me');
    final ids = [
      for (final r in rows)
        (r['requester'] == me ? r['addressee'] : r['requester']).toString(),
    ];
    if (ids.isEmpty) return [];
    final people = await _sb
        .from('profiles')
        .select('id, username, display_name, avatar_url')
        .inFilter('id', ids);
    return List<Map<String, dynamic>>.from(people);
  }

  Future<void> _sendToFriend() async {
    final friends = _friends();
    final picked = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: const Color(0xFF111111),
      builder: (sheet) => SafeArea(
        child: FutureBuilder<List<Map<String, dynamic>>>(
          future: friends,
          builder: (context, snap) {
            final people = snap.data;
            if (people == null || people.isEmpty) {
              return SizedBox(
                height: 160,
                child: Center(
                  child: Text(
                    snap.hasError
                        ? 'Could not load your connections.'
                        : people == null
                            ? 'Loading...'
                            : 'No connections yet.',
                    style: const TextStyle(color: Color(0xFF8A8A8A)),
                  ),
                ),
              );
            }
            return ListView(shrinkWrap: true, children: [
              for (final p in people)
                ListTile(
                  leading: CircleAvatar(
                    backgroundColor: const Color(0xFF1C1C1C),
                    backgroundImage:
                        (p['avatar_url'] ?? '').toString().isEmpty
                            ? null
                            : NetworkImage(p['avatar_url'].toString()),
                  ),
                  title: Text(
                      '${p['display_name'] ?? p['username'] ?? 'V user'}',
                      style: const TextStyle(color: Colors.white)),
                  onTap: () => Navigator.of(sheet).pop(p['id'].toString()),
                ),
            ]);
          },
        ),
      ),
    );
    if (picked == null) return;
    try {
      final cid = await _sb.rpc('start_chat', params: {'other': picked});
      await _sb.from('messages').insert({
        'conversation_id': cid.toString(),
        'sender_id': _sb.auth.currentUser!.id,
        'body': 'Shared a post\nvpost:${widget.postId}',
      });
      if (mounted) _toast('Sent');
    } catch (_) {
      if (mounted) _toast('Could not send the post.');
    }
  }

  Future<void> _setReposted(bool want) async {
    final uid = _sb.auth.currentUser?.id;
    if (uid == null) {
      _toast('Sign in to repost.');
      return;
    }
    try {
      if (want) {
        await _sb
            .from('reposts')
            .insert({'post_id': widget.postId, 'user_id': uid});
      } else {
        await _sb
            .from('reposts')
            .delete()
            .eq('post_id', widget.postId)
            .eq('user_id', uid);
      }
      if (mounted) _toast(want ? 'Reposted' : 'Repost removed');
    } catch (_) {
      if (mounted) _toast('Could not update your repost.');
    }
  }

  Widget _shareTile(
      BuildContext sheet, IconData icon, String label, VoidCallback onTap) {
    return ListTile(
      leading: Icon(icon, color: Colors.white),
      title: Text(label, style: const TextStyle(color: Colors.white)),
      onTap: () {
        Navigator.of(sheet).pop();
        onTap();
      },
    );
  }

  Widget _wrap(int index, Widget tile) {
    return GestureDetector(
      onTap: () => openPhotoViewer(context, widget.urls, index: index),
      onDoubleTapDown: (d) => _lastTap = d.globalPosition,
      onDoubleTap: _doubleTap,
      child: tile,
    );
  }

  String _fmt(int n) {
    if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(1)}M';
    if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)}K';
    return '$n';
  }

  /// An icon button with no number next to it.
  Widget _action(Widget icon, VoidCallback onTap) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: 4,
          vertical: 10,
        ),
        child: icon,
      ),
    );
  }

  /// "3.2K Likes • 412 Comments", shown inside the picture, bottom left.
  Widget _countsOverlay() {
    final likes = '${_fmt(_likes)} ${_likes == 1 ? 'Like' : 'Likes'}';
    final comments =
        '${_fmt(_comments)} ${_comments == 1 ? 'Comment' : 'Comments'}';

    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      child: IgnorePointer(
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 28, 16, 10),
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0x00000000), Color(0x99000000)],
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (widget.overlayHeader != null) ...[
                widget.overlayHeader!,
                const SizedBox(height: 4),
              ],
              Text(
                '$likes  •  $comments',
                style: const TextStyle(
                  color: Color(0xE6FFFFFF),
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  shadows: [Shadow(blurRadius: 6, color: Colors.black54)],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _heart() {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 180),
      transitionBuilder: (child, anim) =>
          ScaleTransition(scale: anim, child: child),
      child: Icon(
        _liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
        key: ValueKey(_liked),
        size: 29,
        color: _liked ? _red : Colors.white,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (widget.urls.isNotEmpty)
        Stack(
          key: _mediaKey,
          children: [
            widget.mediaBuilder(_wrap),
            _countsOverlay(),
            for (final b in _bursts)
              Positioned(
                key: ValueKey(b.id),
                left: b.pos.dx - 45,
                top: b.pos.dy - 45,
                width: 90,
                height: 90,
                child: _HeartBurst(
                  tilt: b.tilt,
                  onDone: () => _removeBurst(b.id),
                ),
              ),
          ],
        ),
      if (widget.urls.isEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 2, 16, 0),
          child: Text(
            '${_fmt(_likes)} ${_likes == 1 ? 'Like' : 'Likes'}  •  '
            '${_fmt(_comments)} ${_comments == 1 ? 'Comment' : 'Comments'}',
            style: const TextStyle(
              color: Color(0xFF8A8A8A),
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
        child: Row(children: [
          _action(_heart(), () => _setLiked(!_liked)),
          // Like and Comment sit close together.
          const SizedBox(width: 0),
          _action(
            // smaller than the heart's box so it matches it
            const VBubbleIcon(size: 24),
            _openComments,
          ),
          const Spacer(),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _share,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
              child: Transform.scale(
                scaleX: -1,
                child: const Icon(
                  Icons.reply_rounded,
                  size: 30,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ]),
      ),
    ]);
  }
}

/// One heart that pops up, floats a little and fades away.
class _HeartBurst extends StatefulWidget {
  const _HeartBurst({required this.tilt, required this.onDone});

  final double tilt;
  final VoidCallback onDone;

  @override
  State<_HeartBurst> createState() => _HeartBurstState();
}

class _HeartBurstState extends State<_HeartBurst>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 850),
  );

  @override
  void initState() {
    super.initState();

    _c.addStatusListener((s) {
      if (s == AnimationStatus.completed) widget.onDone();
    });

    _c.forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final t = _c.value;
          final popT = t / 0.3 > 1.0 ? 1.0 : t / 0.3;
          final pop = Curves.easeOutBack.transform(popT);
          final scale = 0.3 + 0.9 * pop;
          final settle = t < 0.3 ? 0.0 : (t - 0.3) / 0.7;
          final rise = -46.0 * settle;
          final fade = settle < 0.5 ? 1.0 : 1.0 - (settle - 0.5) * 2.0;

          return Opacity(
            opacity: fade < 0.0 ? 0.0 : fade,
            child: Transform.translate(
              offset: Offset(0, rise),
              child: Transform.rotate(
                angle: widget.tilt,
                child: Transform.scale(
                  scale: scale,
                  child: const Icon(
                    Icons.favorite_rounded,
                    size: 90,
                    color: _red,
                    shadows: [
                      Shadow(blurRadius: 24, color: Colors.black54),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// The post id inside a shared-post message, or null for a normal message.
String? sharedPostId(String body) =>
    RegExp(r'^Shared a post\nvpost:(\S+)$').firstMatch(body)?.group(1);

/// A shared post, shown inside a chat bubble.
class SharedPost extends StatefulWidget {
  const SharedPost({super.key, required this.postId, required this.color});

  final String postId;
  final Color color;

  @override
  State<SharedPost> createState() => _SharedPostState();
}

class _SharedPostState extends State<SharedPost> {
  late final Future<Map<String, dynamic>?> _post = Supabase.instance.client
      .from('posts')
      .select(
          'author_id, body, image_urls, profiles!author_id(username, display_name)')
      .eq('id', widget.postId)
      .maybeSingle();

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(color: widget.color, fontSize: 14);
    return SizedBox(
      width: 220,
      child: FutureBuilder<Map<String, dynamic>?>(
        future: _post,
        builder: (context, snap) {
          final p = snap.data;
          if (p == null) {
            return Text(
                snap.connectionState == ConnectionState.done
                    ? 'Post not available'
                    : 'Loading post...',
                style: style);
          }
          final a = p['profiles'] as Map?;
          final urls = List<String>.from(p['image_urls'] ?? const []);
          final body = (p['body'] ?? '').toString();
          return GestureDetector(
            onTap: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) =>
                  ProfileScreen(userId: p['author_id'].toString()),
            )),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${a?['display_name'] ?? a?['username'] ?? 'V user'}',
                  style: style.copyWith(fontWeight: FontWeight.w700)),
              if (body.isNotEmpty)
                Text(body,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: style),
              if (urls.isNotEmpty) ...[
                const SizedBox(height: 6),
                GestureDetector(
                  onTap: () => openPhotoViewer(context, urls, index: 0),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.network(urls.first,
                        width: 220, height: 220, fit: BoxFit.cover),
                  ),
                ),
              ],
            ]),
          );
        },
      ),
    );
  }
}