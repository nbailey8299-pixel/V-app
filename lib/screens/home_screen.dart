import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../offline_cache.dart';
import '../widgets/auth_kit.dart' show VMark;
import '../widgets/v_icons.dart';
import 'comms_screen.dart';
import 'create_post_screen.dart';
import 'home_widgets.dart';
import 'notifications_page.dart';
import 'profile_screen.dart';
import 'search_screen.dart';
import 'verified_badge.dart';
import 'verified_create_post_screen.dart';

const _grey = Color(0xFF8A8A8A);

// Bottom bar colours, taken from the design pictures.
const _navBar = Color(0xFF0F1014);
const _navLine = Color(0xFF242529);
const _navIdle = Color(0xFF9B9DA9);
const _navCyan = Color(0xFF3FC1E8);
const _navIndigo = Color(0xFF6773E3);
const _navViolet = Color(0xFF8E6BE8);
const _navGradient = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [_navCyan, _navIndigo, _navViolet],
);

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _index = 0;
  int _refresh = 0;

  bool _hasUnread = false;
  StreamSubscription<List<Map<String, dynamic>>>? _notifSub;
  Timer? _presence;

  @override
  void initState() {
    super.initState();
    _watchNotifications();
    _beat();
    _presence = Timer.periodic(const Duration(seconds: 45), (_) => _beat());
  }

  @override
  void dispose() {
    _notifSub?.cancel();
    _presence?.cancel();
    super.dispose();
  }

  /// Tells the server you are online (used for the community Online count).
  Future<void> _beat() async {
    try {
      await Supabase.instance.client.rpc('touch_presence');
    } catch (_) {}
  }

  /// Listens live: the red dot shows as soon as a new notification arrives
  /// and goes away once they are all read.
  void _watchNotifications() {
    final uid = Supabase.instance.client.auth.currentUser?.id;
    if (uid == null) return;

    _notifSub = Supabase.instance.client
        .from('notifications')
        .stream(primaryKey: ['id'])
        .eq('user_id', uid)
        .order('created_at', ascending: false)
        .limit(50)
        .listen(
      (rows) {
        final unread = rows.any((r) => r['read'] != true);
        if (mounted && unread != _hasUnread) {
          setState(() => _hasUnread = unread);
        }
      },
      onError: (_) {},
    );
  }

  /// Official and paid verified accounts get the Create Post screen that
  /// also allows video. Everyone else gets the normal one.
  Future<bool> _isVerified() async {
    final sb = Supabase.instance.client;
    final uid = sb.auth.currentUser?.id;
    if (uid == null) return false;

    try {
      final me = await sb
          .from('profiles')
          .select('account_type, is_verified, paid_verified_until')
          .eq('id', uid)
          .maybeSingle();
      return verifiedBadgeFor(me) != null;
    } catch (_) {
      try {
        final me = await sb
            .from('profiles')
            .select('account_type, is_verified')
            .eq('id', uid)
            .maybeSingle();
        return verifiedBadgeFor(me) != null;
      } catch (_) {
        return false;
      }
    }
  }

  Future<void> _onPlus() async {
    final verified = await _isVerified();
    if (!mounted) return;

    final posted = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => verified
            ? const VerifiedCreatePostScreen()
            : const CreatePostScreen(),
      ),
    );

    if (posted == true && mounted) {
      setState(() {
        _index = 0;
        _refresh++;
      });
    }
  }

  // Every icon below is sized so it looks the same size on screen
  // (about 20 dp of visible shape). The icons themselves are unchanged.
  //
  // Idle icons are a soft grey. The page you are on gets its icon filled
  // white, then painted with a cyan to violet light, a short bar on top of
  // its slot and a soft glow that only spills a little way down from that
  // bar (it never reaches the icon). Only the active tab has any colour.
  Widget _nav(
    IconData icon,
    IconData activeIcon,
    String label,
    VoidCallback onTap, {
    bool on = false,
    bool tile = false,
    double size = 24,
    Widget Function(Color color, bool on)? builder,
  }) {
    final color = on ? Colors.white : _navIdle;

    Widget glyph = tile
        ? Container(
            width: 20.5,
            height: 20.5,
            decoration: BoxDecoration(
              border: Border.all(color: _navIdle, width: 1.3),
              borderRadius: BorderRadius.circular(6.5),
            ),
            child: const Icon(
              Icons.add_rounded,
              size: 13,
              color: _navIdle,
            ),
          )
        : builder != null
            ? builder(color, on)
            : Icon(
                on ? activeIcon : icon,
                size: size,
                color: color,
              );

    if (on) {
      glyph = ShaderMask(
        blendMode: BlendMode.srcIn,
        shaderCallback: (rect) => _navGradient.createShader(rect),
        child: glyph,
      );
    }

    return Expanded(
      child: Tooltip(
        message: label,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Stack(
            alignment: Alignment.center,
            children: [
              // soft light that only spills a little way down from the
              // top bar, fading out sideways and downwards
              Positioned(
                top: 0,
                child: IgnorePointer(
                  child: AnimatedOpacity(
                    opacity: on ? 1 : 0,
                    duration: const Duration(milliseconds: 180),
                    child: ShaderMask(
                      blendMode: BlendMode.dstIn,
                      shaderCallback: (rect) => const LinearGradient(
                        colors: [
                          Color(0x00FFFFFF),
                          Color(0xFFFFFFFF),
                          Color(0x00FFFFFF),
                        ],
                        stops: [0.0, 0.5, 1.0],
                      ).createShader(rect),
                      // Only 10 tall: the icon starts about 11 below the top
                      // line, so this light fades out before it touches it.
                      child: Container(
                        width: 84,
                        height: 10,
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Color(0x666A7BE8),
                              Color(0x226A7BE8),
                              Color(0x006A7BE8),
                            ],
                            stops: [0.0, 0.45, 1.0],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              // the short bar on top of the active slot
              Positioned(
                top: 0,
                child: IgnorePointer(
                  child: AnimatedOpacity(
                    opacity: on ? 1 : 0,
                    duration: const Duration(milliseconds: 180),
                    child: Container(
                      width: 40,
                      height: 2.5,
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          colors: [_navCyan, _navViolet],
                        ),
                        borderRadius: BorderRadius.vertical(
                          bottom: Radius.circular(2),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              // The icon is centred inside the full slot. Before, the stack
              // was only as tall as the icon, so the bar and glow (top: 0)
              // sat on the head of the icon instead of the top line.
              Positioned.fill(
                child: Center(child: glyph),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openNotifications() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => const NotificationsPage(),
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
          _HomeFeed(
            key: ValueKey(_refresh),
            onNotifications: _openNotifications,
            hasUnread: _hasUnread,
          ),
          const CommsScreen(),
          const SearchScreen(),
        ],
      ),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: _navBar,
          // faint line that separates the posts from the bottom bar
          border: Border(top: BorderSide(color: _navLine)),
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 50,
            child: Row(
              children: [
                _nav(
                  Icons.home_outlined,
                  Icons.home_rounded,
                  'Home',
                  () => setState(() => _index = 0),
                  on: _index == 0,
                  size: 27,
                ),
                _nav(
                  Icons.chat_bubble_outline_rounded,
                  Icons.chat_bubble_outline_rounded,
                  'Comms',
                  () => setState(() => _index = 1),
                  on: _index == 1,
                  builder: (color, on) => VCommsIcon(
                    size: 21,
                    color: color,
                  ),
                ),
                _nav(
                  Icons.add_rounded,
                  Icons.add_rounded,
                  'Create post',
                  _onPlus,
                  tile: true,
                ),
                _nav(
                  Icons.search_rounded,
                  Icons.search_rounded,
                  'Search',
                  () => setState(() => _index = 2),
                  on: _index == 2,
                  builder: (color, on) =>
                      _BigCircleSearchIcon(size: 27, color: color),
                ),
                _nav(
                  Icons.storefront_outlined,
                  Icons.storefront_rounded,
                  'Trade',
                  () => vToast(
                    context,
                    'Trade unlocks when V reaches 3,000 users',
                  ),
                  builder: (color, on) =>
                      _ThinStoreIcon(size: 25, color: color),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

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
          // was 36: a little smaller now
          child: const VMark(width: 30),
        );
      },
    );
  }
}

/// Search icon: large circular lens with a short, compact handle.
/// The line weight grows and shrinks with [size].
class _BigCircleSearchIcon extends StatelessWidget {
  const _BigCircleSearchIcon({
    this.size = 30,
    this.color = Colors.white,
  });

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _BigCircleSearchPainter(color),
      ),
    );
  }
}

class _BigCircleSearchPainter extends CustomPainter {
  const _BigCircleSearchPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      // thin ink (was 0.1)
      ..strokeWidth = size.width * 0.065
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;

    canvas.drawCircle(
      Offset(size.width * 0.43, size.height * 0.42),
      size.width * 0.31,
      paint,
    );

    // Shorter handle than before.
    final handle = Path()
      ..moveTo(size.width * 0.66, size.height * 0.65)
      ..lineTo(size.width * 0.79, size.height * 0.78);

    canvas.drawPath(handle, paint);
  }

  @override
  bool shouldRepaint(covariant _BigCircleSearchPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// Thin line storefront icon (same line weight as the search icon).
class _ThinStoreIcon extends StatelessWidget {
  const _ThinStoreIcon({this.size = 25, this.color = Colors.white});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _ThinStorePainter(color)),
    );
  }
}

class _ThinStorePainter extends CustomPainter {
  const _ThinStorePainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;

    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.065
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;

    // awning with three scallops
    final r = Radius.circular(s * 0.14);
    final awning = Path()
      ..moveTo(s * 0.20, s * 0.16)
      ..lineTo(s * 0.80, s * 0.16)
      ..lineTo(s * 0.92, s * 0.42)
      ..arcToPoint(Offset(s * 0.64, s * 0.42), radius: r, clockwise: true)
      ..arcToPoint(Offset(s * 0.36, s * 0.42), radius: r, clockwise: true)
      ..arcToPoint(Offset(s * 0.08, s * 0.42), radius: r, clockwise: true)
      ..close();

    // walls and door
    final body = Path()
      ..moveTo(s * 0.14, s * 0.47)
      ..lineTo(s * 0.14, s * 0.86)
      ..lineTo(s * 0.86, s * 0.86)
      ..lineTo(s * 0.86, s * 0.47)
      ..moveTo(s * 0.40, s * 0.86)
      ..lineTo(s * 0.40, s * 0.68)
      ..lineTo(s * 0.60, s * 0.68)
      ..lineTo(s * 0.60, s * 0.86);

    canvas.drawPath(awning, paint);
    canvas.drawPath(body, paint);
  }

  @override
  bool shouldRepaint(covariant _ThinStorePainter oldDelegate) =>
      oldDelegate.color != color;
}

/// Thin line bell for the top bar: a little fuller than a normal bell, with
/// the same line weight as the search and Trade icons in the bottom bar.
class _ThinBellIcon extends StatelessWidget {
  const _ThinBellIcon({this.size = 29, this.color = Colors.white});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _ThinBellPainter(color)),
    );
  }
}

class _ThinBellPainter extends CustomPainter {
  const _ThinBellPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;

    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.065
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;

    // the bell: round dome, flared rim
    final bell = Path()
      ..moveTo(s * 0.14, s * 0.75)
      ..cubicTo(s * 0.24, s * 0.67, s * 0.25, s * 0.55, s * 0.25, s * 0.43)
      ..cubicTo(s * 0.25, s * 0.29, s * 0.36, s * 0.20, s * 0.50, s * 0.20)
      ..cubicTo(s * 0.64, s * 0.20, s * 0.75, s * 0.29, s * 0.75, s * 0.43)
      ..cubicTo(s * 0.75, s * 0.55, s * 0.76, s * 0.67, s * 0.86, s * 0.75)
      ..close();

    // the little top knob and the clapper underneath
    final extras = Path()
      ..moveTo(s * 0.50, s * 0.20)
      ..lineTo(s * 0.50, s * 0.12)
      ..moveTo(s * 0.40, s * 0.84)
      ..arcToPoint(
        Offset(s * 0.60, s * 0.84),
        radius: Radius.circular(s * 0.10),
        clockwise: false,
      );

    canvas.drawPath(bell, paint);
    canvas.drawPath(extras, paint);
  }

  @override
  bool shouldRepaint(covariant _ThinBellPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// A small line shown above the posts while they are a saved copy.
class _OfflineNotice extends StatelessWidget {
  const _OfflineNotice();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: Row(children: [
        Icon(Icons.cloud_off_rounded, size: 15, color: _grey),
        SizedBox(width: 8),
        Text(
          'No connection. Showing saved posts.',
          style: TextStyle(color: _grey, fontSize: 12.5),
        ),
      ]),
    );
  }
}

class _HomeFeed extends StatefulWidget {
  const _HomeFeed({
    super.key,
    required this.onNotifications,
    this.hasUnread = false,
  });

  final VoidCallback onNotifications;
  final bool hasUnread;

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

  // true while the posts on screen are a saved copy, because there is no data
  bool _offline = false;

  @override
  void dispose() {
    _pull.dispose();
    _refreshing.dispose();
    super.dispose();
  }

  // Online: load from Supabase and save a copy on the phone.
  // No data: show the saved copy instead.
  Future<List<Map<String, dynamic>>> _loadPosts() async {
    try {
      final posts = await _fetchPosts();
      _offline = false;
      OfflineCache.save('home_posts', posts);
      return posts;
    } catch (e) {
      final saved = await OfflineCache.load('home_posts');
      if (saved is List) {
        _offline = true;
        return [
          for (final p in saved) Map<String, dynamic>.from(p as Map),
        ];
      }
      rethrow;
    }
  }

  Future<List<Map<String, dynamic>>> _fetchPosts() async {
    final rows = await _sb
        .from('posts')
        .select(
          'id, author_id, community_id, body, image_urls, image_ratios, '
          'video_url, created_at, '
          'profiles!author_id(username, display_name, avatar_url, is_verified, '
          'account_type, paid_verified_until), '
          'communities!community_id(name, avatar_url, is_verified)',
        )
        .order('created_at', ascending: false)
        .limit(30);

    final posts = [
      for (final r in rows) Map<String, dynamic>.from(r as Map),
    ];

    if (posts.isEmpty) return posts;

    final ids = [for (final p in posts) p['id'].toString()];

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
            'profiles(username, display_name, avatar_url, is_verified, '
            'account_type, paid_verified_until)',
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

      OfflineCache.save('home_statuses', out);
      return out;
    } catch (_) {
      final saved = await OfflineCache.load('home_statuses');
      if (saved is List) {
        // a status only lives 24 hours, so a saved one may have expired
        final since = DateTime.now().subtract(const Duration(hours: 24));
        return [
          for (final s in saved)
            if ((DateTime.tryParse('${(s as Map)['created_at']}') ?? since)
                .isAfter(since))
              Map<String, dynamic>.from(s),
        ];
      }
      return [];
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
      if (me != null) OfflineCache.save('home_me', me);
      return me;
    } catch (_) {
      final saved = await OfflineCache.load('home_me');
      return saved is Map ? Map<String, dynamic>.from(saved) : null;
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
          height: 46,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: widget.onNotifications,
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        // thin line bell, same colour as the bottom bar icons
                        const _ThinBellIcon(size: 29, color: _navIdle),
                        // red dot, only when there is something unread
                        if (widget.hasUnread)
                          Positioned(
                            right: 2,
                            top: 2,
                            child: Container(
                              width: 11,
                              height: 11,
                              decoration: BoxDecoration(
                                color: const Color(0xFFFF3B4F),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.black,
                                  width: 1.8,
                                ),
                              ),
                            ),
                          ),
                      ],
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
                    size: 40,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _postList() {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _posts,
      builder: (context, snap) {
        // No second V logo or replacement loading animation.
        if (snap.connectionState != ConnectionState.done) {
          return const SizedBox.shrink();
        }

        if (snap.hasError) {
          return Padding(
            padding: const EdgeInsets.all(32),
            child: Center(
              child: Text(
                'Could not load posts. Pull down to try again.\n\n'
                '${snap.error}',
                textAlign: TextAlign.center,
                style: const TextStyle(color: _grey, fontSize: 12),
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

        return Column(
          children: [
            if (_offline) const _OfflineNotice(),
            for (final p in posts)
              PostCard(
                key: ValueKey(p['id']),
                post: p,
                mine: p['author_id'] == _sb.auth.currentUser?.id,
                onChanged: _reload,
              ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          // fixed top bar: stays in place while the feed scrolls
          _header(),
          const SizedBox(height: 8),
          // faint line between the top bar and the statuses, edge to edge
          Container(height: 1, color: _navLine),
          Expanded(
            child: NotificationListener<ScrollNotification>(
              onNotification: _onScroll,
              child: ListView(
                padding: EdgeInsets.zero,
                physics: const BouncingScrollPhysics(
                  parent: AlwaysScrollableScrollPhysics(),
                ),
                children: [
                  const SizedBox(height: 14),
                  FutureBuilder<Map<String, dynamic>?>(
                    future: _me,
                    builder: (context, snap) => StatusRow(
                      statuses: _statuses,
                      myAvatarUrl: snap.data?['avatar_url']?.toString(),
                      onChanged: _reload,
                    ),
                  ),
                  const SizedBox(height: 16),
                  _postList(),
                  const SizedBox(height: 30),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
