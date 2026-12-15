import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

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
    ..showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: const Color(0xFF1A1A1A),
        duration: const Duration(seconds: 2),
      ),
    );
}

// ---------------------------------------------------------------------------
// Avatar
// ---------------------------------------------------------------------------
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
            ? Image.network(
                url!,
                fit: BoxFit.cover,
                errorBuilder: (c, e, s) =>
                    Icon(Icons.person, color: _grey, size: size * 0.55),
              )
            : Icon(Icons.person, color: _grey, size: size * 0.55),
      ),
    );
  }
}

/// Soft blue to purple ring with a faint glow. Only used when a status exists.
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
        boxShadow: [
          BoxShadow(color: Color(0x334F8FE8), blurRadius: 9),
        ],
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

// ---------------------------------------------------------------------------
// Status row: your circle (plus badge to post), then people with a live status
// ---------------------------------------------------------------------------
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
              const SizedBox(height: 7),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: labelSize,
                      ),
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
    void open() => view(
          context,
          authorId: _me,
          name: 'Your Status',
          avatar: myAvatarUrl,
          mine: true,
        );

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
                  ? _StatusRing(
                      child: VAvatar(url: myAvatarUrl, size: 54),
                    )
                  : Container(
                      width: 64,
                      height: 64,
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: const Color(0xFF1C1C1C),
                        border: Border.all(
                          color: const Color(0xFF5A5A5A),
                          width: 1.5,
                        ),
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
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.black, width: 2),
                  ),
                  child: const Icon(
                    Icons.add,
                    size: 16,
                    color: Colors.black,
                  ),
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
      height: 102,
      child: FutureBuilder<List<Map<String, dynamic>>>(
        future: statuses,
        builder: (context, snap) {
          final all = snap.data ?? [];
          final live = all.any((s) => s['author_id'].toString() == _me);
          final others =
              all.where((s) => s['author_id'].toString() != _me).toList();

          return ListView(
            scrollDirection: Axis.horizontal,
            // top: 4 gives the glow room so it is not cut off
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
      () => view(
        context,
        authorId: s['author_id'].toString(),
        name: name,
        avatar: avatar,
        mine: false,
      ),
      badge: verifiedBadgeFor(p, size: 11),
    );
  }
}

// ---------------------------------------------------------------------------
// One post: header, text, photos, action row
// ---------------------------------------------------------------------------
String _timeAgo(String iso) {
  final t = DateTime.tryParse(iso)?.toLocal();
  if (t == null) return '';

  final d = DateTime.now().difference(t);
  if (d.inMinutes < 1) return 'now';
  if (d.inMinutes < 60) return '${d.inMinutes}m ago';
  if (d.inHours < 24) return '${d.inHours}h ago';
  return '${d.inDays}d ago';
}

/// A thin solid line between posts that runs from the left edge of the
/// screen to the right edge (no fading at the ends).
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

  Future<void> _delete(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        backgroundColor: const Color(0xFF111111),
        title: const Text(
          'Delete this post?',
          style: TextStyle(color: Colors.white),
        ),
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
      if (context.mounted) {
        vToast(context, 'Could not delete the post.');
      }
    }
  }

  Future<void> _menu(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF111111),
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (mine)
              ListTile(
                leading:
                    const Icon(Icons.delete_outline, color: Colors.white),
                title: const Text(
                  'Delete post',
                  style: TextStyle(color: Colors.white),
                ),
                onTap: () {
                  Navigator.of(sheet).pop();
                  _delete(context);
                },
              )
            else
              ListTile(
                leading: const Icon(Icons.flag_outlined, color: Colors.white),
                title: const Text(
                  'Report',
                  style: TextStyle(color: Colors.white),
                ),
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
    final profile = post['profiles'] as Map?;
    final name =
        (profile?['display_name'] ?? profile?['username'] ?? 'V user')
            .toString();
    final community = post['communities'] as Map?;
    final shownName =
        community != null ? community['name'].toString() : name;
    // Communities and Official accounts get the green badge. A normal account
    // with paid verification gets the blue one.
    final Widget? badge = community != null
        ? (community['is_verified'] == true
            ? const VerifiedBadge(size: 15)
            : null)
        : verifiedBadgeFor(profile, size: 15);
    final body = (post['body'] ?? '').toString();
    final urls = List<String>.from(post['image_urls'] ?? const []);
    final videoUrl = (post['video_url'] ?? '').toString();

    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 4, 8),
            child: Row(
              children: [
                GestureDetector(
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) =>
                          ProfileScreen(userId: post['author_id'].toString()),
                    ),
                  ),
                  child: community != null
                      ? CommunityAvatar(
                          url: community['avatar_url']?.toString(),
                          size: 42,
                        )
                      : VAvatar(
                          url: profile?['avatar_url']?.toString(),
                          size: 42,
                        ),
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
                      Text(
                        community != null
                            ? '$name \u2022 ${_timeAgo((post['created_at'] ?? '').toString())}'
                            : _timeAgo((post['created_at'] ?? '').toString()),
                        style: const TextStyle(color: _grey, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => _menu(context),
                  icon: const Icon(
                    Icons.more_vert,
                    color: Colors.white,
                    size: 22,
                  ),
                ),
              ],
            ),
          ),
          if (body.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: Text(
                body,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  height: 1.35,
                ),
              ),
            ),
          // a video (official accounts only), full width above the actions
          if (videoUrl.isNotEmpty) VideoPostPlayer(url: videoUrl),
          PostEngagement(
            postId: post['id'].toString(),
            urls: urls,
            initialLiked: post['liked'] as bool?,
            initialLikes: (post['like_count'] as num?)?.toInt(),
            initialComments: (post['comment_count'] as num?)?.toInt(),
            mediaBuilder: (wrap) => _PostMedia(urls: urls, wrap: wrap),
          ),
          const _FadeDivider(),
        ],
      ),
    );
  }
}

/// Edge to edge, no frame. A single photo is full width, with one of four
/// heights. Two to four photos share a block of the same overall size.
class _PostMedia extends StatelessWidget {
  const _PostMedia({required this.urls, required this.wrap});

  final List<String> urls;
  final TileWrap wrap;

  static const double _ratio = 4 / 5;

  // Heights for one photo (width / height). A bigger number is shorter.
  static const _heights = [
    4 / 5, // big (the old size)
    4 / 3, // a bit more than half
    16 / 9, // a bit less than half
    16 / 5, // a quarter
  ];

  Widget _img(int i, double ratio) =>
      wrap(i, AspectRatio(aspectRatio: ratio, child: _NetImg(urls[i])));

  Widget _row(int a, int b) => Row(
        children: [
          Expanded(child: _img(a, _ratio)),
          const SizedBox(width: 2),
          Expanded(child: _img(b, _ratio)),
        ],
      );

  @override
  Widget build(BuildContext context) {
    if (urls.isEmpty) return const SizedBox.shrink();

    switch (urls.length) {
      case 1:
        // picked from the photo link, so a post keeps its size on refresh
        final sum = urls[0].codeUnits.fold<int>(0, (a, b) => a + b);
        return _img(0, _heights[sum % _heights.length]);
      case 2:
        return _row(0, 1);
      case 3:
        return Column(
          children: [
            _img(0, 1.6),
            const SizedBox(height: 2),
            _row(1, 2),
          ],
        );
      default:
        return Column(
          children: [
            _row(0, 1),
            const SizedBox(height: 2),
            _row(2, 3),
          ],
        );
    }
  }
}

class _NetImg extends StatelessWidget {
  const _NetImg(this.url);

  final String url;

  @override
  Widget build(BuildContext context) {
    return Image.network(
      url,
      fit: BoxFit.cover,
      loadingBuilder: (context, child, progress) =>
          progress == null ? child : Container(color: _dark),
      errorBuilder: (context, error, stack) => Container(
        color: _dark,
        child: const Icon(Icons.broken_image_outlined, color: _grey),
      ),
    );
  }
}
