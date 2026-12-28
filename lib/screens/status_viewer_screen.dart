import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:video_player/video_player.dart';

import '../v_links.dart';
import '../widgets/v_rich_text.dart';
import '../widgets/v_sticker_picker.dart';
import 'profile_screen.dart';
import 'verified_badge.dart';

const _grey = Color(0xFF8A8A8A);
const _dark = Color(0xFF111111);
const _soft = Color(0xFFD5DAE3);
const _blue = Color(0xFF4DA3FF);

class _HeartBurst {
  const _HeartBurst(this.id, this.pos);
  final int id;
  final Offset pos;
}

class StatusViewerScreen extends StatefulWidget {
  const StatusViewerScreen({
    super.key,
    required this.authorId,
    required this.name,
    required this.avatarUrl,
    required this.mine,
  });

  final String authorId;
  final String name;
  final String? avatarUrl;
  final bool mine;

  @override
  State<StatusViewerScreen> createState() => _StatusViewerScreenState();
}

class _StatusViewerScreenState extends State<StatusViewerScreen>
    with SingleTickerProviderStateMixin {
  final _sb = Supabase.instance.client;
  late final AnimationController _anim;
  final _reply = TextEditingController();

  List<Map<String, dynamic>> _items = [];
  Map<String, dynamic>? _authorProfile;
  final Set<String> _likedIds = {};
  final Map<String, int> _likeCounts = {};

  bool _loading = true;
  bool _ready = false;
  bool _sending = false;
  bool _away = false;
  int _index = 0;
  int _token = 0;
  VideoPlayerController? _video;
  int _views = 0;
  int _likes = 0;

  final List<_HeartBurst> _bursts = [];
  int _burstId = 0;
  Offset? _lastDoubleTapPos;

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(vsync: this)
      ..addStatusListener((s) {
        if (s == AnimationStatus.completed) _next();
      });
    _load();
  }

  @override
  void dispose() {
    _token++;
    _anim.dispose();
    _video?.dispose();
    _reply.dispose();
    super.dispose();
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(msg),
        backgroundColor: const Color(0xFF1A1A1A),
        duration: const Duration(seconds: 2),
      ));
  }

  Future<void> _load() async {
    try {
      final p = await _sb
          .from('profiles')
          .select(
              'id, username, display_name, avatar_url, is_verified, account_type, paid_verified_until')
          .eq('id', widget.authorId)
          .maybeSingle();
      if (p != null) _authorProfile = Map<String, dynamic>.from(p as Map);
    } catch (_) {}

    try {
      final rows = await _sb
          .from('statuses')
          .select(
              'id, media_url, media_type, caption, media_ratio, created_at, '
              'video_trim_start_ms, video_trim_end_ms, overlay_json')
          .eq('author_id', widget.authorId)
          .gt('expires_at', DateTime.now().toUtc().toIso8601String())
          .order('created_at', ascending: true);
      _items = List<Map<String, dynamic>>.from(rows as List);
    } catch (_) {
      _items = [];
    }
    if (!mounted) return;
    setState(() => _loading = false);
    if (_items.isNotEmpty) _start(0);
  }

  Future<void> _markViewed(String statusId) async {
    if (widget.mine) return;
    try {
      await _sb.from('status_views').upsert(
        {
          'status_id': statusId,
          'viewer_id': _sb.auth.currentUser!.id,
          'viewed_at': DateTime.now().toUtc().toIso8601String(),
        },
        onConflict: 'status_id,viewer_id',
      );
    } catch (_) {}
  }

  Future<void> _loadViewCount(String statusId) async {
    if (!widget.mine) return;
    try {
      final rows = await _sb
          .from('status_views')
          .select('viewer_id')
          .eq('status_id', statusId);
      if (mounted) setState(() => _views = (rows as List).length);
    } catch (_) {}
  }

  Future<void> _loadLikeState(String statusId) async {
    try {
      final rows = await _sb
          .from('status_likes')
          .select('user_id')
          .eq('status_id', statusId);
      final me = _sb.auth.currentUser?.id;
      if (!mounted) return;
      final liked = (rows as List)
          .any((r) => (r as Map)['user_id'].toString() == me);
      setState(() {
        if (liked) {
          _likedIds.add(statusId);
        } else {
          _likedIds.remove(statusId);
        }
        _likeCounts[statusId] = rows.length;
        _likes = rows.length;
      });
    } catch (_) {}
  }

  Future<void> _toggleLike({bool forceLike = false, Offset? tapPos}) async {
    if (widget.mine || _items.isEmpty) return;
    final me = _sb.auth.currentUser?.id;
    if (me == null) return;
    final statusId = _items[_index]['id'].toString();
    final wasLiked = _likedIds.contains(statusId);
    if (forceLike && wasLiked) return;
    final next = !wasLiked;

    setState(() {
      if (next) {
        _likedIds.add(statusId);
        _likeCounts[statusId] = (_likeCounts[statusId] ?? 0) + 1;
        _likes = _likeCounts[statusId]!;
      } else {
        _likedIds.remove(statusId);
        _likeCounts[statusId] =
            ((_likeCounts[statusId] ?? 1) - 1).clamp(0, 999999);
        _likes = _likeCounts[statusId]!;
      }
    });

    if (forceLike) {
      final media = MediaQuery.of(context).size;
      final pos = tapPos ??
          Offset(media.width * 0.5, media.height * 0.42);
      setState(() => _bursts.add(_HeartBurst(_burstId++, pos)));
    }

    try {
      if (next) {
        await _sb.from('status_likes').upsert(
          {
            'status_id': statusId,
            'user_id': me,
          },
          onConflict: 'status_id,user_id',
        );
      } else {
        await _sb
            .from('status_likes')
            .delete()
            .eq('status_id', statusId)
            .eq('user_id', me);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        if (next) {
          _likedIds.remove(statusId);
          _likeCounts[statusId] =
              ((_likeCounts[statusId] ?? 1) - 1).clamp(0, 999999);
          _likes = _likeCounts[statusId]!;
        } else {
          _likedIds.add(statusId);
          _likeCounts[statusId] = (_likeCounts[statusId] ?? 0) + 1;
          _likes = _likeCounts[statusId]!;
        }
      });
    }
  }

  void _removeBurst(int id) {
    if (mounted) {
      setState(() => _bursts.removeWhere((b) => b.id == id));
    }
  }

  Future<void> _showViewers(String statusId) async {
    _hold(true);
    try {
      final rows = await _sb
          .from('status_views')
          .select('viewer_id, viewed_at')
          .eq('status_id', statusId)
          .order('viewed_at', ascending: false);

      final list = List<Map<String, dynamic>>.from(rows as List);
      final ids = [for (final r in list) r['viewer_id'].toString()];

      Map<String, dynamic> map = {};
      if (ids.isNotEmpty) {
        try {
          final profs = await _sb
              .from('profiles')
              .select(
                  'id, username, display_name, avatar_url, is_verified, account_type, paid_verified_until')
              .inFilter('id', ids);
          map = {
            for (final p in profs) (p as Map)['id'].toString(): p,
          };
        } catch (_) {}
      }

      if (!mounted) return;
      await showModalBottomSheet<void>(
        context: context,
        backgroundColor: const Color(0xFF141414),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
        builder: (_) => SafeArea(
          child: SizedBox(
            height: MediaQuery.of(context).size.height * 0.45,
            child: Column(
              children: [
                const SizedBox(height: 12),
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFF3A3A3A),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  list.isEmpty ? 'Views' : 'Viewed by ${list.length}',
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15.5,
                      fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: list.isEmpty
                      ? const Center(
                          child: Text(
                            'No one viewed yet',
                            style: TextStyle(color: _grey, fontSize: 14),
                          ),
                        )
                      : ListView.builder(
                          itemCount: list.length,
                          itemBuilder: (_, i) {
                            final row = list[i];
                            final id = row['viewer_id'].toString();
                            final prof = map[id] as Map?;
                            final av = prof?['avatar_url']?.toString();
                            final name = (prof?['display_name'] ??
                                    prof?['username'] ??
                                    'V user')
                                .toString();
                            final ago = _ago(row['viewed_at']?.toString());
                            final badge = verifiedBadgeFor(prof, size: 14);
                            return ListTile(
                              dense: true,
                              leading: CircleAvatar(
                                backgroundColor: const Color(0xFF1C1C1C),
                                backgroundImage: (av == null || av.isEmpty)
                                    ? null
                                    : NetworkImage(av),
                                child: (av == null || av.isEmpty)
                                    ? const Icon(Icons.person,
                                        color: _grey, size: 18)
                                    : null,
                              ),
                              title: Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      name,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                          color: Colors.white, fontSize: 14),
                                    ),
                                  ),
                                  if (badge != null)
                                    Padding(
                                      padding: const EdgeInsets.only(left: 4),
                                      child: badge,
                                    ),
                                ],
                              ),
                              trailing: ago.isEmpty
                                  ? null
                                  : Text(
                                      ago,
                                      style: const TextStyle(
                                          color: _grey, fontSize: 12),
                                    ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        ),
      );
    } catch (_) {
    } finally {
      _hold(false);
    }
  }

  Future<void> _showLikes(String statusId) async {
    _hold(true);
    try {
      final rows = await _sb
          .from('status_likes')
          .select('user_id, created_at')
          .eq('status_id', statusId)
          .order('created_at', ascending: false);

      final list = List<Map<String, dynamic>>.from(rows as List);
      final ids = [for (final r in list) r['user_id'].toString()];

      Map<String, dynamic> map = {};
      if (ids.isNotEmpty) {
        try {
          final profs = await _sb
              .from('profiles')
              .select(
                  'id, username, display_name, avatar_url, is_verified, account_type, paid_verified_until')
              .inFilter('id', ids);
          map = {
            for (final p in profs) (p as Map)['id'].toString(): p,
          };
        } catch (_) {}
      }

      if (!mounted) return;
      await showModalBottomSheet<void>(
        context: context,
        backgroundColor: const Color(0xFF141414),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
        builder: (_) => SafeArea(
          child: SizedBox(
            height: MediaQuery.of(context).size.height * 0.45,
            child: Column(
              children: [
                const SizedBox(height: 12),
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFF3A3A3A),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  list.isEmpty ? 'Likes' : 'Liked by ${list.length}',
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15.5,
                      fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: list.isEmpty
                      ? const Center(
                          child: Text(
                            'No likes yet',
                            style: TextStyle(color: _grey, fontSize: 14),
                          ),
                        )
                      : ListView.builder(
                          itemCount: list.length,
                          itemBuilder: (_, i) {
                            final row = list[i];
                            final id = row['user_id'].toString();
                            final prof = map[id] as Map?;
                            final av = prof?['avatar_url']?.toString();
                            final name = (prof?['display_name'] ??
                                    prof?['username'] ??
                                    'V user')
                                .toString();
                            final badge = verifiedBadgeFor(prof, size: 14);
                            return ListTile(
                              dense: true,
                              leading: CircleAvatar(
                                backgroundColor: const Color(0xFF1C1C1C),
                                backgroundImage: (av == null || av.isEmpty)
                                    ? null
                                    : NetworkImage(av),
                                child: (av == null || av.isEmpty)
                                    ? const Icon(Icons.person,
                                        color: _grey, size: 18)
                                    : null,
                              ),
                              title: Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      name,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                          color: Colors.white, fontSize: 14),
                                    ),
                                  ),
                                  if (badge != null)
                                    Padding(
                                      padding: const EdgeInsets.only(left: 4),
                                      child: badge,
                                    ),
                                ],
                              ),
                              trailing: const Icon(Icons.favorite_rounded,
                                  color: _blue, size: 18),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        ),
      );
    } catch (_) {
    } finally {
      _hold(false);
    }
  }

  Future<void> _openReplySheet() async {
    if (widget.mine) return;
    _hold(true);
    _reply.clear();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF141414),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) {
        return Padding(
          padding: EdgeInsets.fromLTRB(
              16, 14, 16, MediaQuery.of(ctx).viewInsets.bottom + 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFF3A3A3A),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _reply,
                      autofocus: true,
                      maxLength: 500,
                      textInputAction: TextInputAction.send,
                      cursorColor: Colors.white,
                      style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        hintText: 'Reply to ${widget.name}...',
                        hintStyle: const TextStyle(color: _grey),
                        counterText: '',
                        filled: true,
                        fillColor: const Color(0xFF1C1C1C),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 12),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide:
                              const BorderSide(color: Color(0xFF2A2A2A)),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide:
                              const BorderSide(color: Color(0xFF2A2A2A)),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: const BorderSide(color: Colors.white54),
                        ),
                      ),
                      onSubmitted: (_) async {
                        final txt = _reply.text.trim();
                        if (txt.isEmpty) return;
                        Navigator.of(ctx).pop();
                        await _sendReplyText(txt);
                      },
                    ),
                  ),
                  IconButton(
                    onPressed: () async {
                      final txt = _reply.text.trim();
                      if (txt.isEmpty) return;
                      Navigator.of(ctx).pop();
                      await _sendReplyText(txt);
                    },
                    icon: const Icon(Icons.send_rounded, color: Colors.white),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
    _hold(false);
  }

  Future<void> _showFriendsSheet() async {
    _hold(true);
    try {
      final me = _sb.auth.currentUser?.id;
      if (me == null) return;

      final rows = await _sb
          .from('connections')
          .select('requester, addressee')
          .or('requester.eq.$me,addressee.eq.$me')
          .eq('status', 'accepted');

      final ids = <String>{};
      for (final r in rows as List) {
        final m = r as Map;
        final req = m['requester']?.toString() ?? '';
        final addr = m['addressee']?.toString() ?? '';
        if (req == me && addr.isNotEmpty) ids.add(addr);
        if (addr == me && req.isNotEmpty) ids.add(req);
      }

      Map<String, dynamic> profsMap = {};
      if (ids.isNotEmpty) {
        try {
          final profs = await _sb
              .from('profiles')
              .select(
                  'id, username, display_name, avatar_url, is_verified, account_type, paid_verified_until')
              .inFilter('id', ids.toList());
          profsMap = {
            for (final p in profs) (p as Map)['id'].toString(): p,
          };
        } catch (_) {}
      }

      if (!mounted) return;
      await showModalBottomSheet<void>(
        context: context,
        backgroundColor: const Color(0xFF141414),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
        builder: (ctx) => SafeArea(
          child: SizedBox(
            height: MediaQuery.of(context).size.height * 0.55,
            child: Column(
              children: [
                const SizedBox(height: 12),
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFF3A3A3A),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Share status to friends',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 15.5,
                      fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 10),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            await vCopyLink(ctx, vStatusLink(widget.authorId));
                          },
                          icon: const Icon(Icons.copy_rounded,
                              size: 16, color: Colors.white),
                          label: const Text('Copy link',
                              style: TextStyle(color: Colors.white)),
                          style: OutlinedButton.styleFrom(
                            side: const BorderSide(color: Color(0xFF2E2E2E)),
                            backgroundColor: const Color(0xFF1A1A1A),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            await vShareLink(
                              ctx,
                              vStatusLink(widget.authorId),
                              subject: '${widget.name} on V',
                            );
                          },
                          icon: const Icon(Icons.north_east_rounded,
                              size: 16, color: Colors.white),
                          label: const Text('Share externally',
                              style: TextStyle(color: Colors.white)),
                          style: OutlinedButton.styleFrom(
                            side: const BorderSide(color: Color(0xFF2E2E2E)),
                            backgroundColor: const Color(0xFF1A1A1A),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Expanded(
                  child: ids.isEmpty
                      ? const Center(
                          child: Text(
                            'No connections yet.',
                            style: TextStyle(color: _grey, fontSize: 14),
                          ),
                        )
                      : ListView(
                          children: [
                            for (final id in ids)
                              Builder(builder: (c) {
                                final prof = profsMap[id] as Map?;
                                final av = prof?['avatar_url']?.toString();
                                final name = (prof?['display_name'] ??
                                        prof?['username'] ??
                                        'V user')
                                    .toString();
                                final badge = verifiedBadgeFor(prof, size: 14);
                                return ListTile(
                                  leading: CircleAvatar(
                                    backgroundColor: const Color(0xFF1C1C1C),
                                    backgroundImage:
                                        (av == null || av.isEmpty)
                                            ? null
                                            : NetworkImage(av),
                                    child: (av == null || av.isEmpty)
                                        ? const Icon(Icons.person,
                                            color: _grey, size: 18)
                                        : null,
                                  ),
                                  title: Row(
                                    children: [
                                      Flexible(
                                        child: Text(
                                          name,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 14.5),
                                        ),
                                      ),
                                      if (badge != null)
                                        Padding(
                                          padding:
                                              const EdgeInsets.only(left: 4),
                                          child: badge,
                                        ),
                                    ],
                                  ),
                                  trailing: const Icon(Icons.send_outlined,
                                      color: _grey, size: 18),
                                  onTap: () {
                                    Navigator.of(c).pop();
                                    _sendToFriend(id, name);
                                  },
                                );
                              }),
                          ],
                        ),
                ),
              ],
            ),
          ),
        ),
      );
    } catch (_) {
    } finally {
      _hold(false);
    }
  }

  Future<void> _sendToFriend(String friendId, String name) async {
    try {
      final cid = await _sb.rpc('start_chat', params: {'other': friendId});
      await _sb.from('messages').insert({
        'conversation_id': cid.toString(),
        'sender_id': _sb.auth.currentUser!.id,
        'body': vStatusLink(widget.authorId),
      });
      _snack('Sent to $name');
    } catch (_) {
      _snack('Could not share status.');
    }
  }

  Future<void> _sendReplyText(String text) async {
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      final cid = await _sb.rpc('start_chat', params: {'other': widget.authorId});
      final statusId =
          _items.isNotEmpty ? _items[_index]['id'].toString() : '';
      await _sb.from('messages').insert({
        'conversation_id': cid.toString(),
        'sender_id': _sb.auth.currentUser!.id,
        'body': '[[status_reply:${widget.authorId}|$statusId]] $text',
      });
      _reply.clear();
      _snack('Reply sent');
    } on PostgrestException catch (e) {
      _snack(e.message);
    } catch (_) {
      _snack('Could not send your reply.');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _precacheNext(int i) {
    if (!mounted || i + 1 >= _items.length) return;
    final next = _items[i + 1];
    if (next['media_type'] == 'video') return;
    final url = next['media_url']?.toString();
    if (url == null || url.isEmpty) return;
    precacheImage(NetworkImage(url), context).catchError((_) {});
  }

  Future<void> _start(int i) async {
    final token = ++_token;
    _anim.stop();
    _anim.value = 0;
    final old = _video;
    _video = null;
    if (mounted) {
      setState(() {
        _index = i;
        _ready = false;
        _bursts.clear();
      });
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => old?.dispose());

    final item = _items[i];
    final id = item['id'].toString();
    _markViewed(id);
    _loadViewCount(id);
    _loadLikeState(id);
    _precacheNext(i);

    var d = const Duration(seconds: 5);
    if (item['media_type'] == 'video') {
      final c = VideoPlayerController.networkUrl(
          Uri.parse(item['media_url'].toString()));
      try {
        await c.initialize();
        if (token != _token || !mounted) {
          await c.dispose();
          return;
        }
        final totalMs = c.value.duration.inMilliseconds;
        final trimStart =
            (item['video_trim_start_ms'] as num?)?.toInt() ?? 0;
        final trimEnd = (item['video_trim_end_ms'] as num?)?.toInt() ?? 0;
        final startMs =
            totalMs > 0 ? trimStart.clamp(0, totalMs - 1).toInt() : 0;
        final endMs =
            (trimEnd > startMs && trimEnd <= totalMs) ? trimEnd : totalMs;
        if (startMs > 0) {
          await c.seekTo(Duration(milliseconds: startMs));
        }
        final effMs = math.max(500, endMs - startMs);
        d = Duration(milliseconds: effMs);
        _video = c;
      } catch (_) {
        await c.dispose();
        if (token != _token || !mounted) return;
      }
    } else {
      try {
        final url = item['media_url'].toString();
        await precacheImage(NetworkImage(url), context)
            .timeout(const Duration(seconds: 12));
      } catch (_) {}
      if (token != _token || !mounted) return;
    }

    if (token != _token || !mounted) return;
    _anim.duration = d;
    setState(() => _ready = true);
    if (!_away) {
      _video?.play();
      _anim.forward(from: 0);
    }
  }

  void _next() {
    if (_index < _items.length - 1) {
      _start(_index + 1);
    } else {
      _close();
    }
  }

  void _prev() => _start(_index > 0 ? _index - 1 : 0);

  void _close() {
    if (mounted) Navigator.of(context).pop();
  }

  void _hold(bool on) {
    if (on) {
      _anim.stop();
      _video?.pause();
    } else if (_ready && !_away) {
      _video?.play();
      _anim.forward();
    }
  }

  Future<void> _openProfile() async {
    _away = true;
    _hold(true);
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => ProfileScreen(userId: widget.authorId),
    ));
    if (!mounted) return;
    _away = false;
    _hold(false);
  }

  Future<void> _delete() async {
    _hold(true);
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        backgroundColor: _dark,
        title: const Text('Delete this status?',
            style: TextStyle(color: Colors.white)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(d).pop(false),
            child: const Text('Cancel', style: TextStyle(color: Colors.white)),
          ),
          TextButton(
            onPressed: () => Navigator.of(d).pop(true),
            child: const Text('Delete', style: TextStyle(color: _soft)),
          ),
        ],
      ),
    );
    if (ok != true) {
      _hold(false);
      return;
    }
    final item = _items[_index];
    try {
      await _sb.from('statuses').delete().eq('id', item['id']);
      try {
        final url = item['media_url'].toString();
        const marker = '/status-media/';
        final at = url.indexOf(marker);
        if (at != -1) {
          await _sb.storage
              .from('status-media')
              .remove([url.substring(at + marker.length)]);
        }
      } catch (_) {}
    } catch (_) {
      _snack('Could not delete the status.');
      _hold(false);
      return;
    }
    _items.removeAt(_index);
    if (_items.isEmpty) {
      _close();
    } else {
      _start(_index >= _items.length ? _items.length - 1 : _index);
    }
  }

  String _ago(String? iso) {
    final t = DateTime.tryParse(iso ?? '')?.toLocal();
    if (t == null) return '';
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return 'now';
    if (d.inMinutes < 60) return '${d.inMinutes}m ago';
    return '${d.inHours}h ago';
  }

  Widget _avatar() {
    final url =
        (_authorProfile?['avatar_url'] ?? widget.avatarUrl)?.toString();
    const empty = ColoredBox(
      color: Color(0xFF1C1C1C),
      child: Icon(Icons.person, color: _grey, size: 20),
    );
    return ClipOval(
      child: SizedBox(
        width: 34,
        height: 34,
        child: (url == null || url.isEmpty)
            ? empty
            : Image.network(url,
                fit: BoxFit.cover, errorBuilder: (c, e, s) => empty),
      ),
    );
  }

  String get _displayName {
    final p = _authorProfile;
    return (p?['display_name'] ?? p?['username'] ?? widget.name).toString();
  }

  Widget _overlaysFor(
    Map<String, dynamic> overlay,
    double w,
    double h,
  ) {
    final children = <Widget>[];

    final spots = overlay['blur_spots'];
    if (spots is List && spots.isNotEmpty) {
      for (final raw in spots) {
        if (raw is! Map) continue;
        final x = (raw['x'] as num?)?.toDouble() ?? 0.5;
        final y = (raw['y'] as num?)?.toDouble() ?? 0.5;
        final rFrac = (raw['r'] as num?)?.toDouble() ?? 0.16;
        final strength = (raw['s'] as num?)?.toDouble() ?? 45;
        final rPx = rFrac * w;
        final sigma = math.max(0.5, strength * 0.28);
        children.add(
          Positioned(
            left: x * w - rPx,
            top: y * h - rPx,
            width: rPx * 2,
            height: rPx * 2,
            child: ClipOval(
              child: BackdropFilter(
                filter: ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
                child: const SizedBox.expand(),
              ),
            ),
          ),
        );
      }
    }

    final text = (overlay['text'] ?? '').toString().trim();
    if (text.isNotEmpty) {
      final tp = overlay['text_pos'];
      double dx = 0.5;
      double dy = 0.72;
      if (tp is List && tp.length >= 2) {
        dx = (tp[0] as num).toDouble().clamp(0.05, 0.95);
        dy = (tp[1] as num).toDouble().clamp(0.05, 0.95);
      }
      final ts = (overlay['text_scale'] as num?)?.toDouble().clamp(0.5, 3.0) ??
          1.0;
      children.add(
        Align(
          alignment: Alignment(dx * 2 - 1, dy * 2 - 1),
          child: Transform.scale(
            scale: ts,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                text,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  shadows: [Shadow(blurRadius: 8, color: Colors.black)],
                ),
              ),
            ),
          ),
        ),
      );
    }

    final stickerUrl = overlay['sticker_url']?.toString();
    if (stickerUrl != null && stickerUrl.isNotEmpty) {
      final sp = overlay['sticker_pos'];
      double dx = 0.5;
      double dy = 0.5;
      if (sp is List && sp.length >= 2) {
        dx = (sp[0] as num).toDouble().clamp(0.05, 0.95);
        dy = (sp[1] as num).toDouble().clamp(0.05, 0.95);
      }
      final scale =
          (overlay['sticker_scale'] as num?)?.toDouble().clamp(0.08, 0.7) ??
              0.28;
      final stickerVideo = overlay['sticker_video'] == true;
      children.add(
        Align(
          alignment: Alignment(dx * 2 - 1, dy * 2 - 1),
          child: VStickerView(
            url: stickerUrl,
            video: stickerVideo,
            size: w * scale,
          ),
        ),
      );
    }

    if (children.isEmpty) return const SizedBox.shrink();
    return IgnorePointer(child: Stack(children: children));
  }

  Widget _media() {
    if (!_ready) {
      return const Center(
        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white54),
      );
    }
    final item = _items[_index];
    final screenSize = MediaQuery.of(context).size;
    final w = screenSize.width;
    final h = screenSize.height;
    final dpr = MediaQuery.of(context).devicePixelRatio;
    final cacheW = (w * dpr).clamp(360, 1440).round();

    final rawOverlay = item['overlay_json'];
    final overlay = rawOverlay is Map
        ? Map<String, dynamic>.from(rawOverlay)
        : const <String, dynamic>{};

    if (item['media_type'] == 'video') {
      final v = _video;
      if (v == null || !v.value.isInitialized) {
        return const Center(
          child: Icon(Icons.videocam_off_outlined, color: _grey, size: 40),
        );
      }
      final ar = v.value.aspectRatio;
      Widget sharp;
      if (ar <= 0.85) {
        sharp = SizedBox.expand(
          child: FittedBox(
            fit: BoxFit.cover,
            child: SizedBox(
              width: v.value.size.width,
              height: v.value.size.height,
              child: VideoPlayer(v),
            ),
          ),
        );
      } else {
        final mh = w / ar;
        sharp = Center(
          child: SizedBox(
            width: w,
            height: mh,
            child: VideoPlayer(v),
          ),
        );
      }

      return Stack(
        fit: StackFit.expand,
        children: [
          sharp,
          _overlaysFor(overlay, w, h),
        ],
      );
    }

    final url = item['media_url'].toString();
    final ratio = double.tryParse(item['media_ratio']?.toString() ?? '');
    Widget img;
    if (ratio != null && ratio <= 0.85) {
      img = SizedBox.expand(
        child: Image.network(
          url,
          fit: BoxFit.cover,
          cacheWidth: cacheW,
          loadingBuilder: (c, child, p) => p == null
              ? child
              : const Center(
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: Colors.white54),
                ),
          errorBuilder: (c, e, s) => const Center(
            child: Icon(Icons.broken_image_outlined, color: _grey, size: 40),
          ),
        ),
      );
    } else {
      img = Center(
        child: AspectRatio(
          aspectRatio: ratio ?? 1,
          child: Image.network(
            url,
            fit: BoxFit.contain,
            cacheWidth: cacheW,
            loadingBuilder: (c, child, p) => p == null
                ? child
                : const Center(
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white54),
                  ),
            errorBuilder: (c, e, s) => const Center(
              child:
                  Icon(Icons.broken_image_outlined, color: _grey, size: 40),
            ),
          ),
        ),
      );
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        img,
        _overlaysFor(overlay, w, h),
      ],
    );
  }

  Widget _bars() {
    return AnimatedBuilder(
      animation: _anim,
      builder: (context, _) => Row(
        children: [
          for (var i = 0; i < _items.length; i++)
            Expanded(
              child: Container(
                height: 2.5,
                margin: const EdgeInsets.symmetric(horizontal: 2),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: LinearProgressIndicator(
                    value: i < _index ? 1 : (i == _index ? _anim.value : 0),
                    backgroundColor: Colors.white24,
                    valueColor: const AlwaysStoppedAnimation(Colors.white),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _tapArea(VoidCallback go, int flex) => Expanded(
        flex: flex,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: go,
          onDoubleTapDown: (d) => _lastDoubleTapPos = d.globalPosition,
          onDoubleTap: widget.mine
              ? null
              : () => _toggleLike(forceLike: true, tapPos: _lastDoubleTapPos),
          onLongPressStart: (_) => _hold(true),
          onLongPressEnd: (_) => _hold(false),
        ),
      );

  Widget _circleBtn({
    required Widget iconChild,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 44,
        height: 44,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Colors.black45,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white24),
        ),
        child: iconChild,
      ),
    );
  }

  Widget _pill(
    IconData icon,
    String text, {
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: Colors.black54,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white24),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: Colors.white, size: 16),
            const SizedBox(width: 6),
            Text(
              text,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500),
            ),
          ],
        ),
      ),
    );
  }

  Widget _burstsLayer() {
    if (_bursts.isEmpty) return const SizedBox.shrink();
    return IgnorePointer(
      child: Stack(
        children: [
          for (final b in _bursts)
            Positioned(
              left: b.pos.dx - 45,
              top: b.pos.dy - 45,
              width: 90,
              height: 90,
              child: _HeartBurstWidget(
                key: ValueKey(b.id),
                onDone: () => _removeBurst(b.id),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        backgroundColor: Colors.black,
        body: Center(
          child:
              CircularProgressIndicator(strokeWidth: 2, color: Colors.white54),
        ),
      );
    }
    if (_items.isEmpty) {
      return Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          iconTheme: const IconThemeData(color: Colors.white),
        ),
        body: const Center(
          child: Text('No status to show.', style: TextStyle(color: _grey)),
        ),
      );
    }

    final item = _items[_index];
    final statusId = item['id'].toString();
    final caption = (item['caption'] ?? '').toString().trim();
    final liked = _likedIds.contains(statusId);
    final media = MediaQuery.of(context);
    final bottomInset = media.viewInsets.bottom;
    final badge = verifiedBadgeFor(_authorProfile, size: 15);

    return Scaffold(
      backgroundColor: Colors.black,
      resizeToAvoidBottomInset: false,
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onVerticalDragEnd: (d) {
          final v = d.primaryVelocity ?? 0;
          if (v < -250) {
            if (widget.mine) {
              _showViewers(statusId);
            } else {
              _openReplySheet();
            }
          } else if (v > 250) {
            _close();
          }
        },
        child: SizedBox.expand(
          child: Stack(
            children: [
              Positioned.fill(child: _media()),
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.black54,
                          Colors.transparent,
                          Colors.transparent,
                          Colors.black54,
                        ],
                        stops: const [0, 0.18, 0.72, 1],
                      ),
                    ),
                  ),
                ),
              ),
              Positioned.fill(
                child: Row(
                  children: [
                    _tapArea(_prev, 1),
                    _tapArea(_next, 2),
                  ],
                ),
              ),
              Positioned.fill(child: _burstsLayer()),
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _bars(),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          IconButton(
                            onPressed: _close,
                            icon: const Icon(Icons.chevron_left,
                                color: Colors.white, size: 28),
                          ),
                          GestureDetector(
                            onTap: _openProfile,
                            child: _avatar(),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: GestureDetector(
                              onTap: _openProfile,
                              behavior: HitTestBehavior.opaque,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Row(
                                    children: [
                                      Flexible(
                                        child: Text(
                                          _displayName,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 15,
                                              fontWeight: FontWeight.w600),
                                        ),
                                      ),
                                      if (badge != null)
                                        Padding(
                                          padding:
                                              const EdgeInsets.only(left: 4),
                                          child: badge,
                                        ),
                                    ],
                                  ),
                                  Text(
                                    _ago(item['created_at']?.toString()),
                                    style: const TextStyle(
                                        color: Colors.white70, fontSize: 12),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          PopupMenuButton<String>(
                            icon: const Icon(Icons.more_vert,
                                color: Colors.white),
                            color: const Color(0xFF1A1A1A),
                            onSelected: (v) async {
                              if (v == 'copy') {
                                await vCopyLink(
                                    context, vStatusLink(widget.authorId));
                              } else if (v == 'share') {
                                await vShareLink(
                                    context, vStatusLink(widget.authorId),
                                    subject: '$_displayName on V');
                              } else if (v == 'delete' && widget.mine) {
                                await _delete();
                              }
                            },
                            itemBuilder: (_) => [
                              const PopupMenuItem(
                                value: 'copy',
                                child: Text('Copy link',
                                    style: TextStyle(color: Colors.white)),
                              ),
                              const PopupMenuItem(
                                value: 'share',
                                child: Text('Share externally',
                                    style: TextStyle(color: Colors.white)),
                              ),
                              if (widget.mine)
                                const PopupMenuItem(
                                  value: 'delete',
                                  child: Text('Delete status',
                                      style: TextStyle(color: Colors.redAccent)),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: bottomInset > 0 ? bottomInset : media.padding.bottom,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (caption.isNotEmpty)
                      Container(
                        width: double.infinity,
                        color: Colors.black38,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 20, vertical: 10),
                        child: VRichText(
                          caption,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 15.5,
                              height: 1.35),
                        ),
                      ),
                    SizedBox(
                      height: 76,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          if (widget.mine)
                            Positioned(
                              left: 16,
                              top: 6,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  _pill(
                                    Icons.visibility_outlined,
                                    '$_views ${_views == 1 ? 'view' : 'views'}',
                                    onTap: () => _showViewers(statusId),
                                  ),
                                  const SizedBox(width: 8),
                                  _pill(
                                    Icons.favorite_rounded,
                                    '$_likes ${_likes == 1 ? 'like' : 'likes'}',
                                    onTap: () => _showLikes(statusId),
                                  ),
                                ],
                              ),
                            ),
                          Positioned(
                            bottom: 8,
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () {
                                if (widget.mine) {
                                  _showViewers(statusId);
                                } else {
                                  _openReplySheet();
                                }
                              },
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                      Icons.keyboard_arrow_up_rounded,
                                      color: Colors.white,
                                      size: 22),
                                  Text(
                                    widget.mine
                                        ? 'Swipe up for views'
                                        : 'Swipe up to reply',
                                    style: const TextStyle(
                                        color: Colors.white70,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w500),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          Positioned(
                            right: 16,
                            bottom: 8,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (!widget.mine) ...[
                                  _circleBtn(
                                    iconChild: Icon(
                                      liked
                                          ? Icons.favorite_rounded
                                          : Icons.favorite_border_rounded,
                                      color: liked ? _blue : Colors.white,
                                      size: 23,
                                    ),
                                    onTap: () => _toggleLike(),
                                  ),
                                  const SizedBox(width: 10),
                                ],
                                _circleBtn(
                                  iconChild: Transform.flip(
                                    flipX: true,
                                    child: const Icon(
                                      Icons.reply_rounded,
                                      color: Colors.white,
                                      size: 23,
                                    ),
                                  ),
                                  onTap: _showFriendsSheet,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HeartBurstWidget extends StatefulWidget {
  const _HeartBurstWidget({super.key, required this.onDone});
  final VoidCallback onDone;

  @override
  State<_HeartBurstWidget> createState() => _HeartBurstWidgetState();
}

class _HeartBurstWidgetState extends State<_HeartBurstWidget>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 850),
  );

  @override
  void initState() {
    super.initState();
    _c.addStatusListener((s) {
      if (s == AnimationStatus.completed) widget.onDone();
    });
    _c.forward();
  }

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
        final popT = t / 0.3 > 1.0 ? 1.0 : t / 0.3;
        final pop = Curves.easeOutBack.transform(popT);
        final scale = 0.3 + 0.9 * pop;
        final settle = t < 0.3 ? 0.0 : (t - 0.3) / 0.7;
        final rise = -46.0 * settle;
        final fade = settle < 0.5 ? 1.0 : 1.0 - (settle - 0.5) * 2.0;
        return Opacity(
          opacity: fade < 0.0 ? 0.0 : fade,
          child: Transform.translate(
            offset: Offset(0, rise),
            child: Transform.scale(
              scale: scale,
              child: const Icon(
                Icons.favorite_rounded,
                size: 90,
                color: _blue,
                shadows: [Shadow(blurRadius: 24, color: Colors.black54)],
              ),
            ),
          ),
        );
      },
    );
  }
}