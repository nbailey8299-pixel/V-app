import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../v_block.dart';
import '../v_links.dart';
import 'chat_screen.dart';
import 'home_widgets.dart';
import 'photo_viewer_screen.dart';
import 'profile_gate.dart';
import 'profile_parts.dart';
import 'profile_setup_screen.dart';
import 'settings_screen.dart';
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
  late final String _uid = widget.userId ?? _sb.auth.currentUser!.id;
  late final bool _mine = _uid == _sb.auth.currentUser?.id;
  late Future<Map<String, dynamic>?> _profile = _loadProfile();
  late Future<List<Map<String, dynamic>>> _posts = loadProfilePosts(_uid);
  late Future<bool> _hasStatus = loadHasStatus(_uid);
  late Future<List<Map<String, dynamic>>> _reposts = loadReposts(_uid);

  int _tab = 0;

  String get _me => _sb.auth.currentUser!.id;

  Map<String, dynamic>? _conn;
  bool _connBusy = false;
  bool _msgBusy = false;
  bool _blocked = false;

  @override
  void initState() {
    super.initState();
    _loadConn();
    vEnsureDeviceId();
    _loadBlock();
  }

  Future<void> _loadBlock() async {
    if (_mine) return;
    final b = await vIsBlocked(_uid);
    if (mounted) setState(() => _blocked = b);
  }

  Future<void> _loadConn() async {
    if (_mine) return;
    try {
      final row = await _sb
          .from('connections')
          .select('id, requester, addressee, status')
          .or('and(requester.eq.$_me,addressee.eq.$_uid),and(requester.eq.$_uid,addressee.eq.$_me)')
          .maybeSingle();
      if (mounted) setState(() => _conn = row);
    } catch (_) {}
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
    } catch (_) {
      _toast('Something went wrong. Try again.');
    } finally {
      _connBusy = false;
    }
  }

  Future<void> _message(Map<String, dynamic> p) async {
    if (_msgBusy || _blocked) return;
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
    } catch (_) {
      _toast('Could not open chat.');
    } finally {
      if (mounted) setState(() => _msgBusy = false);
    }
  }

  Future<Map<String, dynamic>?> _loadProfile() async {
    return await _sb
        .from('profiles')
        .select(
            'username, display_name, avatar_url, banner_url, bio, game_tags, is_verified, account_type, paid_verified_until, game_uid, game_uid_game, links')
        .eq('id', _uid)
        .maybeSingle();
  }

  Future<void> _reload() async {
    setState(() {
      _profile = _loadProfile();
      _posts = loadProfilePosts(_uid);
      _hasStatus = loadHasStatus(_uid);
      _reposts = loadReposts(_uid);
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

  Future<void> _menu() async {
    void soon(String what) => _toast('$what is coming soon');
    final items = _mine
        ? [
            _MenuItem('Edit profile', Icons.edit_outlined, _edit),
            _MenuItem(
              'Share profile',
              Icons.share_outlined,
              () => vShareLink(
                context,
                vProfileLink(_uid),
                subject: 'Check this V profile',
              ),
            ),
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
            if (_tab == 0)
              _body(_posts, 'No posts yet.')
            else
              _body(_reposts, 'No reposts yet.'),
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
    final bannerH = top + 140;
    final hasUid = uid.isNotEmpty && uidGame.isNotEmpty;

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(
        height: bannerH + ((!_mine && hasUid) ? 88 : 70),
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
              onPressed: _menu,
              icon: const Icon(Icons.more_horiz, color: Colors.white),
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
                onTap: () => _previewAvatar(avatar),
              ),
            ),
          ),
          if (hasUid || !_mine)
            Positioned(
              right: 16,
              top: bannerH + 4,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (hasUid)
                    PUidLine(
                        game: uidGame, uid: uid, onCopy: () => _copyUid(uid)),
                  if (hasUid && !_mine) const SizedBox(height: 8),
                  if (!_mine && !_blocked)
                    PMessageButton(
                      busy: _msgBusy,
                      onTap: () => _message(p),
                    ),
                  if (!_mine && _blocked)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 7),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1C1C1E),
                        borderRadius: BorderRadius.circular(20),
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
        padding: const EdgeInsets.fromLTRB(19, 0, 19, 0),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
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
              const SizedBox(width: 6),
              badge,
            ],
          ]),
          if (username.isNotEmpty)
            Text('@$username',
                style: const TextStyle(color: _grey, fontSize: 14)),
          if (tags.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Wrap(spacing: 6, runSpacing: 6, children: [
                for (final t in tags) PChip(t),
              ]),
            ),
          if (bio.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(bio,
                  style: const TextStyle(
                      color: Colors.white, fontSize: 14, height: 1.35)),
            ),
          if (links.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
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

  Widget _tabs() {
    Widget tab(int i, String label) => Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() => _tab = i),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 12),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: _tab == i ? Colors.white : const Color(0xFF2A2A2A),
                    width: 1.5,
                  ),
                ),
              ),
              child: Text(label,
                  style: TextStyle(
                      color: _tab == i ? Colors.white : _grey,
                      fontSize: 15,
                      fontWeight: FontWeight.w600)),
            ),
          ),
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(19, 10, 19, 18),
      child: Row(children: [
        tab(0, 'Posts'),
        tab(1, 'Reposts'),
      ]),
    );
  }

  Widget _body(Future<List<Map<String, dynamic>>> list, String empty) {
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
          return const Padding(
            padding: EdgeInsets.all(40),
            child: Center(
              child: CircularProgressIndicator(
                  strokeWidth: 2, color: Colors.white),
            ),
          );
        }
        if (snap.hasError) {
          return Padding(
            padding: const EdgeInsets.all(32),
            child: Center(
              child: Text(
                  'Could not load posts. Pull down to try again.\n\n${snap.error}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: _grey, fontSize: 12)),
            ),
          );
        }
        final posts = snap.data ?? [];
        if (posts.isEmpty) {
          return Padding(
            padding: const EdgeInsets.all(40),
            child: Center(
              child: Text(empty, style: const TextStyle(color: _grey)),
            ),
          );
        }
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
            ),
        ]);
      },
    );
  }
}