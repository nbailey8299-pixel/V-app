// community_posts_screen.dart
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'community_create_post_screen.dart';
import 'home_widgets.dart' show PostCard, vToast;

const _bg = Color(0xFF000000);
const _grey = Color(0xFF8A8A8A);

class CommunityPostsScreen extends StatefulWidget {
  const CommunityPostsScreen({
    super.key,
    required this.communityId,
    this.communityName,
    this.communityVerified = false,
  });

  final String communityId;
  final String? communityName;
  final bool communityVerified;

  @override
  State<CommunityPostsScreen> createState() => _CommunityPostsScreenState();
}

class _CommunityPostsScreenState extends State<CommunityPostsScreen> {
  final _sb = Supabase.instance.client;
  bool _loading = true;
  bool _canPost = false;
  String? _error;
  List<Map<String, dynamic>> _posts = [];
  Map<String, dynamic> _community = {};

  String get _me => _sb.auth.currentUser?.id ?? '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final c = await _sb
          .from('communities')
          .select('id, name, avatar_url, is_verified, is_private')
          .eq('id', widget.communityId)
          .maybeSingle();
      if (c != null) {
        _community = Map<String, dynamic>.from(c as Map);
      } else {
        _community = {
          'id': widget.communityId,
          'name': widget.communityName ?? 'Community',
          'is_verified': widget.communityVerified,
        };
      }

      bool canPost = false;
      if (_me.isNotEmpty) {
        try {
          final mem = await _sb
              .from('community_members')
              .select('role')
              .eq('community_id', widget.communityId)
              .eq('user_id', _me)
              .maybeSingle();
          final role = (mem?['role'] ?? '').toString().trim().toLowerCase();
          canPost = role == 'owner' || role == 'admin';
        } catch (_) {}
      }

      try {
        final ov = await _sb
            .from('community_overview')
            .select('member_count')
            .eq('id', widget.communityId)
            .maybeSingle();
        if (ov != null) {
          _community['member_count'] = ov['member_count'];
        }
      } catch (_) {}

      final raw = await _sb
          .from('posts')
          .select(
            'id, author_id, community_id, body, image_urls, image_ratios, '
            'video_url, video_trim_start_ms, video_trim_end_ms, created_at, game_tags, '
            'post_type, poll_options, poll_ends_at, challenge_target_community_id, '
            'tournament_id, moderation_status, is_flagged, '
            'is_sponsored, sponsored_label, sponsor_cta_url, sponsor_badge_text',
          )
          .eq('community_id', widget.communityId)
          .order('created_at', ascending: false)
          .limit(150);

      final rows = [
        for (final r in raw)
          if ((r['moderation_status'] ?? 'published').toString() != 'removed')
            Map<String, dynamic>.from(r as Map)
      ];

      if (rows.isNotEmpty) {
        final postIds = [for (final p in rows) p['id'].toString()];
        final authorIds = {
          for (final p in rows)
            if (p['author_id'] != null) p['author_id'].toString()
        }.toList();

        Map<String, Map<String, dynamic>> profMap = {};
        if (authorIds.isNotEmpty) {
          try {
            final profs = await _sb
                .from('profiles')
                .select(
                    'id, username, display_name, avatar_url, is_verified, account_type, paid_verified_until, message_privacy')
                .inFilter('id', authorIds);
            profMap = {
              for (final p in profs)
                p['id'].toString(): Map<String, dynamic>.from(p as Map),
            };
          } catch (_) {}
        }

        Map<String, Map<String, dynamic>> statsMap = {};
        try {
          final st = await _sb
              .from('post_stats')
              .select('post_id, like_count, comment_count')
              .inFilter('post_id', postIds);
          statsMap = {
            for (final s in st)
              s['post_id'].toString(): Map<String, dynamic>.from(s as Map),
          };
        } catch (_) {}

        Set<String> likedSet = {};
        if (_me.isNotEmpty) {
          try {
            final lk = await _sb
                .from('post_likes')
                .select('post_id')
                .eq('user_id', _me)
                .inFilter('post_id', postIds);
            likedSet = {for (final l in lk) l['post_id'].toString()};
          } catch (_) {}
        }

        final pollIds = [
          for (final p in rows)
            if ((p['post_type'] ?? 'normal') == 'poll') p['id'].toString()
        ];
        final countsByPost = <String, Map<String, int>>{};
        final myVotes = <String, String>{};
        if (pollIds.isNotEmpty) {
          try {
            final votes = await _sb
                .from('post_poll_votes')
                .select('post_id, user_id, option_id')
                .inFilter('post_id', pollIds);
            for (final v in votes) {
              final pid = v['post_id'].toString();
              final oid = v['option_id'].toString();
              countsByPost.putIfAbsent(pid, () => {});
              countsByPost[pid]![oid] =
                  (countsByPost[pid]![oid] ?? 0) + 1;
              if (v['user_id'].toString() == _me) myVotes[pid] = oid;
            }
          } catch (_) {}
        }

        final challengeIds = [
          for (final p in rows)
            if ((p['post_type'] ?? 'normal') == 'challenge')
              p['id'].toString()
        ];
        Map<String, Map<String, dynamic>> chMap = {};
        Map<String, Map<String, dynamic>> targetCommMap = {};
        if (challengeIds.isNotEmpty) {
          try {
            final chRows = await _sb
                .from('community_challenges')
                .select(
                    'post_id, from_community_id, to_community_id, status, moderator_title, ended_at')
                .inFilter('post_id', challengeIds);
            chMap = {
              for (final r in chRows)
                r['post_id'].toString():
                    Map<String, dynamic>.from(r as Map),
            };
            final toIds = {
              for (final r in chRows)
                if (r['to_community_id'] != null)
                  r['to_community_id'].toString()
            }.toList();
            if (toIds.isNotEmpty) {
              final cs = await _sb
                  .from('communities')
                  .select('id, name, avatar_url, is_verified')
                  .inFilter('id', toIds);
              targetCommMap = {
                for (final c in cs)
                  c['id'].toString(): Map<String, dynamic>.from(c as Map),
              };
            }
          } catch (_) {}
        }

        for (final p in rows) {
          final id = p['id'].toString();
          p['profiles'] = profMap[p['author_id'].toString()];
          p['communities'] = _community;
          p['liked'] = likedSet.contains(id);
          p['like_count'] =
              (statsMap[id]?['like_count'] as num?)?.toInt() ?? 0;
          p['comment_count'] =
              (statsMap[id]?['comment_count'] as num?)?.toInt() ?? 0;
          p['is_sponsored'] = p['is_sponsored'] == true ||
              (p['post_type'] ?? '').toString() == 'sponsored';
          p['sponsored_label'] =
              (p['sponsored_label'] ?? p['sponsor_badge_text'] ?? 'Sponsored')
                  .toString();
          if (countsByPost.containsKey(id)) {
            p['poll_counts'] = countsByPost[id];
          }
          if (myVotes.containsKey(id)) {
            p['my_poll_vote'] = myVotes[id];
          }
          if (chMap.containsKey(id)) {
            final ch = chMap[id]!;
            p['challenge_status'] = ch['status'] ?? 'pending';
            p['challenge_moderator_title'] = ch['moderator_title'] ?? 'Host';
            final toId = ch['to_community_id']?.toString();
            if (toId != null) {
              p['challenge_target_community'] = targetCommMap[toId];
            }
          }
        }
      }

      if (!mounted) return;
      setState(() {
        _canPost = canPost;
        _posts = rows;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _createPost() async {
    final posted = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => CommunityCreatePostScreen(
          communityId: widget.communityId,
          communityName:
              (widget.communityName ?? _community['name'] ?? 'Community')
                  .toString(),
          communityVerified: _community['is_verified'] == true,
        ),
      ),
    );
    if (posted == true && mounted) {
      vToast(context, 'Post published');
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final title =
        (widget.communityName ?? _community['name'] ?? 'Community').toString();
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _bg,
        elevation: 0,
        scrolledUnderElevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: Text(
          '$title · Posts',
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
              color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700),
        ),
        actions: [
          if (_canPost)
            IconButton(
              onPressed: _createPost,
              tooltip: 'New community post',
              icon: const Icon(Icons.add, color: Colors.white),
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: Colors.white))
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'Could not load posts.\n$_error',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: _grey),
                    ),
                  ),
                )
              : RefreshIndicator(
                  color: Colors.white,
                  backgroundColor: const Color(0xFF111111),
                  onRefresh: _load,
                  child: _posts.isEmpty
                      ? ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          children: [
                            const SizedBox(height: 100),
                            const Center(
                              child: Text('No community posts yet.',
                                  style: TextStyle(
                                      color: _grey, fontSize: 14)),
                            ),
                            if (_canPost) ...[
                              const SizedBox(height: 16),
                              Center(
                                child: ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.white,
                                    foregroundColor: Colors.black,
                                  ),
                                  onPressed: _createPost,
                                  icon: const Icon(Icons.add, size: 18),
                                  label: const Text('Create post'),
                                ),
                              ),
                            ],
                          ],
                        )
                      : ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(0, 8, 0, 30),
                          children: [
                            for (final p in _posts)
                              PostCard(
                                key: ValueKey(p['id']),
                                post: p,
                                mine: p['author_id'].toString() == _me,
                                onChanged: _load,
                                showCommunityJoinButton: false,
                              ),
                          ],
                        ),
                ),
    );
  }
}