// home_screen.dart
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../offline_cache.dart';
import '../v_device.dart';
import '../v_impressions.dart';
import '../v_media_fast.dart';
import '../widgets/auth_kit.dart' show VMark;
import '../widgets/v_icons.dart';
import '../widgets/v_skeleton.dart';
import 'comms_screen.dart';
import 'create_post_screen.dart';
import 'home_widgets.dart';
import 'live_screen.dart';
import 'notifications_page.dart';
import 'official_create_post_screen.dart';
import 'profile_parts.dart' show loadHasStatus, loadProfilePosts;
import 'profile_screen.dart';
import 'search_screen.dart';
import 'trade_screen.dart';
import 'verified_badge.dart';
import 'verified_create_post_screen.dart';
import 'video_post_player.dart';

const _grey = Color(0xFF8A8A8A);
const _navBar = Color(0xFF000000);
const _navLine = Color(0xFF1E1E1E);
const _navIdle = Color(0xFF9B9DA9);
const _navCyan = Color(0xFF3FC1E8);
const _navIndigo = Color(0xFF6773E3);
const _navViolet = Color(0xFF8E6BE8);
const _liveRed = Color(0xFFFF3B4F);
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
    VDevice.register();
    _presence = Timer.periodic(const Duration(seconds: 45), (_) => _beat());
  }

  @override
  void dispose() {
    _notifSub?.cancel();
    _presence?.cancel();
    VImpressions.flush();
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

  Future<Map<String, dynamic>?> _profileMeta() async {
    final uid = Supabase.instance.client.auth.currentUser?.id;
    if (uid == null) return null;

    Map<String, dynamic>? out;

    try {
      final prof = await OfflineCache.load('profile_$uid');
      if (prof is Map) out = Map<String, dynamic>.from(prof);
    } catch (_) {}

    if (out == null) {
      try {
        final cached = await OfflineCache.load('verify_$uid');
        if (cached is Map) out = Map<String, dynamic>.from(cached);
      } catch (_) {}
    }

    try {
      final sb = Supabase.instance.client;
      final me = await sb
          .from('profiles')
          .select('account_type, is_verified, paid_verified_until')
          .eq('id', uid)
          .maybeSingle();
      if (me != null) {
        final m = Map<String, dynamic>.from(me);
        await OfflineCache.save('verify_$uid', m);
        out = <String, dynamic>{...?out, ...m};
      }
    } catch (_) {}

    return out;
  }

  Future<void> _onPlus() async {
    HapticFeedback.selectionClick();
    final meta = await _profileMeta();
    if (!mounted) return;

    final type = (meta?['account_type'] ?? 'normal').toString();
    final verified = meta != null && verifiedBadgeFor(meta) != null;

    final Widget screen;
    if (type == 'official') {
      screen = const OfficialCreatePostScreen();
    } else if (verified) {
      screen = const VerifiedCreatePostScreen();
    } else {
      screen = const CreatePostScreen();
    }

    final posted = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => screen),
    );
    if (posted == true && mounted) {
      setState(() {
        _index = 0;
        _refresh++;
      });
    }
  }

  void _switchTab(int i) {
    if (_index == i) return;
    HapticFeedback.selectionClick();
    VideoPostPlayer.pauseAll();
    PostAudioPlayer.pauseAll();
    setState(() => _index = i);
  }

  Widget _nav(
    IconData icon,
    IconData activeIcon,
    String label,
    VoidCallback onTap, {
    bool on = false,
    bool tile = false,
    double size = 22,
    Widget Function(Color color, bool on)? builder,
  }) {
    final color = on ? Colors.white : _navIdle;

    Widget glyph = tile
        ? Container(
            width: 18.5,
            height: 18.5,
            decoration: BoxDecoration(
              border: Border.all(color: _navIdle, width: 1.3),
              borderRadius: BorderRadius.circular(6),
            ),
            child: const Icon(
              Icons.add_rounded,
              size: 12.5,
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
                        width: 76,
                        height: 8,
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
                      width: 36,
                      height: 2.2,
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

  Widget _bellIcon(Color color, bool on) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Icon(
          on ? Icons.notifications_rounded : Icons.notifications_none_rounded,
          size: 22,
          color: color,
        ),
        if (_hasUnread)
          Positioned(
            right: -1,
            top: -1,
            child: Container(
              width: 7,
              height: 7,
              decoration: const BoxDecoration(
                color: _liveRed,
                shape: BoxShape.circle,
              ),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          IndexedStack(
            index: _index,
            children: [
              _HomeFeed(
                key: ValueKey(_refresh),
                active: _index == 0,
              ),
              CommsScreen(),
              const _ClipsSoon(),
              const NotificationsPage(),
              const TradeScreen(),
            ],
          ),
          if (_index == 0)
            Positioned(
              right: 16,
              bottom: 16,
              child: GestureDetector(
                onTap: _onPlus,
                child: Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: const Color(0xCC1A1A1A),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: Colors.white.withOpacity(0.35),
                      width: 1.4,
                    ),
                    boxShadow: const [
                      BoxShadow(
                        color: Colors.black54,
                        blurRadius: 10,
                        offset: Offset(0, 4),
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.add_rounded,
                    color: Colors.white,
                    size: 28,
                  ),
                ),
              ),
            ),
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
            height: 43,
            child: Row(
              children: [
                _nav(
                  Icons.home_outlined,
                  Icons.home_rounded,
                  'Home',
                  () => _switchTab(0),
                  on: _index == 0,
                  size: 24,
                ),
                _nav(
                  Icons.chat_bubble_outline_rounded,
                  Icons.chat_bubble_outline_rounded,
                  'Comms',
                  () => _switchTab(1),
                  on: _index == 1,
                  builder: (color, on) => VCommsIcon(
                    size: 19,
                    color: color,
                    filled: on,
                  ),
                ),
                _nav(
                  Icons.play_circle_outline_rounded,
                  Icons.play_circle_rounded,
                  'Clips',
                  () => _switchTab(2),
                  on: _index == 2,
                  builder: (color, on) =>
                      _ClipsIcon(size: 22, color: color, filled: on),
                ),
                _nav(
                  Icons.notifications_none_rounded,
                  Icons.notifications_none_rounded,
                  'Notifications',
                  () => _switchTab(3),
                  on: _index == 3,
                  builder: _bellIcon,
                ),
                _nav(
                  Icons.storefront_outlined,
                  Icons.storefront_rounded,
                  'Trade',
                  () => _switchTab(4),
                  on: _index == 4,
                  builder: (color, on) =>
                      _ThinStoreIcon(size: 22, color: color, filled: on),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BigCircleSearchIcon extends StatelessWidget {
  const _BigCircleSearchIcon({this.size = 27, this.color = Colors.white});
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: CustomPaint(painter: _BigCircleSearchPainter(color)),
      );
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
  bool shouldRepaint(covariant _BigCircleSearchPainter old) =>
      old.color != color;
}

class _ThinStoreIcon extends StatelessWidget {
  const _ThinStoreIcon({
    this.size = 22,
    this.color = Colors.white,
    this.filled = false,
  });
  final double size;
  final Color color;
  final bool filled;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: CustomPaint(painter: _ThinStorePainter(color, filled)),
      );
}

class _ThinStorePainter extends CustomPainter {
  const _ThinStorePainter(this.color, [this.filled = false]);
  final Color color;
  final bool filled;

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
    if (filled) {
      final fill = Paint()
        ..color = color
        ..style = PaintingStyle.fill
        ..isAntiAlias = true;
      canvas.saveLayer(Offset.zero & size, Paint());
      canvas.drawPath(awning, fill);
      canvas.drawPath(awning, paint);
      canvas.drawRect(Rect.fromLTRB(s * 0.14, s * 0.47, s * 0.86, s * 0.86), fill);
      canvas.drawRect(
        Rect.fromLTRB(s * 0.40, s * 0.68, s * 0.60, s * 0.87),
        Paint()..blendMode = BlendMode.clear,
      );
      canvas.restore();
      return;
    }
    canvas.drawPath(awning, paint);
    canvas.drawPath(body, paint);
  }

  @override
  bool shouldRepaint(covariant _ThinStorePainter old) =>
      old.color != color || old.filled != filled;
}

/// Clips tab icon: a rounded square with a play triangle.
/// Filled (colour inside) while the tab is open.
class _ClipsIcon extends StatelessWidget {
  const _ClipsIcon({
    this.size = 22,
    this.color = Colors.white,
    this.filled = false,
  });
  final double size;
  final Color color;
  final bool filled;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: CustomPaint(painter: _ClipsPainter(color, filled)),
      );
}

class _ClipsPainter extends CustomPainter {
  const _ClipsPainter(this.color, this.filled);
  final Color color;
  final bool filled;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final box = RRect.fromRectAndRadius(
      Rect.fromLTRB(s * 0.10, s * 0.14, s * 0.90, s * 0.86),
      Radius.circular(s * 0.20),
    );
    final tri = Path()
      ..moveTo(s * 0.42, s * 0.34)
      ..lineTo(s * 0.67, s * 0.50)
      ..lineTo(s * 0.42, s * 0.66)
      ..close();
    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.065
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;
    if (filled) {
      canvas.saveLayer(Offset.zero & size, Paint());
      canvas.drawRRect(
        box,
        Paint()
          ..color = color
          ..style = PaintingStyle.fill
          ..isAntiAlias = true,
      );
      canvas.drawRRect(box, line);
      canvas.drawPath(tri, Paint()..blendMode = BlendMode.clear);
      canvas.restore();
      return;
    }
    canvas.drawRRect(box, line);
    canvas.drawPath(tri, line);
  }

  @override
  bool shouldRepaint(covariant _ClipsPainter old) =>
      old.color != color || old.filled != filled;
}

/// Placeholder until Clips (and Live inside it) are built.
class _ClipsSoon extends StatelessWidget {
  const _ClipsSoon();

  @override
  Widget build(BuildContext context) {
    return const Material(
      color: Colors.black,
      child: SafeArea(
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _ClipsIcon(size: 56, color: Color(0xFF3A3A3A)),
              SizedBox(height: 16),
              Text('Clips',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.w700)),
              SizedBox(height: 6),
              Text('Short gameplay clips are coming soon.',
                  style: TextStyle(color: _grey, fontSize: 13)),
            ],
          ),
        ),
      ),
    );
  }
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

class _HomeFeed extends StatefulWidget {
  const _HomeFeed({
    super.key,
    this.active = true,
  });

  final bool active;

  @override
  State<_HomeFeed> createState() => _HomeFeedState();
}

class _HomeFeedState extends State<_HomeFeed>
    with SingleTickerProviderStateMixin {
  final _sb = Supabase.instance.client;
  final _scroll = ScrollController();

  late final AnimationController _shimmer = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  );

  late Future<List<Map<String, dynamic>>> _statuses = _loadStatuses();
  late Future<Map<String, dynamic>?> _me = _loadMe();

  List<Map<String, dynamic>> _posts = <Map<String, dynamic>>[];
  bool _initialLoading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  String? _error;
  bool _offline = false;

  bool _pulling = false;
  bool _refreshing = false;
  bool _armed = false;
  bool _prefetched = false;

  int _seed = math.Random().nextInt(1000000) + 1;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    unawaited(VMediaCache.warm());
    VMediaOutbox.homeFeedTick.addListener(_onFeedTick);
    _loadInitial();
  }

  @override
  void didUpdateWidget(covariant _HomeFeed oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active && !widget.active) {
      VideoPostPlayer.pauseAll();
      PostAudioPlayer.pauseAll();
    }
  }

  @override
  void dispose() {
    VMediaOutbox.homeFeedTick.removeListener(_onFeedTick);
    _shimmer.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onFeedTick() {
    unawaited(_syncFromCache());
  }

  Future<void> _syncFromCache() async {
    final cached = await OfflineCache.loadList('home_posts');
    if (!mounted || cached.isEmpty) return;

    final pendingCached =
        cached.where((p) => p['_pending'] == true).toList();
    final freshCached =
        cached.where((p) => p['_pending'] != true).toList();

    final stillPendingIds = {
      for (final p in pendingCached) p['id'].toString()
    };

    final kept = <Map<String, dynamic>>[];
    for (final p in _posts) {
      final isPending = p['_pending'] == true;
      final id = p['id'].toString();
      if (!isPending || stillPendingIds.contains(id)) {
        kept.add(p);
      }
    }

    final existingIds = {for (final p in kept) p['id'].toString()};

    for (final p in pendingCached) {
      final id = p['id'].toString();
      if (!existingIds.contains(id)) {
        kept.insert(0, p);
        existingIds.add(id);
      }
    }

    final toAdd = <Map<String, dynamic>>[];
    for (final p in freshCached) {
      final id = p['id'].toString();
      if (!existingIds.contains(id)) {
        toAdd.add(p);
        existingIds.add(id);
      }
    }

    if (!mounted) return;
    setState(() {
      _posts = <Map<String, dynamic>>[...toAdd.reversed, ...kept];
    });
    _prefetchPostMedia(_posts);
  }

  void _prefetchPostMedia(List<Map<String, dynamic>> posts) {
    final urls = <String?>[];
    for (final p in posts) {
      final imgs = p['image_urls'];
      if (imgs is List) {
        for (final u in imgs) {
          urls.add(u?.toString());
        }
      }
      final prof = p['profiles'];
      if (prof is Map) urls.add(prof['avatar_url']?.toString());
      final comm = p['communities'];
      if (comm is Map) urls.add(comm['avatar_url']?.toString());
    }
    VMediaCache.prefetch(urls.take(60));
  }

  Future<void> _prefetchAppData() async {
    final uid = _sb.auth.currentUser?.id;
    if (uid == null) return;
    try {
      final prof = await _sb
          .from('profiles')
          .select(
              'username, display_name, avatar_url, banner_url, bio, game_tags, is_verified, account_type, paid_verified_until, game_uid, game_uid_game, links, message_privacy')
          .eq('id', uid)
          .maybeSingle();
      if (prof != null) {
        await OfflineCache.save('profile_$uid', prof);
        VMediaCache.prefetch([
          prof['avatar_url']?.toString(),
          prof['banner_url']?.toString(),
        ]);
      }

      try {
        final ownPosts = await loadProfilePosts(uid);
        await OfflineCache.save('profile_posts_$uid', ownPosts);
        _prefetchPostMedia(ownPosts);
      } catch (_) {}

      try {
        final has = await loadHasStatus(uid);
        await OfflineCache.save('profile_status_$uid', has);
      } catch (_) {}

      try {
        final chats = await _sb.rpc('my_chats');
        final list = [
          for (final r in (chats as List)) Map<String, dynamic>.from(r as Map)
        ];
        await OfflineCache.save('comms_chats', list);
        VMediaCache.prefetch(
            list.map((c) => c['other_avatar']?.toString()));
      } catch (_) {}

      try {
        final groups = await _sb.rpc('my_groups');
        final list = [
          for (final r in (groups as List)) Map<String, dynamic>.from(r as Map)
        ];
        await OfflineCache.save('comms_groups', list);
        VMediaCache.prefetch(
            list.map((g) => g['avatar_url']?.toString()));
      } catch (_) {}

      try {
        final mem = await _sb
            .from('community_members')
            .select('community_id, muted, role')
            .eq('user_id', uid)
            .eq('status', 'active');
        final ids = <String>{};
        final muted = <String, bool>{};
        final roles = <String, String>{};
        for (final r in mem) {
          final id = r['community_id'].toString();
          ids.add(id);
          muted[id] = r['muted'] == true;
          roles[id] = r['role'].toString();
        }
        final all = await _sb
            .from('community_overview')
            .select()
            .order('is_verified', ascending: false)
            .order('member_count', ascending: false)
            .limit(120);
        final allList = [
          for (final r in all) Map<String, dynamic>.from(r as Map)
        ];
        final mine =
            allList.where((c) => ids.contains(c['id'].toString())).toList();
        final discover =
            allList.where((c) => !ids.contains(c['id'].toString())).toList();
        await OfflineCache.save('comm_mine', mine);
        await OfflineCache.save('comm_discover', discover);
        await OfflineCache.save('comm_muted', muted);
        await OfflineCache.save('comm_roles', roles);
        VMediaCache.prefetch([
          for (final c in mine) ...[
            c['avatar_url']?.toString(),
            c['banner_url']?.toString(),
          ],
          for (final c in discover.take(20)) ...[
            c['avatar_url']?.toString(),
            c['banner_url']?.toString(),
          ],
        ]);
      } catch (_) {}
    } catch (_) {}
  }

  void _onScroll() {
    if (_loadingMore || !_hasMore || _initialLoading) return;
    if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 500) {
      _loadMore();
    }
  }

  Future<void> _loadInitial({bool skipCache = false}) async {
    if (!skipCache) {
      final cached = await OfflineCache.loadList('home_posts');
      if (mounted && cached.isNotEmpty && _posts.isEmpty) {
        setState(() {
          _posts = cached;
          _initialLoading = false;
          _hasMore = cached.length >= 30;
        });
        _prefetchPostMedia(cached);
      }
    }

    if (mounted && _posts.isEmpty) {
      setState(() {
        _initialLoading = true;
        _error = null;
      });
    }

    try {
      final posts = await _fetchPage(0);
      final cachedBefore = await OfflineCache.loadList('home_posts');

      final pending = <Map<String, dynamic>>[];
      final seen = <String>{};
      for (final p in <Map<String, dynamic>>[...cachedBefore, ..._posts]) {
        if (p['_pending'] == true) {
          final id = p['id'].toString();
          if (seen.add(id)) pending.add(p);
        }
      }

      final pendingIds = {for (final p in pending) p['id'].toString()};
      final merged = <Map<String, dynamic>>[
        ...pending,
        ...posts.where((p) => !pendingIds.contains(p['id'].toString())),
      ];

      await OfflineCache.save('home_posts', merged);

      if (!mounted) return;
      setState(() {
        _posts = merged;
        _hasMore = posts.length >= 30;
        _initialLoading = false;
        _offline = false;
        _error = null;
      });

      _prefetchPostMedia(merged);

      if (!_prefetched) {
        _prefetched = true;
        unawaited(_prefetchAppData());
      }

      unawaited(VMediaOutbox.flush());
    } catch (e) {
      final saved = await OfflineCache.loadList('home_posts');
      if (!mounted) return;
      if (_posts.isNotEmpty || saved.isNotEmpty) {
        setState(() {
          if (_posts.isEmpty) _posts = saved;
          _offline = true;
          _initialLoading = false;
          _hasMore = false;
          _error = null;
        });
        _prefetchPostMedia(_posts);
      } else {
        setState(() {
          _initialLoading = false;
          _error = vIsNetworkError(e)
              ? "You're offline.\nConnect once to load your feed."
              : 'Could not load posts. Pull down to try again.';
        });
      }
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore) return;
    setState(() => _loadingMore = true);
    try {
      final realCount = _posts.where((p) => p['_pending'] != true).length;
      final more = await _fetchPage(realCount);
      if (!mounted) return;

      final existing = {for (final p in _posts) p['id'].toString()};
      final fresh = <Map<String, dynamic>>[
        for (final p in more)
          if (!existing.contains(p['id'].toString())) p
      ];

      final merged = <Map<String, dynamic>>[..._posts, ...fresh];
      await OfflineCache.save('home_posts', merged);

      if (!mounted) return;
      setState(() {
        _posts = merged;
        _hasMore = more.length >= 30;
        _loadingMore = false;
      });
      _prefetchPostMedia(fresh);
    } catch (_) {
      if (mounted) {
        setState(() {
          _loadingMore = false;
          _offline = true;
        });
      }
    }
  }

  Future<List<Map<String, dynamic>>> _fetchPage(int offset) async {
    List<Map<String, dynamic>> posts;
    try {
      dynamic raw;
      try {
        raw = await _sb.rpc(
          'get_v_feed_ranked',
          params: {'p_limit': 30, 'p_offset': offset, 'p_seed': _seed},
        );
      } catch (_) {
        try {
          raw = await _sb.rpc(
            'get_v_feed_ranked',
            params: {'p_limit': 30, 'p_offset': offset},
          );
        } catch (_) {
          raw = await _sb.rpc(
            'get_v_feed',
            params: {'p_limit': 30, 'p_offset': offset},
          );
        }
      }
      posts = [
        for (final r in (raw as List)) Map<String, dynamic>.from(r as Map),
      ];
    } catch (_) {
      final rows = await _sb
          .from('posts')
          .select(
            'id, author_id, community_id, body, image_urls, image_ratios, '
            'video_url, video_trim_start_ms, video_trim_end_ms, created_at, game_tags, '
            'post_type, poll_options, poll_ends_at, challenge_target_community_id, tournament_id, '
            'audio_url, audio_name, link, is_sponsored, sponsor_type, sponsor_official_id, sponsor_status, sponsor_note, allow_comments',
          )
          .order('created_at', ascending: false)
          .range(offset, offset + 29);
      posts = [
        for (final r in rows) Map<String, dynamic>.from(r as Map),
      ];
    }
    if (posts.isEmpty) return posts;

    final ids = [for (final p in posts) p['id'].toString()];

    try {
      final metaRows = await _sb
          .from('posts')
          .select(
            'id, community_id, post_type, poll_options, poll_ends_at, '
            'challenge_target_community_id, tournament_id, '
            'audio_url, audio_name, link, is_sponsored, sponsor_type, '
            'sponsor_official_id, sponsor_status, sponsor_note, image_ratios, allow_comments',
          )
          .inFilter('id', ids);
      final metaMap = {
        for (final m in metaRows) m['id'].toString(): m,
      };
      for (final p in posts) {
        final meta = metaMap[p['id'].toString()];
        if (meta == null) continue;
        p['community_id'] ??= meta['community_id'];
        p['post_type'] ??= meta['post_type'] ?? 'normal';
        p['poll_options'] ??= meta['poll_options'];
        p['poll_ends_at'] ??= meta['poll_ends_at'];
        p['challenge_target_community_id'] ??=
            meta['challenge_target_community_id'];
        p['tournament_id'] ??= meta['tournament_id'];
        p['audio_url'] ??= meta['audio_url'];
        p['audio_name'] ??= meta['audio_name'];
        p['link'] ??= meta['link'];
        p['is_sponsored'] ??= meta['is_sponsored'];
        p['sponsor_type'] ??= meta['sponsor_type'];
        p['sponsor_official_id'] ??= meta['sponsor_official_id'];
        p['sponsor_status'] ??= meta['sponsor_status'];
        p['sponsor_note'] ??= meta['sponsor_note'];
        p['image_ratios'] ??= meta['image_ratios'];
        p['allow_comments'] ??= meta['allow_comments'];
      }
    } catch (_) {}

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
              'account_type, paid_verified_until, message_privacy',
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
      Map<String, Map<String, dynamic>> commMap = {};
      try {
        final comms = await _sb
            .from('communities')
            .select('id, name, avatar_url, is_verified, is_private')
            .inFilter('id', commIds);
        commMap = {
          for (final c in comms)
            c['id'].toString(): Map<String, dynamic>.from(c as Map),
        };
      } catch (_) {}

      try {
        final ov = await _sb
            .from('community_overview')
            .select('id, member_count')
            .inFilter('id', commIds);
        for (final o in ov) {
          final id = o['id'].toString();
          if (commMap.containsKey(id)) {
            commMap[id]!['member_count'] = o['member_count'];
          } else {
            commMap[id] = {
              'id': id,
              'name': 'Community',
              'member_count': o['member_count'],
            };
          }
        }
      } catch (_) {}

      final me = _sb.auth.currentUser?.id;
      Set<String> memberSet = {};
      Set<String> pendingSet = {};
      if (me != null) {
        try {
          final mem = await _sb
              .from('community_members')
              .select('community_id')
              .eq('user_id', me)
              .eq('status', 'active')
              .inFilter('community_id', commIds);
          memberSet = {for (final r in mem) r['community_id'].toString()};
        } catch (_) {}
        try {
          final req = await _sb
              .from('community_join_requests')
              .select('community_id')
              .eq('user_id', me)
              .eq('status', 'pending')
              .inFilter('community_id', commIds);
          pendingSet = {for (final r in req) r['community_id'].toString()};
        } catch (_) {}
      }

      for (final post in posts) {
        final cid = post['community_id']?.toString();
        if (cid == null) continue;
        post['communities'] = commMap[cid];
        post['community_is_member'] = memberSet.contains(cid);
        post['community_request_pending'] = pendingSet.contains(cid);
      }
    }

    final pollIds = [
      for (final p in posts)
        if ((p['post_type'] ?? 'normal') == 'poll') p['id'].toString()
    ];
    if (pollIds.isNotEmpty) {
      try {
        final votes = await _sb
            .from('post_poll_votes')
            .select('post_id, user_id, option_id')
            .inFilter('post_id', pollIds);
        final countsByPost = <String, Map<String, int>>{};
        final myVotes = <String, String>{};
        final me = _sb.auth.currentUser?.id;
        for (final v in votes) {
          final pid = v['post_id'].toString();
          final oid = v['option_id'].toString();
          countsByPost.putIfAbsent(pid, () => {});
          countsByPost[pid]![oid] = (countsByPost[pid]![oid] ?? 0) + 1;
          if (me != null && v['user_id'].toString() == me) {
            myVotes[pid] = oid;
          }
        }
        for (final p in posts) {
          final pid = p['id'].toString();
          if (countsByPost.containsKey(pid)) {
            p['poll_counts'] = countsByPost[pid];
          }
          if (myVotes.containsKey(pid)) {
            p['my_poll_vote'] = myVotes[pid];
          }
        }
      } catch (_) {}
    }

    final challengeIds = [
      for (final p in posts)
        if ((p['post_type'] ?? 'normal') == 'challenge') p['id'].toString()
    ];
    if (challengeIds.isNotEmpty) {
      try {
        final rows = await _sb
            .from('community_challenges')
            .select('post_id, from_community_id, to_community_id, status')
            .inFilter('post_id', challengeIds);
        final map = {
          for (final r in rows) r['post_id'].toString(): r,
        };
        final toIds = {
          for (final r in rows) r['to_community_id'].toString()
        }.toList();
        Map<String, Map<String, dynamic>> toMap = {};
        if (toIds.isNotEmpty) {
          try {
            final cs = await _sb
                .from('communities')
                .select('id, name, avatar_url, is_verified')
                .inFilter('id', toIds);
            toMap = {
              for (final c in cs)
                c['id'].toString(): Map<String, dynamic>.from(c as Map),
            };
          } catch (_) {}
        }
        Set<String> adminTo = {};
        final me = _sb.auth.currentUser?.id;
        if (me != null && toIds.isNotEmpty) {
          try {
            final cm = await _sb
                .from('community_members')
                .select('community_id')
                .eq('user_id', me)
                .eq('status', 'active')
                .inFilter('community_id', toIds)
                .or('role.eq.owner,role.eq.admin');
            adminTo = {for (final r in cm) r['community_id'].toString()};
          } catch (_) {}
        }
        for (final p in posts) {
          final pid = p['id'].toString();
          final ch = map[pid];
          if (ch == null) continue;
          p['challenge_status'] = ch['status'] ?? 'pending';
          final toId = ch['to_community_id']?.toString();
          if (toId != null) {
            p['challenge_target_community'] = toMap[toId];
            p['can_respond_challenge'] = adminTo.contains(toId);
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

  Future<List<Map<String, dynamic>>> _fetchStatusesNetwork() async {
    final rows = await _sb
        .from('statuses')
        .select(
          'author_id, created_at, expires_at, '
          'profiles(username, display_name, avatar_url, is_verified, '
          'account_type, paid_verified_until)',
        )
        .gt('expires_at', DateTime.now().toUtc().toIso8601String())
        .order('created_at', ascending: false)
        .limit(30);
    final seen = <String>{};
    final out = <Map<String, dynamic>>[];
    for (final r in rows) {
      if (seen.add(r['author_id'].toString())) {
        out.add(Map<String, dynamic>.from(r));
      }
    }
    await OfflineCache.save('home_statuses', out);
    VMediaCache.prefetch([
      for (final s in out)
        if (s['profiles'] is Map)
          (s['profiles'] as Map)['avatar_url']?.toString()
    ]);
    return out;
  }

  Future<void> _refreshStatusesInBackground() async {
    try {
      final fresh = await _fetchStatusesNetwork();
      if (mounted) {
        setState(() => _statuses = Future.value(fresh));
      }
    } catch (_) {}
  }

  Future<List<Map<String, dynamic>>> _loadStatuses() async {
    final now = DateTime.now().toUtc();
    final saved = await OfflineCache.load('home_statuses');
    if (saved is List) {
      final cached = <Map<String, dynamic>>[];
      for (final s in saved) {
        if (s is! Map) continue;
        final exp = DateTime.tryParse('${s['expires_at'] ?? ''}')?.toUtc();
        if (exp != null && exp.isAfter(now)) {
          cached.add(Map<String, dynamic>.from(s));
        }
      }
      if (cached.isNotEmpty) {
        unawaited(_refreshStatusesInBackground());
        return cached;
      }
    }
    try {
      return await _fetchStatusesNetwork();
    } catch (_) {
      return [];
    }
  }

  Future<Map<String, dynamic>?> _fetchMeNetwork() async {
    final user = _sb.auth.currentUser;
    if (user == null) return null;
    final me = await _sb
        .from('profiles')
        .select('avatar_url, display_name, username')
        .eq('id', user.id)
        .maybeSingle();
    if (me != null) {
      await OfflineCache.save('home_me', me);
      VMediaCache.downloadAndCache(me['avatar_url']?.toString());
    }
    return me;
  }

  Future<void> _refreshMeInBackground() async {
    try {
      final fresh = await _fetchMeNetwork();
      if (mounted) {
        setState(() => _me = Future.value(fresh));
      }
    } catch (_) {}
  }

  Future<Map<String, dynamic>?> _loadMe() async {
    final saved = await OfflineCache.load('home_me');
    if (saved is Map) {
      unawaited(_refreshMeInBackground());
      return Map<String, dynamic>.from(saved);
    }
    try {
      return await _fetchMeNetwork();
    } catch (_) {
      return null;
    }
  }

  Future<void> _reload() async {
    HapticFeedback.lightImpact();
    if (mounted) {
      setState(() {
        _statuses = _loadStatuses();
        _me = _loadMe();
      });
    }
    await _loadInitial();
  }

  Future<void> _doRefresh() async {
    if (_refreshing) return;
    setState(() {
      _refreshing = true;
    });
    _shimmer.repeat();
    try {
      VImpressions.flush();
    } catch (_) {}
    await Future.delayed(const Duration(milliseconds: 350));
    _seed = math.Random().nextInt(1000000) + 1;
    if (mounted) {
      setState(() {
        _statuses = _loadStatuses();
        _me = _loadMe();
      });
    }
    await _loadInitial(skipCache: true);
    await Future.delayed(const Duration(milliseconds: 500));
    if (mounted) {
      _shimmer.stop();
      _shimmer.value = 0;
      setState(() {
        _refreshing = false;
        _pulling = false;
      });
    }
  }

  bool _onScrollNotification(ScrollNotification n) {
    if (n.depth != 0 || n.metrics.axis != Axis.vertical) return false;
    final over = n.metrics.pixels < 0 ? -n.metrics.pixels : 0.0;
    if (n is ScrollUpdateNotification) {
      if (n.dragDetails != null) {
        _armed = over >= 80;
        final pullingNow = over > 8;
        if (pullingNow != _pulling && mounted) {
          setState(() => _pulling = pullingNow);
        }
      } else if (_armed) {
        _armed = false;
        _doRefresh();
      }
    } else if (n is ScrollEndNotification) {
      _armed = false;
      if (_pulling && mounted) setState(() => _pulling = false);
    }
    return false;
  }

  Widget _flowingV() {
    final active = _pulling || _refreshing;
    if (!active) return const VMark(width: 28);

    return SizedBox(
      width: 30,
      height: 30,
      child: Center(
        child: AnimatedBuilder(
          animation: _shimmer,
          builder: (_, __) {
            final t = _shimmer.value;
            return ShaderMask(
              blendMode: BlendMode.srcIn,
              shaderCallback: (rect) => LinearGradient(
                begin: Alignment(-1.5 + t * 3, 0),
                end: Alignment(-0.5 + t * 3, 0),
                colors: const [
                  Color(0xFF7A7A7A),
                  Colors.white,
                  Color(0xFF7A7A7A),
                ],
                stops: const [0.25, 0.5, 0.75],
              ).createShader(rect),
              child: const VMark(width: 28),
            );
          },
        ),
      ),
    );
  }

  Future<void> _openSearch() async {
    HapticFeedback.selectionClick();
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const SearchScreen()),
    );
  }

  Future<void> _openLive() async {
    HapticFeedback.selectionClick();
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const LiveScreen()),
    );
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
                  onTap: _openSearch,
                  child: const Padding(
                    padding: EdgeInsets.all(6),
                    child: _BigCircleSearchIcon(size: 24, color: Colors.white),
                  ),
                ),
              ),
              _flowingV(),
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
                    size: 38,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _feedBody() {
    if (_initialLoading) {
      return const Column(
        children: [
          VSkeletonPost(),
          VSkeletonPost(),
          VSkeletonPost(),
        ],
      );
    }
    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.all(32),
        child: Center(
          child: Text(
            _error!,
            textAlign: TextAlign.center,
            style: const TextStyle(color: _grey, fontSize: 12.5, height: 1.4),
          ),
        ),
      );
    }
    if (_posts.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(32),
        child: Center(
          child: Text(
            _offline
                ? "You're offline.\nNo saved posts yet."
                : 'No posts yet. Tap + to make the first one.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: _grey),
          ),
        ),
      );
    }

    return Column(
      children: [
        if (_offline) const _OfflineNotice(),
        for (final p in _posts)
          ImpressionBox(
            key: ValueKey('imp_${p['id']}'),
            postId: p['id'].toString(),
            enabled: p['_pending'] != true &&
                !p['id'].toString().startsWith('local_'),
            child: PostCard(
              key: ValueKey(p['id']),
              post: p,
              mine: p['author_id'] == _sb.auth.currentUser?.id,
              onChanged: _reload,
            ),
          ),
        if (_loadingMore)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 18),
            child: SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white70,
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
          const SizedBox(height: 4),
          Container(height: 1, color: const Color(0x12FFFFFF)),
          Expanded(
            child: NotificationListener<ScrollNotification>(
              onNotification: _onScrollNotification,
              child: ListView(
                controller: _scroll,
                padding: EdgeInsets.zero,
                physics: const BouncingScrollPhysics(
                  parent: AlwaysScrollableScrollPhysics(),
                ),
                children: [
                  const SizedBox(height: 8),
                  FutureBuilder<Map<String, dynamic>?>(
                    future: _me,
                    builder: (context, snap) => StatusRow(
                      statuses: _statuses,
                      myAvatarUrl: snap.data?['avatar_url']?.toString(),
                      onChanged: _reload,
                    ),
                  ),
                  const SizedBox(height: 6),
                  _feedBody(),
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

class _LiveDot extends StatelessWidget {
  const _LiveDot();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 7,
      height: 7,
      decoration: const BoxDecoration(
        color: _liveRed,
        shape: BoxShape.circle,
      ),
    );
  }
}