// home_widgets.dart
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:just_audio/just_audio.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../offline_cache.dart';
import '../v_links.dart';
import '../v_media_fast.dart';
import '../widgets/v_rich_text.dart';
import 'community_match_room_screen.dart';
import 'community_screen.dart';
import 'community_widgets.dart' show CommunityAvatar, fmtCount;
import 'create_status_screen.dart';
import 'post_engagement.dart';
import 'profile_screen.dart';
import 'status_viewer_screen.dart';
import 'tournament_screen.dart';
import 'verified_badge.dart';
import 'video_post_player.dart';

const _grey = Color(0xFF8A8A8A);
const _dark = Color(0xFF111111);
const _soft = Color(0xFFD5DAE3);
const _lineSoft = Color(0xFF262A33);
const _ringBlue = Color(0xFF4F8FE8);
const _ringViolet = Color(0xFF8E6BE8);
const _vBlue = Color(0xFF4DA3FF);

void vToast(BuildContext context, String msg) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.info_outline_rounded,
              color: Colors.white70, size: 16),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              msg,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
      behavior: SnackBarBehavior.floating,
      backgroundColor: const Color(0xFF1A1A1A),
      elevation: 8,
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFF2A2A2A)),
      ),
      duration: const Duration(seconds: 2),
    ));
}

class VAvatar extends StatelessWidget {
  const VAvatar({super.key, required this.url, required this.size});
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
            ? VMediaImage(
                url!,
                width: size,
                height: size,
                fit: BoxFit.cover,
                backgroundColor: const Color(0xFF1C1C1C),
                errorIcon: Icons.person,
              )
            : Icon(Icons.person, color: _grey, size: size * 0.55),
      ),
    );
  }
}

class _StatusRing extends StatelessWidget {
  const _StatusRing({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [_ringBlue, _ringViolet],
        ),
        boxShadow: [BoxShadow(color: Color(0x334F8FE8), blurRadius: 9)],
      ),
      child: Container(
        padding: const EdgeInsets.all(3),
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.black,
        ),
        child: child,
      ),
    );
  }
}

class StatusRow extends StatelessWidget {
  const StatusRow({
    super.key,
    required this.statuses,
    this.myAvatarUrl,
    this.onChanged,
  });

  final Future<List<Map<String, dynamic>>> statuses;
  final String? myAvatarUrl;
  final VoidCallback? onChanged;

  String get _me => Supabase.instance.client.auth.currentUser?.id ?? '';

  Widget _item(
    Widget circle,
    String label,
    VoidCallback onTap, {
    double labelSize = 11,
    Widget? badge,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.only(right: 14),
        child: SizedBox(
          width: 78,
          child: Column(
            children: [
              circle,
              const SizedBox(height: 5),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: Colors.white, fontSize: labelSize),
                    ),
                  ),
                  if (badge != null) ...[
                    const SizedBox(width: 2),
                    badge,
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> create(BuildContext context) async {
    final posted = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const CreateStatusScreen()),
    );
    if (posted == true) onChanged?.call();
  }

  Future<void> view(
    BuildContext context, {
    required String authorId,
    required String name,
    required String? avatar,
    required bool mine,
  }) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => StatusViewerScreen(
          authorId: authorId,
          name: name,
          avatarUrl: avatar,
          mine: mine,
        ),
      ),
    );
    if (mine) onChanged?.call();
  }

  Widget _own(BuildContext context, bool live) {
    void open() => view(context,
        authorId: _me, name: 'Your Status', avatar: myAvatarUrl, mine: true);

    return _item(
      SizedBox(
        width: 74,
        height: 74,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            GestureDetector(
              onTap: live ? open : () => create(context),
              child: live
                  ? _StatusRing(child: VAvatar(url: myAvatarUrl, size: 64))
                  : SizedBox(
                      width: 74,
                      height: 74,
                      child: Center(
                        child: VAvatar(url: myAvatarUrl, size: 68),
                      ),
                    ),
            ),
            Positioned(
              right: -2,
              bottom: -2,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => create(context),
                child: Container(
                  width: 23,
                  height: 23,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.black, width: 2),
                  ),
                  child: const Icon(Icons.add, size: 15, color: Colors.black),
                ),
              ),
            ),
          ],
        ),
      ),
      'Your Status',
      live ? open : () => create(context),
      labelSize: 10.5,
    );
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 104,
      child: FutureBuilder<List<Map<String, dynamic>>>(
        future: statuses,
        builder: (context, snap) {
          final all = snap.data ?? [];
          final live = all.any((s) => s['author_id'].toString() == _me);
          final others =
              all.where((s) => s['author_id'].toString() != _me).toList();

          return ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.only(left: 16, top: 2),
            children: [
              _own(context, live),
              for (final s in others) _other(context, s),
            ],
          );
        },
      ),
    );
  }

  Widget _other(BuildContext context, Map<String, dynamic> s) {
    final p = s['profiles'] as Map?;
    final name =
        (p?['display_name'] ?? p?['username'] ?? 'V user').toString();
    final avatar = p?['avatar_url']?.toString();

    return _item(
      _StatusRing(child: VAvatar(url: avatar, size: 68)),
      name,
      () => view(context,
          authorId: s['author_id'].toString(),
          name: name,
          avatar: avatar,
          mine: false),
      badge: verifiedBadgeFor(p, size: 10),
    );
  }
}

String _timeAgo(String iso) {
  final t = DateTime.tryParse(iso)?.toLocal();
  if (t == null) return '';
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 1) return 'now';
  if (d.inMinutes < 60) return '${d.inMinutes}m ago';
  if (d.inHours < 24) return '${d.inHours}h ago';
  return '${d.inDays}d ago';
}

class _FadeDivider extends StatelessWidget {
  const _FadeDivider();
  @override
  Widget build(BuildContext context) {
    return Container(
      height: 1,
      margin: const EdgeInsets.only(top: 6),
      color: const Color(0x33FFFFFF),
    );
  }
}

class PostAudioPlayer extends StatefulWidget {
  const PostAudioPlayer({
    super.key,
    required this.url,
    required this.name,
  });

  final String url;
  final String name;

  static final Set<_PostAudioPlayerState> _instances = {};
  static _PostAudioPlayerState? _active;

  static void pauseAll() {
    for (final s in List<_PostAudioPlayerState>.from(_instances)) {
      s._pause();
    }
  }

  @override
  State<PostAudioPlayer> createState() => _PostAudioPlayerState();
}

class _PostAudioPlayerState extends State<PostAudioPlayer>
    with WidgetsBindingObserver {
  final _player = AudioPlayer();
  Timer? _visTimer;
  StreamSubscription<PlayerState>? _stateSub;
  StreamSubscription<Duration>? _posSub;

  bool _ready = false;
  bool _playing = false;
  bool _userPaused = false;
  bool _visible = false;
  bool _initializing = false;
  bool _completed = false;
  int _attempts = 0;
  Duration _pos = Duration.zero;
  Duration _dur = Duration.zero;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    PostAudioPlayer._instances.add(this);
    _init();
    _visTimer = Timer.periodic(const Duration(milliseconds: 400), (_) {
      _checkVisibility();
    });
  }

  @override
  void didUpdateWidget(covariant PostAudioPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      _attempts = 0;
      _userPaused = false;
      _completed = false;
      _init();
    }
  }

  Future<String?> _trySignedUrl(String url) async {
    try {
      final uri = Uri.parse(url);
      final marker = '/storage/v1/object/public/';
      final idx = uri.path.indexOf(marker);
      if (idx == -1) return null;
      final rest = uri.path.substring(idx + marker.length);
      final slash = rest.indexOf('/');
      if (slash <= 0) return null;
      final bucket = rest.substring(0, slash);
      final path = Uri.decodeComponent(rest.substring(slash + 1));
      if (bucket.isEmpty || path.isEmpty) return null;
      final signed = await Supabase.instance.client.storage
          .from(bucket)
          .createSignedUrl(path, 3600);
      return signed;
    } catch (_) {
      return null;
    }
  }

  Future<void> _init() async {
    if (_initializing) return;
    _initializing = true;
    try {
      await _player.stop();
      _stateSub?.cancel();
      _posSub?.cancel();
      _stateSub = null;
      _posSub = null;

      if (mounted) {
        setState(() {
          _ready = false;
          _playing = false;
          _pos = Duration.zero;
          _dur = Duration.zero;
        });
      }

      final raw = widget.url.trim();
      if (raw.isEmpty) return;

      final isHttp = raw.startsWith('http://') || raw.startsWith('https://');
      final candidates = <MapEntry<String, bool>>[];

      final local = VMediaCache.localPath(raw);
      if (local != null && File(local).existsSync()) {
        candidates.add(MapEntry(local, true));
      }

      if (isHttp) {
        final signed = await _trySignedUrl(raw);
        if (signed != null) candidates.add(MapEntry(signed, false));
        candidates.add(MapEntry(raw, false));
      } else {
        var p = raw;
        if (p.startsWith('file://')) p = p.substring(7);
        if (File(p).existsSync()) candidates.add(MapEntry(p, true));
      }

      bool loaded = false;
      Duration? duration;
      for (final c in candidates) {
        try {
          duration = c.value
              ? await _player.setFilePath(c.key)
              : await _player.setUrl(c.key);
          loaded = true;
          break;
        } catch (_) {}
      }

      if (!loaded) {
        _attempts++;
        if (mounted && _attempts <= 6) {
          Future.delayed(const Duration(seconds: 2), () {
            if (mounted) _init();
          });
        }
        return;
      }

      _attempts = 0;
      try {
        await _player.setVolume(1.0);
      } catch (_) {}
      try {
        await _player.setLoopMode(LoopMode.off);
      } catch (_) {}

      _stateSub = _player.playerStateStream.listen((s) {
        if (!mounted) return;
        final p = s.playing && s.processingState != ProcessingState.completed;
        if (p != _playing) setState(() => _playing = p);
        if (s.processingState == ProcessingState.completed) {
          _player.seek(Duration.zero);
          _player.pause();
          _completed = true;
          if (PostAudioPlayer._active == this) {
            PostAudioPlayer._active = null;
          }
          if (mounted) {
            setState(() {
              _playing = false;
              _pos = Duration.zero;
            });
          }
        }
      });
      _posSub = _player.positionStream.listen((p) {
        if (mounted) setState(() => _pos = p);
      });

      if (mounted) {
        setState(() {
          if (duration != null && duration.inMilliseconds > 0) {
            _dur = duration;
          }
          _ready = true;
        });
      }
      WidgetsBinding.instance.addPostFrameCallback((_) => _checkVisibility());
    } catch (_) {
      _attempts++;
      if (mounted && _attempts <= 6) {
        Future.delayed(const Duration(seconds: 2), () {
          if (mounted) _init();
        });
      }
    } finally {
      _initializing = false;
    }
  }

  bool _isDescendant(Element ancestor, Element node) {
    if (ancestor == node) return true;
    bool found = false;
    ancestor.visitChildren((child) {
      if (!found && _isDescendant(child, node)) found = true;
    });
    return found;
  }

  bool _inActiveIndexedStack() {
    final target = context as Element;
    final chain = <Element>[];
    context.visitAncestorElements((e) {
      chain.add(e);
      return true;
    });
    for (var i = 0; i < chain.length; i++) {
      final e = chain[i];
      final w = e.widget;
      if (w is! IndexedStack) continue;
      final idx = w.index ?? 0;
      Element? raw;
      Element? slotChild;
      if (i == 0) {
        raw = e;
        slotChild = target;
      } else {
        raw = chain[i - 1];
        slotChild = i >= 2 ? chain[i - 2] : target;
      }
      var slot = -1;
      var j = 0;
      raw.visitChildren((c) {
        if (c == slotChild) slot = j;
        j++;
      });
      if (slot < 0) {
        raw.visitChildren((c) {
          if (slot < 0 && _isDescendant(c, target)) slot = j;
          j++;
        });
      }
      if (slot >= 0 && slot != idx) return false;
    }
    return true;
  }

  bool _onScreen() {
    if (!mounted) return false;
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.attached) return false;
    final top = box.localToGlobal(Offset.zero).dy;
    final screen = MediaQuery.of(context).size.height;
    return top + box.size.height > 80 && top < screen - 60;
  }

  Future<void> _checkVisibility() async {
    if (!mounted || !_ready) return;
    final route = ModalRoute.of(context);
    final routeActive = route == null || route.isCurrent;
    final stackActive = _inActiveIndexedStack();
    final visible = stackActive && routeActive && _onScreen();
    _visible = visible;

    if (!visible) {
      _userPaused = false;
      _completed = false;
      if (_playing) {
        await _pause();
      } else if (PostAudioPlayer._active == this) {
        PostAudioPlayer._active = null;
      }
      return;
    }

    if (!_userPaused && !_playing && !_completed) {
      final active = PostAudioPlayer._active;
      if (active != null && active != this && active._visible) return;
      if (active != null && active != this) {
        await active._pause();
      }
      PostAudioPlayer._active = this;
      _startPlay();
    }
  }

  void _startPlay() {
    try {
      _player.play().then<void>((_) {}, onError: (_) {});
    } catch (_) {}
  }

  Future<void> _pause() async {
    try {
      await _player.pause();
    } catch (_) {}
    if (PostAudioPlayer._active == this) {
      PostAudioPlayer._active = null;
    }
    if (mounted && _playing) setState(() => _playing = false);
  }

  Future<void> _toggle() async {
    if (!_ready) {
      _attempts = 0;
      _init();
      return;
    }
    if (_playing) {
      _userPaused = true;
      await _pause();
    } else {
      _userPaused = false;
      _completed = false;
      PostAudioPlayer.pauseAll();
      PostAudioPlayer._active = this;
      _startPlay();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      _pause();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    PostAudioPlayer._instances.remove(this);
    if (PostAudioPlayer._active == this) PostAudioPlayer._active = null;
    _visTimer?.cancel();
    _stateSub?.cancel();
    _posSub?.cancel();
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final totalMs = _dur.inMilliseconds > 0 ? _dur.inMilliseconds : 1;
    final prog = (_pos.inMilliseconds / totalMs).clamp(0.0, 1.0);

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 2, 16, 8),
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
      decoration: BoxDecoration(
        color: const Color(0xFF14171B),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _lineSoft),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          GestureDetector(
            onTap: _toggle,
            child: Icon(
              _playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
              color: Colors.white,
              size: 18,
            ),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              '🎵 ${widget.name}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 36,
            height: 2.5,
            child: LinearProgressIndicator(
              value: prog,
              backgroundColor: Colors.white24,
              valueColor: const AlwaysStoppedAnimation(Colors.white),
            ),
          ),
        ],
      ),
    );
  }
}

class ReportPostScreen extends StatefulWidget {
  const ReportPostScreen({
    super.key,
    required this.postId,
    required this.authorId,
  });

  final String postId;
  final String authorId;

  @override
  State<ReportPostScreen> createState() => _ReportPostScreenState();
}

class _ReportPostScreenState extends State<ReportPostScreen> {
  final _sb = Supabase.instance.client;
  final _details = TextEditingController();

  String _reason = 'Spam';
  bool _sending = false;

  final _options = const [
    ('Spam', 'Spam or misleading'),
    ('Harassment', 'Harassment or bullying'),
    ('Lewd content', 'Lewd or inappropriate content'),
    ('Others', 'Other reason'),
  ];

  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_sending) return;
    final uid = _sb.auth.currentUser?.id;
    if (uid == null) return;
    setState(() => _sending = true);
    try {
      await _sb.from('reports').insert({
        'reporter_id': uid,
        'target_type': 'post',
        'target_id': widget.postId,
        'target_user_id': widget.authorId,
        'reason': _reason.toLowerCase().replaceAll(' ', '_'),
        'details': _details.text.trim(),
        'status': 'open',
      });
      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _sending = false);
        vToast(context, 'Could not send report. Try again.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text(
          'Report post',
          style: TextStyle(color: Colors.white, fontSize: 17),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(18),
          children: [
            const Text(
              'Why do you want to report this post?',
              style: TextStyle(
                color: Colors.white,
                fontSize: 17,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 14),
            for (final o in _options)
              GestureDetector(
                onTap: () => setState(() => _reason = o.$1),
                child: Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                  decoration: BoxDecoration(
                    color: _reason == o.$1
                        ? const Color(0xFF1C222D)
                        : const Color(0xFF111111),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: _reason == o.$1
                          ? _vBlue
                          : const Color(0xFF262626),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        _reason == o.$1
                            ? Icons.radio_button_checked_rounded
                            : Icons.radio_button_off_rounded,
                        color: _reason == o.$1 ? _vBlue : _grey,
                        size: 20,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              o.$1,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 14.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              o.$2,
                              style: const TextStyle(
                                color: _grey,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            if (_reason == 'Others') ...[
              const SizedBox(height: 4),
              TextField(
                controller: _details,
                maxLines: 4,
                maxLength: 300,
                cursorColor: Colors.white,
                style: const TextStyle(color: Colors.white, fontSize: 14),
                decoration: InputDecoration(
                  hintText: 'Tell us what is wrong with this post...',
                  hintStyle: const TextStyle(color: _grey),
                  filled: true,
                  fillColor: const Color(0xFF111111),
                  counterStyle: const TextStyle(color: _grey),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: Color(0xFF262626)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: Color(0xFF262626)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: Colors.white54),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 18),
            SizedBox(
              height: 46,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: Colors.black,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: _sending ? null : _send,
                child: _sending
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.black,
                        ),
                      )
                    : const Text(
                        'Send report',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Uri? _parseLinkUri(String raw) {
  final t = raw.trim();
  if (t.isEmpty || t.contains(' ')) return null;
  final u = Uri.tryParse(t.contains('://') ? t : 'https://$t');
  if (u == null || (u.scheme != 'https' && u.scheme != 'http')) return null;
  return u.host.contains('.') ? u : null;
}

Widget _postLinkIcon(String url, {Color color = Colors.white70}) {
  final host = _parseLinkUri(url)?.host.toLowerCase() ?? '';
  bool on(String d) => host == d || host.endsWith('.$d');
  FaIconData? icon;
  if (on('twitch.tv')) icon = FontAwesomeIcons.twitch;
  if (on('youtube.com') || on('youtu.be')) icon = FontAwesomeIcons.youtube;
  if (on('discord.gg') || on('discord.com')) icon = FontAwesomeIcons.discord;
  if (on('tiktok.com')) icon = FontAwesomeIcons.tiktok;
  if (on('instagram.com')) icon = FontAwesomeIcons.instagram;
  if (on('x.com') || on('twitter.com')) icon = FontAwesomeIcons.xTwitter;
  if (on('facebook.com')) icon = FontAwesomeIcons.facebook;
  if (icon != null) return FaIcon(icon, size: 16, color: color);
  return Icon(Icons.link_rounded, size: 17, color: color);
}

Future<void> _launchExternalLink(BuildContext context, String raw) async {
  final uri = _parseLinkUri(raw);
  if (uri == null) {
    vToast(context, 'Invalid link');
    return;
  }
  try {
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) vToast(context, 'Could not open link');
  } catch (_) {
    if (context.mounted) vToast(context, 'Could not open link');
  }
}

String _audioDisplayName(Map<String, dynamic> post) {
  final raw = (post['audio_name'] ?? '').toString().trim();
  if (raw.isEmpty) return 'MP3';
  final low = raw.toLowerCase();
  final generic = RegExp(
      r'^(mp3|m4a|wav|aac|ogg|audio|voice|voice_note|voice_message|bin|file|sound)(\.\w+)?$');
  if (generic.hasMatch(low) || low.endsWith('.mp3') || low.endsWith('.m4a')) {
    return 'MP3';
  }
  return raw.length > 30 ? '${raw.substring(0, 30)}...' : raw;
}

bool _isSponsoredPost(Map<String, dynamic> post) {
  if (post['is_sponsored'] == true) return true;
  final st = (post['sponsor_type'] ?? '').toString().toLowerCase();
  final status = (post['sponsor_status'] ?? '').toString().toLowerCase();
  if (st == 'official' &&
      (status == 'approved' || status == 'paid' || status == 'active')) {
    return true;
  }
  return false;
}

class _CommunityJoinButton extends StatefulWidget {
  const _CommunityJoinButton({
    required this.communityId,
    required this.isPrivate,
    required this.initialMember,
    required this.initialPending,
  });

  final String communityId;
  final bool isPrivate;
  final bool initialMember;
  final bool initialPending;

  @override
  State<_CommunityJoinButton> createState() => _CommunityJoinButtonState();
}

class _CommunityJoinButtonState extends State<_CommunityJoinButton> {
  final _sb = Supabase.instance.client;
  late bool _member = widget.initialMember;
  late bool _pending = widget.initialPending;
  bool _busy = false;

  Future<void> _join() async {
    if (_busy) return;
    if (_member) {
      Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => CommunityScreen(communityId: widget.communityId),
      ));
      return;
    }
    if (widget.isPrivate) {
      final ok = await showModalBottomSheet<bool>(
        context: context,
        backgroundColor: const Color(0xFF14151A),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
        builder: (sheet) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Request to join',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'This community is private. Send a request to join?',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: _grey, fontSize: 14),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(sheet, false),
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: _lineSoft),
                        ),
                        child: const Text('Cancel',
                            style: TextStyle(color: Colors.white)),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton(
                        onPressed: () => Navigator.pop(sheet, true),
                        style: FilledButton.styleFrom(
                          backgroundColor: _vBlue,
                          foregroundColor: Colors.white,
                        ),
                        child: const Text('Request'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
      if (ok != true) return;
    }
    setState(() => _busy = true);
    try {
      if (widget.isPrivate) {
        await _sb.from('community_join_requests').upsert({
          'community_id': widget.communityId,
          'user_id': _sb.auth.currentUser!.id,
          'status': 'pending',
        }, onConflict: 'community_id,user_id');
        if (!mounted) return;
        setState(() {
          _pending = true;
          _busy = false;
        });
        if (mounted) vToast(context, 'Request sent.');
      } else {
        final res = await _sb
            .rpc('join_community', params: {'cid': widget.communityId});
        if (!mounted) return;
        if (res == 'pending') {
          setState(() {
            _pending = true;
            _busy = false;
          });
          vToast(context, 'Request sent.');
        } else {
          setState(() {
            _member = true;
            _busy = false;
          });
          vToast(context, 'Joined community');
        }
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      final msg = e.toString();
      if (msg.contains('23505')) {
        setState(() => _member = true);
      } else {
        vToast(context, 'Could not join. Try again.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final label = _member
        ? 'Enter'
        : (_pending ? 'Requested' : (widget.isPrivate ? 'Request' : 'Join'));

    final isJoinAction = !_member && !_pending;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _busy || _pending ? null : _join,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: isJoinAction ? _vBlue : const Color(0xFF1B1F27),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isJoinAction ? _vBlue : _lineSoft,
          ),
        ),
        child: Text(
          _busy ? '...' : label,
          style: TextStyle(
            color: isJoinAction ? Colors.white : _soft,
            fontSize: 11,
            fontWeight: FontWeight.w700,
            height: 1.1,
          ),
        ),
      ),
    );
  }
}

class _PollCard extends StatefulWidget {
  const _PollCard({
    required this.postId,
    required this.options,
    required this.initialCounts,
    required this.initialMyVote,
    this.endsAt,
  });

  final String postId;
  final List<Map<String, String>> options;
  final Map<String, int> initialCounts;
  final String? initialMyVote;
  final String? endsAt;

  @override
  State<_PollCard> createState() => _PollCardState();
}

class _PollCardState extends State<_PollCard> {
  final _sb = Supabase.instance.client;
  late Map<String, int> _counts = Map<String, int>.from(widget.initialCounts);
  late String? _myVote = widget.initialMyVote;
  bool _busy = false;

  int get _total => _counts.values.fold(0, (a, b) => a + b);

  Future<void> _vote(String optId) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final res = await _sb.rpc('vote_post_poll', params: {
        'p_post_id': widget.postId,
        'p_option_id': optId,
      });
      final map = <String, int>{};
      if (res is Map) {
        for (final e in res.entries) {
          final v = e.value;
          map[e.key.toString()] =
              v is num ? v.toInt() : int.tryParse('$v') ?? 0;
        }
      }
      if (!mounted) return;
      setState(() {
        _counts = map;
        _myVote = optId;
        _busy = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _busy = false);
        vToast(context, 'Could not vote.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = _total;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF111216),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _lineSoft),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.bar_chart_rounded, color: _soft, size: 16),
              const SizedBox(width: 6),
              const Text(
                'POLL',
                style: TextStyle(
                  color: _soft,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                ),
              ),
              const Spacer(),
              if (widget.endsAt != null)
                Text(
                  _timeAgo(widget.endsAt!),
                  style: const TextStyle(color: _grey, fontSize: 11),
                ),
            ],
          ),
          const SizedBox(height: 8),
          for (final o in widget.options)
            _optionRow(o['id']!, o['text']!, total),
          const SizedBox(height: 4),
          Text(
            '$total ${total == 1 ? 'vote' : 'votes'}',
            style: const TextStyle(color: _grey, fontSize: 11.5),
          ),
        ],
      ),
    );
  }

  Widget _optionRow(String id, String text, int total) {
    final c = _counts[id] ?? 0;
    final pct = total == 0 ? 0.0 : c / total;
    final mine = _myVote == id;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _vote(id),
      child: Container(
        margin: const EdgeInsets.only(bottom: 7),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: const Color(0xFF14151A),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: mine ? Colors.white70 : _lineSoft),
        ),
        child: Stack(
          children: [
            Positioned.fill(
              child: FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: pct.clamp(0.0, 1.0),
                child: Container(
                  decoration: BoxDecoration(
                    color: const Color(0x33FFFFFF),
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ),
            Row(
              children: [
                if (mine)
                  const Padding(
                    padding: EdgeInsets.only(right: 5),
                    child: Icon(Icons.check_circle,
                        color: Colors.white, size: 14),
                  ),
                Expanded(
                  child: Text(
                    text,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 13.5,
                      fontWeight: mine ? FontWeight.w600 : FontWeight.w400,
                    ),
                  ),
                ),
                Text(
                  '${(pct * 100).round()}% · $c',
                  style: const TextStyle(color: _soft, fontSize: 11.5),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ChallengeCard extends StatefulWidget {
  const _ChallengeCard({
    required this.post,
    required this.communityId,
  });

  final Map<String, dynamic> post;
  final String communityId;

  @override
  State<_ChallengeCard> createState() => _ChallengeCardState();
}

class _ChallengeCardState extends State<_ChallengeCard> {
  final _sb = Supabase.instance.client;
  late String _status =
      (widget.post['challenge_status'] ?? 'pending').toString();
  late bool _canRespond = widget.post['can_respond_challenge'] == true;
  bool _busy = false;

  Future<void> _respond(bool accept) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final res = await _sb.rpc('respond_community_challenge', params: {
        'p_post_id': widget.post['id'],
        'p_accept': accept,
      });
      if (!mounted) return;
      setState(() {
        _status = res?.toString() ?? (accept ? 'accepted' : 'declined');
        _canRespond = false;
        _busy = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _busy = false);
        vToast(context, 'Could not respond.');
      }
    }
  }

  void _openRoom() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => CommunityMatchRoomScreen(
          postId: widget.post['id'].toString(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final from = widget.post['communities'] as Map?;
    final to = widget.post['challenge_target_community'] as Map?;
    final s = _status.toLowerCase();
    final accepted = s == 'accepted' || s == 'live' || s == 'ongoing';
    final declined = s == 'declined' || s == 'rejected';

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF111216),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _lineSoft),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.sports_kabaddi_outlined,
                  color: _soft, size: 17),
              const SizedBox(width: 7),
              const Text(
                'COMMUNITY CHALLENGE',
                style: TextStyle(
                  color: _soft,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                ),
              ),
              const Spacer(),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFF1B1F27),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: _lineSoft),
                ),
                child: Text(
                  _status.toUpperCase(),
                  style: const TextStyle(
                    color: _soft,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    CommunityAvatar(
                      url: from?['avatar_url']?.toString(),
                      size: 28,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        (from?['name'] ?? 'Community').toString(),
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 8),
                child: Text('VS',
                    style: TextStyle(
                      color: _grey,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    )),
              ),
              Expanded(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Flexible(
                      child: Text(
                        (to?['name'] ?? 'Target').toString(),
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.right,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    CommunityAvatar(
                      url: to?['avatar_url']?.toString(),
                      size: 28,
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (_canRespond && _status == 'pending') ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _busy ? null : () => _respond(false),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: _lineSoft),
                      foregroundColor: _grey,
                    ),
                    child: const Text('Decline'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton(
                    onPressed: _busy ? null : () => _respond(true),
                    style: FilledButton.styleFrom(
                      backgroundColor: _vBlue,
                      foregroundColor: Colors.white,
                    ),
                    child: const Text('Accept'),
                  ),
                ),
              ],
            ),
          ] else if (accepted) ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              height: 42,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: Colors.black,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: _openRoom,
                icon: const Icon(Icons.play_circle_outline_rounded, size: 18),
                label: const Text(
                  'Watch Match · Enter Match Room',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ] else if (declined) ...[
            const SizedBox(height: 10),
            const Text(
              'Challenge declined.',
              style: TextStyle(color: _grey, fontSize: 12),
            ),
          ],
        ],
      ),
    );
  }
}

class _TournamentPostCard extends StatelessWidget {
  const _TournamentPostCard({required this.communityId});
  final String communityId;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF111216),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _lineSoft),
      ),
      child: Row(
        children: [
          const Icon(Icons.emoji_events_outlined, color: _soft, size: 22),
          const SizedBox(width: 10),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'TOURNAMENT TABLE',
                  style: TextStyle(
                    color: _soft,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                  ),
                ),
                SizedBox(height: 2),
                Text(
                  'Bracket and matches are live',
                  style: TextStyle(color: _grey, fontSize: 12),
                ),
              ],
            ),
          ),
          OutlinedButton(
            onPressed: () {
              Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => TournamentScreen(
                  ownerType: 'community',
                  ownerId: communityId,
                ),
              ));
            },
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.white,
              side: const BorderSide(color: _lineSoft),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            ),
            child: const Text('View Table',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }
}

List<Map<String, String>> _parsePollOptions(dynamic raw) {
  final out = <Map<String, String>>[];
  if (raw is List) {
    for (var i = 0; i < raw.length; i++) {
      final e = raw[i];
      if (e is Map) {
        out.add({
          'id': (e['id'] ?? 'o${i + 1}').toString(),
          'text': (e['text'] ?? '').toString(),
        });
      } else {
        out.add({'id': 'o${i + 1}', 'text': e.toString()});
      }
    }
  }
  return out;
}

class PostCard extends StatelessWidget {
  const PostCard({
    super.key,
    required this.post,
    required this.mine,
    required this.onChanged,
    this.hideHeader = false,
    this.showCommunityJoinButton = true,
  });

  final Map<String, dynamic> post;
  final bool mine;
  final Future<void> Function() onChanged;
  final bool hideHeader;
  final bool showCommunityJoinButton;

  Future<void> _cancelPending(BuildContext context) async {
    final id = post['id'].toString();
    final actions = await OfflineCache.outbox();
    for (final a in actions) {
      final p = a['payload'];
      if (p is Map && p['optimistic_id']?.toString() == id) {
        await OfflineCache.removeAction(a['_local_id'].toString());
      }
    }
    await OfflineCache.removeListItem(
      'home_posts',
      (e) => e['id']?.toString() == id,
    );
    try {
      await OfflineCache.removeListItem(
        'profile_posts_${post['author_id']}',
        (e) => e['id']?.toString() == id,
      );
    } catch (_) {}
    VMediaOutbox.homeFeedTick.value++;
    await onChanged();
    if (context.mounted) vToast(context, 'Upload cancelled');
  }

  Future<void> _delete(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        backgroundColor: const Color(0xFF111111),
        title:
            const Text('Delete this post?', style: TextStyle(color: Colors.white)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(d).pop(false),
            child: const Text('Cancel', style: TextStyle(color: Colors.white)),
          ),
          TextButton(
            onPressed: () => Navigator.of(d).pop(true),
            child: const Text('Delete', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await Supabase.instance.client
          .from('posts')
          .delete()
          .eq('id', post['id']);
      await onChanged();
    } catch (_) {
      if (context.mounted) vToast(context, 'Could not delete the post.');
    }
  }

  Future<void> _toggleSave(BuildContext context) async {
    if (_isSponsoredPost(post)) {
      vToast(context, 'Sponsored posts cannot be saved');
      return;
    }
    final sb = Supabase.instance.client;
    final uid = sb.auth.currentUser?.id;
    if (uid == null) {
      vToast(context, 'Sign in to save posts.');
      return;
    }
    final pid = post['id'].toString();
    try {
      final rows = await sb
          .from('saved_posts')
          .select('post_id')
          .eq('post_id', pid)
          .eq('user_id', uid)
          .limit(1);
      if (rows.isNotEmpty) {
        await sb
            .from('saved_posts')
            .delete()
            .eq('post_id', pid)
            .eq('user_id', uid);
        if (context.mounted) vToast(context, 'Removed from saved');
      } else {
        await sb.from('saved_posts').insert({
          'post_id': pid,
          'user_id': uid,
        });
        if (context.mounted) vToast(context, 'Saved');
      }
    } catch (_) {
      if (context.mounted) vToast(context, 'Could not update saved posts.');
    }
  }

  Future<void> _toggleRepost(BuildContext context) async {
    final sb = Supabase.instance.client;
    final uid = sb.auth.currentUser?.id;
    if (uid == null) {
      vToast(context, 'Sign in to repost.');
      return;
    }
    final pid = post['id'].toString();
    try {
      final existing = await sb
          .from('reposts')
          .select('post_id')
          .eq('post_id', pid)
          .eq('user_id', uid)
          .maybeSingle();
      if (existing != null) {
        await sb
            .from('reposts')
            .delete()
            .eq('post_id', pid)
            .eq('user_id', uid);
        if (context.mounted) vToast(context, 'Repost removed');
      } else {
        await sb.from('reposts').insert({
          'post_id': pid,
          'user_id': uid,
        });
        if (context.mounted) vToast(context, 'Reposted');
      }
    } catch (_) {
      if (context.mounted) vToast(context, 'Could not update repost.');
    }
  }

  Future<void> _openReport(BuildContext context) async {
    final done = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => ReportPostScreen(
          postId: post['id'].toString(),
          authorId: post['author_id'].toString(),
        ),
      ),
    );
    if (done == true && context.mounted) {
      vToast(context, "Thanks, we'll look into it.");
    }
  }

  Future<void> _menu(BuildContext context) async {
    final pending = post['_pending'] == true;
    final sponsored = _isSponsoredPost(post);
    final link = vPostLink(post['id'].toString());

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF111111),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: const Color(0xFF333333),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 8),
            if (pending)
              ListTile(
                leading:
                    const Icon(Icons.cancel_outlined, color: Colors.white),
                title: const Text('Cancel upload',
                    style: TextStyle(color: Colors.white)),
                onTap: () {
                  Navigator.of(sheet).pop();
                  _cancelPending(context);
                },
              )
            else ...[
              if (!sponsored)
                ListTile(
                  leading: const Icon(Icons.bookmark_border_rounded,
                      color: Colors.white),
                  title: const Text('Save',
                      style: TextStyle(color: Colors.white)),
                  onTap: () {
                    Navigator.of(sheet).pop();
                    _toggleSave(context);
                  },
                ),
              ListTile(
                leading: const Icon(Icons.link_rounded, color: Colors.white),
                title: const Text('Copy link',
                    style: TextStyle(color: Colors.white)),
                onTap: () {
                  Navigator.of(sheet).pop();
                  vCopyLink(context, link);
                },
              ),
              if (!mine)
                ListTile(
                  leading: const Icon(Icons.sync_rounded, color: Colors.white),
                  title: const Text('Repost',
                      style: TextStyle(color: Colors.white)),
                  onTap: () {
                    Navigator.of(sheet).pop();
                    _toggleRepost(context);
                  },
                ),
              if (mine)
                ListTile(
                  leading:
                      const Icon(Icons.delete_outline, color: Colors.white70),
                  title: const Text('Delete',
                      style: TextStyle(color: Colors.white70)),
                  onTap: () {
                    Navigator.of(sheet).pop();
                    _delete(context);
                  },
                )
              else
                ListTile(
                  leading: const Icon(Icons.flag_outlined, color: Colors.white),
                  title: const Text('Report',
                      style: TextStyle(color: Colors.white)),
                  onTap: () {
                    Navigator.of(sheet).pop();
                    _openReport(context);
                  },
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _visitButton(BuildContext context, String link, String cta) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _launchExternalLink(context, link),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 7),
        decoration: BoxDecoration(
          color: const Color(0xFF6B92F2),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFFDCE4FF), width: 1.2),
          boxShadow: const [
            BoxShadow(
              color: Color(0x44000000),
              blurRadius: 6,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: Text(
          cta.isEmpty ? 'Visit' : cta,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  Widget _sponsoredTag() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.52),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withOpacity(0.22), width: 0.9),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.campaign_rounded, color: Colors.white70, size: 12.5),
          SizedBox(width: 4.5),
          Text(
            'Sponsored',
            style: TextStyle(
              color: Color(0xFFE6E6E6),
              fontSize: 10.5,
              fontWeight: FontWeight.w500,
              letterSpacing: 0.2,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pending = post['_pending'] == true;
    final sponsored = _isSponsoredPost(post);
    final locked = sponsored;
    final profileMap = post['profiles'] as Map?;
    final profile = profileMap == null
        ? null
        : {
            ...Map<String, dynamic>.from(profileMap),
            'id': post['author_id'],
          };
    final name = (profile?['display_name'] ??
            profile?['username'] ??
            'V user')
        .toString();
    final community = post['communities'] as Map?;
    final Map cm = community ?? const {};
    final isCommunity = community != null;
    final shownName = isCommunity ? cm['name'].toString() : name;
    final Widget? badge = isCommunity
        ? (cm['is_verified'] == true
            ? const VerifiedBadge(size: 13)
            : null)
        : verifiedBadgeFor(profile, size: 13);
    final body = (post['body'] ?? '').toString();
    final postType = (post['post_type'] ?? 'normal').toString();
    final urls = List<String>.from(post['image_urls'] ?? const []);
    final ratios = [
      for (final r in (post['image_ratios'] as List? ?? const []))
        if (r is num)
          r.toDouble()
        else
          double.tryParse(r.toString()) ?? 0.0
    ].where((r) => r > 0.45 && r < 2.4).toList();
    final videoUrl = (post['video_url'] ?? '').toString();
    final audioUrl = (post['audio_url'] ?? '').toString().trim();
    final link = (post['link'] ?? '').toString().trim();
    final sponsorCta = (post['sponsor_cta'] ?? 'Visit').toString();
    final gameTags = [
      for (final t in (post['game_tags'] as List? ?? const [])) t.toString()
    ];
    final timeAgo = _timeAgo((post['created_at'] ?? '').toString());
    final localVideoPath = VMediaCache.localPath(videoUrl);
    final trimStartMs = (post['video_trim_start_ms'] as num?)?.toInt();
    final trimEndMs = (post['video_trim_end_ms'] as num?)?.toInt();
    final communityId = community?['id']?.toString();

    Widget mediaContent(TileWrap wrap) {
      if (videoUrl.isNotEmpty) {
        final videoWidget = localVideoPath != null
            ? VLocalVideoPreview(path: localVideoPath, pending: pending)
            : VideoPostPlayer(
                url: videoUrl,
                trimStartMs: trimStartMs,
                trimEndMs: trimEndMs,
              );
        return wrap(0, videoWidget);
      }
      return _PostMedia(urls: urls, wrap: wrap, ratios: ratios);
    }

    final avatarUrl = isCommunity
        ? cm['avatar_url']?.toString()
        : profile?['avatar_url']?.toString();

    final Widget? profileOverlayHeader = hideHeader
        ? Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              isCommunity
                  ? CommunityAvatar(url: avatarUrl, size: 18)
                  : VAvatar(url: avatarUrl, size: 18),
              const SizedBox(width: 5),
              Text(
                '• $timeAgo',
                style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _menu(context),
                child: const Padding(
                  padding: EdgeInsets.all(2),
                  child: Icon(Icons.more_horiz,
                      color: Colors.white70, size: 16),
                ),
              ),
            ],
          )
        : null;

    Widget communityHeader() {
      final memberCount = (cm['member_count'] as num?)?.toInt() ?? 0;
      final isPrivate = cm['is_private'] == true;
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CommunityAvatar(url: cm['avatar_url']?.toString(), size: 40),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        shownName,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (cm['is_verified'] == true) ...[
                      const SizedBox(width: 3),
                      const VerifiedBadge(size: 13),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  '• ${fmtCount(memberCount)} members',
                  style: const TextStyle(color: _grey, fontSize: 12),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (pending)
                    const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.schedule, size: 12, color: _grey),
                        SizedBox(width: 4),
                        Text('Sending...',
                            style: TextStyle(color: _grey, fontSize: 11)),
                      ],
                    )
                  else
                    Text(
                      timeAgo,
                      style: const TextStyle(color: _grey, fontSize: 11),
                    ),
                  IconButton(
                    onPressed: () => _menu(context),
                    constraints:
                        const BoxConstraints(minWidth: 28, minHeight: 28),
                    padding: EdgeInsets.zero,
                    icon: const Icon(Icons.more_vert,
                        color: Colors.white70, size: 19),
                  ),
                ],
              ),
              if (showCommunityJoinButton) ...[
                const SizedBox(height: 2),
                _CommunityJoinButton(
                  communityId: communityId ?? '',
                  isPrivate: isPrivate,
                  initialMember: post['community_is_member'] == true,
                  initialPending: post['community_request_pending'] == true,
                ),
              ],
            ],
          ),
        ],
      );
    }

    Widget regularHeader() {
      return Row(
        children: [
          GestureDetector(
            onTap: locked
                ? null
                : () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) =>
                          ProfileScreen(userId: post['author_id'].toString()),
                    )),
            child: VAvatar(url: avatarUrl, size: 40),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: locked
                  ? null
                  : () {
                      Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) =>
                            ProfileScreen(userId: post['author_id'].toString()),
                      ));
                    },
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          shownName,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (badge != null) ...[
                        const SizedBox(width: 2),
                        badge,
                      ],
                    ],
                  ),
                  if (community != null)
                    Text(
                      name,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: _grey, fontSize: 12),
                    ),
                ],
              ),
            ),
          ),
          if (pending)
            const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.schedule, size: 12, color: _grey),
                SizedBox(width: 4),
                Text('Sending...',
                    style: TextStyle(color: _grey, fontSize: 12)),
              ],
            )
          else
            Text(
              timeAgo,
              style: const TextStyle(color: _grey, fontSize: 12),
            ),
          IconButton(
            onPressed: () => _menu(context),
            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
            icon: const Icon(Icons.more_vert,
                color: Colors.white70, size: 20),
          ),
        ],
      );
    }

    Widget bodyAndTypes() {
      final pollOpts = _parsePollOptions(post['poll_options']);
      final pollCountsRaw = post['poll_counts'];
      final pollCounts = <String, int>{};
      if (pollCountsRaw is Map) {
        for (final e in pollCountsRaw.entries) {
          pollCounts[e.key.toString()] =
              e.value is num ? (e.value as num).toInt() : 0;
        }
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (body.isNotEmpty)
            Padding(
              padding: EdgeInsets.fromLTRB(16, hideHeader ? 8 : 0, 16, 8),
              child: VExpandableText(
                body,
                trimLines: 2,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  height: 1.35,
                ),
              ),
            ),
          if (audioUrl.isNotEmpty)
            PostAudioPlayer(
              url: audioUrl,
              name: _audioDisplayName(post),
            ),
          if (!sponsored && link.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: GestureDetector(
                onTap: () => _launchExternalLink(context, link),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF14171B),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _lineSoft),
                  ),
                  child: Row(
                    children: [
                      _postLinkIcon(link),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          link,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: _soft,
                            fontSize: 12.5,
                            height: 1.3,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          if (postType == 'poll' && pollOpts.isNotEmpty)
            _PollCard(
              postId: post['id'].toString(),
              options: pollOpts,
              initialCounts: pollCounts,
              initialMyVote: post['my_poll_vote']?.toString(),
              endsAt: post['poll_ends_at']?.toString(),
            ),
          if (postType == 'challenge' && communityId != null)
            _ChallengeCard(post: post, communityId: communityId),
          if (postType == 'tournament' && communityId != null)
            _TournamentPostCard(communityId: communityId),
          if (gameTags.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final t in gameTags.take(4)) _PostTag(t),
                ],
              ),
            ),
        ],
      );
    }

    final Widget? sponsoredBadge = sponsored ? _sponsoredTag() : null;
    final Widget? visitBtn = (sponsored && link.isNotEmpty)
        ? _visitButton(context, link, sponsorCta)
        : null;

    Widget content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!hideHeader)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 6, 6),
            child: isCommunity ? communityHeader() : regularHeader(),
          ),
        bodyAndTypes(),
        if (urls.isNotEmpty || videoUrl.isNotEmpty)
          IgnorePointer(
            ignoring: pending,
            child: PostEngagement(
              postId: post['id'].toString(),
              urls: videoUrl.isNotEmpty ? [videoUrl] : urls,
              initialLiked: post['liked'] as bool?,
              initialLikes: (post['like_count'] as num?)?.toInt(),
              initialComments: (post['comment_count'] as num?)?.toInt(),
              overlayHeader: profileOverlayHeader,
              mediaBuilder: mediaContent,
              allowComments: post['allow_comments'] != false,
              locked: locked,
              floatingBottomLeft: sponsoredBadge,
              floatingBottomRight: visitBtn,
            ),
          )
        else
          IgnorePointer(
            ignoring: pending,
            child: PostEngagement(
              postId: post['id'].toString(),
              urls: const [],
              initialLiked: post['liked'] as bool?,
              initialLikes: (post['like_count'] as num?)?.toInt(),
              initialComments: (post['comment_count'] as num?)?.toInt(),
              overlayHeader: profileOverlayHeader,
              mediaBuilder: mediaContent,
              allowComments: post['allow_comments'] != false,
              locked: locked,
              floatingBottomLeft: sponsoredBadge,
              floatingBottomRight: visitBtn,
            ),
          ),
        const _FadeDivider(),
      ],
    );

    if (hideHeader) {
      content = GestureDetector(
        behavior: HitTestBehavior.translucent,
        onLongPress: () => _menu(context),
        child: content,
      );
    }

    return Padding(
      padding: EdgeInsets.only(bottom: hideHeader ? 14 : 18),
      child: content,
    );
  }
}

class _PostTag extends StatelessWidget {
  const _PostTag(this.label);
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFF14171B),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF262A33)),
      ),
      child: Text(
        label.toUpperCase(),
        style: const TextStyle(
          color: _soft,
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _PostMedia extends StatelessWidget {
  const _PostMedia({
    required this.urls,
    required this.wrap,
    this.ratios = const [],
  });

  final List<String> urls;
  final TileWrap wrap;
  final List<double> ratios;

  Widget _tile(int i) => wrap(
        i,
        SizedBox.expand(
          child: _NetImg(urls[i]),
        ),
      );

  double get _singleRatio {
    if (ratios.isEmpty) return 4 / 5;
    final r = ratios.first;
    return r.clamp(0.8, 1.78);
  }

  @override
  Widget build(BuildContext context) {
    if (urls.isEmpty) return const SizedBox.shrink();

    if (urls.length == 1) {
      return AspectRatio(
        aspectRatio: _singleRatio,
        child: _tile(0),
      );
    }

    Widget grid;
    switch (urls.length) {
      case 2:
        grid = Row(
          children: [
            Expanded(child: _tile(0)),
            const SizedBox(width: 2),
            Expanded(child: _tile(1)),
          ],
        );
        break;
      case 3:
        grid = Column(
          children: [
            Expanded(flex: 3, child: _tile(0)),
            const SizedBox(height: 2),
            Expanded(
              flex: 2,
              child: Row(
                children: [
                  Expanded(child: _tile(1)),
                  const SizedBox(width: 2),
                  Expanded(child: _tile(2)),
                ],
              ),
            ),
          ],
        );
        break;
      default:
        grid = Column(
          children: [
            Expanded(
              child: Row(
                children: [
                  Expanded(child: _tile(0)),
                  const SizedBox(width: 2),
                  Expanded(child: _tile(1)),
                ],
              ),
            ),
            const SizedBox(height: 2),
            Expanded(
              child: Row(
                children: [
                  Expanded(child: _tile(2)),
                  const SizedBox(width: 2),
                  Expanded(child: _tile(3)),
                ],
              ),
            ),
          ],
        );
    }

    return AspectRatio(
      aspectRatio: 4 / 5,
      child: grid,
    );
  }
}

class _NetImg extends StatelessWidget {
  const _NetImg(this.url);
  final String url;

  @override
  Widget build(BuildContext context) {
    return VMediaImage(
      url,
      fit: BoxFit.cover,
      backgroundColor: _dark,
      errorIcon: Icons.broken_image_outlined,
    );
  }
}