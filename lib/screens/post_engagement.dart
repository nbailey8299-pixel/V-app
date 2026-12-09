import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'comments_sheet.dart';
import 'photo_viewer_screen.dart';

/// Wraps one photo tile so it reacts to tap and double tap.
typedef TileWrap = Widget Function(int index, Widget tile);

/// The photos of a post plus the row of buttons under them.
/// - tap a photo: open it full screen
/// - double tap a photo: like the post
/// - heart: like or unlike, speech bubble: comments
/// Repost and share are placeholders for now.
class PostEngagement extends StatefulWidget {
  const PostEngagement({
    super.key,
    required this.postId,
    required this.urls,
    required this.mediaBuilder,
  });

  final String postId;
  final List<String> urls;

  /// Builds the photo layout. Call `wrap(index, tile)` around every photo tile.
  final Widget Function(TileWrap wrap) mediaBuilder;

  @override
  State<PostEngagement> createState() => _PostEngagementState();
}

class _PostEngagementState extends State<PostEngagement> {
  final _sb = Supabase.instance.client;
  bool _liked = false;
  bool _busy = false;
  bool _burst = false;

  @override
  void initState() {
    super.initState();
    _loadLiked();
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
      final r = await _sb
          .from('post_likes')
          .select('post_id')
          .eq('post_id', widget.postId)
          .eq('user_id', _sb.auth.currentUser!.id)
          .maybeSingle();
      if (mounted) setState(() => _liked = r != null);
    } catch (_) {}
  }

  Future<void> _setLiked(bool want) async {
    if (_busy || want == _liked) return;
    _busy = true;
    setState(() => _liked = want);
    try {
      final uid = _sb.auth.currentUser!.id;
      if (want) {
        await _sb.from('post_likes').insert({'post_id': widget.postId});
      } else {
        await _sb
            .from('post_likes')
            .delete()
            .eq('post_id', widget.postId)
            .eq('user_id', uid);
      }
    } on PostgrestException catch (e) {
      if (e.code != '23505') {
        if (mounted) {
          setState(() => _liked = !want);
          _toast('Could not update your like.');
        }
      }
    } catch (_) {
      if (mounted) {
        setState(() => _liked = !want);
        _toast('Could not update your like.');
      }
    } finally {
      _busy = false;
    }
  }

  void _doubleTap() {
    _setLiked(true);
    setState(() => _burst = true);
    Future.delayed(const Duration(milliseconds: 750), () {
      if (mounted) setState(() => _burst = false);
    });
  }

  Widget _wrap(int index, Widget tile) {
    return GestureDetector(
      onTap: () => Navigator.of(context).push(MaterialPageRoute(
        builder: (_) =>
            PhotoViewerScreen(urls: widget.urls, initialIndex: index),
      )),
      onDoubleTap: _doubleTap,
      child: tile,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (widget.urls.isNotEmpty)
        Stack(alignment: Alignment.center, children: [
          widget.mediaBuilder(_wrap),
          IgnorePointer(
            child: AnimatedOpacity(
              opacity: _burst ? 1 : 0,
              duration: const Duration(milliseconds: 200),
              child: AnimatedScale(
                scale: _burst ? 1.0 : 0.5,
                duration: const Duration(milliseconds: 250),
                curve: Curves.easeOutBack,
                child: const Icon(
                  Icons.favorite,
                  size: 96,
                  color: Colors.white,
                  shadows: [Shadow(blurRadius: 24, color: Colors.black54)],
                ),
              ),
            ),
          ),
        ]),
      Padding(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
        child: Row(children: [
          IconButton(
            onPressed: () => _setLiked(!_liked),
            icon: Icon(_liked ? Icons.favorite : Icons.favorite_border,
                color: Colors.white, size: 27),
          ),
          IconButton(
            onPressed: () => showCommentsSheet(context, widget.postId),
            icon: const Icon(Icons.chat_bubble_outline,
                color: Colors.white, size: 27),
          ),
          IconButton(
            onPressed: () => _toast('Repost is coming soon'),
            icon: const Icon(Icons.repeat, color: Colors.white, size: 27),
          ),
          const Spacer(),
          IconButton(
            onPressed: () => _toast('Share is coming soon'),
            icon: Transform.rotate(
              angle: -0.5,
              child: const Icon(Icons.send_outlined,
                  color: Colors.white, size: 25),
            ),
          ),
        ]),
      ),
    ]);
  }
}
