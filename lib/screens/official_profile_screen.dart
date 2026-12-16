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

  Future<void> _menu() async {
    void soon(String what) => vToast(context, '$what is coming soon');
    final items = <List<dynamic>>[
      if (_isMe) ...[
        ['Edit profile', Icons.edit_outlined, _edit],
        ['Subscription', Icons.workspace_premium_outlined, () => soon('Subscription')],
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

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF111111),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheet) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const SizedBox(height: 10),
          Container(
            width: 36,
            height: 4,
            decoration: BoxDecoration(
              color: const Color(0xFF3A3A3A),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 6),
          for (final it in items)
            ListTile(
              dense: true,
              leading: Icon(it[1] as IconData, color: Colors.white, size: 21),
              title: Text(it[0] as String,
                  style: const TextStyle(color: Colors.white, fontSize: 15.5)),
              onTap: () {
                Navigator.of(sheet).pop();
                (it[2] as VoidCallback)();
              },
            ),
          const SizedBox(height: 8),
        ]),
      ),
    );
  }

  Widget _round(Widget child) {
    return Container(
      width: 38,
      height: 38,
      decoration: const BoxDecoration(
        color: Color(0x66000000),
        shape: BoxShape.circle,
      ),
      child: Center(child: child),
    );
  }

  Widget _topBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 0),
      child: Row(
        children: [
          _round(
            IconButton(
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
              onPressed: () => Navigator.of(context).maybePop(),
              icon: const Icon(
                Icons.arrow_back_ios_new_rounded,
                color: Colors.white,
                size: 18,
              ),
            ),
          ),
          const Spacer(),
          _round(
            IconButton(
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
              onPressed: _menu,
              icon: const Icon(Icons.more_horiz,
                  color: Colors.white, size: 20),
            ),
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
            onFollowers: _openFollowers,
            onCommunity: _hasCommunity ? _openCommunity : null,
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
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 70),
              child: Center(
                child: Text(
                  'No posts yet.',
                  style: TextStyle(color: _grey, fontSize: 14),
                ),
              ),
            )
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