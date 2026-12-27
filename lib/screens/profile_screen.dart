import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../offline_cache.dart';
import '../v_block.dart';
import '../v_links.dart';
import '../v_media_fast.dart';
import '../v_verification.dart';
import 'chat_screen.dart';
import 'home_widgets.dart';
import 'photo_viewer_screen.dart';
import 'profile_gate.dart';
import 'profile_parts.dart';
import 'profile_setup_screen.dart';
import 'settings_screen.dart';
import 'status_viewer_screen.dart';
import 'v_premium_screen.dart';
import 'verified_badge.dart';

const _grey = Color(0xFF8A8A8A);
const _dark = Color(0xFF111111);

class _MenuItem {
  _MenuItem(this.label, this.icon, this.onTap);
  final String label;
  final IconData icon;
  final VoidCallback onTap;
}

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key, this.userId});

  final String? userId;

  @override
  Widget build(BuildContext context) => ProfileGate(
        userId: userId,
        normal: (_) => NormalProfileScreen(userId: userId),
      );
}

class NormalProfileScreen extends StatefulWidget {
  const NormalProfileScreen({super.key, this.userId});

  final String? userId;

  @override
  State<NormalProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<NormalProfileScreen> {
  final _sb = Supabase.instance.client;
  late final String _uid =
      widget.userId ?? _sb.auth.currentUser?.id ?? 'unknown';
  late final bool _mine = _uid == _sb.auth.currentUser?.id;
  late Future<Map<String, dynamic>?> _profile = _loadProfileWithCache();
  late Future<List<Map<String, dynamic>>> _posts = _loadPostsWithCache();
  late Future<bool> _hasStatus = _loadHasStatusWithCache();

  bool _profileOffline = false;
  bool _postsOffline = false;

  String get _me => _sb.auth.currentUser?.id ?? '';

  Map<String, dynamic>? _conn;
  bool _connBusy = false;
  bool _msgBusy = false;
  bool _blocked = false;

  @override
  void initState() {
    super.initState();
    unawaited(VMediaCache.warm());
    _loadConn();
    vEnsureDeviceId();
    _loadBlock();
  }

  Future<void> _loadBlock() async {
    if (_mine) return;
    final key = 'profile_blocked_$_uid';
    try {
      final b = await vIsBlocked(_uid);
      await OfflineCache.save(key, b);
      if (mounted) setState(() => _blocked = b);
    } catch (_) {
      final cached = await OfflineCache.load(key);
      if (cached is bool && mounted) setState(() => _blocked = cached);
    }
  }

  Future<void> _loadConn() async {
    if (_mine) return;
    final key = 'profile_conn_$_uid';
    try {
      final row = await _sb
          .from('connections')
          .select('id, requester, addressee, status')
          .or('and(requester.eq.$_me,addressee.eq.$_uid),and(requester.eq.$_uid,addressee.eq.$_me)')
          .maybeSingle();
      if (row != null) {
        await OfflineCache.save(key, row);
      } else {
        await OfflineCache.save(key, <String, dynamic>{});
      }
      if (mounted) setState(() => _conn = row);
    } catch (_) {
      final cached = await OfflineCache.load(key);
      if (cached is Map && cached.isNotEmpty && mounted) {
        setState(() => _conn = Map<String, dynamic>.from(cached));
      }
    }
  }

  String get _connLabel {
    final c = _conn;
    if (c == null) return 'Connect';
    if (c['status'] == 'accepted') return 'Remove connection';
    if (c['addressee'] == _me) return 'Accept request';
    return 'Cancel request';
  }

  IconData get _connIcon {
    final c = _conn;
    if (c == null) return Icons.person_add_alt_1_outlined;
    if (c['status'] == 'accepted') return Icons.person_remove_outlined;
    if (c['addressee'] == _me) return Icons.check_circle_outline;
    return Icons.close;
  }

  Future<void> _connTap() async {
    if (_connBusy || _blocked) return;
    _connBusy = true;
    try {
      final c = _conn;
      if (c == null) {
        await _sb
            .from('connections')
            .insert({'requester': _me, 'addressee': _uid});
        _toast('Request sent');
      } else if (c['status'] == 'pending' && c['addressee'] == _me) {
        await _sb
            .from('connections')
            .update({'status': 'accepted'}).eq('id', c['id']);
        _toast('Connected');
      } else if (c['status'] == 'pending') {
        await _sb.from('connections').delete().eq('id', c['id']);
        _toast('Request cancelled');
      } else {
        final ok = await showDialog<bool>(
          context: context,
          builder: (d) => AlertDialog(
            backgroundColor: const Color(0xFF111111),
            title: const Text('Remove connection?',
                style: TextStyle(color: Colors.white, fontSize: 18)),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(d).pop(false),
                child: const Text('Cancel',
                    style: TextStyle(color: Colors.white)),
              ),
              TextButton(
                onPressed: () => Navigator.of(d).pop(true),
                child: const Text('Remove',
                    style: TextStyle(color: Colors.white)),
              ),
            ],
          ),
        );
        if (ok != true) return;
        await _sb.from('connections').delete().eq('id', c['id']);
        _toast('Connection removed');
      }
      await _loadConn();
    } on PostgrestException catch (e) {
      _toast(e.message);
    } catch (e) {
      _toast(vIsNetworkError(e)
          ? 'No connection. Try again when online.'
          : 'Something went wrong. Try again.');
    } finally {
      _connBusy = false;
    }
  }

  bool _canMessage(Map<String, dynamic> p) {
    if (_mine || _blocked) return false;
    final privacy = (p['message_privacy'] ?? 'public').toString();
    if (privacy == 'private') return false;
    if (privacy == 'connected') {
      return _conn != null && _conn!['status'] == 'accepted';
    }
    return true;
  }

  Future<void> _message(Map<String, dynamic> p) async {
    if (_msgBusy || _blocked) return;
    if (!_canMessage(p)) {
      final privacy = (p['message_privacy'] ?? 'public').toString();
      _toast(privacy == 'connected'
          ? 'Only connections can message this user.'
          : 'This user has messages turned off.');
      return;
    }
    setState(() => _msgBusy = true);
    try {
      final cid = await _sb.rpc('start_chat', params: {'other': _uid});
      if (!mounted) return;
      final name = visibleText(p['display_name']).isNotEmpty
          ? visibleText(p['display_name'])
          : (p['username']?.toString() ?? 'V user');
      await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => ChatScreen(
          conversationId: cid.toString(),
          otherId: _uid,
          name: name,
          avatarUrl: p['avatar_url']?.toString(),
        ),
      ));
    } catch (e) {
      _toast(vIsNetworkError(e)
          ? 'No connection. Try again when online.'
          : 'Could not open chat.');
    } finally {
      if (mounted) setState(() => _msgBusy = false);
    }
  }

  Future<Map<String, dynamic>?> _fetchProfileNetwork() {
    return _sb
        .from('profiles')
        .select(
            'username, display_name, avatar_url, banner_url, bio, game_tags, is_verified, account_type, paid_verified_until, game_uid, game_uid_game, links, message_privacy')
        .eq('id', _uid)
        .maybeSingle();
  }

  Future<void> _refreshProfileInBackground() async {
    try {
      final fresh = await _fetchProfileNetwork();
      if (fresh == null) return;
      _profileOffline = false;
      await OfflineCache.save('profile_$_uid', fresh);
      VMediaCache.prefetch([
        fresh['avatar_url']?.toString(),
        fresh['banner_url']?.toString(),
      ]);
      if (mounted) setState(() => _profile = Future.value(fresh));
    } catch (e) {
      if (vIsNetworkError(e)) _profileOffline = true;
    }
  }

  Future<Map<String, dynamic>?> _loadProfileWithCache() async {
    final key = 'profile_$_uid';
    final cached = await OfflineCache.load(key);
    if (cached is Map) {
      unawaited(_refreshProfileInBackground());
      return Map<String, dynamic>.from(cached);
    }
    try {
      final fresh = await _fetchProfileNetwork();
      if (fresh != null) {
        await OfflineCache.save(key, fresh);
        VMediaCache.prefetch([
          fresh['avatar_url']?.toString(),
          fresh['banner_url']?.toString(),
        ]);
      }
      _profileOffline = false;
      return fresh;
    } catch (e) {
      if (vIsNetworkError(e)) {
        _profileOffline = true;
        if (_mine) {
          final homeMe = await OfflineCache.load('home_me');
          if (homeMe is Map) {
            return {
              'username': homeMe['username'],
              'display_name': homeMe['display_name'],
              'avatar_url': homeMe['avatar_url'],
            };
          }
        }
        return null;
      }
      rethrow;
    }
  }

  Future<void> _refreshPostsInBackground() async {
    try {
      final fresh = await loadProfilePosts(_uid);
      _postsOffline = false;
      await OfflineCache.save('profile_posts_$_uid', fresh);
      if (mounted) setState(() => _posts = Future.value(fresh));
    } catch (e) {
      if (vIsNetworkError(e)) _postsOffline = true;
    }
  }

  Future<List<Map<String, dynamic>>> _loadPostsWithCache() async {
    final key = 'profile_posts_$_uid';
    final cached = await OfflineCache.loadList(key);
    if (cached.isNotEmpty) {
      unawaited(_refreshPostsInBackground());
      return cached;
    }
    try {
      final fresh = await loadProfilePosts(_uid);
      await OfflineCache.save(key, fresh);
      _postsOffline = false;
      return fresh;
    } catch (e) {
      if (vIsNetworkError(e)) {
        _postsOffline = true;
        return [];
      }
      rethrow;
    }
  }

  Future<void> _refreshStatusInBackground() async {
    try {
      final fresh = await loadHasStatus(_uid);
      await OfflineCache.save('profile_status_$_uid', fresh);
      if (mounted) setState(() => _hasStatus = Future.value(fresh));
    } catch (_) {}
  }

  Future<bool> _loadHasStatusWithCache() async {
    final key = 'profile_status_$_uid';
    final cached = await OfflineCache.load(key);
    if (cached is bool) {
      unawaited(_refreshStatusInBackground());
      return cached;
    }
    try {
      final fresh = await loadHasStatus(_uid);
      await OfflineCache.save(key, fresh);
      return fresh;
    } catch (_) {
      return false;
    }
  }

  Future<void> _reload() async {
    setState(() {
      _profile = _loadProfileWithCache();
      _posts = _loadPostsWithCache();
      _hasStatus = _loadHasStatusWithCache();
    });
    _loadConn();
    _loadBlock();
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

  Future<void> _openPremium() async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const VPremiumScreen()),
    );
    if (mounted) await _reload();
  }

  Future<void> _openVerification(Map<String, dynamic>? p) async {
    final active = isProfileVerifiedActive(p);
    if (!active) {
      await VVerification.showPaidVerificationSheet(context);
      if (mounted) _reload();
      return;
    }

    final untilRaw = p?['paid_verified_until']?.toString();
    final until = untilRaw != null && untilRaw.isNotEmpty
        ? DateTime.tryParse(untilRaw)?.toLocal()
        : null;
    final permanent = until == null;

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF0F121B),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.verified_rounded, color: Color(0xFF4F8FE8), size: 22),
                  SizedBox(width: 8),
                  Text(
                    'Verified active',
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w700),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                permanent
                    ? 'Your verification is active permanently.'
                    : 'Expires: ${until!.year}-${until.month.toString().padLeft(2, '0')}-${until.day.toString().padLeft(2, '0')} ${until.hour.toString().padLeft(2, '0')}:${until.minute.toString().padLeft(2, '0')}',
                style: const TextStyle(color: Color(0xFF8A8A8A), fontSize: 13),
              ),
              const SizedBox(height: 12),
              const Text(
                'Active benefits:\n• Blue badge\n• Video posting\n• Top comment priority & search placement\n• Higher trust for trades\n• No ads\n• Small video promo boost\n• V Premium & Rage Block discount',
                style: TextStyle(color: Colors.white70, fontSize: 12.5, height: 1.4),
              ),
              const SizedBox(height: 16),
              if (!permanent)
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () async {
                      Navigator.pop(sheet);
                      await VVerification.showPaidVerificationSheet(context);
                      if (mounted) _reload();
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF6D5DF6),
                      foregroundColor: Colors.white,
                      minimumSize: const Size(double.infinity, 46),
                    ),
                    child: const Text('Renew verification'),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _menu(BuildContext context, Map<String, dynamic>? profile) async {
    void soon(String what) => _toast('$what is coming soon');
    final items = _mine
        ? [
            _MenuItem('Edit profile', Icons.edit_outlined, _edit),
            _MenuItem(
                'Subscription',
                Icons.workspace_premium_outlined,
                _openPremium),
            _MenuItem(
              'Share profile',
              Icons.share_outlined,
              () => vShareLink(
                context,
                vProfileLink(_uid),
                subject: 'Check this V profile',
              ),
            ),
            _MenuItem('Settings', Icons.settings_outlined, _openSettings),
            _MenuItem('Verification', Icons.verified_outlined,
                () => _openVerification(profile)),
          ]
        : [
            _MenuItem(_connLabel, _connIcon, _connTap),
            _MenuItem(
              _blocked ? 'Unblock' : 'Block',
              _blocked ? Icons.lock_open_rounded : Icons.block,
              () async {
                await vToggleBlock(context, _uid, onChanged: () {
                  _loadBlock();
                  _loadConn();
                });
              },
            ),
            _MenuItem('Report', Icons.flag_outlined, () => soon('Report')),
            _MenuItem(
              'Share profile',
              Icons.share_outlined,
              () => vShareLink(
                context,
                vProfileLink(_uid),
                subject: 'Check this V profile',
              ),
            ),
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
                                Icon(items[i].icon,
                                    color: Colors.white, size: 20),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    items[i].label,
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
      items[selected].onTap();
    }
  }

  Future<void> _onAvatarTap(String avatarUrl, Map<String, dynamic> p) async {
    final live = await _hasStatus;
    if (!mounted) return;

    if (live && avatarUrl.isNotEmpty) {
      final pick = await showModalBottomSheet<String>(
        context: context,
        backgroundColor: const Color(0xFF111111),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        builder: (sheet) => SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const SizedBox(height: 8),
            ListTile(
              leading:
                  const Icon(Icons.circle, color: Color(0xFF4F8FE8), size: 18),
              title: const Text('View status',
                  style: TextStyle(color: Colors.white, fontSize: 16)),
              onTap: () => Navigator.of(sheet).pop('status'),
            ),
            ListTile(
              leading: const Icon(Icons.person_outline,
                  color: Colors.white, size: 20),
              title: const Text('View profile picture',
                  style: TextStyle(color: Colors.white, fontSize: 16)),
              onTap: () => Navigator.of(sheet).pop('photo'),
            ),
            const SizedBox(height: 8),
          ]),
        ),
      );
      if (!mounted || pick == null) return;
      if (pick == 'status') {
        final name = visibleText(p['display_name']).isNotEmpty
            ? visibleText(p['display_name'])
            : (p['username']?.toString() ?? 'V user');
        await Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => StatusViewerScreen(
            authorId: _uid,
            name: name,
            avatarUrl: avatarUrl,
            mine: _mine,
          ),
        ));
        if (_mine) _reload();
      } else {
        await _previewAvatar(avatarUrl);
      }
      return;
    }
    await _previewAvatar(avatarUrl);
  }

  Future<void> _previewAvatar(String url) async {
    if (url.isEmpty) return;
    final local = VMediaCache.localPath(url);
    unawaited(VMediaCache.downloadAndCache(url));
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
              child: local != null && File(local).existsSync()
                  ? Image.file(File(local), fit: BoxFit.cover)
                  : VMediaImage(
                      url,
                      width: 230,
                      height: 230,
                      fit: BoxFit.cover,
                      backgroundColor: _dark,
                      errorIcon: Icons.person,
                    ),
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

  Future<void> _openLink(String url) async {
    final u = linkUri(url);
    var ok = false;
    try {
      if (u != null) {
        ok = await launchUrl(u, mode: LaunchMode.externalApplication);
      }
    } catch (_) {}
    if (!ok && mounted) _toast('Could not open link');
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
                  return const _ProfileHeaderSkeleton();
                }
                if (snap.hasError) {
                  return _offlineHeader(context);
                }
                if (snap.data == null) {
                  if (_profileOffline) return _offlineHeader(context);
                  return _notFound(context);
                }
                return _header(context, snap.data!);
              },
            ),
            _singlePostsTab(),
            const SizedBox(height: 14),
            _body(_posts),
            const SizedBox(height: 30),
          ],
        ),
      ),
    );
  }

  Widget _offlineHeader(BuildContext context) {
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
            child: Text(
              "You're offline.\nConnect once to load this profile.",
              textAlign: TextAlign.center,
              style: TextStyle(color: _grey, height: 1.4),
            ),
          ),
        ),
      ]),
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
    final username = (p['username'] ?? '').toString();
    final shown = visibleText(p['display_name']);
    final name = shown.isNotEmpty
        ? shown
        : (username.isNotEmpty ? username : 'V user');
    final bio = visibleText(p['bio']);
    final badge = verifiedBadgeFor(p, size: 18);
    final banner = (p['banner_url'] ?? '').toString();
    final avatar = (p['avatar_url'] ?? '').toString();
    final uid = (p['game_uid'] ?? '').toString();
    final uidGame = (p['game_uid_game'] ?? '').toString();
    final tags = [
      for (final t in (p['game_tags'] as List? ?? const [])) t.toString(),
    ];
    final links = [
      for (final l in (p['links'] as List? ?? const [])) l.toString(),
    ].where((l) => linkUri(l) != null).take(3).toList();
    final top = MediaQuery.of(context).padding.top;
    final bannerH = top + 132;
    final hasUid = uid.isNotEmpty && uidGame.isNotEmpty;
    final showMessage = _canMessage(p);
    final localBanner = VMediaCache.localPath(banner);
    if (banner.startsWith('http') && localBanner == null) {
      unawaited(VMediaCache.downloadAndCache(banner));
    }
    if (avatar.startsWith('http')) {
      unawaited(VMediaCache.downloadAndCache(avatar));
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(
        height: bannerH + 94,
        width: double.infinity,
        child: Stack(children: [
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: bannerH,
            child: Stack(fit: StackFit.expand, children: [
              if (banner.isEmpty)
                const ColoredBox(color: _dark)
              else if (localBanner != null && File(localBanner).existsSync())
                Image.file(
                  File(localBanner),
                  fit: BoxFit.cover,
                  errorBuilder: (c, e, s) => const ColoredBox(color: _dark),
                )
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
                      Color(0x55000000),
                      Color(0x00000000),
                      Color(0xFF000000),
                    ],
                    stops: [0.0, 0.52, 1.0],
                  ),
                ),
              ),
            ]),
          ),
          Positioned(
            top: top + 4,
            left: 4,
            child: IconButton(
              onPressed: () => Navigator.of(context).maybePop(),
              icon: const Icon(Icons.arrow_back, color: Colors.white),
            ),
          ),
          Positioned(
            top: top + 4,
            right: 4,
            child: IconButton(
              onPressed: () => _menu(context, p),
              icon: const Icon(Icons.more_vert, color: Colors.white),
            ),
          ),
          Positioned(
            left: 19,
            top: bannerH - 49,
            child: FutureBuilder<bool>(
              future: _hasStatus,
              builder: (context, snap) => PAvatar(
                url: avatar,
                live: snap.data == true,
                onTap: () => _onAvatarTap(avatar, p),
              ),
            ),
          ),
          Positioned(
            left: 19,
            right: (!_mine || hasUid) ? 150 : 19,
            top: bannerH + 50,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Flexible(
                    child: Text(name,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.w700)),
                  ),
                  if (badge != null) ...[
                    const SizedBox(width: 3),
                    badge,
                  ],
                ]),
                if (username.isNotEmpty)
                  Text('@$username',
                      style: const TextStyle(color: _grey, fontSize: 14)),
              ],
            ),
          ),
          if (hasUid || (!_mine && !_blocked))
            Positioned(
              right: 16,
              top: bannerH + 10,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (hasUid)
                    PUidLine(
                        game: uidGame, uid: uid, onCopy: () => _copyUid(uid)),
                  if (hasUid && !_mine) const SizedBox(height: 8),
                  if (showMessage)
                    PMessageButton(
                      busy: _msgBusy,
                      onTap: () => _message(p),
                    ),
                  if (!_mine && _blocked)
                    Container(
                      height: 36,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: const Color(0xFF1C1C1E),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: const Color(0xFF333333)),
                      ),
                      child: const Text(
                        'Blocked',
                        style: TextStyle(color: _grey, fontSize: 13),
                      ),
                    ),
                ],
              ),
            ),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(19, 16, 19, 0),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (tags.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Wrap(spacing: 6, runSpacing: 6, children: [
                for (final t in tags) PChip(t),
              ]),
            ),
          if (bio.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(bio,
                  style: const TextStyle(
                      color: Colors.white, fontSize: 14, height: 1.35)),
            ),
          if (links.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Row(children: [
                for (final l in links)
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _openLink(l),
                    child: Padding(
                      padding: const EdgeInsets.only(
                          right: 20, top: 6, bottom: 6),
                      child: linkIcon(l),
                    ),
                  ),
              ]),
            ),
        ]),
      ),
    ]);
  }

  Widget _singlePostsTab() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(19, 18, 19, 0),
      child: Column(
        children: [
          const Text(
            'Posts',
            style: TextStyle(
              color: Colors.white,
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 9),
          Container(
            width: 44,
            height: 2,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 2),
          Container(height: 1, color: const Color(0xFF222222)),
        ],
      ),
    );
  }

  Widget _body(Future<List<Map<String, dynamic>>> list) {
    if (_blocked) {
      return const Padding(
        padding: EdgeInsets.all(40),
        child: Center(
          child: Text(
            'You blocked this user.',
            style: TextStyle(color: _grey),
          ),
        ),
      );
    }
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: list,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Column(children: [
            _PostSkeleton(),
            _PostSkeleton(),
          ]);
        }
        if (snap.hasError) {
          return const Padding(
            padding: EdgeInsets.all(32),
            child: Center(
              child: Text(
                'Could not load posts. Pull down to try again.',
                textAlign: TextAlign.center,
                style: TextStyle(color: _grey, fontSize: 12.5, height: 1.4),
              ),
            ),
          );
        }
        final posts = snap.data ?? [];
        if (posts.isEmpty) {
          return Padding(
            padding: const EdgeInsets.all(44),
            child: Center(
              child: Text(
                _postsOffline
                    ? "You're offline.\nNo saved posts yet."
                    : 'No posts yet.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: _grey, height: 1.4),
              ),
            ),
          );
        }
        VMediaCache.prefetch([
          for (final p in posts.take(15))
            for (final u in (p['image_urls'] as List? ?? const []))
              u?.toString(),
        ]);
        return Column(children: [
          for (final p in posts)
            if ((p['image_urls'] as List? ?? const []).isNotEmpty)
              ProfilePhotoPost(
                key: ValueKey(p['id']),
                post: p,
                mine: p['author_id'] == _me,
                onChanged: _reload,
              )
            else
              PostCard(
                key: ValueKey(p['id']),
                post: p,
                mine: p['author_id'] == _me,
                onChanged: _reload,
                hideHeader: true,
              ),
        ]);
      },
    );
  }
}

class _ProfileHeaderSkeleton extends StatefulWidget {
  const _ProfileHeaderSkeleton();

  @override
  State<_ProfileHeaderSkeleton> createState() => _ProfileHeaderSkeletonState();
}

class _ProfileHeaderSkeletonState extends State<_ProfileHeaderSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Widget _box(double w, double h, {double r = 6}) {
    return AnimatedBuilder(
      animation: _c,
      builder: (_, __) => Container(
        width: w,
        height: h,
        decoration: BoxDecoration(
          color: Color.lerp(
              const Color(0xFF121212), const Color(0xFF1F1F1F), _c.value),
          borderRadius: BorderRadius.circular(r),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    final h = top + 132;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Stack(
          clipBehavior: Clip.none,
          children: [
            _box(double.infinity, h, r: 0),
            Positioned(
              left: 19,
              top: h - 49,
              child: _box(90, 90, r: 45),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 19),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _box(140, 18),
              const SizedBox(height: 8),
              _box(90, 13),
              const SizedBox(height: 14),
              Row(children: [
                _box(66, 28, r: 16),
                const SizedBox(width: 8),
                _box(110, 28, r: 16)
              ]),
              const SizedBox(height: 12),
              _box(200, 12),
            ],
          ),
        ),
      ],
    );
  }
}

class _PostSkeleton extends StatefulWidget {
  const _PostSkeleton();

  @override
  State<_PostSkeleton> createState() => _PostSkeletonState();
}

class _PostSkeletonState extends State<_PostSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Widget _box(double w, double h, {double r = 6}) {
    return AnimatedBuilder(
      animation: _c,
      builder: (_, __) => Container(
        width: w,
        height: h,
        decoration: BoxDecoration(
          color: Color.lerp(
              const Color(0xFF121212), const Color(0xFF1E1E1E), _c.value),
          borderRadius: BorderRadius.circular(r),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            _box(38, 38, r: 19),
            const SizedBox(width: 10),
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _box(100, 11),
              const SizedBox(height: 5),
              _box(60, 9),
            ]),
          ]),
          const SizedBox(height: 12),
          _box(double.infinity, 220, r: 8),
        ],
      ),
    );
  }
}