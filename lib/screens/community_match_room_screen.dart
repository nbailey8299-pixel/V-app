// community_match_room_screen.dart
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'home_widgets.dart' show VAvatar, vToast;
import 'verified_badge.dart';

const _bg = Color(0xFF000000);
const _card = Color(0xFF121212);
const _card2 = Color(0xFF161616);
const _line = Color(0xFF242424);
const _grey = Color(0xFF8A8A8A);
const _soft = Color(0xFFD5DAE3);
const _red = Color(0xFFF43F5E);
const _gold = Color(0xFFE0A24A);
const _green = Color(0xFF3DDC84);
const _blue = Color(0xFF4F8FE8);

class CommunityMatchRoomScreen extends StatefulWidget {
  const CommunityMatchRoomScreen({
    super.key,
    required this.postId,
  });

  final String postId;

  @override
  State<CommunityMatchRoomScreen> createState() =>
      _CommunityMatchRoomScreenState();
}

class _CommunityMatchRoomScreenState
    extends State<CommunityMatchRoomScreen> {
  final _sb = Supabase.instance.client;
  final _commentCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();

  StreamSubscription<dynamic>? _playerSub;
  StreamSubscription<dynamic>? _commentSub;
  StreamSubscription<dynamic>? _challengeSub;

  bool _loading = true;
  String? _error;

  Map<String, dynamic>? _challenge;
  Map<String, dynamic> _fromComm = {};
  Map<String, dynamic> _toComm = {};
  List<Map<String, dynamic>> _players = [];
  List<Map<String, dynamic>> _comments = [];
  final Map<String, Map<String, dynamic>> _profiles = {};

  bool _isRef = false;
  bool _isAdminFrom = false;
  bool _isAdminTo = false;
  bool _canEditRules = false;

  String _mode = 'spectator'; // spectator | captain | ref
  bool _sendingComment = false;
  String? _pendingImageUrl;
  bool _uploadingImage = false;

  String get _me => _sb.auth.currentUser?.id ?? '';

  String get _modTitle {
    final t = (_challenge?['moderator_title'] ?? 'Host').toString().trim();
    if (t.isEmpty || t.toLowerCase() == 'referee') return 'Host';
    return t;
  }

  String get _fromId => (_challenge?['from_community_id'] ?? '').toString();
  String get _toId => (_challenge?['to_community_id'] ?? '').toString();

  bool get _ended => _challenge?['ended_at'] != null;

  bool _isSideAdmin(String cid) => cid == _fromId ? _isAdminFrom : _isAdminTo;

  bool _canCallOutSide(String cid) {
    if (_ended) return false;
    if (_mode == 'ref') return _isRef;
    if (_mode == 'captain') return _isSideAdmin(cid);
    return false;
  }

  bool get _canScoreNow => _mode == 'ref' && _isRef && !_ended;

  bool _canRemovePlayer(String cid, String uid) {
    if (_ended) return false;
    if (_mode != 'captain') return false;
    if (!_isSideAdmin(cid)) return false;
    if (uid == _me) return false;
    return true;
  }

  int _totalFor(String communityId) {
    var sum = 0;
    for (final p in _players) {
      if (p['community_id']?.toString() == communityId) {
        sum += (p['points'] as num?)?.toInt() ?? 0;
      }
    }
    return sum;
  }

  List<Map<String, dynamic>> _sidePlayers(String communityId) {
    final list = _players
        .where((p) => p['community_id']?.toString() == communityId)
        .toList();
    int rank(String r) => r == 'captain' ? 0 : (r == 'star' ? 1 : 2);
    list.sort((a, b) {
      final r = rank(a['slot_role'].toString())
          .compareTo(rank(b['slot_role'].toString()));
      if (r != 0) return r;
      return (a['created_at'] ?? '')
          .toString()
          .compareTo((b['created_at'] ?? '').toString());
    });
    return list;
  }

  List<Map<String, dynamic>> get _speakers {
    final out = <String, Map<String, dynamic>>{};
    for (final p in _players) {
      if (p['eliminated'] == true) continue;
      final uid = p['user_id'].toString();
      out[uid] = {
        'user_id': uid,
        'role': p['slot_role'] == 'captain' ? 'Captain' : 'Player',
      };
    }
    final refId = _challenge?['referee_id']?.toString();
    if (refId != null && refId.isNotEmpty) {
      out[refId] = {'user_id': refId, 'role': _modTitle};
    }
    return out.values.toList();
  }

  @override
  void initState() {
    super.initState();
    _boot();
  }

  @override
  void dispose() {
    _playerSub?.cancel();
    _commentSub?.cancel();
    _challengeSub?.cancel();
    _commentCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _boot() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await _loadAll();
      _subscribeRealtime();
      if (mounted) setState(() => _loading = false);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _loading = false;
        });
      }
    }
  }

  Future<void> _loadAll() async {
    final ch = await _sb
        .from('community_challenges')
        .select()
        .eq('post_id', widget.postId)
        .maybeSingle();
    if (ch == null) throw 'Challenge not found';
    _challenge = Map<String, dynamic>.from(ch as Map);

    final cids = [_fromId, _toId].where((e) => e.isNotEmpty).toList();
    if (cids.isNotEmpty) {
      final comms = await _sb
          .from('communities')
          .select('id, name, avatar_url, is_verified')
          .inFilter('id', cids);
      for (final c in comms) {
        final m = Map<String, dynamic>.from(c as Map);
        if (m['id'].toString() == _fromId) _fromComm = m;
        if (m['id'].toString() == _toId) _toComm = m;
      }
      try {
        final ov = await _sb
            .from('community_overview')
            .select('id, member_count')
            .inFilter('id', cids);
        for (final o in ov) {
          final m = Map<String, dynamic>.from(o as Map);
          if (m['id'].toString() == _fromId) {
            _fromComm['member_count'] = m['member_count'];
          }
          if (m['id'].toString() == _toId) {
            _toComm['member_count'] = m['member_count'];
          }
        }
      } catch (_) {}
    }

    final pRows = await _sb
        .from('community_challenge_players')
        .select()
        .eq('post_id', widget.postId)
        .order('created_at');
    _players = [for (final r in pRows) Map<String, dynamic>.from(r as Map)];

    final cRows = await _sb
        .from('community_challenge_comments')
        .select()
        .eq('post_id', widget.postId)
        .order('created_at', ascending: true);
    _comments = [for (final r in cRows) Map<String, dynamic>.from(r as Map)];

    await _loadProfiles([
      for (final p in _players) p['user_id'].toString(),
      for (final c in _comments) c['user_id'].toString(),
      if ((_challenge?['referee_id'] ?? '').toString().isNotEmpty)
        _challenge!['referee_id'].toString(),
    ]);

    await _checkPermissions();
  }

  Future<void> _loadProfiles(Iterable<String> ids) async {
    final missing = ids
        .where((i) => i.isNotEmpty && !_profiles.containsKey(i))
        .toSet()
        .toList();
    if (missing.isEmpty) return;
    try {
      final rows = await _sb
          .from('profiles')
          .select(
              'id, username, display_name, avatar_url, is_verified, account_type, paid_verified_until')
          .inFilter('id', missing);
      for (final r in rows) {
        final m = Map<String, dynamic>.from(r as Map);
        _profiles[m['id'].toString()] = m;
      }
    } catch (_) {}
  }

  Future<void> _checkPermissions() async {
    try {
      final r = await _sb.rpc('challenge_is_ref', params: {
        'p_post_id': widget.postId,
      });
      _isRef = r == true;
    } catch (_) {
      _isRef = false;
    }
    if (_fromId.isNotEmpty) {
      try {
        final r = await _sb.rpc('challenge_is_side_admin', params: {
          'p_post_id': widget.postId,
          'p_community_id': _fromId,
        });
        _isAdminFrom = r == true;
      } catch (_) {
        _isAdminFrom = false;
      }
    }
    if (_toId.isNotEmpty) {
      try {
        final r = await _sb.rpc('challenge_is_side_admin', params: {
          'p_post_id': widget.postId,
          'p_community_id': _toId,
        });
        _isAdminTo = r == true;
      } catch (_) {
        _isAdminTo = false;
      }
    }
    _canEditRules = _isRef || _isAdminFrom || _isAdminTo;

    if (_isRef) {
      _mode = 'ref';
    } else if (_isAdminFrom || _isAdminTo) {
      _mode = 'captain';
    } else {
      _mode = 'spectator';
    }
  }

  void _subscribeRealtime() {
    _challengeSub?.cancel();
    _challengeSub = _sb
        .from('community_challenges')
        .stream(primaryKey: ['post_id'])
        .eq('post_id', widget.postId)
        .listen((rows) {
      if (!mounted || rows.isEmpty) return;
      setState(() {
        _challenge = Map<String, dynamic>.from(rows.first as Map);
      });
    }, onError: (_) {});

    _playerSub?.cancel();
    _playerSub = _sb
        .from('community_challenge_players')
        .stream(primaryKey: ['id'])
        .eq('post_id', widget.postId)
        .listen((rows) {
      if (!mounted) return;
      setState(() {
        _players = [for (final r in rows) Map<String, dynamic>.from(r as Map)];
      });
      _loadProfiles(rows.map((e) => e['user_id'].toString()));
    }, onError: (_) {});

    _commentSub?.cancel();
    _commentSub = _sb
        .from('community_challenge_comments')
        .stream(primaryKey: ['id'])
        .eq('post_id', widget.postId)
        .order('created_at', ascending: true)
        .listen((rows) {
      if (!mounted) return;
      setState(() {
        _comments = [for (final r in rows) Map<String, dynamic>.from(r as Map)];
      });
      _loadProfiles(rows.map((e) => e['user_id'].toString()));
    }, onError: (_) {});
  }

  String _nameOf(String id) {
    final p = _profiles[id];
    return (p?['display_name'] ?? p?['username'] ?? 'V user').toString();
  }

  String _handleOf(String id) {
    final p = _profiles[id];
    return (p?['username'] ?? 'user').toString();
  }

  String _timeAgo(String? iso) {
    if (iso == null) return '';
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return '';
    final d = DateTime.now().difference(dt);
    if (d.inMinutes < 1) return 'now';
    if (d.inMinutes < 60) return '${d.inMinutes}m ago';
    if (d.inHours < 24) return '${d.inHours}h ago';
    return '${d.inDays}d ago';
  }

  Future<void> _adjustPoints(String playerId, int delta) async {
    if (!_isRef) {
      vToast(context, 'Only the $_modTitle can adjust points');
      return;
    }
    try {
      await _sb.rpc('challenge_adjust_points', params: {
        'p_player_id': playerId,
        'p_delta': delta,
      });
    } catch (e) {
      if (mounted) vToast(context, 'Could not update points');
    }
  }

  Future<void> _toggleEliminated(Map<String, dynamic> p) async {
    if (!_isRef) {
      vToast(context, 'Only the $_modTitle can eliminate players');
      return;
    }
    final elim = p['eliminated'] != true;
    try {
      await _sb.rpc('challenge_set_eliminated', params: {
        'p_player_id': p['id'],
        'p_eliminated': elim,
      });
    } catch (_) {
      if (mounted) vToast(context, 'Could not update player');
    }
  }

  Future<void> _removePlayer(String playerId) async {
    try {
      await _sb.rpc('challenge_remove_player', params: {
        'p_player_id': playerId,
      });
    } catch (_) {
      if (mounted) vToast(context, 'Could not remove player');
    }
  }

  Future<void> _callOutPlayer(String communityId) async {
    if (!_canCallOutSide(communityId)) {
      vToast(context, 'Not allowed in this view');
      return;
    }
    if (_ended) {
      vToast(context, 'Match has ended');
      return;
    }

    final rows = await _sb
        .from('community_members')
        .select('user_id, profiles!user_id(username, display_name, avatar_url)')
        .eq('community_id', communityId)
        .eq('status', 'active');

    final existing = {for (final p in _players) p['user_id'].toString()};

    final candidates = <Map<String, dynamic>>[];
    for (final r in rows) {
      final uid = r['user_id'].toString();
      if (existing.contains(uid)) continue;
      final pr = r['profiles'] as Map?;
      candidates.add({
        'user_id': uid,
        'username': pr?['username']?.toString() ?? 'user',
        'display_name': pr?['display_name']?.toString() ?? 'Member',
        'avatar_url': pr?['avatar_url']?.toString(),
      });
    }

    if (!mounted) return;
    if (candidates.isEmpty) {
      vToast(context, 'All active members are already in the lineup.');
      return;
    }

    final picked = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      backgroundColor: _card2,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: SizedBox(
          height: MediaQuery.of(ctx).size.height * 0.6,
          child: Column(
            children: [
              const SizedBox(height: 14),
              Text('Call out Player',
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              Expanded(
                child: ListView.builder(
                  itemCount: candidates.length,
                  itemBuilder: (_, i) {
                    final c = candidates[i];
                    return ListTile(
                      leading: VAvatar(
                          url: c['avatar_url']?.toString(), size: 36),
                      title: Text(c['display_name'].toString(),
                          style: const TextStyle(
                              color: Colors.white, fontSize: 14)),
                      subtitle: Text('@${c['username']}',
                          style:
                              const TextStyle(color: _grey, fontSize: 11.5)),
                      trailing: const Icon(Icons.add_circle_outline,
                          color: Colors.white, size: 20),
                      onTap: () => Navigator.pop(ctx, c),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (picked == null) return;

    final slotRole = _sidePlayers(communityId)
            .any((e) => e['slot_role'] == 'captain')
        ? 'star'
        : 'captain';

    try {
      await _sb.rpc('challenge_call_player', params: {
        'p_post_id': widget.postId,
        'p_community_id': communityId,
        'p_user_id': picked['user_id'],
        'p_slot_role': slotRole,
      });
    } catch (e) {
      if (mounted) vToast(context, 'Could not add player');
    }
  }

  Future<void> _assignHost() async {
    if (!(_canEditRules || _isRef)) {
      vToast(context,
          'Only community admins or V Admin can assign a ${_modTitle}');
      return;
    }

    // Load members of both communities
    List<Map<String, dynamic>> candidates = [];
    try {
      final ids = [_fromId, _toId].where((e) => e.isNotEmpty).toList();
      if (ids.isNotEmpty) {
        final rows = await _sb
            .from('community_members')
            .select(
                'user_id, community_id, profiles!user_id(username, display_name, avatar_url)')
            .inFilter('community_id', ids)
            .eq('status', 'active');
        final seen = <String>{};
        for (final r in rows) {
          final uid = r['user_id'].toString();
          if (!seen.add(uid)) continue;
          final pr = r['profiles'] as Map?;
          final cid = r['community_id'].toString();
          final commName = cid == _fromId
              ? (_fromComm['name'] ?? 'Team A').toString()
              : (_toComm['name'] ?? 'Team B').toString();
          candidates.add({
            'user_id': uid,
            'username': pr?['username']?.toString() ?? 'user',
            'display_name': pr?['display_name']?.toString() ?? 'Member',
            'avatar_url': pr?['avatar_url']?.toString(),
            'community': commName,
          });
        }
      }
    } catch (_) {}

    if (!mounted) return;

    final titleCtrl = TextEditingController(text: _modTitle);
    String search = '';

    final picked = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      backgroundColor: _card2,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          final filtered = search.trim().isEmpty
              ? candidates
              : candidates
                  .where((c) =>
                      (c['display_name'] ?? '')
                          .toString()
                          .toLowerCase()
                          .contains(search.trim().toLowerCase()) ||
                      (c['username'] ?? '')
                          .toString()
                          .toLowerCase()
                          .contains(search.trim().toLowerCase()))
                  .toList();
          return SafeArea(
            child: Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(ctx).viewInsets.bottom,
              ),
              child: SizedBox(
                height: MediaQuery.of(ctx).size.height * 0.72,
                child: Column(
                  children: [
                    const SizedBox(height: 12),
                    Text('Assign ${_modTitle}',
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w700)),
                    const SizedBox(height: 10),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: TextField(
                        controller: titleCtrl,
                        style: const TextStyle(
                            color: Colors.white, fontSize: 14),
                        decoration: InputDecoration(
                          labelText: 'Title (Host / Judge)',
                          labelStyle: const TextStyle(color: _grey),
                          filled: true,
                          fillColor: _card,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Container(
                        height: 40,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(
                          color: _card,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: _line),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.search, color: _grey, size: 18),
                            const SizedBox(width: 8),
                            Expanded(
                              child: TextField(
                                onChanged: (v) =>
                                    setLocal(() => search = v),
                                style: const TextStyle(
                                    color: Colors.white, fontSize: 14),
                                decoration: const InputDecoration(
                                  hintText: 'Search members...',
                                  hintStyle:
                                      TextStyle(color: _grey, fontSize: 13),
                                  border: InputBorder.none,
                                  isDense: true,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: filtered.isEmpty
                          ? const Center(
                              child: Text('No members found.',
                                  style: TextStyle(color: _grey)),
                            )
                          : ListView.builder(
                              itemCount: filtered.length,
                              itemBuilder: (_, i) {
                                final c = filtered[i];
                                final currentRef =
                                    (_challenge?['referee_id'] ?? '')
                                            .toString() ==
                                        c['user_id'].toString();
                                return ListTile(
                                  leading: VAvatar(
                                      url: c['avatar_url']?.toString(),
                                      size: 38),
                                  title: Text(
                                    c['display_name'].toString(),
                                    style: const TextStyle(
                                        color: Colors.white, fontSize: 14),
                                  ),
                                  subtitle: Text(
                                    '@${c['username']} • ${c['community']}',
                                    style: const TextStyle(
                                        color: _grey, fontSize: 11.5),
                                  ),
                                  trailing: currentRef
                                      ? const Icon(Icons.check_circle,
                                          color: _green, size: 20)
                                      : const Icon(Icons.chevron_right,
                                          color: _grey),
                                  onTap: () =>
                                      Navigator.pop(ctx, c),
                                );
                              },
                            ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                      child: Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => Navigator.pop(ctx, null),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.white,
                                side: const BorderSide(color: _line),
                              ),
                              child: const Text('Cancel'),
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
        },
      ),
    );

    final title = titleCtrl.text.trim().isEmpty
        ? 'Host'
        : titleCtrl.text.trim();
    titleCtrl.dispose();

    if (picked == null) return;

    try {
      await _sb.rpc('challenge_assign_referee', params: {
        'p_post_id': widget.postId,
        'p_referee_id': picked['user_id'],
        'p_moderator_title': title,
      });
      await _loadAll();
      if (mounted) setState(() {});
      vToast(context, '$_modTitle assigned');
    } catch (_) {
      if (mounted) vToast(context, 'Could not assign host');
    }
  }

  Future<void> _lockAndEnd() async {
    if (!_isRef) {
      vToast(context, 'Only the $_modTitle can lock & end the match');
      return;
    }
    if (_ended) return;

    final aName = (_fromComm['name'] ?? 'Team A').toString();
    final bName = (_toComm['name'] ?? 'Team B').toString();
    final aScore = _totalFor(_fromId);
    final bScore = _totalFor(_toId);

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _card2,
        title: const Text('Lock & End Match?',
            style: TextStyle(color: Colors.white, fontSize: 17)),
        content: Text(
          'Final score: $aName ($aScore pts) vs $bName ($bScore pts). This cannot be undone.',
          style: const TextStyle(color: _grey, fontSize: 13, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel', style: TextStyle(color: _grey)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
                backgroundColor: Colors.white, foregroundColor: Colors.black),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Confirm Lock'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    try {
      await _sb.rpc('challenge_lock_match', params: {
        'p_post_id': widget.postId,
      });
      await _loadAll();
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) vToast(context, 'Could not lock match');
    }
  }

  Future<void> _openRulesSheet() async {
    final rulesMap = (_challenge?['rules_format'] as Map?) ?? const {};
    final rule1 = (rulesMap['format_rule'] ??
            'Call of Duty Mobile • 3v3 / 4v4 Custom Room. First team to win 2 maps takes the challenge.')
        .toString();
    final rule2 = (rulesMap['authority_rule'] ??
            'The assigned neutral $_modTitle controls live scoring, can eliminate rule-breakers, and locks the final match result.')
        .toString();
    final rule3 = (rulesMap['fair_play_rule'] ??
            'No emulators, hacks, or unverified subs. Screenshot proof must be uploaded in the comments if a dispute arises.')
        .toString();

    final game =
        (_challenge?['match_game'] ?? 'Call of Duty: Mobile').toString();
    final format = (_challenge?['match_format'] ?? 'BO3').toString();

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: _card2,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text('RULES & FORMAT',
                          style: TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.6)),
                    ),
                    if (_canEditRules && !_ended)
                      TextButton(
                        onPressed: () {
                          Navigator.pop(ctx);
                          _editRulesDialog(game, format, rule1, rule2, rule3);
                        },
                        child: const Text('Edit Rules',
                            style: TextStyle(color: _blue, fontSize: 13)),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                _ruleBox('Format: $format ($game)', rule1),
                const SizedBox(height: 10),
                _ruleBox('$_modTitle Authority', rule2),
                const SizedBox(height: 10),
                _ruleBox('Fair Play & Disconnects', rule3),
                if (_ended) ...[
                  const SizedBox(height: 10),
                  const Text('Rules are locked because the match has ended.',
                      style: TextStyle(color: _grey, fontSize: 11.5)),
                ],
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  height: 44,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF222222),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Got it'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _ruleBox(String title, String body) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          Text(body,
              style: const TextStyle(
                  color: Colors.white70, fontSize: 12.5, height: 1.4)),
        ],
      ),
    );
  }

  Future<void> _editRulesDialog(
    String game,
    String format,
    String r1,
    String r2,
    String r3,
  ) async {
    final gameCtrl = TextEditingController(text: game);
    final formatCtrl = TextEditingController(text: format);
    final titleCtrl = TextEditingController(text: _modTitle);
    final r1Ctrl = TextEditingController(text: r1);
    final r2Ctrl = TextEditingController(text: r2);
    final r3Ctrl = TextEditingController(text: r3);

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _card2,
        title: const Text('Edit Rules & Format',
            style: TextStyle(color: Colors.white, fontSize: 17)),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: gameCtrl,
                style: const TextStyle(color: Colors.white, fontSize: 13.5),
                decoration: const InputDecoration(
                  labelText: 'Game',
                  labelStyle: TextStyle(color: _grey, fontSize: 12),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: formatCtrl,
                style: const TextStyle(color: Colors.white, fontSize: 13.5),
                decoration: const InputDecoration(
                  labelText: 'Format (e.g. BO3)',
                  labelStyle: TextStyle(color: _grey, fontSize: 12),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: titleCtrl,
                style: const TextStyle(color: Colors.white, fontSize: 13.5),
                decoration: const InputDecoration(
                  labelText: 'Host title (Host / Judge)',
                  labelStyle: TextStyle(color: _grey, fontSize: 12),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: r1Ctrl,
                maxLines: 2,
                style: const TextStyle(color: Colors.white, fontSize: 13),
                decoration: const InputDecoration(
                  labelText: 'Format rule',
                  labelStyle: TextStyle(color: _grey, fontSize: 12),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: r2Ctrl,
                maxLines: 2,
                style: const TextStyle(color: Colors.white, fontSize: 13),
                decoration: const InputDecoration(
                  labelText: 'Authority rule',
                  labelStyle: TextStyle(color: _grey, fontSize: 12),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: r3Ctrl,
                maxLines: 2,
                style: const TextStyle(color: Colors.white, fontSize: 13),
                decoration: const InputDecoration(
                  labelText: 'Fair play rule',
                  labelStyle: TextStyle(color: _grey, fontSize: 12),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel', style: TextStyle(color: _grey)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
                backgroundColor: Colors.white, foregroundColor: Colors.black),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );

    if (ok != true) {
      gameCtrl.dispose();
      formatCtrl.dispose();
      titleCtrl.dispose();
      r1Ctrl.dispose();
      r2Ctrl.dispose();
      r3Ctrl.dispose();
      return;
    }
    try {
      await _sb.rpc('challenge_update_rules', params: {
        'p_post_id': widget.postId,
        'p_match_game': gameCtrl.text.trim(),
        'p_match_format': formatCtrl.text.trim(),
        'p_moderator_title': titleCtrl.text.trim().isEmpty
            ? 'Host'
            : titleCtrl.text.trim(),
        'p_rules': {
          'format_rule': r1Ctrl.text.trim(),
          'authority_rule': r2Ctrl.text.trim(),
          'fair_play_rule': r3Ctrl.text.trim(),
        },
      });
      await _loadAll();
      if (mounted) setState(() {});
      vToast(context, 'Rules updated');
    } catch (_) {
      if (mounted) vToast(context, 'Could not save rules');
    } finally {
      gameCtrl.dispose();
      formatCtrl.dispose();
      titleCtrl.dispose();
      r1Ctrl.dispose();
      r2Ctrl.dispose();
      r3Ctrl.dispose();
    }
  }

  Future<void> _pickCommentImage() async {
    if (_uploadingImage) return;
    final x = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1200,
      imageQuality: 80,
    );
    if (x == null) return;
    setState(() => _uploadingImage = true);
    try {
      final bytes = await x.readAsBytes();
      final ext = x.name.toLowerCase().endsWith('.png') ? 'png' : 'jpg';
      final path =
          'challenges/${widget.postId}/${DateTime.now().millisecondsSinceEpoch}.$ext';
      await _sb.storage.from('community-media').uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(
              contentType: ext == 'png' ? 'image/png' : 'image/jpeg',
            ),
          );
      final url = _sb.storage.from('community-media').getPublicUrl(path);
      if (mounted) {
        setState(() {
          _pendingImageUrl = url;
          _uploadingImage = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _uploadingImage = false);
        vToast(context, 'Could not upload image');
      }
    }
  }

  Future<void> _sendComment() async {
    final text = _commentCtrl.text.trim();
    if (text.isEmpty && _pendingImageUrl == null) return;
    if (_sendingComment) return;

    setState(() => _sendingComment = true);
    try {
      await _sb.rpc('challenge_post_comment', params: {
        'p_post_id': widget.postId,
        'p_body': text,
        'p_image_url': _pendingImageUrl,
      });
      _commentCtrl.clear();
      if (mounted) {
        setState(() {
          _pendingImageUrl = null;
          _sendingComment = false;
        });
      }
      await Future.delayed(const Duration(milliseconds: 120));
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    } catch (_) {
      if (mounted) {
        setState(() => _sendingComment = false);
        vToast(context, 'Could not send comment');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _bg,
        elevation: 0,
        scrolledUnderElevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text('MATCH ROOM',
            style: TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.6)),
        actions: [
          if ((_mode == 'ref' && _isRef) ||
              (_mode == 'captain' && (_isAdminFrom || _isAdminTo)))
            IconButton(
              tooltip: 'Assign $_modTitle',
              onPressed: _assignHost,
              icon: const Icon(Icons.gavel_rounded, color: Colors.white),
            ),
          IconButton(
            onPressed: _boot,
            icon: const Icon(Icons.refresh, color: Colors.white),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: Colors.white))
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text('Could not load match room.\n$_error',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: _grey)),
                  ),
                )
              : Column(
                  children: [
                    _roleTabs(),
                    Expanded(
                      child: ListView(
                        controller: _scrollCtrl,
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                        children: [
                          _stageCard(),
                          const SizedBox(height: 14),
                          _stageAudioBar(),
                          const SizedBox(height: 14),
                          _lineupsSection(),
                          const SizedBox(height: 18),
                          _commentsSection(),
                        ],
                      ),
                    ),
                    _bottomBar(),
                  ],
                ),
    );
  }

  Widget _roleTabs() {
    Widget tab(String key, String label, bool allowed) {
      final on = _mode == key;
      return Expanded(
        child: GestureDetector(
          onTap: () {
            if (!allowed) {
              vToast(context, 'Not allowed for your role in this match');
              return;
            }
            setState(() => _mode = key);
          },
          child: Container(
            margin: const EdgeInsets.all(3),
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(
              color: on ? Colors.white : Colors.transparent,
              borderRadius: BorderRadius.circular(16),
            ),
            alignment: Alignment.center,
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: on ? Colors.black : _grey,
                fontSize: 12.5,
                fontWeight: on ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 6),
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _line),
      ),
      child: Row(
        children: [
          tab('spectator', 'Spectator', true),
          tab('captain', 'Team Captain', _isAdminFrom || _isAdminTo),
          tab('ref', _modTitle, _isRef),
        ],
      ),
    );
  }

  Widget _stageCard() {
    final fromName = (_fromComm['name'] ?? 'Team A').toString();
    final toName = (_toComm['name'] ?? 'Team B').toString();
    final fromCount = (_fromComm['member_count'] as num?)?.toInt() ??
        _sidePlayers(_fromId).length;
    final toCount =
        (_toComm['member_count'] as num?)?.toInt() ?? _sidePlayers(_toId).length;
    final aPts = _totalFor(_fromId);
    final bPts = _totalFor(_toId);
    final status = _ended
        ? 'MATCH ENDED'
        : ((_challenge?['status'] ?? 'accepted').toString().toUpperCase());
    final refId = (_challenge?['referee_id'] ?? '').toString();

    final game =
        (_challenge?['match_game'] ?? 'Call of Duty: Mobile').toString();
    final format = (_challenge?['match_format'] ?? 'BO3').toString();

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _line),
      ),
      child: Column(
        children: [
          Row(
            children: [
              const Icon(Icons.sports_kabaddi_outlined,
                  color: _soft, size: 16),
              const SizedBox(width: 6),
              const Text('COMMUNITY CHALLENGE',
                  style: TextStyle(
                      color: _soft,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.6)),
              const Spacer(),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFF1B1F27),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: _line),
                ),
                child: Text(status,
                    style: const TextStyle(
                        color: _soft,
                        fontSize: 10,
                        fontWeight: FontWeight.w700)),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: Column(
                  children: [
                    VAvatar(url: _fromComm['avatar_url']?.toString(), size: 48),
                    const SizedBox(height: 8),
                    Text(fromName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text('$fromCount members',
                        style: const TextStyle(color: _grey, fontSize: 11)),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 3),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1A1A1A),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: _line),
                      ),
                      child: Text('$aPts pts',
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w700)),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Column(
                  children: [
                    const Text('VS',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.w800)),
                    const SizedBox(height: 4),
                    Text('$format • $game',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: _grey, fontSize: 10.5)),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: _ended
                            ? _green.withOpacity(0.18)
                            : _gold.withOpacity(0.18),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                            color: _ended
                                ? _green.withOpacity(0.6)
                                : _gold.withOpacity(0.6)),
                      ),
                      child: Text(
                        _ended
                            ? 'FINISHED'
                            : (refId.isNotEmpty
                                ? '${_modTitle.toUpperCase()} ASSIGNED'
                                : 'NO ${_modTitle.toUpperCase()}'),
                        style: TextStyle(
                            color: _ended ? _green : _gold,
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Column(
                  children: [
                    VAvatar(url: _toComm['avatar_url']?.toString(), size: 48),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Flexible(
                          child: Text(toName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700)),
                        ),
                        if (_toComm['is_verified'] == true) ...[
                          const SizedBox(width: 4),
                          const VerifiedBadge(size: 13),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text('$toCount members',
                        style: const TextStyle(color: _grey, fontSize: 11)),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 3),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1A1A1A),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: _line),
                      ),
                      child: Text('$bPts pts',
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w700)),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _stageAudioBar() {
    final speakers = _speakers;
    final isSpeaker = speakers.any((s) => s['user_id'] == _me);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: _card2,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _line),
      ),
      child: Row(
        children: [
          const Icon(Icons.mic_none_rounded, color: _soft, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'GENERAL CALL • ${speakers.length} speakers',
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Text(
                  'Only $_modTitle, captains & active lineup can talk. Voice stage connects via VEIL.',
                  style: const TextStyle(color: _grey, fontSize: 10.5),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: isSpeaker
                  ? _green.withOpacity(0.16)
                  : const Color(0xFF1A1A1A),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                  color: isSpeaker ? _green.withOpacity(0.5) : _line),
            ),
            child: Text(
              isSpeaker ? 'CAN TALK' : 'LISTEN ONLY',
              style: TextStyle(
                color: isSpeaker ? _green : _grey,
                fontSize: 9.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _lineupsSection() {
    final sideA = _sidePlayers(_fromId);
    final sideB = _sidePlayers(_toId);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Text('TEAM LINEUPS',
                style: TextStyle(
                    color: _grey,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8)),
            const Spacer(),
            Text(
              _ended
                  ? 'Match ended'
                  : _mode == 'ref'
                      ? 'Score & eliminate controls active'
                      : _mode == 'captain'
                          ? 'Tap + to call out players'
                          : 'Viewing as Spectator',
              style: const TextStyle(color: _grey, fontSize: 10.5),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _teamSection(_fromId, sideA),
        const SizedBox(height: 16),
        _teamSection(_toId, sideB),
      ],
    );
  }

  Widget _teamSection(String cid, List<Map<String, dynamic>> list) {
    final comm = cid == _fromId ? _fromComm : _toComm;
    final name = (comm['name'] ?? 'Community').toString();
    final count = (comm['member_count'] as num?)?.toInt() ?? list.length;
    final total = _totalFor(cid);
    final full = list.length >= 5;
    final canCall = _canCallOutSide(cid) && !full && !_ended;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              VAvatar(url: comm['avatar_url']?.toString(), size: 30),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(name,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700)),
                        ),
                        if (comm['is_verified'] == true) ...[
                          const SizedBox(width: 5),
                          const VerifiedBadge(size: 13),
                        ],
                      ],
                    ),
                    Text('$count members',
                        style: const TextStyle(color: _grey, fontSize: 11)),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: const Color(0xFF1A1A1A),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: _line),
                ),
                child: Text('$total pts',
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w700)),
              ),
            ],
          ),
          if (canCall) ...[
            const SizedBox(height: 12),
            GestureDetector(
              onTap: () => _callOutPlayer(cid),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(
                  color: _card2,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _line),
                ),
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.add, color: _grey, size: 18),
                    SizedBox(width: 8),
                    Text('Call out Player',
                        style: TextStyle(
                            color: Colors.white70,
                            fontSize: 13,
                            fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
            ),
          ],
          if (list.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Text('No players called out yet.',
                  style: TextStyle(color: _grey.withOpacity(0.8), fontSize: 12)),
            )
          else
            for (final p in list) _playerCard(cid, p),
        ],
      ),
    );
  }

  Widget _playerCard(String cid, Map<String, dynamic> p) {
    final uid = p['user_id'].toString();
    final prof = _profiles[uid];
    final name = _nameOf(uid);
    final handle = _handleOf(uid);
    final role = (p['slot_role'] ?? 'star').toString();
    final pts = (p['points'] as num?)?.toInt() ?? 0;
    final eliminated = p['eliminated'] == true;
    final isCapt = role == 'captain';
    final canScore = _canScoreNow;
    final canRemove = _canRemovePlayer(cid, uid);
    final badge = verifiedBadgeFor(prof, size: 12);

    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _card2,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
            color: eliminated ? _red.withOpacity(0.5) : _line),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          VAvatar(url: prof?['avatar_url']?.toString(), size: 38),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(isCapt ? '[CPT] ' : '[STAR] ',
                        style: TextStyle(
                            color: isCapt ? _gold : _grey,
                            fontSize: 10,
                            fontWeight: FontWeight.w800)),
                    Flexible(
                      child: Text('@$handle',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: eliminated ? _grey : Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            decoration: eliminated
                                ? TextDecoration.lineThrough
                                : null,
                          )),
                    ),
                    if (badge != null) ...[
                      const SizedBox(width: 4),
                      badge,
                    ],
                  ],
                ),
                if (name != handle) ...[
                  const SizedBox(height: 2),
                  Text(name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: _grey, fontSize: 11)),
                ],
                if (eliminated) ...[
                  const SizedBox(height: 6),
                  Text('ELIMINATED BY ${_modTitle.toUpperCase()}',
                      style: const TextStyle(
                          color: _red,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.4)),
                ],
                if (canScore) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      _scoreBtn(Icons.remove, () => _adjustPoints(p['id'], -1)),
                      const SizedBox(width: 8),
                      _scoreBtn(Icons.add, () => _adjustPoints(p['id'], 1)),
                      const Spacer(),
                      GestureDetector(
                        onTap: () => _toggleEliminated(p),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: eliminated
                                ? const Color(0xFF1A1A1A)
                                : _red.withOpacity(0.18),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                                color: eliminated
                                    ? _line
                                    : _red.withOpacity(0.6)),
                          ),
                          child: Text(
                            eliminated ? 'Restore' : 'Eliminate',
                            style: TextStyle(
                                color: eliminated ? _grey : _red,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                if (canRemove) ...[
                  const SizedBox(height: 10),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: GestureDetector(
                      onTap: () => _removePlayer(p['id'].toString()),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: _red.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: _red.withOpacity(0.4)),
                        ),
                        child: const Text('Remove',
                            style: TextStyle(
                                color: _red,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700)),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
            decoration: BoxDecoration(
              color: const Color(0xFF1A1A1A),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: _line),
            ),
            child: Text('$pts pts',
                style: TextStyle(
                    color: eliminated ? _grey : Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }

  Widget _scoreBtn(IconData icon, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          color: const Color(0xFF1B1F27),
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: _line),
        ),
        child: Icon(icon, color: Colors.white, size: 15),
      ),
    );
  }

  Widget _commentsSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text('COMMENTS (${_comments.length})',
                style: const TextStyle(
                    color: _grey,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8)),
            const Spacer(),
            const Text('Live thread',
                style: TextStyle(color: _grey, fontSize: 10.5)),
          ],
        ),
        const SizedBox(height: 10),
        if (_comments.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 20),
            child: Center(
              child: Text('No comments yet. Start the banter.',
                  style: TextStyle(color: _grey, fontSize: 12.5)),
            ),
          )
        else
          for (final c in _comments) _commentTile(c),
      ],
    );
  }

  Widget _commentTile(Map<String, dynamic> c) {
    final uid = c['user_id'].toString();
    final prof = _profiles[uid];
    final body = (c['body'] ?? '').toString();
    final img = (c['image_url'] ?? '').toString();
    final roleTag = _roleTagFor(uid);

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          VAvatar(url: prof?['avatar_url']?.toString(), size: 30),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text('@${_handleOf(uid)}',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700)),
                    ),
                    if (roleTag != null) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1A1A1A),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: _line),
                        ),
                        child: Text(roleTag,
                            style: const TextStyle(
                                color: _soft, fontSize: 9)),
                      ),
                    ],
                    const Spacer(),
                    Text(_timeAgo(c['created_at']?.toString()),
                        style: const TextStyle(color: _grey, fontSize: 10.5)),
                  ],
                ),
                if (body.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(body,
                      style: const TextStyle(
                          color: Colors.white, fontSize: 13, height: 1.35)),
                ],
                if (img.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.network(
                      img,
                      height: 160,
                      width: double.infinity,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Container(
                        height: 100,
                        color: _card,
                        alignment: Alignment.center,
                        child: const Icon(Icons.broken_image_outlined,
                            color: _grey),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  String? _roleTagFor(String uid) {
    if ((_challenge?['referee_id'] ?? '').toString() == uid) {
      return _modTitle;
    }
    for (final p in _players) {
      if (p['user_id'].toString() == uid && p['slot_role'] == 'captain') {
        return 'Captain';
      }
    }
    return null;
  }

  Widget _bottomBar() {
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
        decoration: const BoxDecoration(
          color: Color(0xFF0B0D10),
          border: Border(top: BorderSide(color: Color(0xFF1C2127))),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_pendingImageUrl != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    const Icon(Icons.image, color: _green, size: 16),
                    const SizedBox(width: 6),
                    const Expanded(
                      child: Text('Screenshot attached',
                          style: TextStyle(color: _soft, fontSize: 12)),
                    ),
                    GestureDetector(
                      onTap: () => setState(() => _pendingImageUrl = null),
                      child: const Icon(Icons.close, color: _grey, size: 16),
                    ),
                  ],
                ),
              ),
            Row(
              children: [
                GestureDetector(
                  onTap: _pickCommentImage,
                  child: Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: _card,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: _line),
                    ),
                    child: _uploadingImage
                        ? const Padding(
                            padding: EdgeInsets.all(10),
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.image_outlined,
                            color: Colors.white, size: 18),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _commentCtrl,
                    style: const TextStyle(color: Colors.white, fontSize: 13.5),
                    decoration: InputDecoration(
                      hintText: 'Write a comment...',
                      hintStyle: const TextStyle(color: _grey, fontSize: 13),
                      filled: true,
                      fillColor: _card,
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 10),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(20),
                        borderSide: const BorderSide(color: _line),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(20),
                        borderSide: const BorderSide(color: Colors.white54),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: _sendingComment ? null : _sendComment,
                  child: Container(
                    width: 38,
                    height: 38,
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.send_rounded,
                        color: Colors.black, size: 18),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  flex: 3,
                  child: GestureDetector(
                    onTap: _lockAndEnd,
                    child: Container(
                      height: 48,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: _ended
                            ? const Color(0xFF1A1A1A)
                            : (_isRef
                                ? Colors.white
                                : const Color(0xFF2A2A2A)),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            _ended
                                ? 'MATCH LOCKED & ENDED'
                                : 'SUBMIT FINAL RESULTS',
                            style: TextStyle(
                              color: _ended
                                  ? _grey
                                  : (_isRef ? Colors.black : Colors.white70),
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.4,
                            ),
                          ),
                          if (!_ended)
                            Text(
                              '${_modTitle.toUpperCase()}: LOCK & END MATCH',
                              style: TextStyle(
                                color: _isRef ? Colors.black54 : _grey,
                                fontSize: 8.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: GestureDetector(
                    onTap: _openRulesSheet,
                    child: Container(
                      height: 48,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: _card,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: _line),
                      ),
                      child: const Text('Rules & Format',
                          style: TextStyle(
                              color: Colors.white,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700)),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}