import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'home_widgets.dart' show PostCard, vToast;
import 'official_edit_screen.dart';
import 'official_followers_screen.dart';
import 'official_profile_header.dart';
import 'profile_parts.dart' show loadProfilePosts;
import 'settings_screen.dart';

const _grey = Color(0xFF8A8A8A);

/// The profile of an Official account. A separate screen from the normal
/// profile: one Posts tab, followers, a Community button. No Message, no game
/// tags, no Reposts.
class OfficialProfileScreen extends StatefulWidget {
  const OfficialProfileScreen({super.key, required this.userId});

  final String userId;

  @override
  State<OfficialProfileScreen> createState() => _OfficialProfileScreenState();
}

class _OfficialProfileScreenState extends State<OfficialProfileScreen> {
  final _sb = Supabase.instance.client;

  Map<String, dynamic>? _profile;
  List<Map<String, dynamic>> _posts = [];
  bool _loading = true;
  String? _error;

  bool get _isMe => _sb.auth.currentUser?.id == widget.userId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final p = await _sb
          .from('profiles')
          .select()
          .eq('id', widget.userId)
          .maybeSingle();

      final posts = await loadProfilePosts(widget.userId);

      if (!mounted) return;

      setState(() {
        _profile = p == null ? null : Map<String, dynamic>.from(p);
        _posts = posts;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _edit() async {
    final p = _profile;
    if (p == null) return;

    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => OfficialEditScreen(profile: p)),
    );

    if (saved == true) _load();
  }

  void _openFollowers() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => OfficialFollowersScreen(userId: widget.userId),
      ),
    );
  }

  void _openCommunity() {
    vToast(context, 'Community is coming soon');
  }

  Widget _topBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
      child: Row(
        children: [
          IconButton(
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(Icons.arrow_back, color: Colors.white),
          ),
          const Spacer(),
          PopupMenuButton<String>(
            color: const Color(0xFF1A1A1A),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            icon: const Icon(Icons.more_horiz, color: Colors.white),
            onSelected: (v) {
              if (v == 'edit') _edit();
              if (v == 'settings') {
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const SettingsScreen()),
                );
              }
              if (v == 'report') vToast(context, 'Reporting is coming soon');
            },
            itemBuilder: (_) => [
              if (_isMe) ...const [
                PopupMenuItem(
                  value: 'edit',
                  child: Text(
                    'Edit profile',
                    style: TextStyle(color: Colors.white),
                  ),
                ),
                PopupMenuItem(
                  value: 'settings',
                  child: Text(
                    'Settings',
                    style: TextStyle(color: Colors.white),
                  ),
                ),
              ] else
                const PopupMenuItem(
                  value: 'report',
                  child: Text(
                    'Report',
                    style: TextStyle(color: Colors.white),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _body() {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
      );
    }

    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.all(32),
        child: Center(
          child: Text(
            'Could not load this profile.\n\n$_error',
            textAlign: TextAlign.center,
            style: const TextStyle(color: _grey, fontSize: 12),
          ),
        ),
      );
    }

    final p = _profile;

    if (p == null) {
      return const Center(
        child: Text('Profile not found.', style: TextStyle(color: _grey)),
      );
    }

    return RefreshIndicator(
      color: Colors.black,
      backgroundColor: Colors.white,
      onRefresh: _load,
      child: ListView(
        padding: EdgeInsets.zero,
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          OfficialProfileHeader(
            userId: widget.userId,
            profile: p,
            isMe: _isMe,
            onEdit: _edit,
            onFollowers: _openFollowers,
            onCommunity: _openCommunity,
          ),
          const SizedBox(height: 16),
          if (_posts.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 60),
              child: Center(
                child: Text(
                  'No posts yet.',
                  style: TextStyle(color: _grey, fontSize: 15),
                ),
              ),
            )
          else
            for (final post in _posts)
              PostCard(
                key: ValueKey(post['id']),
                post: post,
                mine: post['author_id'] == _sb.auth.currentUser?.id,
                onChanged: _load,
              ),
          const SizedBox(height: 30),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(
          children: [
            _topBar(),
            Expanded(child: _body()),
          ],
        ),
      ),
    );
  }
}
