import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../offline_cache.dart';
import '../v_media_fast.dart';
import '../widgets/v_rich_text.dart';
import 'community_widgets.dart' show CommunityAvatar;
import 'create_status_screen.dart';
import 'post_engagement.dart';
import 'profile_screen.dart';
import 'status_viewer_screen.dart';
import 'verified_badge.dart';
import 'video_post_player.dart';

const _grey = Color(0xFF8A8A8A);
const _dark = Color(0xFF111111);
const _ringBlue = Color(0xFF4F8FE8);
const _ringViolet = Color(0xFF8E6BE8);

void vToast(BuildContext context, String msg) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: const Color(0xFF1A1A1A),
      duration: const Duration(seconds: 2),
    ));
}

class VAvatar extends StatelessWidget {
  const VAvatar({super.key, required this.url, required this.size});
  final String? url;
  final double size;

  @override
  Widget build(BuildContext context) {
    final has = url != null && url!.isNotEmpty;
    return ClipOval(
      child: Container(
        width: size,
        height: size,
        color: const Color(0xFF1C1C1C),
        child: has
            ? VMediaImage(
                url!,
                width: size,
                height: size,
                fit: BoxFit.cover,
                backgroundColor: const Color(0xFF1C1C1C),
                errorIcon: Icons.person,
              )
            : Icon(Icons.person, color: _grey, size: size * 0.55),
      ),
    );
  }
}

class _StatusRing extends StatelessWidget {
  const _StatusRing({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [_ringBlue, _ringViolet],
        ),
        boxShadow: [BoxShadow(color: Color(0x334F8FE8), blurRadius: 9)],
      ),
      child: Container(
        padding: const EdgeInsets.all(3),
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.black,
        ),
        child: child,
      ),
    );
  }
}

class StatusRow extends StatelessWidget {
  const StatusRow({
    super.key,
    required this.statuses,
    this.myAvatarUrl,
    this.onChanged,
  });

  final Future<List<Map<String, dynamic>>> statuses;
  final String? myAvatarUrl;
  final VoidCallback? onChanged;

  String get _me => Supabase.instance.client.auth.currentUser?.id ?? '';

  Widget _item(
    Widget circle,
    String label,
    VoidCallback onTap, {
    double labelSize = 12,
    Widget? badge,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.only(right: 14),
        child: SizedBox(
          width: 68,
          child: Column(
            children: [
              circle,
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: Colors.white, fontSize: labelSize),
                    ),
                  ),
                  if (badge != null) ...[
                    const SizedBox(width: 3),
                    badge,
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> create(BuildContext context) async {
    final posted = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const CreateStatusScreen()),
    );
    if (posted == true) onChanged?.call();
  }

  Future<void> view(
    BuildContext context, {
    required String authorId,
    required String name,
    required String? avatar,
    required bool mine,
  }) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => StatusViewerScreen(
          authorId: authorId,
          name: name,
          avatarUrl: avatar,
          mine: mine,
        ),
      ),
    );
    if (mine) onChanged?.call();
  }

  Widget _own(BuildContext context, bool live) {
    void open() => view(context,
        authorId: _me, name: 'Your Status', avatar: myAvatarUrl, mine: true);

    return _item(
      SizedBox(
        width: 64,
        height: 64,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            GestureDetector(
              onTap: live ? open : () => create(context),
              child: live
                  ? _StatusRing(child: VAvatar(url: myAvatarUrl, size: 54))
                  : Container(
                      width: 64,
                      height: 64,
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: const Color(0xFF1C1C1C),
                        border: Border.all(
                            color: const Color(0xFF5A5A5A), width: 1.5),
                      ),
                      child: VAvatar(url: myAvatarUrl, size: 54),
                    ),
            ),
            Positioned(
              right: -3,
              bottom: -3,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => create(context),
                child: Container(
                  width: 23,
                  height: 23,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.black, width: 2),
                  ),
                  child: const Icon(Icons.add, size: 15, color: Colors.black),
                ),
              ),
            ),
          ],
        ),
      ),
      'Your Status',
      live ? open : () => create(context),
      labelSize: 11,
    );
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 100,
      child: FutureBuilder<List<Map<String, dynamic>>>(
        future: statuses,
        builder: (context, snap) {
          final all = snap.data ?? [];
          final live = all.any((s) => s['author_id'].toString() == _me);
          final others =
              all.where((s) => s['author_id'].toString() != _me).toList();

          return ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.only(left: 16, top: 4),
            children: [
              _own(context, live),
              for (final s in others) _other(context, s),
            ],
          );
        },
      ),
    );
  }

  Widget _other(BuildContext context, Map<String, dynamic> s) {
    final p = s['profiles'] as Map?;
    final name =
        (p?['display_name'] ?? p?['username'] ?? 'V user').toString();
    final avatar = p?['avatar_url']?.toString();

    return _item(
      _StatusRing(child: VAvatar(url: avatar, size: 58)),
      name,
      () => view(context,
          authorId: s['author_id'].toString(),
          name: name,
          avatar: avatar,
          mine: false),
      badge: verifiedBadgeFor(p, size: 11),
    );
  }
}

String _timeAgo(String iso) {
  final t = DateTime.tryParse(iso)?.toLocal();
  if (t == null) return '';
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 1) return 'now';
  if (d.inMinutes < 60) return '${d.inMinutes}m ago';
  if (d.inHours < 24) return '${d.inHours}h ago';
  return '${d.inDays}d ago';
}

class _FadeDivider extends StatelessWidget {
  const _FadeDivider();
  @override
  Widget build(BuildContext context) {
    return Container(
      height: 1,
      margin: const EdgeInsets.only(top: 6),
      color: const Color(0x33FFFFFF),
    );
  }
}

class _FollowPill extends StatefulWidget {
  const _FollowPill({required this.profile});
  final Map? profile;

  @override
  State<_FollowPill> createState() => _FollowPillState();
}

class _FollowPillState extends State<_FollowPill> {
  bool _following = false;
  bool _busy = false;
  bool _loaded = false;

  String? get _uid => widget.profile?['id']?.toString();
  bool get _official => widget.profile?['account_type'] == 'official';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final uid = _uid;
    if (uid == null) return;
    final sb = Supabase.instance.client;
    final me = sb.auth.currentUser?.id;
    if (me == null || me == uid) return;
    try {
      if (_official) {
        final r = await sb.rpc('official_follow_info', params: {'p_user': uid});
        final list = r as List;
        if (list.isNotEmpty) {
          _following = (list.first as Map)['i_follow'] == true;
        }
      } else {
        final r = await sb
            .from('follows')
            .select('follower_id')
            .eq('follower_id', me)
            .eq('followee_id', uid)
            .maybeSingle();
        _following = r != null;
      }
    } catch (_) {}
    if (mounted) setState(() => _loaded = true);
  }

  Future<void> _toggle() async {
    if (_busy) return;
    final uid = _uid;
    if (uid == null) return;
    final sb = Supabase.instance.client;
    final me = sb.auth.currentUser?.id;
    if (me == null) return;
    setState(() => _busy = true);
    final want = !_following;
    setState(() => _following = want);
    try {
      if (_official) {
        await sb.rpc('follow_official', params: {
          'p_user': uid,
          'p_follow': want,
        });
      } else {
        if (want) {
          await sb.from('follows').insert({
            'follower_id': me,
            'followee_id': uid,
          });
        } else {
          await sb
              .from('follows')
              .delete()
              .eq('follower_id', me)
              .eq('followee_id', uid);
        }
      }
    } catch (_) {
      if (mounted) setState(() => _following = !want);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) return const SizedBox.shrink();
    return GestureDetector(
      onTap: _toggle,
      child: Container(
        height: 28,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: _following ? Colors.transparent : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: _following ? const Color(0xFF444444) : Colors.white,
          ),
        ),
        child: Text(
          _following ? 'Following' : 'Follow',
          style: TextStyle(
            color: _following ? Colors.white70 : Colors.black,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

class PostCard extends StatelessWidget {
  const PostCard({
    super.key,
    required this.post,
    required this.mine,
    required this.onChanged,
  });

  final Map<String, dynamic> post;
  final bool mine;
  final Future<void> Function() onChanged;

  Future<void> _cancelPending(BuildContext context) async {
    final id = post['id'].toString();
    final actions = await OfflineCache.outbox();
    for (final a in actions) {
      final p = a['payload'];
      if (p is Map && p['optimistic_id']?.toString() == id) {
        await OfflineCache.removeAction(a['_local_id'].toString());
      }
    }
    await OfflineCache.removeListItem(
      'home_posts',
      (e) => e['id']?.toString() == id,
    );
    try {
      await OfflineCache.removeListItem(
        'profile_posts_${post['author_id']}',
        (e) => e['id']?.toString() == id,
      );
    } catch (_) {}
    VMediaOutbox.homeFeedTick.value++;
    await onChanged();
    if (context.mounted) vToast(context, 'Upload cancelled');
  }

  Future<void> _delete(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        backgroundColor: const Color(0xFF111111),
        title:
            const Text('Delete this post?', style: TextStyle(color: Colors.white)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(d).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(d).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await Supabase.instance.client
          .from('posts')
          .delete()
          .eq('id', post['id']);
      await onChanged();
    } catch (_) {
      if (context.mounted) vToast(context, 'Could not delete the post.');
    }
  }

  Future<void> _menu(BuildContext context) async {
    final pending = post['_pending'] == true;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF111111),
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (pending)
              ListTile(
                leading:
                    const Icon(Icons.cancel_outlined, color: Colors.white),
                title: const Text('Cancel upload',
                    style: TextStyle(color: Colors.white)),
                onTap: () {
                  Navigator.of(sheet).pop();
                  _cancelPending(context);
                },
              )
            else if (mine)
              ListTile(
                leading: const Icon(Icons.delete_outline, color: Colors.white),
                title: const Text('Delete post',
                    style: TextStyle(color: Colors.white)),
                onTap: () {
                  Navigator.of(sheet).pop();
                  _delete(context);
                },
              )
            else
              ListTile(
                leading: const Icon(Icons.flag_outlined, color: Colors.white),
                title: const Text('Report',
                    style: TextStyle(color: Colors.white)),
                onTap: () {
                  Navigator.of(sheet).pop();
                  vToast(context, 'Reporting is coming soon');
                },
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pending = post['_pending'] == true;
    final profileMap = post['profiles'] as Map?;
    final profile = profileMap == null
        ? null
        : {
            ...Map<String, dynamic>.from(profileMap),
            'id': post['author_id'],
          };
    final name = (profile?['display_name'] ??
            profile?['username'] ??
            'V user')
        .toString();
    final community = post['communities'] as Map?;
    final shownName = community != null ? community['name'].toString() : name;
    final Widget? badge = community != null
        ? (community['is_verified'] == true
            ? const VerifiedBadge(size: 15)
            : null)
        : verifiedBadgeFor(profile, size: 15);
    final body = (post['body'] ?? '').toString();
    final urls = List<String>.from(post['image_urls'] ?? const []);
    final videoUrl = (post['video_url'] ?? '').toString();
    final gameTags = [
      for (final t in (post['game_tags'] as List? ?? const [])) t.toString()
    ];
    final timeAgo = _timeAgo((post['created_at'] ?? '').toString());
    final isVerifiedAuthor = verifiedBadgeFor(profile) != null;
    final localVideoPath = VMediaCache.localPath(videoUrl);

    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 6, 6),
            child: Row(
              children: [
                GestureDetector(
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) =>
                        ProfileScreen(userId: post['author_id'].toString()),
                  )),
                  child: community != null
                      ? CommunityAvatar(
                          url: community['avatar_url']?.toString(), size: 40)
                      : VAvatar(
                          url: profile?['avatar_url']?.toString(), size: 40),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              shownName,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          if (badge != null) ...[
                            const SizedBox(width: 5),
                            badge,
                          ],
                        ],
                      ),
                      if (community != null)
                        Text(
                          name,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: _grey, fontSize: 12),
                        ),
                    ],
                  ),
                ),
                if (isVerifiedAuthor && !mine) ...[
                  _FollowPill(profile: profile),
                  const SizedBox(width: 4),
                ],
                if (pending)
                  const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.schedule, size: 12, color: _grey),
                      SizedBox(width: 4),
                      Text('Sending...',
                          style: TextStyle(color: _grey, fontSize: 12)),
                    ],
                  )
                else
                  Text(
                    timeAgo,
                    style: const TextStyle(color: _grey, fontSize: 12),
                  ),
                IconButton(
                  onPressed: () => _menu(context),
                  constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                  icon: const Icon(Icons.more_vert,
                      color: Colors.white70, size: 20),
                ),
              ],
            ),
          ),
          if (body.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: VExpandableText(
                body,
                trimLines: 2,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  height: 1.35,
                ),
              ),
            ),
          if (gameTags.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final t in gameTags.take(4)) _PostTag(t),
                ],
              ),
            ),
          if (videoUrl.isNotEmpty)
            localVideoPath != null
                ? VLocalVideoPreview(path: localVideoPath, pending: pending)
                : VideoPostPlayer(url: videoUrl),
          IgnorePointer(
            ignoring: pending,
            child: PostEngagement(
              postId: post['id'].toString(),
              urls: urls,
              initialLiked: post['liked'] as bool?,
              initialLikes: (post['like_count'] as num?)?.toInt(),
              initialComments: (post['comment_count'] as num?)?.toInt(),
              mediaBuilder: (wrap) => _PostMedia(urls: urls, wrap: wrap),
            ),
          ),
          const _FadeDivider(),
        ],
      ),
    );
  }
}

class _PostTag extends StatelessWidget {
  const _PostTag(this.label);
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFF0E1714),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF20352B)),
      ),
      child: Text(
        label.toUpperCase(),
        style: const TextStyle(
          color: Color(0xFFB8D8C8),
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _PostMedia extends StatelessWidget {
  const _PostMedia({required this.urls, required this.wrap});
  final List<String> urls;
  final TileWrap wrap;

  // Force EVERY picture post on Home to this single ratio.
  static const double forcedRatio = 4 / 5;

  Widget _tile(int i) => wrap(
        i,
        SizedBox.expand(
          child: _NetImg(urls[i]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    if (urls.isEmpty) return const SizedBox.shrink();

    Widget grid;
    switch (urls.length) {
      case 1:
        grid = _tile(0);
        break;
      case 2:
        grid = Row(
          children: [
            Expanded(child: _tile(0)),
            const SizedBox(width: 2),
            Expanded(child: _tile(1)),
          ],
        );
        break;
      case 3:
        grid = Column(
          children: [
            Expanded(flex: 3, child: _tile(0)),
            const SizedBox(height: 2),
            Expanded(
              flex: 2,
              child: Row(
                children: [
                  Expanded(child: _tile(1)),
                  const SizedBox(width: 2),
                  Expanded(child: _tile(2)),
                ],
              ),
            ),
          ],
        );
        break;
      default:
        grid = Column(
          children: [
            Expanded(
              child: Row(
                children: [
                  Expanded(child: _tile(0)),
                  const SizedBox(width: 2),
                  Expanded(child: _tile(1)),
                ],
              ),
            ),
            const SizedBox(height: 2),
            Expanded(
              child: Row(
                children: [
                  Expanded(child: _tile(2)),
                  const SizedBox(width: 2),
                  Expanded(child: _tile(3)),
                ],
              ),
            ),
          ],
        );
    }

    return AspectRatio(
      aspectRatio: forcedRatio,
      child: grid,
    );
  }
}

class _NetImg extends StatelessWidget {
  const _NetImg(this.url);
  final String url;

  @override
  Widget build(BuildContext context) {
    return VMediaImage(
      url,
      fit: BoxFit.cover,
      backgroundColor: _dark,
      errorIcon: Icons.broken_image_outlined,
    );
  }
}