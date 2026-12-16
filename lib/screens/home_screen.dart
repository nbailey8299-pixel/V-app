import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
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

  Future<void> _beat() async {
    try {
      await Supabase.instance.client.rpc('touch_presence');
    } catch (_) {}
  }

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
    HapticFeedback.selectionClick();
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
    HapticFeedback.selectionClick();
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
                  () {
                    HapticFeedback.selectionClick();
                    setState(() => _index = 0);
                  },
                  on: _index == 0,
                  size: 27,
                ),
                _nav(
                  Icons.chat_bubble_outline_rounded,
                  Icons.chat_bubble_outline_rounded,
                  'Comms',
                  () {
                    HapticFeedback.selectionClick();
                    setState(() => _index = 1);
                  },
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
                  () {
                    HapticFeedback.selectionClick();
                    setState(() => _index = 2);
                  },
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
        final raw = (widget.pull.value / 90).clamp(0.0, 1.0);
        final p = Curves.easeOut.transform(raw);
        final Color color;

        if (refreshing) {
          final wave = (math.sin(_c.value * 2 * math.pi) + 1) / 2;
          color = Color.lerp(_logoActive, _logoRest, wave)!;
        } else {
          color = Color.lerp(_logoRest, _logoActive, p)!;
        }

        final scale = refreshing ? 1.0 + 0.05 * math.sin(_c.value * 2 * math.pi) : 0.85 + 0.15 * p;
        final angle = refreshing ? _c.value * 2 * math.pi : p * 0.35;

        return Transform.rotate(
          angle: angle,
          child: Transform.scale(
            scale: scale,
            child: ColorFiltered(
              colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
              child: const VMark(width: 30),
            ),
          ),
        );
      },
    );
  }
}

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
      ..strokeWidth = size.width * 0.065
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;

    canvas.drawCircle(
      Offset(size.width * 0.43, size.height * 0.42),
      size.width * 0.31,
      paint,
    );

    final handle = Path()
      ..moveTo(size.width * 0.66, size.height * 0.65)
      ..lineTo(size.width * 0.79, size.height * 0.78);

    canvas.drawPath(handle, paint);
  }

  @override
  bool shouldRepaint(covariant _BigCircleSearchPainter oldDelegate) =>
      oldDelegate.color != color;
}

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

    final r = Radius.circular(s * 0.14);
    final awning = Path()
      ..moveTo(s * 0.20, s * 0.16)
      ..lineTo(s * 0.80, s * 0.16)
      ..lineTo(s * 0.92, s * 0.42)
      ..arcToPoint(Offset(s * 0.64, s * 0.42), radius: r, clockwise: true)
      ..arcToPoint(Offset(s * 0.36, s * 0.42), radius: r, clockwise: true)
      ..arcToPoint(Offset(s * 0.08, s * 0.42), radius: r, clockwise: true)
      ..close();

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

class _ThinBellIcon extends StatelessWidget {
  const _ThinBellIcon({this.size = 24, this.color = Colors.white});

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
      ..strokeWidth = s * 0.052
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;

    final bell = Path()
      ..moveTo(s * 0.16, s * 0.74)
      ..cubicTo(s * 0.25, s * 0.67, s * 0.26, s * 0.55, s * 0.26, s * 0.44)
      ..cubicTo(s * 0.26, s * 0.30, s * 0.37, s * 0.21, s * 0.50, s * 0.21)
      ..cubicTo(s * 0.63, s * 0.21, s * 0.74, s * 0.30, s * 0.74, s * 0.44)
      ..cubicTo(s * 0.74, s * 0.55, s * 0.75, s * 0.67, s * 0.84, s * 0.74)
      ..close();

    final extras = Path()
      ..moveTo(s * 0.50, s * 0.21)
      ..lineTo(s * 0.50, s * 0.14)
      ..moveTo(s * 0.41, s * 0.82)
      ..arcToPoint(
        Offset(s * 0.59, s * 0.82),
        radius: Radius.circular(s * 0.09),
        clockwise: false,
      );

    canvas.drawPath(bell, paint);
    canvas.drawPath(extras, paint);
  }

  @override
  bool shouldRepaint(covariant _ThinBellPainter oldDelegate) =>
      oldDelegate.color != color;
}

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

class _SkeletonPost extends StatefulWidget {
  const _SkeletonPost();

  @override
  State<_SkeletonPost> createState() => _SkeletonPostState();
}

class _SkeletonPostState extends State<_SkeletonPost>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final t = _c.value;
        final grad = LinearGradient(
          begin: Alignment(-1.0 + 2 * t, -0.3),
          end: Alignment(-0.2 + 2 * t, 0.3),
          colors: const [
            Color(0xFF111111),
            Color(0xFF1D1D1D),
            Color(0xFF111111),
          ],
        );
        Widget box(double w, double h, {double r = 6}) => Container(
              width: w,
              height: h,
              decoration: BoxDecoration(
                gradient: grad,
                borderRadius: BorderRadius.circular(r),
              ),
            );
        return Padding(
          padding: const EdgeInsets.only(bottom: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Row(children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: grad,
                    ),
                  ),
                  const SizedBox(width: 11),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      box(120, 12),
                      const SizedBox(height: 6),
                      box(70, 10),
                    ],
                  ),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: box(240, 12),
              ),
              AspectRatio(
                aspectRatio: 4 / 5,
                child: Container(
                  width: double.infinity,
                  decoration: BoxDecoration(gradient: grad),
                ),
              ),
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
                child: Row(children: [
                  box(28, 28, r: 14),
                  const SizedBox(width: 12),
                  box(28, 28, r: 14),
                ]),
              ),
            ],
          ),
        );
      },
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
  static const int _pageSize = 30;

  List<Map<String, dynamic>> _postsList = [];
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  bool _offline = false;
  Set<String> _hiddenIds = {};
  String? _errorMsg;

  late Future<List<Map<String, dynamic>>> _statuses = _loadStatuses();
  late Future<Map<String, dynamic>?> _me = _loadMe();

  final _pull = ValueNotifier<double>(0);
  final _refreshing = ValueNotifier<bool>(false);
  bool _armed = false;

  @override
  void initState() {
    super.initState();
    _loadInitial();
  }

  @override
  void dispose() {
    _pull.dispose();
    _refreshing.dispose();
    super.dispose();
  }

  Future<void> _loadHidden() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getStringList('v_hidden_posts') ?? [];
      _hiddenIds = list.toSet();
    } catch (_) {}
  }

  Future<void> _loadInitial() async {
    await _loadHidden();
    if (mounted) {
      setState(() {
        _loading = true;
        _errorMsg = null;
      });
    }
    try {
      final posts = await _fetchPosts(offset: 0);
      _offline = false;
      _postsList = posts;
      _hasMore = posts.length >= _pageSize;
      OfflineCache.save('home_posts', posts);
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    } catch (e) {
      final saved = await OfflineCache.load('home_posts');
      if (saved is List) {
        _offline = true;
        _postsList = [
          for (final p in saved) Map<String, dynamic>.from(p as Map),
        ];
        _hasMore = false;
        if (mounted) {
          setState(() {
            _loading = false;
          });
        }
      } else {
        if (mounted) {
          setState(() {
            _loading = false;
            _errorMsg =
                'Could not load posts. Pull down to try again.\n\n$e';
          });
        }
      }
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore || _offline || _loading) return;
    setState(() => _loadingMore = true);
    try {
      final next = await _fetchPosts(offset: _postsList.length);
      final existing = {for (final p in _postsList) p['id'].toString()};
      for (final p in next) {
        if (existing.add(p['id'].toString())) {
          _postsList.add(p);
        }
      }
      _hasMore = next.length >= _pageSize;
      if (mounted) setState(() => _loadingMore = false);
    } catch (_) {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  Future<List<Map<String, dynamic>>> _fetchPosts({int offset = 0}) async {
    List<Map<String, dynamic>> posts;

    try {
      final raw = await _sb.rpc(
        'get_v_feed',
        params: {'p_limit': _pageSize, 'p_offset': offset},
      );
      posts = [
        for (final r in (raw as List)) Map<String, dynamic>.from(r as Map),
      ];
    } catch (_) {
      final rows = await _sb
          .from('posts')
          .select(
            'id, author_id, community_id, body, image_urls, image_ratios, '
            'video_url, created_at, game_tags',
          )
          .order('created_at', ascending: false)
          .range(offset, offset + _pageSize - 1);
      posts = [
        for (final r in rows) Map<String, dynamic>.from(r as Map),
      ];
    }

    if (posts.isEmpty) return posts;

    final ids = [for (final p in posts) p['id'].toString()];

    final authorIds = {
      for (final p in posts)
        if (p['author_id'] != null) p['author_id'].toString()
    }.toList();

    if (authorIds.isNotEmpty) {
      try {
        final profs = await _sb
            .from('profiles')
            .select(
              'id, username, display_name, avatar_url, is_verified, '
              'account_type, paid_verified_until',
            )
            .inFilter('id', authorIds);
        final map = {
          for (final p in profs) p['id'].toString(): p,
        };
        for (final post in posts) {
          post['profiles'] = map[post['author_id'].toString()];
        }
      } catch (_) {}
    }

    final commIds = {
      for (final p in posts)
        if (p['community_id'] != null) p['community_id'].toString()
    }.toList();

    if (commIds.isNotEmpty) {
      try {
        final comms = await _sb
            .from('communities')
            .select('id, name, avatar_url, is_verified')
            .inFilter('id', commIds);
        final map = {
          for (final c in comms) c['id'].toString(): c,
        };
        for (final post in posts) {
          if (post['community_id'] != null) {
            post['communities'] = map[post['community_id'].toString()];
          }
        }
      } catch (_) {}
    }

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
      _statuses = _loadStatuses();
      _me = _loadMe();
    });
    await _loadInitial();
  }

  Future<void> _doRefresh() async {
    if (_refreshing.value) return;
    HapticFeedback.mediumImpact();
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

      if (n.metrics.maxScrollExtent > 0 &&
          n.metrics.pixels >= n.metrics.maxScrollExtent - 400) {
        _loadMore();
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
                        const _ThinBellIcon(size: 24, color: _navIdle),
                        if (widget.hasUnread)
                          Positioned(
                            right: 1,
                            top: 1,
                            child: Container(
                              width: 9,
                              height: 9,
                              decoration: BoxDecoration(
                                color: const Color(0xFFFF3B4F),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.black,
                                  width: 1.6,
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
    if (_loading) {
      return const Column(
        children: [
          _SkeletonPost(),
          _SkeletonPost(),
          _SkeletonPost(),
        ],
      );
    }

    if (_errorMsg != null && _postsList.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(32),
        child: Center(
          child: Text(
            _errorMsg!,
            textAlign: TextAlign.center,
            style: const TextStyle(color: _grey, fontSize: 12),
          ),
        ),
      );
    }

    final visible = [
      for (final p in _postsList)
        if (!_hiddenIds.contains(p['id'].toString())) p,
    ];

    if (visible.isEmpty) {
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
        for (final p in visible)
          PostCard(
            key: ValueKey(p['id']),
            post: p,
            mine: p['author_id'] == _sb.auth.currentUser?.id,
            onChanged: _reload,
          ),
        if (_loadingMore)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Center(
              child: SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white54,
                ),
              ),
            ),
          ),
        if (!_hasMore && visible.length > 5)
          const Padding(
            padding: EdgeInsets.fromLTRB(0, 8, 0, 18),
            child: Center(
              child: Text(
                "You're all caught up",
                style: TextStyle(color: _grey, fontSize: 12.5),
              ),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          _header(),
          const SizedBox(height: 8),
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