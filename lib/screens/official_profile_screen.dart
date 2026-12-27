import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../v_block.dart';
import '../v_links.dart';
import 'chat_screen.dart' show ChatScreen;
import 'home_widgets.dart' show PostCard, vToast;
import 'official_edit_screen.dart';
import 'official_followers_screen.dart';
import 'official_profile_header.dart';
import 'profile_parts.dart' show loadProfilePosts;
import 'search_screen.dart';
import 'settings_screen.dart';

const _grey = Color(0xFF8A8A8A);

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
  bool _blocked = false;
  bool _followingForUpdates = false;

  static const bool _hasCommunity = false;

  bool get _isMe => _sb.auth.currentUser?.id == widget.userId;

  @override
  void initState() {
    super.initState();
    _load();
    _checkBlock();
  }

  Future<void> _checkBlock() async {
    if (_isMe) return;
    final b = await vIsBlocked(widget.userId);
    if (mounted) setState(() => _blocked = b);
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

  Future<void> _message() async {
    final p = _profile;
    if (p == null || _blocked) return;

    try {
      final cid = await _sb.rpc(
        'start_chat_with_official',
        params: {'p_other': widget.userId},
      );

      if (!mounted) return;

      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ChatScreen(
            conversationId: cid.toString(),
            otherId: widget.userId,
            name: (p['display_name'] ?? p['username'] ?? 'V user').toString(),
            avatarUrl: p['avatar_url']?.toString(),
          ),
        ),
      );
    } on PostgrestException catch (e) {
      if (mounted) vToast(context, e.message);
    } catch (_) {
      if (mounted) vToast(context, 'Could not open the chat. Try again.');
    }
  }

  Future<void> _followForUpdates() async {
    if (_isMe || _followingForUpdates) return;
    setState(() => _followingForUpdates = true);
    try {
      await _sb.rpc('follow_official', params: {
        'p_user': widget.userId,
        'p_follow': true,
      });
      if (mounted) vToast(context, 'Following updates from V');
    } catch (_) {
      if (mounted) {
        setState(() => _followingForUpdates = false);
        vToast(context, 'Could not follow. Try again.');
      }
    }
  }

  Future<void> _menu() async {
    void soon(String what) => vToast(context, '$what is coming soon');
    final items = <List<dynamic>>[
      if (_isMe) ...[
        ['Edit profile', Icons.edit_outlined, _edit],
        [
          'Subscription',
          Icons.workspace_premium_outlined,
          () => soon('Subscription')
        ],
        [
          'Share profile',
          Icons.share_outlined,
          () => vShareLink(
                context,
                vProfileLink(widget.userId),
                subject: 'Check this V profile',
              )
        ],
        [
          'Settings',
          Icons.settings_outlined,
          () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const SettingsScreen()),
              )
        ],
        ['Verification', Icons.verified_outlined, () => soon('Verification')],
      ] else ...[
        [
          _blocked ? 'Unblock' : 'Block',
          _blocked ? Icons.lock_open_rounded : Icons.block,
          () async {
            await vToggleBlock(context, widget.userId, onChanged: () {
              _checkBlock();
              _load();
            });
          }
        ],
        ['Report', Icons.flag_outlined, () => soon('Report')],
        [
          'Share profile',
          Icons.share_outlined,
          () => vShareLink(
                context,
                vProfileLink(widget.userId),
                subject: 'Check this V profile',
              )
        ],
      ]
    ];

    final selected = await showGeneralDialog<int>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Close menu',
      barrierColor: Colors.black26,
      transitionDuration: const Duration(milliseconds: 140),
      pageBuilder: (ctx, _, __) {
        final top = MediaQuery.of(ctx).padding.top;
        return Stack(
          children: [
            Positioned(
              top: top + 48,
              right: 16,
              child: Material(
                color: Colors.transparent,
                child: Container(
                  width: 196,
                  decoration: BoxDecoration(
                    color: const Color(0xFF1B1B1E),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFF2E2E33)),
                    boxShadow: const [
                      BoxShadow(
                        color: Colors.black87,
                        blurRadius: 18,
                        offset: Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var i = 0; i < items.length; i++) ...[
                        if (i > 0)
                          const Divider(
                            color: Color(0xFF2A2A2E),
                            height: 1,
                            indent: 12,
                            endIndent: 12,
                          ),
                        InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: () => Navigator.of(ctx).pop(i),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 13),
                            child: Row(
                              children: [
                                Icon(items[i][1] as IconData,
                                    color: Colors.white, size: 20),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    items[i][0] as String,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 15,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
      transitionBuilder: (_, anim, __, child) => FadeTransition(
        opacity: anim,
        child: ScaleTransition(
          scale: Tween(begin: 0.96, end: 1.0).animate(anim),
          alignment: Alignment.topRight,
          child: child,
        ),
      ),
    );
    if (selected != null) {
      (items[selected][2] as VoidCallback)();
    }
  }

  Widget _topBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
      child: Row(
        children: [
          IconButton(
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(Icons.arrow_back_ios_new_rounded,
                color: Colors.white, size: 19),
          ),
          const Spacer(),
          IconButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const SearchScreen()),
            ),
            icon: const Icon(Icons.search_rounded, color: Colors.white, size: 24),
          ),
          IconButton(
            onPressed: _menu,
            icon: const Icon(Icons.more_horiz, color: Colors.white, size: 24),
          ),
        ],
      ),
    );
  }

  Widget _emptyState() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 54, horizontal: 24),
      child: Column(
        children: [
          const Icon(
            Icons.sports_esports_outlined,
            color: Color(0xFF33363D),
            size: 68,
          ),
          const SizedBox(height: 16),
          const Text(
            'No posts yet',
            style: TextStyle(
              color: Colors.white,
              fontSize: 16.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Be among the first to see updates from V.',
            textAlign: TextAlign.center,
            style: TextStyle(color: _grey, fontSize: 13.5),
          ),
          if (!_isMe) ...[
            const SizedBox(height: 20),
            GestureDetector(
              onTap: _followForUpdates,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                decoration: BoxDecoration(
                  color: const Color(0xFF111216),
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: const Color(0xFF2E323B)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.notifications_none_rounded,
                        color: Colors.white, size: 18),
                    const SizedBox(width: 7),
                    Text(
                      _followingForUpdates
                          ? 'Following'
                          : 'Follow for updates',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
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
            onFollowers: _openFollowers,
            onCommunity: _hasCommunity ? _openCommunity : _openCommunity,
            onMessage:
                (!_isMe && !_blocked && p['allow_messages'] == true)
                    ? _message
                    : null,
          ),
          if (_blocked)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 60),
              child: Center(
                child: Text('You blocked this user.',
                    style: TextStyle(color: _grey, fontSize: 14)),
              ),
            )
          else if (_posts.isEmpty)
            _emptyState()
          else ...[
            const SizedBox(height: 12),
            for (final post in _posts)
              PostCard(
                key: ValueKey(post['id']),
                post: post,
                mine: post['author_id'] == _sb.auth.currentUser?.id,
                onChanged: _load,
              ),
          ],
          const SizedBox(height: 30),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          Positioned.fill(child: _body()),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(bottom: false, child: _topBar()),
          ),
        ],
      ),
    );
  }
}