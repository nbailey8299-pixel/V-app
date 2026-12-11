import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'create_status_screen.dart';
import 'post_engagement.dart';
import 'profile_screen.dart';
import 'status_viewer_screen.dart';

const _grey = Color(0xFF8A8A8A);
const _dark = Color(0xFF111111);

void vToast(BuildContext context, String msg) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: const Color(0xFF1A1A1A),
      duration: const Duration(seconds: 2),
    ));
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
            ? Image.network(url!,
                fit: BoxFit.cover,
                errorBuilder: (c, e, s) =>
                    Icon(Icons.person, color: _grey, size: size * 0.55))
            : Icon(Icons.person, color: _grey, size: size * 0.55),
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

  /// Your own picture, shown in the "Your Status" circle.
  final String? myAvatarUrl;

  /// Called after you post or delete a status, so the feed can reload.
  final VoidCallback? onChanged;

  String get _me => Supabase.instance.client.auth.currentUser?.id ?? '';

  Widget _item(Widget circle, String label, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.only(right: 14),
        child: SizedBox(
          width: 68,
          child: Column(children: [
            circle,
            const SizedBox(height: 7),
            Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, fontSize: 12)),
          ]),
        ),
      ),
    );
  }

  Future<void> _create(BuildContext context) async {
    final posted = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const CreateStatusScreen()),
    );
    if (posted == true) onChanged?.call();
  }

  Future<void> _view(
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

  /// Your own circle: your picture in a ring, with a small white plus badge
  /// on the bottom right edge. The badge posts a new status. The circle opens
  /// your live statuses (or posts one if you have none). The ring turns white
  /// while you have a live status.
  Widget _own(BuildContext context, bool live) {
    void open() => _view(context,
        authorId: _me, name: 'Your Status', avatar: myAvatarUrl, mine: true);
    return _item(
      SizedBox(
        width: 64,
        height: 64,
        child: Stack(clipBehavior: Clip.none, children: [
          GestureDetector(
            onTap: live ? open : () => _create(context),
            child: Container(
              width: 64,
              height: 64,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF1C1C1C),
                border: Border.all(
                    color: live ? Colors.white : const Color(0xFF5A5A5A),
                    width: 1.5),
              ),
              child: VAvatar(url: myAvatarUrl, size: 54),
            ),
          ),
          Positioned(
            right: -3,
            bottom: -3,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _create(context),
              child: Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.black, width: 2),
                ),
                child: const Icon(Icons.add, size: 16, color: Colors.black),
              ),
            ),
          ),
        ]),
      ),
      'Your Status',
      live ? open : () => _create(context),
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
            padding: const EdgeInsets.only(left: 16),
            children: [
              _own(context, live),
              for (final s in others)
                _other(context, s),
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
      Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 1.5),
        ),
        child: VAvatar(url: avatar, size: 58),
      ),
      name,
      () => _view(
        context,
        authorId: s['author_id'].toString(),
        name: name,
        avatar: avatar,
        mine: false,
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// One post: header, text, photos (each keeps its own shape), action row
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

/// A thin line that fades out at both ends, so it blends into the background.
/// It is a little more visible than before in the middle.
class _FadeDivider extends StatelessWidget {
  const _FadeDivider();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 1,
      margin: const EdgeInsets.only(top: 6),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [
            Color(0x00FFFFFF),
            Color(0x38FFFFFF),
            Color(0x38FFFFFF),
            Color(0x00FFFFFF),
          ],
          stops: [0.0, 0.2, 0.8, 1.0],
        ),
      ),
    );
  }
}

/// How tall a post's photos may get, as a share of the screen height.
/// Each post gets one of three sizes (decided by its id, so a post always
/// looks the same): big as before, medium, or small.
double _heightShare(String postId) {
  var sum = 0;
  for (final c in postId.codeUnits) {
    sum += c;
  }
  switch (sum % 3) {
    case 0:
      return 0.5; // big: the same as before
    case 1:
      return 0.4; // medium
    default:
      return 0.32; // small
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
        title: const Text('Delete this post?',
            style: TextStyle(color: Colors.white)),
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
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (mine)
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
              title:
                  const Text('Report', style: TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.of(sheet).pop();
                vToast(context, 'Reporting is coming soon');
              },
            ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final profile = post['profiles'] as Map?;
    final name = (profile?['display_name'] ?? profile?['username'] ?? 'V user')
        .toString();
    final verified = profile?['is_verified'] == true;
    final body = (post['body'] ?? '').toString();
    final urls = List<String>.from(post['image_urls'] ?? const []);
    final ratios = [
      for (final r in (post['image_ratios'] as List? ?? const []))
        (r as num).toDouble(),
    ];

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 4, 8),
          child: Row(children: [
            GestureDetector(
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) =>
                      ProfileScreen(userId: post['author_id'].toString()),
                ),
              ),
              child:
                  VAvatar(url: profile?['avatar_url']?.toString(), size: 42),
            ),
            const SizedBox(width: 11),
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
                              fontSize: 15,
                              fontWeight: FontWeight.w600)),
                    ),
                    if (verified) ...[
                      const SizedBox(width: 5),
                      const Icon(Icons.verified, size: 15, color: Colors.white),
                    ],
                  ]),
                  Text(_timeAgo((post['created_at'] ?? '').toString()),
                      style: const TextStyle(color: _grey, fontSize: 12)),
                ],
              ),
            ),
            IconButton(
              onPressed: () => _menu(context),
              icon: const Icon(Icons.more_vert, color: Colors.white, size: 22),
            ),
          ]),
        ),
        if (body.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: Text(body,
                style: const TextStyle(
                    color: Colors.white, fontSize: 15, height: 1.35)),
          ),
        PostEngagement(
          postId: post['id'].toString(),
          urls: urls,
          initialLiked: post['liked'] as bool?,
          initialLikes: (post['like_count'] as num?)?.toInt(),
          initialComments: (post['comment_count'] as num?)?.toInt(),
          mediaBuilder: (wrap) => _PostMedia(
            urls: urls,
            ratios: ratios,
            wrap: wrap,
            heightShare: _heightShare(post['id'].toString()),
          ),
        ),
        const _FadeDivider(),
      ]),
    );
  }
}

/// Edge to edge, no frame. Every photo keeps its own shape (tall, square
/// or wide), but together the photos of one post never use more than
/// [heightShare] of the screen height (0.5, 0.4 or 0.32 depending on the
/// post). 2 to 4 photos use a tidy grid.
/// Every photo is wrapped so a tap opens it and a double tap likes the post.
class _PostMedia extends StatelessWidget {
  const _PostMedia({
    required this.urls,
    required this.ratios,
    required this.wrap,
    required this.heightShare,
  });

  final List<String> urls;
  final List<double> ratios;
  final TileWrap wrap;
  final double heightShare;

  /// The photo's own shape (width / height), but never taller than [maxH]
  /// when it is [w] wide, and never wider than 1.9.
  double _ratio(int i, double w, double maxH) {
    final raw = i < ratios.length ? ratios[i] : 1.0;
    final top = raw > 1.9 ? 1.9 : raw;
    var lowest = w / maxH;
    if (lowest > 1.9) lowest = 1.9;
    return top < lowest ? lowest : top;
  }

  Widget _img(int i, double ratio) =>
      wrap(i, AspectRatio(aspectRatio: ratio, child: _NetImg(urls[i])));

  Widget _row(int a, int b, double ratio) => Row(children: [
        Expanded(child: _img(a, ratio)),
        const SizedBox(width: 2),
        Expanded(child: _img(b, ratio)),
      ]);

  @override
  Widget build(BuildContext context) {
    if (urls.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(builder: (context, c) {
      final w = c.maxWidth;
      // A post's photos never use more than its share of the screen height.
      final maxH = MediaQuery.of(context).size.height * heightShare;
      final tile = (w - 2) / 2; // one square tile in a row of two
      switch (urls.length) {
        case 1:
          return _img(0, _ratio(0, w, maxH));
        case 2:
          return _row(0, 1, tile > maxH ? tile / maxH : 1.0);
        case 3:
          final room = maxH - tile - 2;
          final first = room > 40 ? _ratio(0, w, room) : 1.9;
          return Column(children: [
            _img(0, first),
            const SizedBox(height: 2),
            _row(1, 2, 1.0),
          ]);
        default:
          final rowMax = (maxH - 2) / 2;
          final r = tile > rowMax ? tile / rowMax : 1.0;
          return Column(children: [
            _row(0, 1, r),
            const SizedBox(height: 2),
            _row(2, 3, r),
          ]);
      }
    });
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
