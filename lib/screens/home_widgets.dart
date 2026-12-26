import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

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

void vToast(BuildContext context, String msg) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: const Color(0xFF1A1A1A),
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
    double labelSize = 12,
    Widget? badge,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.only(right: 14),
        child: SizedBox(
          width: 68,
          child: Column(
            children: [
              circle,
              const SizedBox(height: 6),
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
                    const SizedBox(width: 3),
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
        width: 64,
        height: 64,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            GestureDetector(
              onTap: live ? open : () => create(context),
              child: live
                  ? _StatusRing(child: VAvatar(url: myAvatarUrl, size: 54))
                  : Container(
                      width: 64,
                      height: 64,
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: const Color(0xFF1C1C1C),
                        border: Border.all(
                            color: const Color(0xFF5A5A5A), width: 1.5),
                      ),
                      child: VAvatar(url: myAvatarUrl, size: 54),
                    ),
            ),
            Positioned(
              right: -3,
              bottom: -3,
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
      labelSize: 11,
    );
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 100,
      child: FutureBuilder<List<Map<String, dynamic>>>(
        future: statuses,
        builder: (context, snap) {
          final all = snap.data ?? [];
          final live = all.any((s) => s['author_id'].toString() == _me);
          final others =
              all.where((s) => s['author_id'].toString() != _me).toList();

          return ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.only(left: 16, top: 4),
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
      _StatusRing(child: VAvatar(url: avatar, size: 58)),
      name,
      () => view(context,
          authorId: s['author_id'].toString(),
          name: name,
          avatar: avatar,
          mine: false),
      badge: verifiedBadgeFor(p, size: 11),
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
                          backgroundColor: Colors.white,
                          foregroundColor: Colors.black,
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

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _busy || _pending ? null : _join,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: _member ? const Color(0xFF1B1F27) : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: _member || _pending ? _lineSoft : Colors.white,
          ),
        ),
        child: Text(
          _busy ? '...' : label,
          style: TextStyle(
            color: _member || _pending ? _soft : Colors.black,
            fontSize: 12,
            fontWeight: FontWeight.w700,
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
          map[e.key.toString()] = v is num ? v.toInt() : int.tryParse('$v') ?? 0;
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
                    child: Icon(Icons.check_circle, color: Colors.white, size: 14),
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
                      backgroundColor: Colors.white,
                      foregroundColor: Colors.black,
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
  });

  final Map<String, dynamic> post;
  final bool mine;
  final Future<void> Function() onChanged;
  final bool hideHeader;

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
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(d).pop(true),
            child: const Text('Delete'),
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

  Future<void> _menu(BuildContext context) async {
    final pending = post['_pending'] == true;
    final link = vPostLink(post['id'].toString());
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF111111),
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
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
            else if (mine) ...[
              ListTile(
                leading: const Icon(Icons.link_rounded, color: Colors.white),
                title: const Text('Copy link',
                    style: TextStyle(color: Colors.white)),
                onTap: () {
                  Navigator.of(sheet).pop();
                  vCopyLink(context, link);
                },
              ),
              ListTile(
                leading: const Icon(Icons.share_outlined, color: Colors.white),
                title: const Text('Share',
                    style: TextStyle(color: Colors.white)),
                onTap: () {
                  Navigator.of(sheet).pop();
                  vShareLink(context, link, subject: 'Check this post on V');
                },
              ),
              ListTile(
                leading: const Icon(Icons.delete_outline, color: Colors.white70),
                title: const Text('Delete post',
                    style: TextStyle(color: Colors.white70)),
                onTap: () {
                  Navigator.of(sheet).pop();
                  _delete(context);
                },
              ),
            ] else ...[
              ListTile(
                leading: const Icon(Icons.link_rounded, color: Colors.white),
                title: const Text('Copy link',
                    style: TextStyle(color: Colors.white)),
                onTap: () {
                  Navigator.of(sheet).pop();
                  vCopyLink(context, link);
                },
              ),
              ListTile(
                leading: const Icon(Icons.share_outlined, color: Colors.white),
                title: const Text('Share',
                    style: TextStyle(color: Colors.white)),
                onTap: () {
                  Navigator.of(sheet).pop();
                  vShareLink(context, link, subject: 'Check this post on V');
                },
              ),
              ListTile(
                leading: const Icon(Icons.flag_outlined, color: Colors.white),
                title: const Text('Report',
                    style: TextStyle(color: Colors.white)),
                onTap: () {
                  Navigator.of(sheet).pop();
                  vToast(context, 'Reporting is coming soon');
                },
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pending = post['_pending'] == true;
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
            ? const VerifiedBadge(size: 15)
            : null)
        : verifiedBadgeFor(profile, size: 15);
    final body = (post['body'] ?? '').toString();
    final postType = (post['post_type'] ?? 'normal').toString();
    final urls = List<String>.from(post['image_urls'] ?? const []);
    final videoUrl = (post['video_url'] ?? '').toString();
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
      return _PostMedia(urls: urls, wrap: wrap);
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
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (cm['is_verified'] == true) ...[
                      const SizedBox(width: 4),
                      const VerifiedBadge(size: 15),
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
              const SizedBox(height: 2),
              _CommunityJoinButton(
                communityId: communityId ?? '',
                isPrivate: isPrivate,
                initialMember: post['community_is_member'] == true,
                initialPending: post['community_request_pending'] == true,
              ),
            ],
          ),
        ],
      );
    }

    Widget regularHeader() {
      return Row(
        children: [
          GestureDetector(
            onTap: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) =>
                  ProfileScreen(userId: post['author_id'].toString()),
            )),
            child: VAvatar(url: avatarUrl, size: 40),
          ),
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
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (badge != null) ...[
                      const SizedBox(width: 3),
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
  const _PostMedia({required this.urls, required this.wrap});
  final List<String> urls;
  final TileWrap wrap;

  static const double forcedRatio = 4 / 5;

  Widget _tile(int i) => wrap(
        i,
        SizedBox.expand(
          child: _NetImg(urls[i]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    if (urls.isEmpty) return const SizedBox.shrink();

    Widget grid;
    switch (urls.length) {
      case 1:
        grid = _tile(0);
        break;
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
      aspectRatio: forcedRatio,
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