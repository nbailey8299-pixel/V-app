import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'home_widgets.dart' show PostCard;

const _grey = Color(0xFF8A8A8A);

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
          'video_url, video_trim_start_ms, video_trim_end_ms, created_at, game_tags, '
          'post_type, poll_options, poll_ends_at, challenge_target_community_id, tournament_id, '
          'profiles!author_id(username, display_name, avatar_url, is_verified), '
          'communities!community_id(id, name, avatar_url, is_verified, is_private)',
        )
        .eq('id', widget.postId)
        .maybeSingle();

    if (row == null) return null;
    final post = Map<String, dynamic>.from(row);

    final cid = post['community_id']?.toString();
    final me = _sb.auth.currentUser?.id;

    if (cid != null) {
      try {
        final ov = await _sb
            .from('community_overview')
            .select('member_count')
            .eq('id', cid)
            .maybeSingle();
        if (post['communities'] is Map) {
          post['communities']['member_count'] = ov?['member_count'];
        }
      } catch (_) {}

      if (me != null) {
        try {
          final m = await _sb
              .from('community_members')
              .select('community_id')
              .eq('community_id', cid)
              .eq('user_id', me)
              .eq('status', 'active')
              .maybeSingle();
          post['community_is_member'] = m != null;
        } catch (_) {}
        try {
          final r = await _sb
              .from('community_join_requests')
              .select('id')
              .eq('community_id', cid)
              .eq('user_id', me)
              .eq('status', 'pending')
              .maybeSingle();
          post['community_request_pending'] = r != null;
        } catch (_) {}
      }
    }

    final postType = (post['post_type'] ?? 'normal').toString();
    if (postType == 'poll') {
      try {
        final votes = await _sb
            .from('post_poll_votes')
            .select('user_id, option_id')
            .eq('post_id', widget.postId);
        final counts = <String, int>{};
        String? mine;
        for (final v in votes) {
          final oid = v['option_id'].toString();
          counts[oid] = (counts[oid] ?? 0) + 1;
          if (me != null && v['user_id'].toString() == me) mine = oid;
        }
        post['poll_counts'] = counts;
        post['my_poll_vote'] = mine;
      } catch (_) {}
    }

    if (postType == 'challenge') {
      try {
        final ch = await _sb
            .from('community_challenges')
            .select('from_community_id, to_community_id, status')
            .eq('post_id', widget.postId)
            .maybeSingle();
        if (ch != null) {
          post['challenge_status'] = ch['status'];
          final toId = ch['to_community_id']?.toString();
          if (toId != null) {
            try {
              final tc = await _sb
                  .from('communities')
                  .select('id, name, avatar_url, is_verified')
                  .eq('id', toId)
                  .maybeSingle();
              post['challenge_target_community'] = tc;
            } catch (_) {}
            if (me != null) {
              try {
                final cm = await _sb
                    .from('community_members')
                    .select('role')
                    .eq('community_id', toId)
                    .eq('user_id', me)
                    .eq('status', 'active')
                    .maybeSingle();
                final role = (cm?['role'] ?? '').toString();
                post['can_respond_challenge'] =
                    role == 'owner' || role == 'admin';
              } catch (_) {}
            }
          }
        }
      } catch (_) {}
    }

    post['liked'] = false;
    post['like_count'] = 0;
    post['comment_count'] = 0;

    try {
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