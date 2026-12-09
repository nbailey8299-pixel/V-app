import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'profile_setup_screen.dart';

const _grey = Color(0xFF8A8A8A);
const _dark = Color(0xFF111111);

void _toast(BuildContext context, String msg) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: const Color(0xFF1A1A1A),
      duration: const Duration(seconds: 2),
    ));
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
  int _tab = 0; // 0 = Posts, 1 = Saved, 2 = Repost

  Future<Map<String, dynamic>?> _loadProfile() async {
    return await _sb
        .from('profiles')
        .select(
            'username, display_name, avatar_url, banner_url, bio, game_tags, is_verified')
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

  /// Opens Edit Profile. When it saves, reload this screen.
  Future<void> _edit() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => const ProfileSetupScreen(editing: true),
      ),
    );
    if (saved == true && mounted) await _reload();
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
            _tabs(),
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
    final tags = [
      for (final t in (p['game_tags'] as List? ?? const [])) t.toString(),
    ];
    final top = MediaQuery.of(context).padding.top;

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(
        height: 200,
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
                stops: [0.0, 0.5, 1.0],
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
              onPressed: () => _toast(context, 'Coming soon'),
              icon: const Icon(Icons.more_vert, color: Colors.white),
            ),
          ),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
            width: 104,
            height: 68,
            child: Stack(clipBehavior: Clip.none, children: [
              Positioned(top: -36, left: 0, child: _avatar(context, avatar)),
            ]),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Flexible(
                      child: Text(name,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 24,
                              fontWeight: FontWeight.w700)),
                    ),
                    if (verified) ...[
                      const SizedBox(width: 6),
                      const Icon(Icons.verified, size: 19, color: Colors.white),
                    ],
                    if (_mine) ...[
                      const SizedBox(width: 10),
                      GestureDetector(
                        onTap: _edit,
                        child: const Icon(Icons.edit_outlined,
                            size: 20, color: Colors.white),
                      ),
                    ],
                  ]),
                  if (username.isNotEmpty)
                    Text('@$username',
                        style: const TextStyle(color: _grey, fontSize: 16)),
                ],
              ),
            ),
          ),
          if (!_mine)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: GestureDetector(
                onTap: () => _toast(context, 'Connect is coming soon'),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 22, vertical: 11),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1C1C1C),
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: const Text('Connect',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w500)),
                ),
              ),
            ),
        ]),
      ),
      if (bio.isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Text(bio,
              style: const TextStyle(
                  color: Color(0xFFB5B5B5), fontSize: 17, height: 1.35)),
        ),
      if (tags.isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
          child: Wrap(spacing: 10, runSpacing: 10, children: [
            for (final t in tags) _chip(t),
          ]),
        ),
    ]);
  }

  Widget _avatar(BuildContext context, String url) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration:
          const BoxDecoration(color: Colors.black, shape: BoxShape.circle),
      child: Stack(children: [
        ClipOval(
          child: SizedBox(
            width: 98,
            height: 98,
            child: url.isEmpty
                ? const ColoredBox(
                    color: _dark,
                    child: Icon(Icons.person, color: _grey, size: 50),
                  )
                : Image.network(
                    url,
                    fit: BoxFit.cover,
                    errorBuilder: (c, e, s) => const ColoredBox(
                      color: _dark,
                      child: Icon(Icons.person, color: _grey, size: 50),
                    ),
                  ),
          ),
        ),
        if (_mine)
          Positioned(
            right: 0,
            bottom: 0,
            child: GestureDetector(
              onTap: _edit,
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFF1C1C1C),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.black, width: 3),
                ),
                child: const Icon(Icons.photo_camera,
                    size: 18, color: Colors.white),
              ),
            ),
          ),
      ]),
    );
  }

  Widget _chip(String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: _dark,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.sports_esports, size: 22, color: Colors.white),
        const SizedBox(width: 8),
        Text(label,
            style: const TextStyle(
                color: Colors.white, fontSize: 16, fontWeight: FontWeight.w500)),
      ]),
    );
  }

  Widget _tabs() {
    final items = _mine ? [0, 1, 2] : [0, 2];
    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Row(children: [
        for (final i in items) Expanded(child: _tabButton(i)),
      ]),
    );
  }

  Widget _tabButton(int i) {
    final on = _tab == i;
    final color = on ? Colors.white : _grey;
    final Widget label;
    if (i == 0) {
      label = Text('Posts',
          style: TextStyle(
              color: color, fontSize: 18, fontWeight: FontWeight.w600));
    } else if (i == 1) {
      label = Text('Saved',
          style: TextStyle(
              color: color, fontSize: 18, fontWeight: FontWeight.w600));
    } else {
      label = Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.repeat, size: 24, color: color),
        if (!_mine) ...[
          const SizedBox(width: 8),
          Text('Repost', style: TextStyle(color: color, fontSize: 17)),
        ],
      ]);
    }
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() => _tab = i),
      child: Column(children: [
        label,
        const SizedBox(height: 8),
        Container(
          height: 2,
          width: 44,
          color: on ? Colors.white : Colors.transparent,
        ),
      ]),
    );
  }

  Widget _body() {
    if (_tab != 0) {
      return Padding(
        padding: const EdgeInsets.all(40),
        child: Center(
          child: Text(
            _tab == 1
                ? 'Saved posts are coming soon.'
                : 'Reposts are coming soon.',
            style: const TextStyle(color: _grey),
          ),
        ),
      );
    }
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
          itemBuilder: (context, i) => _tile(context, posts[i]),
        );
      },
    );
  }

  Widget _tile(BuildContext context, Map<String, dynamic> p) {
    final urls = List<String>.from(p['image_urls'] ?? const []);
    final body = (p['body'] ?? '').toString();
    return GestureDetector(
      onTap: () => _toast(context, 'Opening a post is coming soon'),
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
