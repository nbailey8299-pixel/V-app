import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'home_widgets.dart' show PostCard;

const _grey = Color(0xFF8A8A8A);

/// One post on its own page (opened from notifications).
class PostViewScreen extends StatefulWidget {
  const PostViewScreen({super.key, required this.postId});

  final String postId;

  @override
  State<PostViewScreen> createState() => _PostViewScreenState();
}

class _PostViewScreenState extends State<PostViewScreen> {
  final _sb = Supabase.instance.client;

  late final Future<Map<String, dynamic>?> _post = _load();

  Future<Map<String, dynamic>?> _load() async {
    final row = await _sb
        .from('posts')
        .select(
          'id, author_id, community_id, body, image_urls, image_ratios, '
          'created_at, '
          'profiles!author_id(username, display_name, avatar_url, is_verified), '
          'communities!community_id(name, avatar_url, is_verified)',
        )
        .eq('id', widget.postId)
        .maybeSingle();

    if (row == null) return null;
    final post = Map<String, dynamic>.from(row);

    post['liked'] = false;
    post['like_count'] = 0;
    post['comment_count'] = 0;

    try {
      final me = _sb.auth.currentUser?.id;
      if (me != null) {
        final likes = await _sb
            .from('post_likes')
            .select('post_id')
            .eq('user_id', me)
            .eq('post_id', widget.postId);
        post['liked'] = (likes as List).isNotEmpty;
      }
    } catch (_) {}

    try {
      final s = await _sb
          .from('post_stats')
          .select('like_count, comment_count')
          .eq('post_id', widget.postId)
          .maybeSingle();
      post['like_count'] = (s?['like_count'] as num?)?.toInt() ?? 0;
      post['comment_count'] = (s?['comment_count'] as num?)?.toInt() ?? 0;
    } catch (_) {}

    return post;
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
        title: const Text('Post',
            style: TextStyle(color: Colors.white, fontSize: 17)),
      ),
      body: FutureBuilder<Map<String, dynamic>?>(
        future: _post,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(
              child: CircularProgressIndicator(
                  strokeWidth: 2, color: Colors.white),
            );
          }

          final post = snap.data;
          if (snap.hasError || post == null) {
            return const Center(
              child: Text('This post is no longer available.',
                  style: TextStyle(color: _grey)),
            );
          }

          return SingleChildScrollView(
            padding: const EdgeInsets.only(top: 8, bottom: 30),
            child: PostCard(
              post: post,
              mine: post['author_id'] == _sb.auth.currentUser?.id,
              onChanged: () async {
                if (mounted) Navigator.of(context).pop();
              },
            ),
          );
        },
      ),
    );
  }
}
