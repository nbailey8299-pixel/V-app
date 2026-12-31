// post_engagement.dart
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../v_links.dart';
import '../widgets/v_icons.dart';
import 'comments_sheet.dart';
import 'photo_viewer_screen.dart';
import 'profile_screen.dart';

typedef TileWrap = Widget Function(int index, Widget tile);

const _red = Color(0xFFFF3B4F);
const _iconWhite = Color(0xE6FFFFFF);
const _actionIconSize = 26.0;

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
    this.allowComments = true,
    this.locked = false,
    this.floatingBottomLeft,
    this.floatingBottomRight,
  });

  final String postId;
  final List<String> urls;
  final Widget Function(TileWrap wrap) mediaBuilder;
  final bool? initialLiked;
  final int? initialLikes;
  final int? initialComments;
  final Widget? overlayHeader;
  final bool allowComments;
  final bool locked;
  final Widget? floatingBottomLeft;
  final Widget? floatingBottomRight;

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
    HapticFeedback.lightImpact();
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

  void _doubleTap() {
    HapticFeedback.mediumImpact();
    _setLiked(true);
    final box = _mediaKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return;
    final global = _lastTap;
    final pos = global == null
        ? box.size.center(Offset.zero)
        : box.globalToLocal(global);
    final tilt = (_rng.nextDouble() - 0.5) * 0.6;
    setState(() => _bursts.add(_Burst(_burstId++, pos, tilt)));
  }

  void _removeBurst(int id) {
    if (mounted) {
      setState(() => _bursts.removeWhere((b) => b.id == id));
    }
  }

  Future<void> _openComments() async {
    if (!widget.allowComments) {
      _toast('Comment turned off');
      return;
    }
    HapticFeedback.selectionClick();
    await showCommentsSheet(context, widget.postId);
    if (mounted) _loadCounts();
  }

  Future<List<Map<String, dynamic>>> _friends() async {
    final me = _sb.auth.currentUser?.id;
    if (me == null) return [];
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
        .inFilter('id', ids)
        .limit(6);
    return List<Map<String, dynamic>>.from(people);
  }

  Future<void> _sendPostToFriend(String friendId) async {
    try {
      final cid = await _sb.rpc('start_chat', params: {'other': friendId});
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

  Future<void> _share() async {
    HapticFeedback.selectionClick();
    final friendsFuture = _friends();
    if (!mounted) return;

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF111111),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFF333333),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 14),
              const Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Share to friends',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              FutureBuilder<List<Map<String, dynamic>>>(
                future: friendsFuture,
                builder: (context, snap) {
                  if (snap.connectionState == ConnectionState.waiting) {
                    return const SizedBox(
                      height: 74,
                      child: Center(
                        child: SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white54,
                          ),
                        ),
                      ),
                    );
                  }
                  final people = snap.data ?? const [];
                  if (people.isEmpty) {
                    return const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Text(
                        'No connections yet.',
                        style: TextStyle(color: Color(0xFF8A8A8A), fontSize: 13),
                      ),
                    );
                  }
                  return SizedBox(
                    height: 82,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: people.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 14),
                      itemBuilder: (_, i) {
                        final p = people[i];
                        final av = (p['avatar_url'] ?? '').toString();
                        final nm = (p['display_name'] ??
                                p['username'] ??
                                'V user')
                            .toString();
                        return GestureDetector(
                          onTap: () {
                            Navigator.of(sheet).pop();
                            _sendPostToFriend(p['id'].toString());
                          },
                          child: SizedBox(
                            width: 60,
                            child: Column(
                              children: [
                                CircleAvatar(
                                  radius: 24,
                                  backgroundColor: const Color(0xFF1C1C1C),
                                  backgroundImage:
                                      av.isEmpty ? null : NetworkImage(av),
                                  child: av.isEmpty
                                      ? const Icon(Icons.person,
                                          color: Color(0xFF8A8A8A), size: 22)
                                      : null,
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  nm,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  );
                },
              ),
              const SizedBox(height: 8),
              const Divider(color: Color(0xFF242424), height: 1),
              const SizedBox(height: 6),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.ios_share_rounded,
                    color: Colors.white, size: 22),
                title: const Text(
                  'Other apps',
                  style: TextStyle(color: Colors.white, fontSize: 14.5),
                ),
                onTap: () {
                  Navigator.of(sheet).pop();
                  vShareLink(
                    context,
                    vPostLink(widget.postId),
                    subject: 'Check this post on V',
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _wrap(int index, Widget tile) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () {
        if (widget.locked) return;
        if (!widget.urls[index].contains('.mp4') &&
            !widget.urls[index].contains('video')) {
          openPhotoViewer(context, widget.urls, index: index);
        }
      },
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

  Widget _action(Widget icon, VoidCallback onTap) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
        child: icon,
      ),
    );
  }

  Widget _countsOverlay() {
    final likes = '${_fmt(_likes)} ${_likes == 1 ? 'Like' : 'Likes'}';
    final commentsText = !widget.allowComments
        ? 'Comment turned off'
        : '${_fmt(_comments)} ${_comments == 1 ? 'Comment' : 'Comments'}';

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
                '$likes  •  $commentsText',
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
        size: _actionIconSize,
        color: _liked ? _red : _iconWhite,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final floatBottom = widget.overlayHeader != null ? 60.0 : 34.0;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (widget.urls.isNotEmpty)
        Stack(
          key: _mediaKey,
          children: [
            widget.mediaBuilder(_wrap),
            _countsOverlay(),
            if (widget.floatingBottomLeft != null)
              Positioned(
                left: 16,
                bottom: floatBottom,
                child: IgnorePointer(child: widget.floatingBottomLeft!),
              ),
            if (widget.floatingBottomRight != null)
              Positioned(
                right: 16,
                bottom: floatBottom,
                child: widget.floatingBottomRight!,
              ),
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
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (widget.overlayHeader != null) ...[
                widget.overlayHeader!,
                const SizedBox(height: 4),
              ],
              if (widget.floatingBottomLeft != null ||
                  widget.floatingBottomRight != null) ...[
                Row(
                  children: [
                    if (widget.floatingBottomLeft != null)
                      IgnorePointer(child: widget.floatingBottomLeft!),
                    const Spacer(),
                    if (widget.floatingBottomRight != null)
                      widget.floatingBottomRight!,
                  ],
                ),
                const SizedBox(height: 6),
              ],
              Text(
                !widget.allowComments
                    ? '${_fmt(_likes)} ${_likes == 1 ? 'Like' : 'Likes'}  •  Comment turned off'
                    : '${_fmt(_likes)} ${_likes == 1 ? 'Like' : 'Likes'}  •  '
                        '${_fmt(_comments)} ${_comments == 1 ? 'Comment' : 'Comments'}',
                style: const TextStyle(
                  color: Color(0xFF8A8A8A),
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
        child: Row(children: [
          _action(_heart(), () => _setLiked(!_liked)),
          _action(
            const VBubbleIcon(size: _actionIconSize, color: _iconWhite),
            _openComments,
          ),
          const Spacer(),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _share,
            child: const Padding(
              padding: EdgeInsets.symmetric(vertical: 8, horizontal: 4),
              child: Icon(
                Icons.reply_rounded,
                size: _actionIconSize,
                color: _iconWhite,
              ),
            ),
          ),
        ]),
      ),
    ]);
  }
}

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
                    shadows: [Shadow(blurRadius: 24, color: Colors.black54)],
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

String? sharedPostId(String body) {
  final clean = vClean(body);
  final direct = VLink.parse(clean);
  if (direct != null && direct.kind == VLinkKind.post) return direct.id;
  final fromText = VLink.fromText(clean);
  if (fromText != null && fromText.kind == VLinkKind.post) return fromText.id;
  final legacy = RegExp(r'vpost:([A-Za-z0-9_\-]+)').firstMatch(clean);
  if (legacy != null) return legacy.group(1);
  return RegExp(r'^Shared a post\nvpost:(\S+)$').firstMatch(body)?.group(1);
}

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
            onTap: () => openVLink(context, vPostLink(widget.postId)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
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