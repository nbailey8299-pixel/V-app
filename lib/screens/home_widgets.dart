import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../v_block.dart';
import '../v_links.dart';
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
    ..showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: const Color(0xFF1A1A1A),
        duration: const Duration(seconds: 2),
      ),
    );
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
    double labelSize = 11.5,
    Widget? badge,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.only(right: 13),
        child: SizedBox(
          width: 66,
          child: Column(
            children: [
              circle,
              const SizedBox(height: 5),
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
                    const SizedBox(width: 2),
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
    HapticFeedback.selectionClick();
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
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0.92, end: 1.0),
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.easeOutBack,
                  builder: (context, scale, child) =>
                      Transform.scale(scale: scale, child: child),
                  child: Container(
                    width: 23,
                    height: 23,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.black, width: 2),
                    ),
                    child: const Icon(
                      Icons.add,
                      size: 15,
                      color: Colors.black,
                    ),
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
      height: 98,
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
      () => view(
        context,
        authorId: s['author_id'].toString(),
        name: name,
        avatar: avatar,
        mine: false,
      ),
      badge: verifiedBadgeFor(p, size: 12),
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

  Future<void> _hidePost(BuildContext context) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = 'v_hidden_posts';
      final list = prefs.getStringList(key) ?? [];
      final id = post['id'].toString();
      if (!list.contains(id)) {
        list.add(id);
        await prefs.setStringList(key, list);
      }
      if (context.mounted) {
        vToast(context, 'Hidden. You will see fewer posts like this.');
      }
      await onChanged();
    } catch (_) {}
  }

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
    HapticFeedback.selectionClick();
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
            else ...[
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
              ListTile(
                leading: const Icon(Icons.block_outlined, color: Colors.white),
                title: const Text(
                  'Block user',
                  style: TextStyle(color: Colors.white),
                ),
                onTap: () {
                  Navigator.of(sheet).pop();
                  vToggleBlock(context, post['author_id'].toString(),
                      onChanged: () => onChanged());
                },
              ),
              ListTile(
                leading:
                    const Icon(Icons.visibility_off_outlined, color: Colors.white),
                title: const Text(
                  'Not interested',
                  style: TextStyle(color: Colors.white),
                ),
                onTap: () {
                  Navigator.of(sheet).pop();
                  _hidePost(context);
                },
              ),
            ],
            ListTile(
              leading: const Icon(Icons.link_rounded, color: Colors.white),
              title: const Text(
                'Copy link',
                style: TextStyle(color: Colors.white),
              ),
              onTap: () {
                Navigator.of(sheet).pop();
                vCopyLink(context, vPostLink(post['id'].toString()));
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _gameTagsChips() {
    final raw = post['game_tags'];
    if (raw is! List) return const SizedBox.shrink();
    final tags = [for (final t in raw) t.toString()].where((t) => t.isNotEmpty);
    if (tags.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Wrap(spacing: 6, runSpacing: 6, children: [
        for (final t in tags)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFF0C1116),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFF2C3A47)),
            ),
            child: Text(
              t.toUpperCase(),
              style: const TextStyle(
                color: Color(0xFFE0E0E0),
                fontSize: 10.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
      ]),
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
    final Widget? badge = community != null
        ? (community['is_verified'] == true
            ? const VerifiedBadge(size: 15)
            : null)
        : verifiedBadgeFor(profile, size: 15);
    final body = (post['body'] ?? '').toString();
    final urls = List<String>.from(post['image_urls'] ?? const []);
    final ratios = <double>[];
    final rawRatios = post['image_ratios'];
    if (rawRatios is List) {
      for (final r in rawRatios) {
        if (r is num) ratios.add(r.toDouble());
      }
    }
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
              child: VExpandableRichText(
                text: body,
                maxLines: 2,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  height: 1.35,
                ),
              ),
            ),
          _gameTagsChips(),
          if (videoUrl.isNotEmpty) VideoPostPlayer(url: videoUrl),
          PostEngagement(
            postId: post['id'].toString(),
            urls: urls,
            initialLiked: post['liked'] as bool?,
            initialLikes: (post['like_count'] as num?)?.toInt(),
            initialComments: (post['comment_count'] as num?)?.toInt(),
            mediaBuilder: (wrap) =>
                _PostMedia(urls: urls, wrap: wrap, ratios: ratios),
          ),
          const _FadeDivider(),
        ],
      ),
    );
  }
}

class _PostMedia extends StatelessWidget {
  const _PostMedia({required this.urls, required this.wrap, this.ratios = const []});

  final List<String> urls;
  final TileWrap wrap;
  final List<double> ratios;

  static const double _ratio = 4 / 5;

  static const _heights = [
    4 / 5,
    4 / 3,
    16 / 9,
    16 / 5,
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
        double ratio;
        if (ratios.isNotEmpty && ratios[0] > 0.3 && ratios[0] < 3.0) {
          ratio = ratios[0].clamp(0.6, 1.91);
        } else {
          final sum = urls[0].codeUnits.fold<int>(0, (a, b) => a + b);
          ratio = _heights[sum % _heights.length];
        }
        return _img(0, ratio);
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
      frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
        if (wasSynchronouslyLoaded) return child;
        return AnimatedOpacity(
          opacity: frame == null ? 0 : 1,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOut,
          child: child,
        );
      },
      loadingBuilder: (context, child, progress) =>
          progress == null ? child : const _ShimmerBox(),
      errorBuilder: (context, error, stack) => Container(
        color: _dark,
        child: const Icon(Icons.broken_image_outlined, color: _grey),
      ),
    );
  }
}

class _ShimmerBox extends StatefulWidget {
  const _ShimmerBox();

  @override
  State<_ShimmerBox> createState() => _ShimmerBoxState();
}

class _ShimmerBoxState extends State<_ShimmerBox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final t = _c.value;
        return Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment(-1.0 + 2 * t, -0.3),
              end: Alignment(-0.2 + 2 * t, 0.3),
              colors: const [
                Color(0xFF121212),
                Color(0xFF1E1E1E),
                Color(0xFF121212),
              ],
            ),
          ),
        );
      },
    );
  }
}