import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../widgets/auth_kit.dart' show VMark;
import 'create_post_screen.dart';
import 'profile_screen.dart';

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

/// Main shell: the feed plus the bottom navigation.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  // 0 = Home, 1 = Comms, 2 = Search. Plus is an action. Trade is locked.
  int _index = 0;
  int _refresh = 0; // bump to reload the feed

  Future<void> _onPlus() async {
    final posted = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const CreatePostScreen()),
    );
    if (posted == true && mounted) {
      setState(() {
        _index = 0;
        _refresh++;
      });
    }
  }

  Widget _nav(IconData icon, VoidCallback onTap, {bool on = false}) {
    return IconButton(
      onPressed: onTap,
      iconSize: 29,
      color: on ? Colors.white : const Color(0xFF9A9A9A),
      icon: Icon(icon),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: IndexedStack(
        index: _index,
        children: [
          _HomeFeed(key: ValueKey(_refresh)),
          const _ComingSoon(title: 'Comms', icon: Icons.chat_bubble_outline),
          const _ComingSoon(title: 'Search', icon: Icons.search),
        ],
      ),
      bottomNavigationBar: Container(
        color: Colors.black,
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 60,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _nav(Icons.home_outlined, () => setState(() => _index = 0),
                    on: _index == 0),
                _nav(Icons.chat_bubble_outline,
                    () => setState(() => _index = 1),
                    on: _index == 1),
                _nav(Icons.search, () => setState(() => _index = 2),
                    on: _index == 2),
                _nav(Icons.add, _onPlus),
                _nav(Icons.sell_outlined,
                    () => _toast(context, 'Trade unlocks when V reaches 3,000 users')),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Feed
// ---------------------------------------------------------------------------
class _HomeFeed extends StatefulWidget {
  const _HomeFeed({super.key});

  @override
  State<_HomeFeed> createState() => _HomeFeedState();
}

class _HomeFeedState extends State<_HomeFeed> {
  final _sb = Supabase.instance.client;
  late Future<List<Map<String, dynamic>>> _posts = _loadPosts();
  late Future<List<Map<String, dynamic>>> _statuses = _loadStatuses();
  late Future<Map<String, dynamic>?> _me = _loadMe();

  Future<List<Map<String, dynamic>>> _loadPosts() async {
    final rows = await _sb
        .from('posts')
        .select(
            'id, author_id, body, image_urls, image_ratios, created_at, profiles(username, display_name, avatar_url, is_verified)')
        .order('created_at', ascending: false)
        .limit(30);
    return List<Map<String, dynamic>>.from(rows);
  }

  Future<List<Map<String, dynamic>>> _loadStatuses() async {
    try {
      final rows = await _sb
          .from('statuses')
          .select('author_id, created_at, profiles(username, display_name, avatar_url)')
          .order('created_at', ascending: false)
          .limit(30);
      final seen = <String>{};
      final out = <Map<String, dynamic>>[];
      for (final r in rows) {
        if (seen.add(r['author_id'].toString())) {
          out.add(Map<String, dynamic>.from(r));
        }
      }
      return out;
    } catch (_) {
      return [];
    }
  }

  Future<Map<String, dynamic>?> _loadMe() async {
    try {
      return await _sb
          .from('profiles')
          .select('avatar_url, display_name, username')
          .eq('id', _sb.auth.currentUser!.id)
          .maybeSingle();
    } catch (_) {
      return null;
    }
  }

  Future<void> _reload() async {
    setState(() {
      _posts = _loadPosts();
      _statuses = _loadStatuses();
      _me = _loadMe();
    });
    try {
      await _posts;
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        color: Colors.black,
        backgroundColor: Colors.white,
        onRefresh: _reload,
        child: ListView(
          padding: EdgeInsets.zero,
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            FutureBuilder<Map<String, dynamic>?>(
              future: _me,
              builder: (context, snap) => Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: SizedBox(
                  height: 52,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      const VMark(width: 40),
                      Align(
                        alignment: Alignment.centerRight,
                        child: GestureDetector(
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(
                                builder: (_) => const ProfileScreen()),
                          ),
                          child: _Avatar(
                              url: snap.data?['avatar_url']?.toString(),
                              size: 50),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 22),
            _StatusRow(statuses: _statuses),
            const SizedBox(height: 14),
            FutureBuilder<List<Map<String, dynamic>>>(
              future: _posts,
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return const Padding(
                    padding: EdgeInsets.all(40),
                    child: Center(
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white)),
                  );
                }
                if (snap.hasError) {
                  return const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(
                      child: Text(
                        'Could not load posts. Pull down to try again.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: _grey),
                      ),
                    ),
                  );
                }
                final posts = snap.data ?? [];
                if (posts.isEmpty) {
                  return const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(
                      child: Text(
                        'No posts yet. Tap + to make the first one.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: _grey),
                      ),
                    ),
                  );
                }
                return Column(children: [
                  for (final p in posts)
                    _PostCard(
                      key: ValueKey(p['id']),
                      post: p,
                      mine: p['author_id'] == _sb.auth.currentUser?.id,
                      onChanged: _reload,
                    ),
                ]);
              },
            ),
            const SizedBox(height: 30),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Status row (viewing and creating statuses comes later)
// ---------------------------------------------------------------------------
class _StatusRow extends StatelessWidget {
  const _StatusRow({required this.statuses});

  final Future<List<Map<String, dynamic>>> statuses;

  Widget _item(BuildContext context, Widget circle, String label) {
    return GestureDetector(
      onTap: () => _toast(context, 'Status is coming soon'),
      child: Padding(
        padding: const EdgeInsets.only(right: 14),
        child: SizedBox(
          width: 74,
          child: Column(children: [
            circle,
            const SizedBox(height: 8),
            Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, fontSize: 12.5)),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 112,
      child: FutureBuilder<List<Map<String, dynamic>>>(
        future: statuses,
        builder: (context, snap) {
          final list = snap.data ?? [];
          return ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.only(left: 16),
            children: [
              _item(
                context,
                Container(
                  width: 70,
                  height: 70,
                  decoration: const BoxDecoration(
                      color: _dark, shape: BoxShape.circle),
                  child: const Icon(Icons.add, color: Colors.white, size: 30),
                ),
                'Your Status',
              ),
              for (final s in list)
                _item(
                  context,
                  Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 1.5),
                    ),
                    child: _Avatar(
                      url: (s['profiles'] as Map?)?['avatar_url']?.toString(),
                      size: 64,
                    ),
                  ),
                  ((s['profiles'] as Map?)?['display_name'] ??
                          (s['profiles'] as Map?)?['username'] ??
                          'V user')
                      .toString(),
                ),
            ],
          );
        },
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// One post: header, text, photos (each keeps its own shape), action icons
// ---------------------------------------------------------------------------
String _timeAgo(String iso) {
  final t = DateTime.tryParse(iso)?.toLocal();
  if (t == null) return '';
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 1) return 'now';
  if (d.inMinutes < 60) return '${d.inMinutes}m ago';
  if (d.inHours < 24) return '${d.inHours}h ago';
  return '${d.inDays}d ago';
}

Widget _postIcon(BuildContext context, IconData icon, {double turn = 0}) {
  return GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: () => _toast(context, 'Coming soon'),
    child: SizedBox(
      width: 32,
      height: 38,
      child: Transform.rotate(
        angle: turn,
        child: Icon(icon, color: Colors.white, size: 26),
      ),
    ),
  );
}

class _PostCard extends StatelessWidget {
  const _PostCard({
    super.key,
    required this.post,
    required this.mine,
    required this.onChanged,
  });

  final Map<String, dynamic> post;
  final bool mine;
  final Future<void> Function() onChanged;

  Future<void> _menu(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF111111),
      builder: (sheet) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (mine)
            ListTile(
              leading: const Icon(Icons.delete_outline, color: Colors.white),
              title: const Text('Delete post',
                  style: TextStyle(color: Colors.white)),
              onTap: () async {
                Navigator.of(sheet).pop();
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (d) => AlertDialog(
                    backgroundColor: const Color(0xFF111111),
                    title: const Text('Delete this post?',
                        style: TextStyle(color: Colors.white)),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.of(d).pop(false),
                        child: const Text('Cancel'),
                      ),
                      TextButton(
                        onPressed: () => Navigator.of(d).pop(true),
                        child: const Text('Delete'),
                      ),
                    ],
                  ),
                );
                if (ok == true) {
                  try {
                    await Supabase.instance.client
                        .from('posts')
                        .delete()
                        .eq('id', post['id']);
                    await onChanged();
                  } catch (_) {
                    if (context.mounted) {
                      _toast(context, 'Could not delete the post.');
                    }
                  }
                }
              },
            )
          else
            ListTile(
              leading: const Icon(Icons.flag_outlined, color: Colors.white),
              title:
                  const Text('Report', style: TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.of(sheet).pop();
                _toast(context, 'Reporting is class _ComingSoon extends StatelessWidget {
  const _ComingSoon({required this.title, required this.icon});

  final String title;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 48, color: _grey),
        const SizedBox(height: 16),
        Text(title,
            style: const TextStyle(color: Colors.white, fontSize: 20)),
        const SizedBox(height: 6),
        const Text('Coming soon', style: TextStyle(color: _grey)),
      ]),
    );
  }
}
  @override
  Widget build(BuildContext context) {
    final profile = post['profiles'] as Map?;
    final name = (profile?['display_name'] ?? profile?['username'] ?? 'V user')
        .toString();
    final verified = profile?['is_verified'] == true;
    final body = (post['body'] ?? '').toString();
    final urls = List<String>.from(post['image_urls'] ?? const []);
    final ratios = [
      for (final r in (post['image_ratios'] as List? ?? const []))
        (r as num).toDouble(),
    ];

    return Padding(
      padding: const EdgeInsets.only(bottom: 22),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 4, 10),
          child: Row(children: [
            GestureDetector(
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) =>
                      ProfileScreen(userId: post['author_id'].toString()),
                ),
              ),
              child: _Avatar(
                  url: profile?['avatar_url']?.toString(), size: 46),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Flexible(
                      child: Text(name,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 17,
                              fontWeight: FontWeight.w600)),
                    ),
                    if (verified) ...[
                      const SizedBox(width: 6),
                      const Icon(Icons.verified, size: 17, color: Colors.white),
                    ],
                  ]),
                  Text(_timeAgo((post['created_at'] ?? '').toString()),
                      style: const TextStyle(color: _grey, fontSize: 13)),
                ],
              ),
            ),
            IconButton(
              onPressed: () => _menu(context),
              icon: const Icon(Icons.more_vert, color: Colors.white),
            ),
          ]),
        ),
        if (body.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Text(body,
                style: const TextStyle(
                    color: Colors.white, fontSize: 17, height: 1.35)),
          ),
        _PostMedia(urls: urls, ratios: ratios),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
          child: Row(children: [
            _postIcon(context, Icons.favorite_border),
            _postIcon(context, Icons.chat_bubble_outline),
            _postIcon(context, Icons.sync),
            const Spacer(),
            _postIcon(context, Icons.send_outlined, turn: -0.45),
          ]),
        ),
      ]),
    );
  }
}

/// Edge to edge, no frame. One photo keeps its own shape (tall or wide,
/// within limits). 2 to 4 photos use a tidy grid.
class _PostMedia extends StatelessWidget {
  const _PostMedia({required this.urls, required this.ratios});

  final List<String> urls;
  final List<double> ratios;

  double _r(int i) {
    final v = i < ratios.length ? ratios[i] : 1.0;
    return v.clamp(0.6, 1.9).toDouble();
  }

  Widget _img(int i, double ratio) =>
      AspectRatio(aspectRatio: ratio, child: _NetImg(urls[i]));

  Widget _row(int a, int b) => Row(children: [
        Expanded(child: _img(a, 1)),
        const SizedBox(width: 2),
        Expanded(child: _img(b, 1)),
      ]);

  @override
  Widget build(BuildContext context) {
    switch (urls.length) {
      case 0:
        return const SizedBox.shrink();
      case 1:
        return _img(0, _r(0));
      case 2:
        return _row(0, 1);
      case 3:
        return Column(children: [
          _img(0, _r(0)),
          const SizedBox(height: 2),
          _row(1, 2),
        ]);
      default:
        return Column(children: [
          _row(0, 1),
          const SizedBox(height: 2),
          _row(2, 3),
        ]);
    }
  }
}

class _NetImg extends StatelessWidget {
  const _NetImg(this.url);
  final String url;

  @override
  Widget build(BuildContext context) {
    return Image.network(
      url,
      fit: BoxFit.cover,
      loadingBuilder: (context, child, progress) =>
          progress == null ? child : Container(color: _dark),
      errorBuilder: (context, error, stack) => Container(
        color: _dark,
        child: const Icon(Icons.broken_image_outlined, color: _grey),
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.url, required this.size});
  final String? url;
  final double size;

  @override
  Widget build(BuildContext context) {
    final has = url != null && url!.isNotEmpty;
    return ClipOval(
      child: Container(
        width: size,
        height: size,
        color: const Color(0xFF1C1C1C),
        child: has
            ? Image.network(url!,
                fit: BoxFit.cover,
                errorBuilder: (c, e, s) =>
                    Icon(Icons.person, color: _grey, size: size * 0.55))
            : Icon(Icons.person, color: _grey, size: size * 0.55),
      ),
    );
  }
}

class _ComingSoon extends StatelessWidget {
  const _ComingSoon({required this.title, required this.icon});

  final String title;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 48, color: _grey),
        const SizedBox(height: 16),
        Text