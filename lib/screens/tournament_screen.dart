import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'home_widgets.dart' show VAvatar;

const _bg = Color(0xFF000000);
const _card = Color(0xFF121212);
const _cardBorder = Color(0xFF1F1F1F);
const _line = Color(0xFF3A3A3A);
const _muted = Color(0xFF8A8A8A);
const _pillActive = Color(0xFF8AB4F8);
const _accent = Color(0xFF8AB4F8);
const _red = Color(0xFFF43F5E);
const _gold = Color(0xFFE0A24A);
const _green = Color(0xFF3DDC84);

class TournamentScreen extends StatefulWidget {
  const TournamentScreen({
    super.key,
    required this.ownerType,
    required this.ownerId,
    this.initialTab = 0,
  });

  final String ownerType;
  final String ownerId;
  final int initialTab;

  @override
  State<TournamentScreen> createState() => _TournamentScreenState();
}

class _TournamentScreenState extends State<TournamentScreen> {
  final _sb = Supabase.instance.client;
  final _scroll = ScrollController();
  final _transformCtrl = TransformationController();
  final _roomMsgCtrl = TextEditingController();

  late int _tab;
  bool _loading = true;
  bool _isAdmin = false;

  String? _tid;
  Map<String, dynamic>? _tournament;
  List<Map<String, dynamic>> _matches = [];
  int _activeRound = 0;
  double _zoom = 1.0;
  StreamSubscription<dynamic>? _matchSub;

  List<Map<String, dynamic>> _rooms = [];
  final Map<String, List<Map<String, dynamic>>> _players = {};
  final Map<String, Map<String, dynamic>> _profiles = {};
  StreamSubscription<dynamic>? _roomSub;
  StreamSubscription<dynamic>? _playerSub;

  Map<String, dynamic>? _openRoom;
  List<Map<String, dynamic>> _roomMsgs = [];
  StreamSubscription<dynamic>? _roomMsgSub;

  String get _me => _sb.auth.currentUser?.id ?? '';
  String get _ownerCol =>
      widget.ownerType == 'community' ? 'community_id' : 'group_id';

  static const _roundMeta = {
    'R16': 'Round of 16',
    'QF': 'Quarter-finals',
    'SF': 'Semi-finals',
    'F': 'Final',
  };

  List<Map<String, dynamic>> get _visibleRooms {
    if (_isAdmin) return _rooms;
    return _rooms.where((r) {
      final rid = r['id'].toString();
      final list = _players[rid] ?? const [];
      if (list.any((p) => p['user_id'].toString() == _me)) return true;
      return r['host_id'].toString() == _me ||
          r['created_by']?.toString() == _me;
    }).toList();
  }

  @override
  void initState() {
    super.initState();
    _tab = widget.initialTab;
    _boot();
  }

  @override
  void dispose() {
    _matchSub?.cancel();
    _roomSub?.cancel();
    _playerSub?.cancel();
    _roomMsgSub?.cancel();
    _scroll.dispose();
    _transformCtrl.dispose();
    _roomMsgCtrl.dispose();
    super.dispose();
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(msg),
        backgroundColor: const Color(0xFF1A1A1A),
        duration: const Duration(seconds: 2),
      ));
  }

  Future<void> _boot() async {
    setState(() => _loading = true);
    try {
      if (widget.ownerType == 'community') {
        final m = await _sb
            .from('community_members')
            .select('role')
            .eq('community_id', widget.ownerId)
            .eq('user_id', _me)
            .maybeSingle();
        final role = (m?['role'] ?? 'member').toString();
        _isAdmin = role == 'owner' || role == 'admin';
      } else {
        try {
          final r =
              await _sb.rpc('group_state', params: {'p_cid': widget.ownerId});
          final list = r as List;
          if (list.isNotEmpty) {
            final s = Map<String, dynamic>.from(list.first as Map);
            _isAdmin = s['my_role'] == 'admin';
          } else {
            _isAdmin = true;
          }
        } catch (_) {
          _isAdmin = true;
        }
      }

      await _loadLatestBracket();
      await _loadRooms();
      _subscribeRealtime();
      if (mounted) setState(() => _loading = false);
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadLatestBracket() async {
    final row = await _sb
        .from('tournaments')
        .select()
        .eq(_ownerCol, widget.ownerId)
        .order('created_at', ascending: false)
        .limit(1)
        .maybeSingle();
    if (row == null) {
      _tid = null;
      _tournament = null;
      _matches = [];
      return;
    }
    _tournament = Map<String, dynamic>.from(row as Map);
    _tid = row['id'].toString();
    await _loadMatches(_tid!);
  }

  Future<void> _loadMatches(String tid) async {
    final rows = await _sb
        .from('tournament_matches')
        .select()
        .eq('tournament_id', tid)
        .order('round_index')
        .order('sort_order');
    final list = [for (final r in rows) Map<String, dynamic>.from(r as Map)];
    list.sort((a, b) {
      final ri = (a['round_index'] as num? ?? 0)
          .compareTo(b['round_index'] as num? ?? 0);
      if (ri != 0) return ri;
      return (a['sort_order'] as num? ?? 0)
          .compareTo(b['sort_order'] as num? ?? 0);
    });
    if (mounted) setState(() => _matches = list);
  }

  Future<void> _loadRooms() async {
    final rows = await _sb
        .from('tournament_rooms')
        .select()
        .eq(_ownerCol, widget.ownerId)
        .neq('status', 'closed')
        .gt('expires_at', DateTime.now().toUtc().toIso8601String())
        .order('created_at', ascending: false);
    final list = [for (final r in rows) Map<String, dynamic>.from(r as Map)];
    if (!mounted) return;
    setState(() => _rooms = list);
    for (final r in list) {
      _loadPlayers(r['id'].toString());
    }
  }

  void _subscribeRealtime() {
    _matchSub?.cancel();
    if (_tid != null) {
      _matchSub = _sb
          .from('tournament_matches')
          .stream(primaryKey: ['id'])
          .eq('tournament_id', _tid!)
          .listen((rows) {
        final list = [for (final r in rows) Map<String, dynamic>.from(r as Map)];
        list.sort((a, b) {
          final ri = (a['round_index'] as num? ?? 0)
              .compareTo(b['round_index'] as num? ?? 0);
          if (ri != 0) return ri;
          return (a['sort_order'] as num? ?? 0)
              .compareTo(b['sort_order'] as num? ?? 0);
        });
        if (mounted) setState(() => _matches = list);
      }, onError: (_) {});
    }

    _roomSub?.cancel();
    _roomSub = _sb
        .from('tournament_rooms')
        .stream(primaryKey: ['id'])
        .eq(_ownerCol, widget.ownerId)
        .listen((rows) {
      final now = DateTime.now().toUtc();
      final active = [
        for (final r in rows)
          if (r['status'] != 'closed' &&
              DateTime.tryParse((r['expires_at'] ?? '').toString())
                      ?.isAfter(now) ==
                  true)
            Map<String, dynamic>.from(r as Map),
      ];
      active.sort((a, b) => (b['created_at'] ?? '')
          .toString()
          .compareTo((a['created_at'] ?? '').toString()));
      if (!mounted) return;
      setState(() {
        _rooms = active;
        if (_openRoom != null) {
          final match = active.where((r) => r['id'] == _openRoom!['id']);
          if (match.isNotEmpty) _openRoom = match.first;
        }
      });
      for (final r in active) {
        _loadPlayers(r['id'].toString());
      }
    }, onError: (_) {});

    _playerSub?.cancel();
    _playerSub = _sb
        .from('tournament_room_players')
        .stream(primaryKey: ['room_id', 'user_id'])
        .listen((rows) {
      final map = <String, List<Map<String, dynamic>>>{};
      for (final r in rows) {
        final rid = r['room_id'].toString();
        map.putIfAbsent(rid, () => []).add(Map<String, dynamic>.from(r as Map));
      }
      if (!mounted) return;
      setState(() {
        _players
          ..clear()
          ..addAll(map);
      });
      _loadProfiles({for (final r in rows) r['user_id'].toString()});
    }, onError: (_) {});
  }

  Future<void> _loadPlayers(String roomId) async {
    try {
      final rows =
          await _sb.from('tournament_room_players').select().eq('room_id', roomId);
      final list = [for (final r in rows) Map<String, dynamic>.from(r as Map)];
      if (mounted) setState(() => _players[roomId] = list);
      _loadProfiles(list.map((e) => e['user_id'].toString()));
    } catch (_) {}
  }

  Future<void> _loadProfiles(Iterable<String> ids) async {
    final missing = ids.where((i) => !_profiles.containsKey(i)).toSet();
    if (missing.isEmpty) return;
    try {
      final rows = await _sb
          .from('profiles')
          .select('id, username, display_name, avatar_url')
          .or(missing.map((i) => 'id.eq.$i').join(','));
      if (!mounted) return;
      setState(() {
        for (final r in rows) {
          final m = Map<String, dynamic>.from(r as Map);
          _profiles[m['id'].toString()] = m;
        }
      });
    } catch (_) {}
  }

  String _nameOf(String id) {
    final p = _profiles[id];
    return (p?['display_name'] ?? p?['username'] ?? 'V user').toString();
  }

  Future<void> _openMatchEditor(Map<String, dynamic> m) async {
    if (!_isAdmin) {
      _toast('Only admins can edit the bracket.');
      return;
    }
    final id = m['id'].toString();
    final code = (m['match_code'] ?? '').toString();
    final slotACtrl = TextEditingController(text: (m['slot_a'] ?? '').toString());
    final slotBCtrl = TextEditingController(text: (m['slot_b'] ?? '').toString());

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF14171B),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 18,
          bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(code,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w700)),
                const Spacer(),
                Text((m['status'] ?? 'upcoming').toString(),
                    style: const TextStyle(color: _muted, fontSize: 12)),
              ],
            ),
            const SizedBox(height: 14),
            TextField(
              controller: slotACtrl,
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                labelText: 'Player / Team A',
                labelStyle: const TextStyle(color: _muted),
                filled: true,
                fillColor: const Color(0xFF1C1F24),
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: slotBCtrl,
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                labelText: 'Player / Team B',
                labelStyle: const TextStyle(color: _muted),
                filled: true,
                fillColor: const Color(0xFF1C1F24),
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                        backgroundColor: _green, foregroundColor: Colors.black),
                    onPressed: () async {
                      Navigator.pop(ctx);
                      final name = slotACtrl.text.trim();
                      await _resolveMatch(m,
                          newA: name.isEmpty ? 'TBD' : name,
                          newB: slotBCtrl.text.trim(),
                          winnerSlot: 'a');
                    },
                    child: const Text('Qualify A',
                        style: TextStyle(fontWeight: FontWeight.w700)),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                        backgroundColor: _green, foregroundColor: Colors.black),
                    onPressed: () async {
                      Navigator.pop(ctx);
                      final name = slotBCtrl.text.trim();
                      await _resolveMatch(m,
                          newA: slotACtrl.text.trim(),
                          newB: name.isEmpty ? 'TBD' : name,
                          winnerSlot: 'b');
                    },
                    child: const Text('Qualify B',
                        style: TextStyle(fontWeight: FontWeight.w700)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                        foregroundColor: _gold,
                        side: const BorderSide(color: _gold)),
                    onPressed: () async {
                      Navigator.pop(ctx);
                      await _resolveMatch(m,
                          newA: 'Disqualified',
                          newB: slotBCtrl.text.trim(),
                          winnerSlot: 'b');
                    },
                    child: const Text('DQ Slot A'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                        foregroundColor: _gold,
                        side: const BorderSide(color: _gold)),
                    onPressed: () async {
                      Navigator.pop(ctx);
                      await _resolveMatch(m,
                          newA: slotACtrl.text.trim(),
                          newB: 'Disqualified',
                          winnerSlot: 'a');
                    },
                    child: const Text('DQ Slot B'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white70,
                        side: const BorderSide(color: Color(0xFF2A2F3A))),
                    onPressed: () async {
                      Navigator.pop(ctx);
                      await _saveSlotsOnly(
                          m, slotACtrl.text.trim(), slotBCtrl.text.trim());
                    },
                    child: const Text('Save players only'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                        foregroundColor: _red,
                        side: const BorderSide(color: _red)),
                    onPressed: () async {
                      Navigator.pop(ctx);
                      await _sb.from('tournament_matches').update({
                        'status': 'upcoming',
                        'winner_user': null,
                      }).eq('id', id);
                      _toast('Match reset');
                    },
                    child: const Text('Reset'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );

    slotACtrl.dispose();
    slotBCtrl.dispose();
  }

  Future<void> _saveSlotsOnly(
      Map<String, dynamic> m, String a, String b) async {
    try {
      await _sb.from('tournament_matches').update({
        'slot_a': a.isEmpty ? 'TBD' : a,
        'slot_b': b.isEmpty ? 'TBD' : b,
      }).eq('id', m['id']);
      _toast('Players updated');
    } catch (_) {
      _toast('Could not save.');
    }
  }

  Future<void> _resolveMatch(
    Map<String, dynamic> m, {
    required String newA,
    required String newB,
    required String winnerSlot,
  }) async {
    final code = (m['match_code'] ?? '').toString();
    final winnerName = winnerSlot == 'a' ? newA : newB;
    try {
      await _sb.from('tournament_matches').update({
        'slot_a': newA.isEmpty ? 'TBD' : newA,
        'slot_b': newB.isEmpty ? 'TBD' : newB,
        'status': 'completed',
        'winner_user': winnerSlot == 'a' ? m['slot_a_user'] : m['slot_b_user'],
      }).eq('id', m['id']);

      if ((m['round_key'] ?? '') != 'F') {
        final nextMatches = _matches.where(
            (x) => x['slot_a'] == 'Winner $code' || x['slot_b'] == 'Winner $code');
        for (final next in nextMatches) {
          final upd = <String, dynamic>{};
          if (next['slot_a'] == 'Winner $code') upd['slot_a'] = winnerName;
          if (next['slot_b'] == 'Winner $code') upd['slot_b'] = winnerName;
          if (upd.isNotEmpty) {
            await _sb.from('tournament_matches').update(upd).eq('id', next['id']);
          }
        }
      }
      _toast('$winnerName qualified');
      if (_tid != null) await _loadMatches(_tid!);
    } catch (_) {
      _toast('Could not update match.');
    }
  }

  Future<void> _openCreateTournament() async {
    final titleCtrl = TextEditingController();
    final tagCtrl = TextEditingController();
    String teamSize = 'squad';
    int slots = 16;

    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF14171B),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) {
          Widget chip(String label, bool selected, VoidCallback onTap) =>
              GestureDetector(
                onTap: onTap,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: selected ? _accent : const Color(0xFF1C1F24),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                        color: selected ? _accent : const Color(0xFF2A2F3A)),
                  ),
                  child: Text(
                    label,
                    style: TextStyle(
                      color: selected ? Colors.black : Colors.white,
                      fontSize: 13,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ),
              );

          return Padding(
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 18,
              bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Create Tournament',
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w700)),
                const SizedBox(height: 12),
                TextField(
                  controller: titleCtrl,
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    hintText: 'Tournament title',
                    hintStyle: const TextStyle(color: Colors.white38),
                    filled: true,
                    fillColor: const Color(0xFF1C1F24),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide.none),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: tagCtrl,
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    hintText: 'Game tag (optional)',
                    hintStyle: const TextStyle(color: Colors.white38),
                    filled: true,
                    fillColor: const Color(0xFF1C1F24),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide.none),
                  ),
                ),
                const SizedBox(height: 14),
                const Text('Mode',
                    style: TextStyle(color: _muted, fontSize: 12.5)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final m in ['solo', 'duo', 'trio', 'squad'])
                      chip(m[0].toUpperCase() + m.substring(1), teamSize == m,
                          () => set(() => teamSize = m)),
                  ],
                ),
                const SizedBox(height: 14),
                const Text('Teams / Slots',
                    style: TextStyle(color: _muted, fontSize: 12.5)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final s in [5, 10, 14, 16])
                      chip('$s', slots == s, () => set(() => slots = s)),
                  ],
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                        backgroundColor: _accent,
                        foregroundColor: Colors.black,
                        padding: const EdgeInsets.symmetric(vertical: 13)),
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text('Generate Table',
                        style: TextStyle(fontWeight: FontWeight.w700)),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );

    final title = titleCtrl.text.trim();
    final tag = tagCtrl.text.trim();
    titleCtrl.dispose();
    tagCtrl.dispose();
    if (ok != true || title.isEmpty) return;

    try {
      final res = await _sb.rpc('create_v_tournament', params: {
        'p_owner_type': widget.ownerType,
        'p_owner_id': widget.ownerId,
        'p_title': title,
        'p_team_size': teamSize,
        'p_slots': slots,
        'p_game_tag': tag.isEmpty ? null : tag,
      });
      final id = res.toString();
      _tid = id;
      await _loadLatestBracket();
      _subscribeRealtime();
      if (mounted) setState(() => _tab = 0);
    } catch (e) {
      _toast('Could not create: $e');
    }
  }

  Future<List<Map<String, dynamic>>> _loadRoomCandidates() async {
    final list = <Map<String, dynamic>>[];
    if (widget.ownerType == 'community') {
      final rows = await _sb
          .from('community_members')
          .select(
              'user_id, profiles!user_id(username, display_name, avatar_url)')
          .eq('community_id', widget.ownerId)
          .eq('status', 'active');
      for (final r in rows) {
        final uid = r['user_id'].toString();
        if (uid == _me) continue;
        final p = r['profiles'] as Map?;
        list.add({
          'user_id': uid,
          'username': p?['username'],
          'display_name': p?['display_name'],
          'avatar_url': p?['avatar_url'],
        });
      }
    } else {
      final gm =
          await _sb.rpc('group_members', params: {'p_cid': widget.ownerId});
      for (final r in (gm as List)) {
        final map = Map<String, dynamic>.from(r as Map);
        if (map['user_id'].toString() == _me) continue;
        list.add(map);
      }
    }
    return list;
  }

  String _candName(List<Map<String, dynamic>> list, String id) {
    final m = list.where((e) => e['user_id'].toString() == id);
    if (m.isEmpty) return 'Member';
    return (m.first['display_name'] ?? m.first['username'] ?? 'Member')
        .toString();
  }

  Future<void> _createRoom() async {
    if (!_isAdmin) {
      _toast('Only admins can create a room.');
      return;
    }

    List<Map<String, dynamic>> candidates = [];
    try {
      candidates = await _loadRoomCandidates();
    } catch (_) {
      _toast('Could not load members.');
      return;
    }

    if (candidates.length < 2) {
      _toast('Need at least 2 other members for a room.');
      return;
    }

    final picked = <String>{};
    String? hostId;
    final titleCtrl = TextEditingController(text: 'Tournament Room');

    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF14171B),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheet) => StatefulBuilder(
        builder: (ctx, set) {
          final ready =
              picked.length >= 2 && picked.length <= 6 && hostId != null;
          return SafeArea(
            child: SizedBox(
              height: MediaQuery.of(ctx).size.height * 0.78,
              child: Column(
                children: [
                  const SizedBox(height: 12),
                  const Text('New Tournament Room',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 16.5,
                          fontWeight: FontWeight.w700)),
                  const Padding(
                    padding: EdgeInsets.fromLTRB(20, 4, 20, 8),
                    child: Text(
                      'Pick 2–6 players (excluding you). Tap a player to make them Host. You are only the creator.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: _muted, fontSize: 12),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: TextField(
                      controller: titleCtrl,
                      style: const TextStyle(color: Colors.white, fontSize: 14),
                      decoration: InputDecoration(
                        hintText: 'Room title',
                        hintStyle: const TextStyle(color: Colors.white38),
                        filled: true,
                        fillColor: const Color(0xFF1C1F24),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 10),
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide.none),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Expanded(
                    child: ListView.builder(
                      itemCount: candidates.length,
                      itemBuilder: (_, i) {
                        final p = candidates[i];
                        final id = p['user_id'].toString();
                        final on = picked.contains(id);
                        final isHost = hostId == id;
                        final name =
                            (p['display_name'] ?? p['username'] ?? 'Member')
                                .toString();
                        return CheckboxListTile(
                          value: on,
                          dense: true,
                          activeColor: _accent,
                          checkColor: Colors.black,
                          secondary:
                              VAvatar(url: p['avatar_url']?.toString(), size: 34),
                          title: Row(
                            children: [
                              Flexible(
                                child: Text(name,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        color: Colors.white, fontSize: 14)),
                              ),
                              if (isHost) ...[
                                const SizedBox(width: 6),
                                const Text('HOST',
                                    style: TextStyle(
                                        color: _gold,
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700)),
                              ],
                            ],
                          ),
                          subtitle: on
                              ? GestureDetector(
                                  onTap: () => set(() => hostId = id),
                                  child: Text(
                                    isHost
                                        ? 'Host of this room'
                                        : 'Tap to make Host',
                                    style: TextStyle(
                                        color: isHost ? _gold : _accent,
                                        fontSize: 11.5),
                                  ),
                                )
                              : null,
                          onChanged: (v) {
                            set(() {
                              if (v == true) {
                                if (picked.length < 6) picked.add(id);
                                hostId ??= id;
                              } else {
                                picked.remove(id);
                                if (hostId == id) {
                                  hostId = picked.isEmpty ? null : picked.first;
                                }
                              }
                            });
                          },
                        );
                      },
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
                    child: SizedBox(
                      width: double.infinity,
                      height: 44,
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                            backgroundColor: _accent,
                            foregroundColor: Colors.black,
                            disabledBackgroundColor: const Color(0xFF2A2A2A)),
                        onPressed:
                            ready ? () => Navigator.pop(ctx, true) : null,
                        child: Text(
                          ready
                              ? 'Create Room (Host: ${_candName(candidates, hostId!)})'
                              : 'Pick 2–6 players + Host',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );

    final title = titleCtrl.text.trim();
    titleCtrl.dispose();
    if (ok != true || title.isEmpty || hostId == null) return;

    try {
      final row = await _sb
          .from('tournament_rooms')
          .insert({
            'owner_type': widget.ownerType,
            _ownerCol: widget.ownerId,
            'host_id': hostId,
            'created_by': _me,
            'title': title,
            'max_players': picked.length,
            'status': 'open',
          })
          .select()
          .single();

      final rid = row['id'].toString();
      final rowsToInsert = [
        for (final uid in picked)
          {
            'room_id': rid,
            'user_id': uid,
            'role': uid == hostId ? 'host' : 'player',
          }
      ];
      await _sb.from('tournament_room_players').upsert(rowsToInsert);
      await _loadRooms();
      _toast('Room created. ${_candName(candidates, hostId!)} is Host.');
    } catch (e) {
      _toast('Could not create room: $e');
    }
  }

  void _openRoomChat(Map<String, dynamic> room) {
    final rid = room['id'].toString();
    _roomMsgSub?.cancel();
    setState(() {
      _openRoom = room;
      _roomMsgs = [];
    });

    _sb
        .from('tournament_room_messages')
        .select()
        .eq('room_id', rid)
        .order('created_at', ascending: true)
        .then((rows) {
      if (!mounted) return;
      setState(() {
        _roomMsgs = [for (final r in rows) Map<String, dynamic>.from(r as Map)];
      });
    }).catchError((_) {});

    _roomMsgSub = _sb
        .from('tournament_room_messages')
        .stream(primaryKey: ['id'])
        .eq('room_id', rid)
        .order('created_at', ascending: true)
        .listen((rows) {
      if (!mounted) return;
      setState(() {
        _roomMsgs = [for (final r in rows) Map<String, dynamic>.from(r as Map)];
      });
      _loadProfiles(rows.map((e) => e['sender_id'].toString()));
    }, onError: (_) {});
  }

  void _closeRoomChat() {
    _roomMsgSub?.cancel();
    setState(() {
      _openRoom = null;
      _roomMsgs = [];
    });
  }

  String _myRoleInRoom(Map<String, dynamic> room) {
    final rid = room['id'].toString();
    final list = _players[rid] ?? const [];
    final mine = list.where((p) => p['user_id'].toString() == _me).toList();
    if (mine.isEmpty) return 'none';
    return mine.first['role'].toString();
  }

  bool _isRoomHost(Map<String, dynamic> room) =>
      room['host_id'].toString() == _me;

  bool _isRoomCreator(Map<String, dynamic> room) {
    final cb = room['created_by']?.toString();
    if (cb != null && cb == _me) return true;
    return _isAdmin;
  }

  Future<void> _sendRoomMsg() async {
    final room = _openRoom;
    if (room == null) return;
    final text = _roomMsgCtrl.text.trim();
    if (text.isEmpty) return;
    _roomMsgCtrl.clear();
    try {
      await _sb.from('tournament_room_messages').insert({
        'room_id': room['id'],
        'sender_id': _me,
        'body': text,
      });
    } catch (_) {
      _toast('You cannot send messages in this room.');
    }
  }

  Future<void> _joinRoom(String roomId, {String? role}) async {
    try {
      await _sb.from('tournament_room_players').upsert({
        'room_id': roomId,
        'user_id': _me,
        'role': role ?? 'player',
      });
      _toast('Joined room');
    } catch (_) {
      _toast('Could not join room.');
    }
  }

  Future<void> _leaveRoom(String roomId) async {
    try {
      await _sb
          .from('tournament_room_players')
          .delete()
          .eq('room_id', roomId)
          .eq('user_id', _me);
    } catch (_) {}
  }

  Future<void> _hostAction(Map<String, dynamic> room, String action) async {
    final rid = room['id'].toString();
    try {
      if (action == 'lock') {
        await _sb.from('tournament_rooms').update({
          'status': room['status'] == 'locked' ? 'open' : 'locked',
        }).eq('id', rid);
      } else if (action == 'close') {
        await _sb.from('tournament_rooms').update({
          'status': 'closed',
          'expires_at': DateTime.now().toUtc().toIso8601String(),
        }).eq('id', rid);
        if (_openRoom?['id'] == rid) _closeRoomChat();
      }
    } catch (_) {
      _toast('Action failed.');
    }
  }

  List<String> get _roundKeys {
    final keys = <String>{for (final m in _matches) m['round_key'].toString()};
    const order = ['R16', 'QF', 'SF', 'F'];
    return [for (final k in order) if (keys.contains(k)) k];
  }

  void _jumpToRound(int index) {
    setState(() => _activeRound = index);
    if (!_scroll.hasClients) return;
    const colW = 230.0;
    final target = (index * colW).clamp(0.0, _scroll.position.maxScrollExtent);
    _scroll.animateTo(target,
        duration: const Duration(milliseconds: 260), curve: Curves.easeOut);
  }

  void _setZoom(double next) {
    final clamped = next.clamp(0.55, 1.6);
    setState(() => _zoom = clamped);
    _transformCtrl.value = Matrix4.identity()..scale(clamped);
  }

  String _countdown(String iso) {
    final exp = DateTime.tryParse(iso)?.toLocal();
    if (exp == null) return '';
    final diff = exp.difference(DateTime.now());
    if (diff.isNegative) return 'Expired';
    return '${diff.inHours}h ${diff.inMinutes % 60}m left';
  }

  @override
  Widget build(BuildContext context) {
    final title = (_tournament?['title'] ?? 'Scrims').toString();
    final keys = _roundKeys;

    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _bg,
        elevation: 0,
        scrolledUnderElevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: Text(title,
            style: const TextStyle(color: Colors.white, fontSize: 17)),
        actions: [
          if (_isAdmin && _openRoom == null)
            IconButton(
              onPressed: _tab == 0 ? _openCreateTournament : _createRoom,
              icon: Icon(_tab == 0 ? Icons.add_circle_outline : Icons.add,
                  color: Colors.white),
              tooltip: _tab == 0 ? 'New tournament' : 'New room',
            ),
        ],
      ),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(
                  strokeWidth: 2, color: Colors.white))
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
                  child: Container(
                    height: 40,
                    decoration: BoxDecoration(
                      color: const Color(0xFF14161D),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: const Color(0xFF262A33)),
                    ),
                    child: Row(
                      children: [
                        Expanded(child: _segBtn(0, 'Table')),
                        Expanded(child: _segBtn(1, 'Room')),
                      ],
                    ),
                  ),
                ),
                Expanded(child: _tab == 0 ? _tableTab(keys) : _roomTab()),
              ],
            ),
    );
  }

  Widget _segBtn(int index, String label) {
    final active = _tab == index;
    return GestureDetector(
      onTap: () {
        if (_tab != index) _closeRoomChat();
        setState(() => _tab = index);
      },
      child: Container(
        margin: const EdgeInsets.all(3),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active ? const Color(0xFF222738) : Colors.transparent,
          borderRadius: BorderRadius.circular(17),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: active ? Colors.white : _muted,
            fontSize: 13.5,
            fontWeight: active ? FontWeight.w600 : FontWeight.w400,
          ),
        ),
      ),
    );
  }

  Widget _tableTab(List<String> keys) {
    if (keys.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('No tournament table yet.',
                style: TextStyle(color: _muted, fontSize: 14)),
            if (_isAdmin) ...[
              const SizedBox(height: 14),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                    backgroundColor: _accent, foregroundColor: Colors.black),
                onPressed: _openCreateTournament,
                icon: const Icon(Icons.add),
                label: const Text('Create Tournament'),
              ),
            ],
          ],
        ),
      );
    }

    final safeIdx = _activeRound.clamp(0, keys.length - 1);

    return Column(
      children: [
        SizedBox(
          height: 38,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            scrollDirection: Axis.horizontal,
            itemCount: keys.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (_, i) {
              final k = keys[i];
              final label = _roundMeta[k] ?? k;
              final active = i == safeIdx;
              return GestureDetector(
                onTap: () => _jumpToRound(i),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  decoration: BoxDecoration(
                    color: active ? _pillActive : const Color(0xFF14161D),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                        color:
                            active ? _pillActive : const Color(0xFF262A33)),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    label,
                    style: TextStyle(
                      color: active ? Colors.black : Colors.white70,
                      fontSize: 12.5,
                      fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 6),
        Expanded(
          child: Stack(
            children: [
              InteractiveViewer(
                transformationController: _transformCtrl,
                constrained: false,
                minScale: 0.55,
                maxScale: 1.6,
                boundaryMargin: const EdgeInsets.all(80),
                onInteractionEnd: (_) {
                  final s = _transformCtrl.value.getMaxScaleOnAxis();
                  if (mounted) setState(() => _zoom = s);
                },
                child: SingleChildScrollView(
                  controller: _scroll,
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(14, 8, 40, 80),
                  child: _bracketTree(keys),
                ),
              ),
              Positioned(
                right: 12,
                bottom: 14,
                child: Column(
                  children: [
                    _zoomBtn(Icons.add, () => _setZoom(_zoom + 0.15)),
                    const SizedBox(height: 6),
                    GestureDetector(
                      onTap: () => _setZoom(1.0),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 5),
                        decoration: BoxDecoration(
                          color: const Color(0xF014171F),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFF262B3A)),
                        ),
                        child: Text('${(_zoom * 100).round()}%',
                            style: const TextStyle(
                                color: Colors.white, fontSize: 10.5)),
                      ),
                    ),
                    const SizedBox(height: 6),
                    _zoomBtn(Icons.remove, () => _setZoom(_zoom - 0.15)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _zoomBtn(IconData icon, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          color: const Color(0xF014171F),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFF262B3A)),
        ),
        child: Icon(icon, color: Colors.white, size: 18),
      ),
    );
  }

  Widget _bracketTree(List<String> keys) {
    const colWidth = 214.0;
    const connWidth = 28.0;
    const topHeader = 34.0;
    const totalHeight = 860.0;

    final firstCount = _matches
        .where((m) => m['round_key'].toString() == keys.first)
        .length
        .clamp(1, 8);
    final baseSlotHeight = totalHeight / firstCount;

    final children = <Widget>[];
    for (var i = 0; i < keys.length; i++) {
      final key = keys[i];
      final list = _matches
          .where((m) => m['round_key'].toString() == key)
          .toList()
        ..sort((a, b) => (a['sort_order'] as num? ?? 0)
            .compareTo(b['sort_order'] as num? ?? 0));
      final slotHeight =
          baseSlotHeight * (firstCount / list.length.clamp(1, 8));

      children.add(
        SizedBox(
          width: colWidth,
          child: Column(
            children: [
              SizedBox(
                height: topHeader,
                child: Center(
                  child: Text(_roundMeta[key] ?? key,
                      style: const TextStyle(color: _muted, fontSize: 12)),
                ),
              ),
              SizedBox(
                height: totalHeight,
                child: Column(
                  children: [
                    for (final m in list)
                      SizedBox(
                        height: slotHeight,
                        child: Center(child: _matchCard(m)),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );

      if (i < keys.length - 1) {
        final nextCount = _matches
            .where((m) => m['round_key'].toString() == keys[i + 1])
            .length
            .clamp(1, 8);
        children.add(
          SizedBox(
            width: connWidth,
            child: Column(
              children: [
                const SizedBox(height: topHeader),
                SizedBox(
                  height: totalHeight,
                  child:
                      CustomPaint(painter: _ElbowPainter(parentCount: nextCount)),
                ),
              ],
            ),
          ),
        );
      }
    }

    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: children);
  }

  Widget _matchCard(Map<String, dynamic> m) {
    final code = (m['match_code'] ?? '').toString();
    final a = (m['slot_a'] ?? '').toString();
    final b = (m['slot_b'] ?? '').toString();
    final status = (m['status'] ?? 'upcoming').toString();
    final done = status == 'completed';

    return GestureDetector(
      onTap: () => _openMatchEditor(m),
      child: Container(
        width: 190,
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
        decoration: BoxDecoration(
          color: done ? const Color(0xFF102016) : _card,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: done ? const Color(0xFF245A36) : _cardBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(code, style: const TextStyle(color: _muted, fontSize: 11)),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1B1B1B),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    status == 'upcoming'
                        ? 'Upcoming'
                        : status[0].toUpperCase() + status.substring(1),
                    style: TextStyle(
                        color: done ? _green : Colors.white70, fontSize: 10),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(a, style: const TextStyle(color: Colors.white, fontSize: 13.5)),
            const SizedBox(height: 5),
            Text(b, style: const TextStyle(color: Colors.white, fontSize: 13.5)),
            if (_isAdmin) ...[
              const SizedBox(height: 8),
              const Text('Tap to edit / qualify',
                  style: TextStyle(color: _muted, fontSize: 9.5)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _roomTab() {
    if (_openRoom != null) return _roomChatView(_openRoom!);

    final visible = _visibleRooms;
    if (visible.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('No active tournament room.',
                style: TextStyle(color: _muted, fontSize: 14)),
            const SizedBox(height: 6),
            Text(
              _isAdmin
                  ? 'Open one for 24h (2–6 players).'
                  : 'No room has been assigned to you yet.',
              style: const TextStyle(color: _muted, fontSize: 12),
            ),
            if (_isAdmin) ...[
              const SizedBox(height: 14),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                    backgroundColor: _accent, foregroundColor: Colors.black),
                onPressed: _createRoom,
                icon: const Icon(Icons.add),
                label: const Text('New Room'),
              ),
            ],
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 80),
      itemCount: visible.length,
      itemBuilder: (_, i) => _roomCard(visible[i]),
    );
  }

  Widget _roomCard(Map<String, dynamic> room) {
    final rid = room['id'].toString();
    final title = (room['title'] ?? 'Tournament Room').toString();
    final maxP = (room['max_players'] as num? ?? 6).toInt();
    final isHost = _isRoomHost(room);
    final isCreator = _isRoomCreator(room);
    final locked = room['status'] == 'locked';
    final list = _players[rid] ?? const [];
    final myRole = _myRoleInRoom(room);

    return GestureDetector(
      onTap: () => _openRoomChat(room),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: _card,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFF222222)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(title,
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700)),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1B1F27),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text('${list.length}/$maxP',
                      style: const TextStyle(color: _accent, fontSize: 12)),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              '${_countdown((room['expires_at'] ?? '').toString())} • ${locked ? 'Locked' : 'Open'}',
              style: const TextStyle(color: _muted, fontSize: 12),
            ),
            if (list.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final p in list)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 5),
                      decoration: BoxDecoration(
                        color: const Color(0xFF181B22),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          VAvatar(
                            url: _profiles[p['user_id'].toString()]
                                ?['avatar_url']
                                ?.toString(),
                            size: 20,
                          ),
                          const SizedBox(width: 6),
                          Text(_nameOf(p['user_id'].toString()),
                              style: const TextStyle(
                                  color: Colors.white, fontSize: 12)),
                          const SizedBox(width: 4),
                          Text(
                            p['role'] == 'host' ? 'Host' : 'Player',
                            style: TextStyle(
                                color: p['role'] == 'host' ? _gold : _accent,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: isHost
                      ? FilledButton(
                          style: FilledButton.styleFrom(
                              backgroundColor: _accent,
                              foregroundColor: Colors.black),
                          onPressed: () => _openRoomChat(room),
                          child: const Text('Enter as Host',
                              style: TextStyle(fontWeight: FontWeight.w700)),
                        )
                      : myRole == 'player'
                          ? FilledButton(
                              style: FilledButton.styleFrom(
                                  backgroundColor: _accent,
                                  foregroundColor: Colors.black),
                              onPressed: () => _openRoomChat(room),
                              child: const Text('Open Room',
                                  style: TextStyle(fontWeight: FontWeight.w700)),
                            )
                          : isCreator
                              ? FilledButton(
                                  style: FilledButton.styleFrom(
                                      backgroundColor: const Color(0xFF1B1F27),
                                      foregroundColor: Colors.white),
                                  onPressed: () => _openRoomChat(room),
                                  child: const Text('View Room (Creator)',
                                      style: TextStyle(
                                          fontWeight: FontWeight.w700)),
                                )
                              : OutlinedButton(
                                  onPressed: locked
                                      ? null
                                      : () => _joinRoom(rid,
                                          role: isHost ? 'host' : null),
                                  child: const Text('Join Room'),
                                ),
                ),
                if (myRole == 'player' && !isHost) ...[
                  const SizedBox(width: 6),
                  IconButton(
                    onPressed: () => _leaveRoom(rid),
                    icon: const Icon(Icons.logout, color: _red, size: 18),
                  ),
                ],
                if (isHost) ...[
                  const SizedBox(width: 8),
                  IconButton(
                    onPressed: () => _hostAction(room, 'lock'),
                    icon: Icon(locked ? Icons.lock : Icons.lock_open,
                        color: Colors.white),
                  ),
                ],
                if (isCreator || isHost) ...[
                  IconButton(
                    onPressed: () => _hostAction(room, 'close'),
                    icon: const Icon(Icons.close, color: _red),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _roomChatView(Map<String, dynamic> room) {
    final rid = room['id'].toString();
    final title = (room['title'] ?? 'Tournament Room').toString();
    final locked = room['status'] == 'locked';
    final isHost = _isRoomHost(room);
    final isCreator = _isRoomCreator(room);
    final myRole = _myRoleInRoom(room);
    final canTalk = isHost || (myRole == 'player' && !locked);

    return Column(
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
          decoration: const BoxDecoration(
            color: Color(0xFF0E1016),
            border: Border(bottom: BorderSide(color: Color(0xFF1E2230))),
          ),
          child: Row(
            children: [
              IconButton(
                onPressed: _closeRoomChat,
                icon: const Icon(Icons.arrow_back, color: Colors.white),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.w700)),
                    Text(
                      '${_countdown((room['expires_at'] ?? '').toString())} • ${locked ? 'Locked' : 'Open'}',
                      style: const TextStyle(color: _muted, fontSize: 11.5),
                    ),
                  ],
                ),
              ),
              if (isHost)
                IconButton(
                  onPressed: () => _hostAction(room, 'lock'),
                  icon: Icon(locked ? Icons.lock : Icons.lock_open,
                      color: Colors.white),
                  tooltip: locked ? 'Unlock room' : 'Lock room',
                ),
              if (isCreator || isHost)
                IconButton(
                  onPressed: () => _hostAction(room, 'close'),
                  icon: const Icon(Icons.close, color: _red),
                  tooltip: 'Close room',
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final p in (_players[rid] ?? const []))
                Chip(
                  backgroundColor: const Color(0xFF181B22),
                  side: const BorderSide(color: Color(0xFF262B3A)),
                  label: Text(
                    '${_nameOf(p['user_id'].toString())}${p['role'] == 'host' ? ' (Host)' : ''}',
                    style: TextStyle(
                        color: p['role'] == 'host' ? _gold : Colors.white,
                        fontSize: 11.5),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: _roomMsgs.isEmpty
              ? const Center(
                  child: Text('No messages yet.',
                      style: TextStyle(color: _muted, fontSize: 13)))
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                  itemCount: _roomMsgs.length,
                  itemBuilder: (_, i) {
                    final m = _roomMsgs[i];
                    final sid = m['sender_id'].toString();
                    final mine = sid == _me;
                    final name = _nameOf(sid);
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        mainAxisAlignment: mine
                            ? MainAxisAlignment.end
                            : MainAxisAlignment.start,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          if (!mine) ...[
                            VAvatar(
                                url: _profiles[sid]?['avatar_url']?.toString(),
                                size: 24),
                            const SizedBox(width: 6),
                          ],
                          Container(
                            constraints: BoxConstraints(
                                maxWidth:
                                    MediaQuery.of(context).size.width * 0.7),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 11, vertical: 8),
                            decoration: BoxDecoration(
                              color: mine
                                  ? const Color(0xFF2A3560)
                                  : const Color(0xFF161922),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: const Color(0xFF232836)),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (!mine)
                                  Text(name,
                                      style: const TextStyle(
                                          color: _accent,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600)),
                                Text((m['body'] ?? '').toString(),
                                    style: const TextStyle(
                                        color: Colors.white, fontSize: 13.5)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
        SafeArea(
          top: false,
          child: Container(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
            decoration: const BoxDecoration(
              color: Color(0xFF0B0D10),
              border: Border(top: BorderSide(color: Color(0xFF1C2127))),
            ),
            child: canTalk
                ? Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _roomMsgCtrl,
                          style: const TextStyle(
                              color: Colors.white, fontSize: 14),
                          decoration: InputDecoration(
                            hintText: 'Message room...',
                            hintStyle: const TextStyle(color: _muted),
                            filled: true,
                            fillColor: const Color(0xFF141824),
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 10),
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(22),
                                borderSide: BorderSide.none),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      GestureDetector(
                        onTap: _sendRoomMsg,
                        child: Container(
                          width: 40,
                          height: 40,
                          decoration: const BoxDecoration(
                              color: _accent, shape: BoxShape.circle),
                          child: const Icon(Icons.arrow_upward_rounded,
                              color: Colors.black, size: 20),
                        ),
                      ),
                    ],
                  )
                : Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 8),
                    child: Row(
                      children: [
                        const Icon(Icons.visibility_outlined,
                            color: _muted, size: 16),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            isCreator && !isHost
                                ? 'You are only the creator. You can read messages and close the room, but cannot talk or lock.'
                                : locked
                                    ? 'Room is locked by the Host. Only the Host can talk.'
                                    : 'Only room players can talk.',
                            style: const TextStyle(
                                color: _muted, fontSize: 12, height: 1.3),
                          ),
                        ),
                      ],
                    ),
                  ),
          ),
        ),
      ],
    );
  }
}

class _ElbowPainter extends CustomPainter {
  _ElbowPainter({required this.parentCount});
  final int parentCount;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = _line
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    final totalH = size.height;
    final childCount = parentCount * 2;
    final childSlot = totalH / childCount;
    final midX = size.width / 2;

    for (var i = 0; i < parentCount; i++) {
      final c1Y = childSlot * (i * 2) + childSlot / 2;
      final c2Y = childSlot * (i * 2 + 1) + childSlot / 2;
      final pY = (c1Y + c2Y) / 2;

      canvas.drawLine(Offset(midX, c1Y), Offset(midX, c2Y), paint);
      canvas.drawLine(Offset(0, c1Y), Offset(midX, c1Y), paint);
      canvas.drawLine(Offset(0, c2Y), Offset(midX, c2Y), paint);
      canvas.drawLine(Offset(midX, pY), Offset(size.width, pY), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _ElbowPainter oldDelegate) =>
      oldDelegate.parentCount != parentCount;
}