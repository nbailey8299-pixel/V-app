import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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

class TournamentScreen extends StatefulWidget {
  const TournamentScreen({
    super.key,
    required this.ownerType,
    required this.ownerId,
    this.initialTab = 0,
  });

  final String ownerType; // 'community' or 'group'
  final String ownerId;
  final int initialTab; // 0 = Table, 1 = Room

  @override
  State<TournamentScreen> createState() => _TournamentScreenState();
}

class _TournamentScreenState extends State<TournamentScreen> {
  final _sb = Supabase.instance.client;
  final _scroll = ScrollController();

  late int _tab;
  bool _loading = true;
  bool _isAdmin = false;

  // Bracket
  String? _tid;
  Map<String, dynamic>? _tournament;
  List<Map<String, dynamic>> _matches = [];
  StreamSubscription<dynamic>? _matchSub;

  // Rooms
  List<Map<String, dynamic>> _rooms = [];
  final Map<String, List<Map<String, dynamic>>> _players = {};
  final Map<String, Map<String, dynamic>> _profiles = {};
  StreamSubscription<dynamic>? _roomSub;
  StreamSubscription<dynamic>? _playerSub;

  String get _me => _sb.auth.currentUser?.id ?? '';
  String get _ownerCol =>
      widget.ownerType == 'community' ? 'community_id' : 'group_id';

  static const _roundMeta = {
    'R16': 'Round of 16',
    'QF': 'Quarter-finals',
    'SF': 'Semi-finals',
    'F': 'Final',
  };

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
    _scroll.dispose();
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
      setState(() => _rooms = active);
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
      final rows = await _sb
          .from('tournament_room_players')
          .select()
          .eq('room_id', roomId);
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
                      color: selected ? _accent : const Color(0xFF2A2F3A),
                    ),
                  ),
                  child: Text(
                    label,
                    style: TextStyle(
                      color: selected ? Colors.black : Colors.white,
                      fontSize: 13,
                      fontWeight:
                          selected ? FontWeight.w700 : FontWeight.w500,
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
                      borderSide: BorderSide.none,
                    ),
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
                      borderSide: BorderSide.none,
                    ),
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
                      chip(
                        m[0].toUpperCase() + m.substring(1),
                        teamSize == m,
                        () => set(() => teamSize = m),
                      ),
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
                      padding: const EdgeInsets.symmetric(vertical: 13),
                    ),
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

  Future<void> _createRoom() async {
    final titleCtrl = TextEditingController(text: 'Tournament Room');
    int maxPlayers = 6;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF14171B),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => Padding(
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
              const Text('New Tournament Room',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w700)),
              const SizedBox(height: 12),
              TextField(
                controller: titleCtrl,
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  hintText: 'Room title',
                  hintStyle: const TextStyle(color: Colors.white38),
                  filled: true,
                  fillColor: const Color(0xFF1C1F24),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              const Text('Max players (2–6)',
                  style: TextStyle(color: _muted, fontSize: 13)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  for (final n in [2, 3, 4, 5, 6])
                    ChoiceChip(
                      label: Text('$n'),
                      selected: maxPlayers == n,
                      onSelected: (_) => set(() => maxPlayers = n),
                      selectedColor: _accent,
                      labelStyle: TextStyle(
                        color: maxPlayers == n ? Colors.black : Colors.white,
                      ),
                      backgroundColor: const Color(0xFF1C1F24),
                    ),
                ],
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: _accent,
                    foregroundColor: Colors.black,
                  ),
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Open Room'),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    final title = titleCtrl.text.trim();
    titleCtrl.dispose();
    if (ok != true || title.isEmpty) return;

    try {
      final row = await _sb
          .from('tournament_rooms')
          .insert({
            'owner_type': widget.ownerType,
            _ownerCol: widget.ownerId,
            'host_id': _me,
            'title': title,
            'max_players': maxPlayers,
            'status': 'open',
          })
          .select()
          .single();
      await _joinRoom(row['id'].toString(), role: 'host');
      await _loadRooms();
    } catch (e) {
      _toast('Could not create room: $e');
    }
  }

  Future<void> _joinRoom(String roomId, {String? role}) async {
    final room = _rooms.firstWhere(
      (r) => r['id'].toString() == roomId,
      orElse: () => <String, dynamic>{},
    );
    final existing = _players[roomId] ?? [];
    final isHost = room['host_id'].toString() == _me;
    final maxP = (room['max_players'] as num? ?? 6).toInt();
    final playersOnly = existing
        .where((p) =>
            p['role'].toString() == 'player' || p['role'].toString() == 'host')
        .length;

    String finalRole = role ?? 'player';
    if (finalRole == 'player') {
      if (isHost) {
        finalRole = 'host';
      } else if (_isAdmin) {
        finalRole = 'spectator';
      } else if (playersOnly >= maxP) {
        finalRole = 'spectator';
      }
    }

    try {
      await _sb.from('tournament_room_players').upsert({
        'room_id': roomId,
        'user_id': _me,
        'role': finalRole,
      });
      _toast(finalRole == 'spectator' ? 'Joined as spectator' : 'Joined room');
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
    if (!_scroll.hasClients) return;
    const colW = 230.0;
    final target = (index * colW).clamp(0.0, _scroll.position.maxScrollExtent);
    _scroll.animateTo(
      target,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOut,
    );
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
    final title = (_tournament?['title'] ?? 'Tournament').toString();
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
          if (_isAdmin)
            IconButton(
              onPressed: _tab == 0 ? _openCreateTournament : _createRoom,
              icon: Icon(
                _tab == 0 ? Icons.add_circle_outline : Icons.meeting_room,
                color: Colors.white,
              ),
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
                Expanded(
                  child: _tab == 0 ? _tableTab(keys) : _roomTab(),
                ),
              ],
            ),
    );
  }

  Widget _segBtn(int index, String label) {
    final active = _tab == index;
    return GestureDetector(
      onTap: () => setState(() => _tab = index),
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
                  backgroundColor: _accent,
                  foregroundColor: Colors.black,
                ),
                onPressed: _openCreateTournament,
                icon: const Icon(Icons.add),
                label: const Text('Create Tournament'),
              ),
            ],
          ],
        ),
      );
    }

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
              return GestureDetector(
                onTap: () => _jumpToRound(i),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  decoration: BoxDecoration(
                    color: _pillActive,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    label,
                    style: const TextStyle(
                      color: Colors.black,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 4),
        Expanded(
          child: SingleChildScrollView(
            controller: _scroll,
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(14, 8, 28, 24),
            child: _bracketTree(keys),
          ),
        ),
      ],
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
                  child: Text(
                    _roundMeta[key] ?? key,
                    style: const TextStyle(color: _muted, fontSize: 12),
                  ),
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
                  child: CustomPaint(
                    painter: _ElbowPainter(parentCount: nextCount),
                  ),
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
    final status = (m['status'] ?? 'Upcoming').toString();

    return Container(
      width: 190,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _cardBorder),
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
                  style: const TextStyle(color: Colors.white70, fontSize: 10),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(a, style: const TextStyle(color: Colors.white, fontSize: 13.5)),
          const SizedBox(height: 5),
          Text(b, style: const TextStyle(color: Colors.white, fontSize: 13.5)),
        ],
      ),
    );
  }

  Widget _roomTab() {
    if (_rooms.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('No active tournament room.',
                style: TextStyle(color: _muted, fontSize: 14)),
            const SizedBox(height: 6),
            const Text('Open one for 24h (2–6 players).',
                style: TextStyle(color: _muted, fontSize: 12)),
            const SizedBox(height: 14),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: _accent,
                foregroundColor: Colors.black,
              ),
              onPressed: _createRoom,
              icon: const Icon(Icons.add),
              label: const Text('New Room'),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 80),
      itemCount: _rooms.length,
      itemBuilder: (_, i) => _roomCard(_rooms[i]),
    );
  }

  Widget _roomCard(Map<String, dynamic> room) {
    final rid = room['id'].toString();
    final title = (room['title'] ?? 'Tournament Room').toString();
    final maxP = (room['max_players'] as num? ?? 6).toInt();
    final isHost = room['host_id'].toString() == _me;
    final locked = room['status'] == 'locked' || room['status'] == 'closed';
    final list = _players[rid] ?? const [];
    final joined = list.any((p) => p['user_id'].toString() == _me);

    return Container(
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
                          url: _profiles[p['user_id'].toString()]?['avatar_url']
                              ?.toString(),
                          size: 20,
                        ),
                        const SizedBox(width: 6),
                        Text(_nameOf(p['user_id'].toString()),
                            style: const TextStyle(
                                color: Colors.white, fontSize: 12)),
                        if (p['role'] == 'host' || p['role'] == 'spectator') ...[
                          const SizedBox(width: 4),
                          Text(
                            p['role'] == 'host' ? 'Host' : 'Spec',
                            style: TextStyle(
                              color: p['role'] == 'host'
                                  ? const Color(0xFFE0A24A)
                                  : _accent,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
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
                child: joined
                    ? OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: _red,
                          side: const BorderSide(color: _red),
                        ),
                        onPressed: isHost ? null : () => _leaveRoom(rid),
                        child: Text(isHost ? 'You are Host' : 'Leave Room'),
                      )
                    : FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: _accent,
                          foregroundColor: Colors.black,
                        ),
                        onPressed: locked
                            ? null
                            : () => _joinRoom(rid,
                                role: isHost ? 'host' : null),
                        child: Text(
                          isHost
                              ? 'Enter as Host'
                              : _isAdmin
                                  ? 'Spectate'
                                  : 'Join Room',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
              ),
              if (isHost) ...[
                const SizedBox(width: 8),
                IconButton(
                  onPressed: () => _hostAction(room, 'lock'),
                  icon: Icon(locked ? Icons.lock : Icons.lock_open,
                      color: Colors.white),
                ),
                IconButton(
                  onPressed: () => _hostAction(room, 'close'),
                  icon: const Icon(Icons.close, color: _red),
                ),
              ],
            ],
          ),
        ],
      ),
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