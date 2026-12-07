import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../style.dart';
import '../widgets/v_logo.dart';
import 'create_post_screen.dart';

/// Main shell: the feed plus the bottom navigation.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  // 0 = Home, 1 = Comms, 2 = Search, 3 = Trade. Plus is an action, not a tab.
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: [
          _HomeFeed(key: ValueKey(_refresh)),
          const _ComingSoon(title: 'Comms', icon: Icons.chat_bubble_outline),
          const _ComingSoon(title: 'Search', icon: Icons.search),
          const _ComingSoon(title: 'Trade', icon: Icons.storefront_outlined),
        ],
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: VColors.background,
          border: Border(top: BorderSide(color: Colors.white.withAlpha(20))),
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 60,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _NavButton(
                  icon: Icons.home_outlined,
                  tooltip: 'Home',
                  selected: _index == 0,
                  onTap: () => setState(() => _index = 0),
                ),
                _NavButton(
                  icon: Icons.chat_bubble_outline,
                  tooltip: 'Comms',
                  selected: _index == 1,
                  onTap: () => setState(() => _index = 1),
                ),
                _NavButton(
                  icon: Icons.search,
                  tooltip: 'Search',
                  selected: _index == 2,
                  onTap: () => setState(() => _index = 2),
                ),
                _NavButton(
                  icon: Icons.add,
                  tooltip: 'Create post',
                  size: 36,
                  onTap: _onPlus,
                ),
                _NavButton(
                  icon: Icons.storefront_outlined,
                  tooltip: 'Trade',
                  selected: _index == 3,
                  onTap: () => setState(() => _index = 3),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NavButton extends StatelessWidget {
  const _NavButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.selected = false,
    this.size = 28,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool selected;
  final double size;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onTap,
      tooltip: tooltip,
      iconSize: size,
      color: selected ? VColors.accent : Colors.white,
      icon: Icon(icon),
    );
  }
}

class _HomeFeed extends StatefulWidget {
  const _HomeFeed({super.key});

  @override
  State<_HomeFeed> createState() => _HomeFeedState();
}

class _HomeFeedState extends State<_HomeFeed> {
  late Future<List<Map<String, dynamic>>> _future = _load();

  Future<List<Map<String, dynamic>>> _load() async {
    final rows = await Supabase.instance.client
        .from('posts')
        .select('id, body, created_at, profiles(username, display_name)')
        .order('created_at', ascending: false)
        .limit(30);
    return List<Map<String, dynamic>>.from(rows);
  }

  Future<void> _reload() async {
    setState(() => _future = _load());
    await _future;
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        onRefresh: _reload,
        child: ListView(
          padding: EdgeInsets.zero,
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            const _TopBar(),
            const _StoriesRow(),
            const SizedBox(height: 12),
            FutureBuilder<List<Map<String, dynamic>>>(
              future: _future,
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return const Column(children: [
                    _SkeletonPost(),
                    _SkeletonPost(),
                  ]);
                }
                if (snap.hasError) {
                  return const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(
                      child: Text(
                        'Could not load posts. Pull down to try again.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: VColors.textSecondary),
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
                        style: TextStyle(color: VColors.textSecondary),
                      ),
                    ),
                  );
                }
                return Column(
                  children: [for (final p in posts) _PostCard(post: p)],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

String _timeAgo(String iso) {
  final t = DateTime.tryParse(iso)?.toLocal();
  if (t == null) return '';
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 1) return 'now';
  if (d.inMinutes < 60) return '${d.inMinutes}m';
  if (d.inHours < 24) return '${d.inHours}h';
  return '${d.inDays}d';
}

class _PostCard extends StatelessWidget {
  const _PostCard({required this.post});

  final Map<String, dynamic> post;

  @override
  Widget build(BuildContext context) {
    final profile = post['profiles'] as Map<String, dynamic>?;
    final name = (profile?['display_name'] ?? profile?['username'] ?? 'V user')
        .toString();
    final body = (post['body'] ?? '').toString();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withAlpha(25),
                ),
                child: const Icon(Icons.person, color: Colors.white54),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(name,
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w600)),
              ),
              Text(_timeAgo((post['created_at'] ?? '').toString()),
                  style: const TextStyle(color: VColors.textSecondary)),
            ],
          ),
        ),
        if (body.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Text(body, style: const TextStyle(fontSize: 16, height: 1.4)),
          ),
        Divider(height: 1, color: Colors.white.withAlpha(20)),
      ],
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
      child: Row(
        children: [
          const SizedBox(width: 44),
          const Expanded(child: Center(child: VLogo(width: 40))),
          _ProfileAvatar(size: 44),
        ],
      ),
    );
  }
}

/// Placeholder avatar with the green "online" dot.
class _ProfileAvatar extends StatelessWidget {
  const _ProfileAvatar({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withAlpha(25),
            ),
            child: Icon(Icons.person, color: Colors.white54, size: size * 0.55),
          ),
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(
              width: size * 0.28,
              height: size * 0.28,
              decoration: BoxDecoration(
                color: const Color(0xFF22C55E),
                shape: BoxShape.circle,
                border: Border.all(color: VColors.background, width: 2),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StoriesRow extends StatelessWidget {
  const _StoriesRow();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      child: Row(
        children: [
          Column(
            children: [
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                      color: Colors.white.withAlpha(200), width: 1.5),
                ),
                child: _ProfileAvatar(size: 72),
              ),
              const SizedBox(height: 8),
              const Text('Your story', style: TextStyle(fontSize: 13)),
            ],
          ),
        ],
      ),
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({required this.width});

  final double width;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: 12,
      decoration: BoxDecoration(
        color: Colors.white.withAlpha(22),
        borderRadius: BorderRadius.circular(6),
      ),
    );
  }
}

/// Grey placeholder shown while posts load.
class _SkeletonPost extends StatelessWidget {
  const _SkeletonPost();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withAlpha(22),
                ),
              ),
              const SizedBox(width: 12),
              const _Bar(width: 160),
            ],
          ),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 4, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Bar(width: 260),
              SizedBox(height: 8),
              _Bar(width: 180),
            ],
          ),
        ),
      ],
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
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 48, color: VColors.textSecondary),
          const SizedBox(height: 16),
          Text(title, style: const TextStyle(fontSize: 20)),
          const SizedBox(height: 6),
          const Text(
            'Coming soon',
            style: TextStyle(color: VColors.textSecondary),
          ),
        ],
      ),
    );
  }
}
