import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../widgets/v_logo.dart';
import 'home_widgets.dart';
import 'post_engagement.dart';
import 'video_post_player.dart';

const _grey = Color(0xFF8A8A8A);
const _dark = Color(0xFF111111);
const _blue = Color(0xFF4DA3FF);
const _green = Color(0xFF3DDC84);

final invisibleChars = RegExp(
    r'[\u00A0\u00AD\u034F\u115F\u1160\u1680\u17B4\u17B5\u180B-\u180E\u2000-\u200F\u2028-\u202F\u205F-\u206F\u2800\u3000\u3164\uFEFF\uFFA0]');

String visibleText(Object? s) =>
    (s ?? '').toString().replaceAll(invisibleChars, '').trim();

const _shortNames = {
  'call of duty mobile': 'CODM',
  'call of duty: mobile': 'CODM',
  'cod mobile': 'CODM',
};

String shortGame(String game) =>
    _shortNames[game.toLowerCase().trim()] ?? game;

Future<List<Map<String, dynamic>>> loadProfilePosts(String uid) async {
  final sb = Supabase.instance.client;
  final rows = await sb
      .from('posts')
      .select(
        'id, author_id, body, image_urls, image_ratios, video_url, created_at, '
        'profiles!author_id(username, display_name, avatar_url, is_verified, '
        'account_type, paid_verified_until)',
      )
      .eq('author_id', uid)
      .order('created_at', ascending: false)
      .limit(30);

  return _withExtras([
    for (final r in rows) Map<String, dynamic>.from(r as Map),
  ]);
}

Future<List<Map<String, dynamic>>> loadReposts(String uid) async {
  final rows = await Supabase.instance.client
      .from('reposts')
      .select(
        'posts!post_id(id, author_id, body, image_urls, image_ratios, '
        'video_url, created_at, '
        'profiles!author_id(username, display_name, avatar_url, is_verified, '
        'account_type, paid_verified_until))',
      )
      .eq('user_id', uid)
      .order('created_at', ascending: false)
      .limit(30);

  return _withExtras([
    for (final r in rows)
      if (r['posts'] != null) Map<String, dynamic>.from(r['posts'] as Map),
  ]);
}

Future<List<Map<String, dynamic>>> _withExtras(
    List<Map<String, dynamic>> posts) async {
  final sb = Supabase.instance.client;
  if (posts.isEmpty) return posts;
  final ids = [for (final p in posts) p['id'].toString()];
  var mine = <String>{};
  try {
    final me = sb.auth.currentUser?.id;
    if (me != null) {
      final likes = await sb
          .from('post_likes')
          .select('post_id')
          .eq('user_id', me)
          .inFilter('post_id', ids);
      mine = {for (final l in likes) l['post_id'].toString()};
    }
  } catch (_) {}

  var stats = <String, Map<String, dynamic>>{};
  try {
    final rowsStats = await sb
        .from('post_stats')
        .select('post_id, like_count, comment_count')
        .inFilter('post_id', ids);
    stats = {
      for (final s in rowsStats)
        s['post_id'].toString(): Map<String, dynamic>.from(s as Map),
    };
  } catch (_) {}

  for (final p in posts) {
    final id = p['id'].toString();
    final s = stats[id];
    p['liked'] = mine.contains(id);
    p['like_count'] = (s?['like_count'] as num?)?.toInt() ?? 0;
    p['comment_count'] = (s?['comment_count'] as num?)?.toInt() ?? 0;
  }
  return posts;
}

Future<bool> loadHasStatus(String uid) async {
  try {
    final rows = await Supabase.instance.client
        .from('statuses')
        .select('id')
        .eq('author_id', uid)
        .gt('expires_at', DateTime.now().toUtc().toIso8601String())
        .limit(1);
    return rows.isNotEmpty;
  } catch (_) {
    return false;
  }
}

Uri? linkUri(String raw) {
  final t = raw.trim();
  if (t.isEmpty || t.contains(' ')) return null;
  final u = Uri.tryParse(t.contains('://') ? t : 'https://$t');
  if (u == null || (u.scheme != 'https' && u.scheme != 'http')) return null;
  return u.host.contains('.') ? u : null;
}

Widget linkIcon(String url, {Color color = _grey}) {
  final host = linkUri(url)?.host.toLowerCase() ?? '';
  bool on(String d) => host == d || host.endsWith('.$d');
  FaIconData? icon;
  if (on('twitch.tv')) icon = FontAwesomeIcons.twitch;
  if (on('youtube.com') || on('youtu.be')) icon = FontAwesomeIcons.youtube;
  if (on('discord.gg') || on('discord.com')) icon = FontAwesomeIcons.discord;
  if (on('tiktok.com')) icon = FontAwesomeIcons.tiktok;
  if (on('instagram.com')) icon = FontAwesomeIcons.instagram;
  if (on('x.com') || on('twitter.com')) icon = FontAwesomeIcons.xTwitter;
  if (on('facebook.com')) icon = FontAwesomeIcons.facebook;
  if (icon != null) return FaIcon(icon, size: 22, color: color);
  if (on('kick.com')) {
    return SizedBox(
      width: 22,
      child: Text('K',
          textAlign: TextAlign.center,
          style: TextStyle(
              color: color, fontSize: 22, height: 1, fontWeight: FontWeight.w900)),
    );
  }
  return Icon(Icons.link, size: 24, color: color);
}

/// Avatar with status ring ONLY when [live] is true.
class PAvatar extends StatelessWidget {
  const PAvatar({
    super.key,
    required this.url,
    required this.live,
    required this.onTap,
  });

  final String url;
  final bool live;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const empty = ColoredBox(
      color: Colors.black,
      child: Center(child: VLogo(width: 46)),
    );

    final image = ClipOval(
      child: SizedBox(
        width: 85,
        height: 85,
        child: url.isEmpty
            ? empty
            : Image.network(url,
                fit: BoxFit.cover, errorBuilder: (c, e, s) => empty),
      ),
    );

    if (!live) {
      return GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(1.5),
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.black,
          ),
          child: image,
        ),
      );
    }

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(2.5),
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF4F8FE8), Color(0xFF8E6BE8)],
          ),
        ),
        child: Container(
          padding: const EdgeInsets.all(3),
          decoration: const BoxDecoration(
              color: Colors.black, shape: BoxShape.circle),
          child: image,
        ),
      ),
    );
  }
}

class PChip extends StatelessWidget {
  const PChip(this.label, {super.key});
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
      decoration: BoxDecoration(
        color: const Color(0xFF0C1116),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFF2C3A47)),
      ),
      child: Text(label.toUpperCase(),
          style: const TextStyle(
              color: Color(0xFFE0E0E0),
              fontSize: 11.5,
              fontWeight: FontWeight.w500)),
    );
  }
}

class PUidLine extends StatelessWidget {
  const PUidLine({
    super.key,
    required this.game,
    required this.uid,
    required this.onCopy,
  });

  final String game;
  final String uid;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onCopy,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: const Color(0xFF0E0E10),
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: const Color(0xFF2E2E33)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Text.rich(
            TextSpan(
              style: const TextStyle(fontSize: 12.2, fontWeight: FontWeight.w500),
              children: [
                TextSpan(
                  text: '${shortGame(game)} UID  |  ',
                  style: const TextStyle(color: _grey),
                ),
                TextSpan(
                  text: uid,
                  style: const TextStyle(color: Color(0xFFD0D0D0)),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          const Icon(Icons.copy_rounded, size: 14, color: _grey),
        ]),
      ),
    );
  }
}

class PMessageButton extends StatelessWidget {
  const PMessageButton({super.key, required this.onTap, this.busy = false});

  final VoidCallback onTap;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: busy ? null : onTap,
      child: Container(
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: const Color(0xFF0E0E10),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFF34343A)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            if (busy)
              const SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: Colors.white),
              )
            else
              const Icon(Icons.chat_bubble_outline_rounded,
                  size: 15, color: Colors.white),
            const SizedBox(width: 7),
            const Text(
              'Message',
              style: TextStyle(
                color: Colors.white,
                fontSize: 13.5,
                fontWeight: FontWeight.w500,
                height: 1.1,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class PConnectButton extends StatefulWidget {
  const PConnectButton({super.key, required this.userId});
  final String userId;

  @override
  State<PConnectButton> createState() => _PConnectButtonState();
}

class _PConnectButtonState extends State<PConnectButton> {
  final _sb = Supabase.instance.client;
  Map<String, dynamic>? _conn;
  bool _busy = false;

  String get _me => _sb.auth.currentUser!.id;
  String get _other => widget.userId;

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
    try {
      final row = await _sb
          .from('connections')
          .select('id, requester, addressee, status')
          .or('and(requester.eq.$_me,addressee.eq.$_other),and(requester.eq.$_other,addressee.eq.$_me)')
          .maybeSingle();
      if (mounted) setState(() => _conn = row);
    } catch (_) {}
  }

  Future<void> _tap() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final c = _conn;
      if (c == null) {
        await _sb
            .from('connections')
            .insert({'requester': _me, 'addressee': _other});
        _toast('Request sent');
      } else if (c['status'] == 'pending' && c['addressee'] == _me) {
        await _sb
            .from('connections')
            .update({'status': 'accepted'}).eq('id', c['id']);
        _toast('Connected');
      } else if (c['status'] == 'pending') {
        await _sb.from('connections').delete().eq('id', c['id']);
        _toast('Request cancelled');
      } else {
        final ok = await showDialog<bool>(
          context: context,
          builder: (d) => AlertDialog(
            backgroundColor: const Color(0xFF111111),
            title: const Text('Remove connection?',
                style: TextStyle(color: Colors.white, fontSize: 18)),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(d).pop(false),
                child: const Text('Cancel',
                    style: TextStyle(color: Colors.white)),
              ),
              TextButton(
                onPressed: () => Navigator.of(d).pop(true),
                child: const Text('Remove',
                    style: TextStyle(color: Colors.white)),
              ),
            ],
          ),
        );
        if (ok != true) return;
        await _sb.from('connections').delete().eq('id', c['id']);
        _toast('Connection removed');
      }
      await _load();
    } on PostgrestException catch (e) {
      _toast(e.message);
    } catch (_) {
      _toast('Something went wrong. Try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = _conn;
    String label;
    bool blue;
    if (c == null) {
      label = 'Connect';
      blue = true;
    } else if (c['status'] == 'accepted') {
      label = 'Connected';
      blue = false;
    } else if (c['addressee'] == _me) {
      label = 'Accept';
      blue = true;
    } else {
      label = 'Requested';
      blue = false;
    }
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: GestureDetector(
        onTap: _tap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: label == 'Connected'
                ? const Color(0xFF0F2A1C)
                : const Color(0xFF1C1C1C),
            borderRadius: BorderRadius.circular(18),
            border:
                blue
                    ? Border.all(color: _blue.withAlpha(120), width: 1.2)
                    : label == 'Connected'
                        ? Border.all(color: _green.withAlpha(120))
                        : null,
          ),
          child: Text(label,
              style: TextStyle(
                  color: blue
                      ? Colors.white
                      : label == 'Connected'
                          ? _green
                          : _grey,
                  fontSize: 14,
                  fontWeight: FontWeight.w500)),
        ),
      ),
    );
  }
}

class ProfilePhotoPost extends StatelessWidget {
  const ProfilePhotoPost({
    super.key,
    required this.post,
    required this.mine,
    required this.onChanged,
  });

  final Map<String, dynamic> post;
  final bool mine;
  final Future<void> Function() onChanged;

  String get _ago {
    final t = DateTime.tryParse('${post['created_at']}');
    if (t == null) return '';
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return 'now';
    if (d.inHours < 1) return '${d.inMinutes}m ago';
    if (d.inDays < 1) return '${d.inHours}h ago';
    return '${d.inDays}d ago';
  }

  Future<void> _menu(BuildContext context) async {
    final ok = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: const Color(0xFF111111),
      builder: (sheet) => SafeArea(
        child: ListTile(
          leading: Icon(mine ? Icons.delete_outline : Icons.flag_outlined,
              color: Colors.white),
          title: Text(mine ? 'Delete post' : 'Report',
              style: const TextStyle(color: Colors.white)),
          onTap: () => Navigator.of(sheet).pop(true),
        ),
      ),
    );
    if (ok != true || !context.mounted) return;
    if (!mine) {
      vToast(context, 'Reporting is coming soon');
      return;
    }
    final sure = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        backgroundColor: const Color(0xFF111111),
        title: const Text('Delete this post?',
            style: TextStyle(color: Colors.white)),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(d).pop(false),
              child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.of(d).pop(true),
              child: const Text('Delete')),
        ],
      ),
    );
    if (sure != true) return;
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

  @override
  Widget build(BuildContext context) {
    final profile = post['profiles'] as Map?;
    final name =
        (profile?['display_name'] ?? profile?['username'] ?? 'V user')
            .toString();
    final body = (post['body'] ?? '').toString();
    final urls = List<String>.from(post['image_urls'] ?? const []);
    final videoUrl = (post['video_url'] ?? '').toString();

    Widget media(TileWrap wrap) {
      Widget img(int i, [double ratio = 4 / 5]) => wrap(
            i,
            AspectRatio(
              aspectRatio: ratio,
              child: Image.network(urls[i],
                  fit: BoxFit.cover,
                  errorBuilder: (c, e, s) => const ColoredBox(color: _dark)),
            ),
          );
      Widget pair(int a, int b) => Row(children: [
            Expanded(child: img(a)),
            const SizedBox(width: 2),
            Expanded(child: img(b)),
          ]);
      if (urls.length == 1) return img(0);
      if (urls.length == 2) return pair(0, 1);
      return Column(children: [
        urls.length == 3 ? img(0, 1.6) : pair(0, 1),
        const SizedBox(height: 2),
        urls.length == 3 ? pair(1, 2) : pair(2, 3),
      ]);
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (body.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: Text(body,
                style: const TextStyle(
                    color: Colors.white, fontSize: 15, height: 1.35)),
          ),
        if (videoUrl.isNotEmpty) VideoPostPlayer(url: videoUrl),
        PostEngagement(
          postId: post['id'].toString(),
          urls: urls,
          initialLiked: post['liked'] as bool?,
          initialLikes: (post['like_count'] as num?)?.toInt(),
          initialComments: (post['comment_count'] as num?)?.toInt(),
          overlayHeader: Row(children: [
            VAvatar(url: profile?['avatar_url']?.toString(), size: 16),
            const SizedBox(width: 6),
            Flexible(
              child: Text(name,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w600)),
            ),
            Text('  •  $_ago',
                style:
                    const TextStyle(color: Color(0xCCFFFFFF), fontSize: 11)),
          ]),
          mediaBuilder: (wrap) => GestureDetector(
            onLongPress: () => _menu(context),
            child: media(wrap),
          ),
        ),
      ]),
    );
  }
}