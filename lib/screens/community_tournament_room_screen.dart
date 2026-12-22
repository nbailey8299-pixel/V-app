import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'home_widgets.dart' show VAvatar;

const _bg = Color(0xFF000000);
const _card = Color(0xFF121212);
const _line = Color(0xFF222222);
const _grey = Color(0xFF8A8A8A);
const _accent = Color(0xFF8AB4F8);
const _red = Color(0xFFF43F5E);

class CommunityTournamentRoomScreen extends StatefulWidget {
  const CommunityTournamentRoomScreen({
    super.key,
    required this.communityId,
  });

  final String communityId;

  @override
  State<CommunityTournamentRoomScreen> createState() =>
      _CommunityTournamentRoomScreenState();
}

class _CommunityTournamentRoomScreenState
    extends State<CommunityTournamentRoomScreen> {
  final _sb = Supabase.instance.client;
  StreamSubscription<dynamic>? _roomSub;
  StreamSubscription<dynamic>? _playerSub;

  bool _loading = true;
  String _myRole = 'member';
  List<Map<String, dynamic>> _rooms = [];
  final Map<String, List<Map<String, dynamic>>> _players = {};
  final Map<String, Map<String, dynamic>> _profiles = {};

  String get _me => _sb.auth.currentUser?.id ?? '';
  bool get _isCommAdmin => _myRole == 'owner' || _myRole == 'admin';

  @override
  void initState() {
    super.initState();
    _boot();
  }

  @override
  void dispose() {
    _roomSub?.cancel();
    _playerSub?.cancel();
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
    try {
      final mem = await _sb
          .from('community_members')
          .select('role')
          .eq('community_id', widget.communityId)
          .eq('user_id', _me)
          .maybeSingle();
      _myRole = (mem?['role'] ?? 'member').toString();

      final rows = await _sb
          .from('tournament_rooms')
          .select()
          .eq('community_id', widget.communityId)
          .gt('expires_at', DateTime.now().toUtc().toIso8601String())
          .order('created_at', ascending: false);
      final list = [for (final r in rows) Map<String, dynamic>.from(r as Map)];

      if (!mounted) return;
      setState(() {
        _rooms = list;
        _loading = false;
      });

      _roomSub = _sb
          .from('tournament_rooms')
          .stream(primaryKey: ['id'])
          .eq('community_id', widget.communityId)
          .listen((rows) {
        final now = DateTime.now().toUtc();
        final active = [
          for (final r in rows)
            if (DateTime.tryParse((r['expires_at'] ?? '').toString())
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

      _playerSub = _sb
          .from('tournament_room_players')
          .stream(primaryKey: ['room_id', 'user_id'])
          .listen((rows) {
        final map = <String, List<Map<String, dynamic>>>{};
        for (final r in rows) {
          final rid = r['room_id'].toString();
          map
              .putIfAbsent(rid, () => [])
              .add(Map<String, dynamic>.from(r as Map));
        }
        if (!mounted) return;
        setState(() {
          _players
            ..clear()
            ..addAll(map);
        });
        final ids = <String>{
          for (final r in rows) r['user_id'].toString(),
        };
        _loadProfiles(ids);
      }, onError: (_) {});

      for (final r in list) {
        _loadPlayers(r['id'].toString());
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadPlayers(String roomId) async {
    try {
      final rows = await _sb
          .from('tournament_room_players')
          .select()
          .eq('room_id', roomId);
      final list = [for (final r in rows) Map<String, dynamic>.from(r as Map)];
      if (!mounted) return;
      setState(() => _players[roomId] = list);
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
                  style: TextStyle(color: _grey, fontSize: 13)),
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
            'owner_type': 'community',
            'community_id': widget.communityId,
            'host_id': _me,
            'title': title,
            'max_players': maxPlayers,
            'status': 'open',
          })
          .select()
          .single();
      final rid = row['id'].toString();
      await _joinRoom(rid, role: 'host');
    } catch (e) {
      _toast('Could not create room.');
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
      } else if (_isCommAdmin) {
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

  String _countdown(String iso) {
    final exp = DateTime.tryParse(iso)?.toLocal();
    if (exp == null) return '';
    final diff = exp.difference(DateTime.now());
    if (diff.isNegative) return 'Expired';
    final h = diff.inHours;
    final m = diff.inMinutes % 60;
    return '${h}h ${m}m left';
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
        title: const Text(
          'Tournament Rooms',
          style: TextStyle(color: Colors.white, fontSize: 17),
        ),
      ),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            )
          : _rooms.isEmpty
              ? const Center(
                  child: Text(
                    'No active tournament room.\nOpen one for 24h.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: _grey),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 90),
                  itemCount: _rooms.length,
                  itemBuilder: (_, i) => _roomCard(_rooms[i]),
                ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: _accent,
        foregroundColor: Colors.black,
        onPressed: _createRoom,
        icon: const Icon(Icons.add),
        label: const Text('New Room'),
      ),
    );
  }

  Widget _roomCard(Map<String, dynamic> room) {
    final rid = room['id'].toString();
    final title = (room['title'] ?? 'Tournament Room').toString();
    final maxP = (room['max_players'] as num? ?? 6).toInt();
    final isHost = room['host_id'].toString() == _me;
    final locked = room['status'] == 'locked' || room['status'] == 'closed';
    final list = _players[rid] ?? const [];
    final myEntry =
        list.where((p) => p['user_id'].toString() == _me).toList();
    final joined = myEntry.isNotEmpty;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFF1B1F27),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${list.length}/$maxP',
                  style: const TextStyle(color: _accent, fontSize: 12),
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            '${_countdown((room['expires_at'] ?? '').toString())} • ${locked ? 'Locked' : 'Open'}',
            style: const TextStyle(color: _grey, fontSize: 12),
          ),
          const SizedBox(height: 12),
          if (list.isNotEmpty)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final p in list)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 5,
                    ),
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
                        Text(
                          _nameOf(p['user_id'].toString()),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          p['role'] == 'host'
                              ? 'Host'
                              : p['role'] == 'spectator'
                                  ? 'Spec'
                                  : '',
                          style: TextStyle(
                            color: p['role'] == 'host'
                                ? const Color(0xFFE0A24A)
                                : _accent,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          const SizedBox(height: 12),
          Row(
            children: [
              if (!joined)
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: _accent,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                    ),
                    onPressed: locked
                        ? null
                        : () => _joinRoom(
                              rid,
                              role: isHost ? 'host' : null,
                            ),
                    child: Text(
                      isHost
                          ? 'Enter as Host'
                          : _isCommAdmin
                              ? 'Spectate'
                              : 'Join Room',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                )
              else
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _red,
                      side: const BorderSide(color: _red),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                    ),
                    onPressed: isHost ? null : () => _leaveRoom(rid),
                    child: Text(isHost ? 'You are Host' : 'Leave Room'),
                  ),
                ),
              if (isHost) ...[
                const SizedBox(width: 8),
                IconButton(
                  onPressed: () => _hostAction(room, 'lock'),
                  icon: Icon(
                    locked ? Icons.lock : Icons.lock_open,
                    color: Colors.white,
                  ),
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