import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../widgets/auth_kit.dart' show VMark;
import '../widgets/v_icons.dart';
import 'comms_screen.dart';
import 'create_post_screen.dart';
import 'home_widgets.dart';
import 'profile_screen.dart';
import 'search_screen.dart';

const _grey = Color(0xFF8A8A8A);
const _navGrey = Color(0xFFB8B8B8);

/// Main shell: Home feed and bottom navigation.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  // 0 = Home, 1 = Comms, 2 = Search.
  // Plus is an action. Trade remains locked.
  int _index = 0;
  int _refresh = 0;

  Future<void> _onPlus() async {
    final posted = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => const CreatePostScreen(),
      ),
    );

    if (posted == true && mounted) {
      setState(() {
        _index = 0;
        _refresh++;
      });
    }
  }

  /// One icon in the floating bottom bar.
  /// [on] = the current tab (soft rounded highlight, white icon).
  /// [tile] = the Plus button (always a small rounded tile).
  Widget _nav(
    IconData icon,
    IconData activeIcon,
    String label,
    VoidCallback onTap, {
    bool on = false,
    bool tile = false,
    double size = 27,
    Widget Function(Color color, bool on)? builder,
  }) {
    return Expanded(
      child: Tooltip(
        message: label,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              width: 54,
              height: 46,
              decoration: BoxDecoration(
                color: tile
                    ? const Color(0xFF3A3A3A)
                    : (on ? const Color(0xFF2A2A2A) : Colors.transparent),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Center(
                child: builder != null
                    ? builder((on || tile) ? Colors.white : _navGrey, on)
                    : Icon(
                        on ? activeIcon : icon,
                        size: size,
                        color: (on || tile) ? Colors.white : _navGrey,
                      ),
              ),
            ),
          ),
        ),
      ),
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
          const CommsScreen(),
          const SearchScreen(),
        ],
      ),
      bottomNavigationBar: Container(
        color: Colors.black,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
            child: Container(
              height: 66,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              decoration: BoxDecoration(
                color: const Color(0xFF1A1A1A),
                borderRadius: BorderRadius.circular(34),
              ),
              child: Row(
                children: [
                  _nav(
                    Icons.home_outlined,
                    Icons.home_filled,
                    'Home',
                    () => setState(() => _index = 0),
                    on: _index == 0,
                  ),
                  _nav(
                    Icons.chat_bubble_outline_rounded,
                    Icons.chat_bubble_rounded,
                    'Comms',
                    () => setState(() => _index = 1),
                    on: _index == 1,
                    builder: (color, on) =>
                        VBubbleIcon(size: 25, color: color, filled: on),
                  ),
                  _nav(
                    Icons.search_rounded,
                    Icons.search_rounded,
                    'Search',
                    () => setState(() => _index = 2),
                    on: _index == 2,
                  ),
                  _nav(
                    Icons.add_rounded,
                    Icons.add_rounded,
                    'Create post',
                    _onPlus,
                    tile: true,
                    size: 30,
                  ),
                  _nav(
                    Icons.swap_horiz_rounded,
                    Icons.swap_horiz_rounded,
                    'Trade',
                    () => vToast(
                      context,
                      'Trade unlocks when V reaches 3,000 users',
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// The V logo at the top. It reacts while you pull down to refresh with a
// colour change only (no spin, no zoom): white -> blue as you pull, then it
// breathes between blue and white while the feed reloads.
// Change the two colours below to try another look.
// ---------------------------------------------------------------------------

const _logoRest = Colors.white;
const _logoActive = Color(0xFF4DA3FF);

class _PullLogo extends StatefulWidget {
  const _PullLogo({required this.pull, required this.refreshing});

  final ValueNotifier<double> pull;
  final ValueNotifier<bool> refreshing;

  @override
  State<_PullLogo> createState() => _PullLogoState();
}

class _PullLogoState extends State<_PullLogo>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1000),
  );

  @override
  void initState() {
    super.initState();
    widget.refreshing.addListener(_sync);
  }

  void _sync() {
    if (widget.refreshing.value) {
      _c.repeat();
    } else {
      _c.stop();
      _c.value = 0;
    }
  }

  @override
  void dispose() {
    widget.refreshing.removeListener(_sync);
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([widget.pull, widget.refreshing, _c]),
      builder: (context, _) {
        final refreshing = widget.refreshing.value;
        final p = (widget.pull.value / 90).clamp(0.0, 1.0);
        final Color color;
        if (refreshing) {
          final wave = (math.sin(_c.value * 2 * math.pi) + 1) / 2;
          color = Color.lerp(_logoActive, _logoRest, wave)!;
        } else {
          color = Color.lerp(_logoRest, _logoActive, p)!;
        }
        return ColorFiltered(
          colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
          child: const VMark(width: 36),
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// Home feed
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

  final _pull = ValueNotifier<double>(0);
  final _refreshing = ValueNotifier<bool>(false);
  bool _armed = false;

  // The last data we loaded. It stays on screen while the feed reloads, and
  // when there is no internet, so you can keep moving around the app.
  List<Map<String, dynamic>>? _cachedPosts;
  List<Map<String, dynamic>>? _cachedStatuses;
  Map<String, dynamic>? _cachedMe;
  bool _offline = false;

  @override
  void dispose() {
    _pull.dispose();
    _refreshing.dispose();
    super.dispose();
  }

  Future<List<Map<String, dynamic>>> _loadPosts() async {
    try {
      final posts = await _fetchPosts();
      _cachedPosts = posts;
      _offline = false;
      return posts;
    } catch (_) {
      final cached = _cachedPosts;
      if (cached != null) {
        _offline = true;
        return cached;
      }
      rethrow;
    }
  }

  Future<List<Map<String, dynamic>>> _fetchPosts() async {
    // "profiles!author_id" tells the database which link to use, because
    // likes and comments tables also connect posts and profiles.
    final rows = await _sb
        .from('posts')
        .select(
          'id, author_id, body, image_urls, image_ratios, created_at, '
          'profiles!author_id(username, display_name, avatar_url, is_verified)',
        )
        .order('created_at', ascending: false)
        .limit(30);

    final posts = [
      for (final r in rows) Map<String, dynamic>.from(r as Map),
    ];
    if (posts.isEmpty) return posts;

    final ids = [for (final p in posts) p['id'].toString()];

    // Which of these posts did I like?
    var mine = <String>{};
    try {
      final me = _sb.auth.currentUser?.id;
      if (me != null) {
        final likes = await _sb
            .from('post_likes')
            .select('post_id')
            .eq('user_id', me)
            .inFilter('post_id', ids);
        mine = {for (final l in likes) l['post_id'].toString()};
      }
    } catch (_) {}

    // Like and comment counts for everyone (from the post_stats view).
    var stats = <String, Map<String, dynamic>>{};
    try {
      final rowsStats = await _sb
          .from('post_stats')
          .select('post_id, like_count, comment_count')
          .inFilter('post_id', ids);
      stats = {
        for (final s in rowsStats)
          s['post_id'].toString(): Map<String, dynamic>.from(s as Map),
      };
    } catch (_) {}

    for (final p in posts) {
      final id = p['id'].toString();
      final s = stats[id];
      p['liked'] = mine.contains(id);
      p['like_count'] = (s?['like_count'] as num?)?.toInt() ?? 0;
      p['comment_count'] = (s?['comment_count'] as num?)?.toInt() ?? 0;
    }
    return posts;
  }

  Future<List<Map<String, dynamic>>> _loadStatuses() async {
    try {
      final rows = await _sb
          .from('statuses')
          .select(
            'author_id, created_at, '
            'profiles(username, display_name, avatar_url)',
          )
          .order('created_at', ascending: false)
          .limit(30);

      final seen = <String>{};
      final out = <Map<String, dynamic>>[];

      for (final r in rows) {
        if (seen.add(r['author_id'].toString())) {
          out.add(Map<String, dynamic>.from(r));
        }
      }

      _cachedStatuses = out;
      return out;
    } catch (_) {
      return _cachedStatuses ?? [];
    }
  }

  Future<Map<String, dynamic>?> _loadMe() async {
    try {
      final user = _sb.auth.currentUser;
      if (user == null) return null;

      final me = await _sb
          .from('profiles')
          .select('avatar_url, display_name, username')
          .eq('id', user.id)
          .maybeSingle();
      if (me != null) _cachedMe = me;
      return me;
    } catch (_) {
      return _cachedMe;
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

  Future<void> _doRefresh() async {
    if (_refreshing.value) return;
    _refreshing.value = true;
    await _reload();
    await Future.delayed(const Duration(milliseconds: 350));
    if (mounted) _refreshing.value = false;
  }

  /// Watches the pull-down. When you pull past the line and let go,
  /// the feed reloads and the V logo changes colour.
  bool _onScroll(ScrollNotification n) {
    if (n.depth != 0 || n.metrics.axis != Axis.vertical) return false;
    final over = n.metrics.pixels < 0 ? -n.metrics.pixels : 0.0;

    if (n is ScrollUpdateNotification) {
      _pull.value = over;
      if (n.dragDetails != null) {
        _armed = over >= 80;
      } else if (_armed) {
        _armed = false;
        _doRefresh();
      }
    } else if (n is ScrollEndNotification) {
      _pull.value = 0;
      _armed = false;
    }
    return false;
  }

  Widget _header() {
    return FutureBuilder<Map<String, dynamic>?>(
      future: _me,
      builder: (context, snap) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
        child: SizedBox(
          height: 48,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const _NotificationsPage(),
                    ),
                  ),
                  child: const Padding(
                    padding: EdgeInsets.all(6),
                    child: Icon(
                      Icons.notifications_none_rounded,
                      size: 28,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
              _PullLogo(pull: _pull, refreshing: _refreshing),
              Align(
                alignment: Alignment.centerRight,
                child: GestureDetector(
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const ProfileScreen(),
                    ),
                  ),
                  child: VAvatar(
                    url: snap.data?['avatar_url']?.toString(),
                    size: 42,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _feedColumn(List<Map<String, dynamic>> posts) {
    return Column(
      children: [
        if (_offline)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Row(children: const [
              Icon(Icons.wifi_off_rounded, size: 16, color: _grey),
              SizedBox(width: 8),
              Text(
                "You're offline. Showing saved posts.",
                style: TextStyle(color: _grey, fontSize: 13),
              ),
            ]),
          ),
        for (final p in posts)
          PostCard(
            key: ValueKey(p['id']),
            post: p,
            mine: p['author_id'] == _sb.auth.currentUser?.id,
            onChanged: _reload,
          ),
      ],
    );
  }

  Widget _postList() {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _posts,
      builder: (context, snap) {
        final cached = _cachedPosts;

        // While the feed reloads, keep showing the posts we already have
        // instead of a blank screen with a spinner.
        if (snap.connectionState != ConnectionState.done) {
          if (cached != null) return _feedColumn(cached);
          return const Padding(
            padding: EdgeInsets.all(40),
            child: Center(
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            ),
          );
        }

        if (snap.hasError) {
          if (cached != null) return _feedColumn(cached);
          return const Padding(
            padding: EdgeInsets.all(32),
            child: Center(
              child: Text(
                "Can't reach V right now.\n"
                'Check your internet, then pull down to try again.',
                textAlign: TextAlign.center,
                style: TextStyle(color: _grey, height: 1.4),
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

        return _feedColumn(posts);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: NotificationListener<ScrollNotification>(
        onNotification: _onScroll,
        child: ListView(
          padding: EdgeInsets.zero,
          physics: const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics(),
          ),
          children: [
            _header(),
            const SizedBox(height: 16),
            FutureBuilder<Map<String, dynamic>?>(
              future: _me,
              builder: (context, snap) => StatusRow(
                statuses: _statuses,
                myAvatarUrl: snap.data?['avatar_url']?.toString(),
                onChanged: _reload,
              ),
            ),
            const SizedBox(height: 10),
            _postList(),
            const SizedBox(height: 30),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Notifications (placeholder until notifications exist)
// ---------------------------------------------------------------------------

class _NotificationsPage extends StatelessWidget {
  const _NotificationsPage();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text(
          'Notifications',
          style: TextStyle(color: Colors.white, fontSize: 18),
        ),
      ),
      body: const Center(
        child: Text(
          'No notifications yet.',
          style: TextStyle(color: _grey),
        ),
      ),
    );
  }
}
