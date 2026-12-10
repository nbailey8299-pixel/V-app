import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'photo_viewer_screen.dart';
import 'profile_setup_screen.dart';
import 'settings_screen.dart';

const _grey = Color(0xFF8A8A8A);
const _dark = Color(0xFF111111);
const _blue = Color(0xFF4DA3FF);

class _MenuItem {
  _MenuItem(this.label, this.icon, this.onTap);
  final String label;
  final IconData icon;
  final VoidCallback onTap;
}

/// Pass a userId to show someone else. Leave it empty for your own profile.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, this.userId});

  final String? userId;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _sb = Supabase.instance.client;
  late final String _uid = widget.userId ?? _sb.auth.currentUser!.id;
  late final bool _mine = _uid == _sb.auth.currentUser?.id;
  late Future<Map<String, dynamic>?> _profile = _loadProfile();
  late Future<List<Map<String, dynamic>>> _posts = _loadPosts();

  Future<Map<String, dynamic>?> _loadProfile() async {
    return await _sb
        .from('profiles')
        .select(
            'username, display_name, avatar_url, banner_url, bio, game_tags, is_verified, game_uid, game_uid_game')
        .eq('id', _uid)
        .maybeSingle();
  }

  Future<List<Map<String, dynamic>>> _loadPosts() async {
    final rows = await _sb
        .from('posts')
        .select('id, body, image_urls, created_at')
        .eq('author_id', _uid)
        .order('created_at', ascending: false)
        .limit(60);
    return List<Map<String, dynamic>>.from(rows);
  }

  Future<void> _reload() async {
    setState(() {
      _profile = _loadProfile();
      _posts = _loadPosts();
    });
    try {
      await _posts;
    } catch (_) {}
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

  Future<void> _edit() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => const ProfileSetupScreen(editing: true),
      ),
    );
    if (saved == true && mounted) await _reload();
  }

  void _openSettings() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const SettingsScreen()),
    );
  }

  Future<void> _menu() async {
    void soon(String what) => _toast('$what is coming soon');
    final items = _mine
        ? [
            _MenuItem('Edit profile', Icons.edit_outlined, _edit),
            _MenuItem('About', Icons.info_outline, () => soon('About')),
            _MenuItem('Subscription', Icons.workspace_premium_outlined,
                () => soon('Subscription')),
            _MenuItem('Settings', Icons.settings_outlined, _openSettings),
            _MenuItem('Support', Icons.support_agent_outlined,
                () => soon('Support')),
            _MenuItem('Verification', Icons.verified_outlined,
                () => soon('Verification')),
          ]
        : [
            _MenuItem('Block', Icons.block, () => soon('Block')),
            _MenuItem('Report', Icons.flag_outlined, () => soon('Report')),
            _MenuItem('Share profile', Icons.share_outlined,
                () => soon('Sharing')),
          ];
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF111111),
      builder: (sheet) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const SizedBox(height: 8),
          for (final it in items)
            ListTile(
              leading: Icon(it.icon, color: Colors.white),
              title: Text(it.label,
                  style: const TextStyle(color: Colors.white, fontSize: 16)),
              onTap: () {
                Navigator.of(sheet).pop();
                it.onTap();
              },
            ),
          const SizedBox(height: 8),
        ]),
      ),
    );
  }

  /// Tap once: small preview. Tap the preview: full screen.
  Future<void> _previewAvatar(String url) async {
    if (url.isEmpty) return;
    final open = await showDialog<bool>(
      context: context,
      barrierColor: Colors.black87,
      builder: (d) => Center(
        child: GestureDetector(
          onTap: () => Navigator.of(d).pop(true),
          child: ClipOval(
            child: SizedBox(
              width: 230,
              height: 230,
              child: Image.network(url, fit: BoxFit.cover),
            ),
          ),
        ),
      ),
    );
    if (open == true && mounted) {
      Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => PhotoViewerScreen(urls: [url]),
      ));
    }
  }

  Future<void> _copyUid(String uid) async {
    await Clipboard.setData(ClipboardData(text: uid));
    if (mounted) _toast('UID copied');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: RefreshIndicator(
        color: Colors.black,
        backgroundColor: Colors.white,
        onRefresh: _reload,
        child: ListView(
          padding: EdgeInsets.zero,
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            FutureBuilder<Map<String, dynamic>?>(
              future: _profile,
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return const SizedBox(
                    height: 300,
                    child: Center(
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    ),
                  );
                }
                if (snap.hasError || snap.data == null) {
                  return _notFound(context);
                }
                return _header(context, snap.data!);
              },
            ),
            _postsLabel(),
            const SizedBox(height: 14),
            _body(),
            const SizedBox(height: 30),
          ],
        ),
      ),
    );
  }

  Widget _notFound(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        IconButton(
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(Icons.arrow_back_ios_new, color: Colors.white),
        ),
        const Padding(
          padding: EdgeInsets.all(40),
          child: Center(
            child: Text('This profile is not available.',
                style: TextStyle(color: _grey)),
          ),
        ),
      ]),
    );
  }

  Widget _header(BuildContext context, Map<String, dynamic> p) {
    final name = (p['display_name'] ?? p['username'] ?? 'V user').toString();
    final username = (p['username'] ?? '').toString();
    final bio = (p['bio'] ?? '').toString().trim();
    final verified = p['is_verified'] == true;
    final banner = (p['banner_url'] ?? '').toString();
    final avatar = (p['avatar_url'] ?? '').toString();
    final uid = (p['game_uid'] ?? '').toString();
    final uidGame = (p['game_uid_game'] ?? '').toString();
    final tags = [
      for (final t in (p['game_tags'] as List? ?? const [])) t.toString(),
    ].take(6).toList();
    final top = MediaQuery.of(context).padding.top;
    // Banner height: change this one number to make the banner taller/shorter.
    const bannerH = 120.0;

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(
        height: bannerH,
        width: double.infinity,
        child: Stack(fit: StackFit.expand, children: [
          if (banner.isEmpty)
            const ColoredBox(color: _dark)
          else
            Image.network(
              banner,
              fit: BoxFit.cover,
              errorBuilder: (c, e, s) => const ColoredBox(color: _dark),
            ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0x66000000),
                  Color(0x00000000),
                  Color(0xFF000000),
                ],
                stops: [0.0, 0.45, 1.0],
              ),
            ),
          ),
          Positioned(
            top: top + 4,
            left: 4,
            child: IconButton(
              onPressed: () => Navigator.of(context).maybePop(),
              icon: const Icon(Icons.arrow_back_ios_new, color: Colors.white),
            ),
          ),
          Positioned(
            top: top + 4,
            right: 4,
            child: IconButton(
              onPressed: _menu,
              icon: const Icon(Icons.more_vert, color: Colors.white),
            ),
          ),
          if (uid.isNotEmpty && uidGame.isNotEmpty)
            Positioned(
              right: 14,
              top: 0,
              bottom: 0,
              child: Center(
                child: GestureDetector(
                  onTap: () => _copyUid(uid),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Text('$uidGame: $uid',
                        style: const TextStyle(
                          color: _blue,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          shadows: [Shadow(blurRadius: 8, color: Colors.black)],
                        )),
                    const SizedBox(width: 6),
                    const Icon(Icons.copy_rounded, size: 15, color: _blue),
                  ]),
                ),
              ),
            ),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
            width: 92,
            height: 56,
            child: Stack(clipBehavior: Clip.none, children: [
              Positioned(top: -34, left: 0, child: _avatar(avatar)),
            ]),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Flexible(
                      child: Text(name,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 21,
                              fontWeight: FontWeight.w700)),
                    ),
                    if (verified) ...[
                      const SizedBox(width: 6),
                      const Icon(Icons.verified, size: 17, color: Colors.white),
                    ],
                  ]),
                  if (username.isNotEmpty)
                    Text('@$username',
                        style: const TextStyle(color: _grey, fontSize: 14)),
                ],
              ),
            ),
          ),
          if (!_mine)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: GestureDetector(
                onTap: () => _toast('Connect is coming soon'),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1C1C1C),
                    borderRadius: BorderRadius.circular(22),
                    // soft blue outline so it looks tappable
                    border: Border.all(
                        color: _blue.withAlpha(120), width: 1.2),
                  ),
                  child: const Text('Connect',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w500)),
                ),
              ),
            ),
        ]),
      ),
      if (bio.isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
          child: Text(bio,
              style: const TextStyle(
                  color: Color(0xFFB5B5B5), fontSize: 15, height: 1.35)),
        ),
      if (tags.isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Wrap(spacing: 4, runSpacing: 6, children: [
            for (final t in tags) _chip(t),
          ]),
        ),
    ]);
  }

  Widget _avatar(String url) {
    return GestureDetector(
      onTap: () => _previewAvatar(url),
      child: Container(
        padding: const EdgeInsets.all(3),
        decoration:
            const BoxDecoration(color: Colors.black, shape: BoxShape.circle),
        child: ClipOval(
          child: SizedBox(
            width: 80,
            height: 80,
            child: url.isEmpty
                ? const ColoredBox(
                    color: _dark,
                    child: Icon(Icons.person, color: _grey, size: 42),
                  )
                : Image.network(
                    url,
                    fit: BoxFit.cover,
                    errorBuilder: (c, e, s) => const ColoredBox(
                      color: _dark,
                      child: Icon(Icons.person, color: _grey, size: 42),
                    ),
                  ),
          ),
        ),
      ),
    );
  }

  Widget _chip(String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: _dark,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(label,
          style: const TextStyle(
              color: Colors.white, fontSize: 14.5, fontWeight: FontWeight.w500)),
    );
  }

  Widget _postsLabel() {
    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Column(children: [
        const Text('Posts',
            style: TextStyle(
                color: Colors.white, fontSize: 17, fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        Container(height: 2, width: 44, color: Colors.white),
      ]),
    );
  }

  Widget _body() {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _posts,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Padding(
            padding: EdgeInsets.all(40),
            child: Center(
              child: CircularProgressIndicator(
                  strokeWidth: 2, color: Colors.white),
            ),
          );
        }
        if (snap.hasError) {
          return const Padding(
            padding: EdgeInsets.all(32),
            child: Center(
              child: Text('Could not load posts. Pull down to try again.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: _grey)),
            ),
          );
        }
        final posts = snap.data ?? [];
        if (posts.isEmpty) {
          return const Padding(
            padding: EdgeInsets.all(40),
            child: Center(
              child: Text('No posts yet.', style: TextStyle(color: _grey)),
            ),
          );
        }
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 0.9,
          ),
          itemCount: posts.length,
          itemBuilder: (context, i) => _tile(posts[i]),
        );
      },
    );
  }

  Widget _tile(Map<String, dynamic> p) {
    final urls = List<String>.from(p['image_urls'] ?? const []);
    final body = (p['body'] ?? '').toString();
    return GestureDetector(
      onTap: () {
        if (urls.isNotEmpty) {
          Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => PhotoViewerScreen(urls: urls),
          ));
        } else {
          _toast('Opening text posts is coming soon');
        }
      },
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Stack(fit: StackFit.expand, children: [
          if (urls.isNotEmpty)
            Image.network(
              urls.first,
              fit: BoxFit.cover,
              errorBuilder: (c, e, s) => const ColoredBox(
                color: _dark,
                child: Icon(Icons.broken_image_outlined, color: _grey),
              ),
            )
          else
            Container(
              color: _dark,
              padding: const EdgeInsets.all(14),
              alignment: Alignment.topLeft,
              child: Text(body,
                  maxLines: 7,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontSize: 15)),
            ),
          if (urls.length > 1)
            const Positioned(
              top: 10,
              right: 10,
              child: Icon(Icons.collections, size: 18, color: Colors.white),
            ),
        ]),
      ),
    );
  }
}
