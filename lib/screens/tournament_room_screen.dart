import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'chat_screen.dart' show ChatAvatar;
import '../widgets/v_bubble.dart';
import '../widgets/v_voice.dart';

const _grey = Color(0xFF8A8A8A);
const _line = Color(0xFF1E1E1E);
const _nameBlue = Color(0xFF7FA6F0);
const _amber = Color(0xFFE0A24A);
const _red = Color(0xFFFF5A67);

class TournamentRoomScreen extends StatefulWidget {
  const TournamentRoomScreen({
    super.key,
    required this.roomId,
    required this.groupId,
  });

  final String roomId;
  final String groupId;

  @override
  State<TournamentRoomScreen> createState() => _TournamentRoomScreenState();
}

class _TournamentRoomScreenState extends State<TournamentRoomScreen> {
  final _sb = Supabase.instance.client;
  final _input = TextEditingController();
  final _focus = FocusNode();

  late final Stream<List<Map<String, dynamic>>> _stream = _sb
      .from('messages')
      .stream(primaryKey: ['id'])
      .eq('conversation_id', widget.roomId)
      .order('created_at', ascending: false)
      .limit(100);

  StreamSubscription<dynamic>? _reactSub;
  List<Map<String, dynamic>> _reactions = [];
  Map<String, dynamic>? _room;
  List<Map<String, dynamic>> _members = [];
  Map<String, Map<String, dynamic>> _people = {};
  Map<String, dynamic>? _replyTo;

  bool _loading = true;
  bool _sending = false;
  bool _recording = false;
  Timer? _timer;
  Duration _left = Duration.zero;

  String get _me => _sb.auth.currentUser?.id ?? '';

  bool get _isAdmin => _room?['room_admin_id']?.toString() == _me;
  bool get _isHost => _room?['room_host_id']?.toString() == _me;

  Map<String, dynamic>? get _myMembership {
    for (final m in _members) {
      if (m['user_id'].toString() == _me) return m;
    }
    return null;
  }

  bool get _isMuted => _myMembership?['room_muted'] == true;

  bool get _canSend {
    if (_isAdmin) return false;
    if (_isMuted) return false;
    return true;
  }

  int get _playerCount =>
      _members.where((m) => m['role'] != 'admin').length;

  @override
  void initState() {
    super.initState();
    _load();
    _watchReactions();
    _timer = Timer.periodic(const Duration(seconds: 20), (_) {
      _load();
      _tick();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _reactSub?.cancel();
    _input.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(msg),
        backgroundColor: const Color(0xFF1A1A1A),
      ));
  }

  void _tick() {
    final exp = DateTime.tryParse('${_room?['expires_at']}')?.toLocal();
    if (exp == null) return;
    final diff = exp.difference(DateTime.now());
    if (!mounted) return;
    if (diff.isNegative) {
      Navigator.of(context).pop();
      return;
    }
    setState(() => _left = diff);
  }

  Future<void> _load() async {
    try {
      try {
        await _sb.rpc('process_expired_rooms');
      } catch (_) {}

      final r = await _sb
          .from('conversations')
          .select()
          .eq('id', widget.roomId)
          .maybeSingle();

      if (r == null) {
        if (mounted) Navigator.of(context).pop();
        return;
      }

      final ms = await _sb
          .from('conversation_members')
          .select('user_id, role, is_host, room_muted, can_speak')
          .eq('conversation_id', widget.roomId);

      final ids = [
        for (final m in ms) m['user_id'].toString(),
      ];

      Map<String, Map<String, dynamic>> ppl = {};
      if (ids.isNotEmpty) {
        final profs = await _sb
            .from('profiles')
            .select('id, username, display_name, avatar_url')
            .inFilter('id', ids);
        ppl = {
          for (final p in profs)
            p['id'].toString(): Map<String, dynamic>.from(p as Map),
        };
      }

      if (!mounted) return;
      setState(() {
        _room = Map<String, dynamic>.from(r as Map);
        _members = [
          for (final m in ms) Map<String, dynamic>.from(m as Map),
        ];
        _people = ppl;
        _loading = false;
      });
      _tick();
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _watchReactions() {
    _reactSub = _sb
        .from('message_reactions')
        .stream(primaryKey: ['message_id', 'user_id', 'emoji'])
        .eq('conversation_id', widget.roomId)
        .listen((rows) {
      if (mounted) {
        setState(() => _reactions = List<Map<String, dynamic>>.from(rows));
      }
    }, onError: (_) {});
  }

  String _nameOf(String id) {
    if (id == _me) return 'You';
    final p = _people[id];
    return (p?['display_name'] ?? p?['username'] ?? 'Player').toString();
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty || _sending || !_canSend) return;
    setState(() => _sending = true);
    try {
      await _sb.from('messages').insert({
        'conversation_id': widget.roomId,
        'sender_id': _me,
        'body': text,
        if (_replyTo != null) 'reply_to': _replyTo!['id'],
      });
      _input.clear();
      if (mounted) setState(() => _replyTo = null);
    } on PostgrestException catch (e) {
      _toast(e.message);
    } catch (_) {
      _toast('Could not send.');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _sendVoice(String path, int ms) async {
    if (!_canSend) {
      if (mounted) setState(() => _recording = false);
      return;
    }
    try {
      final url = await vUploadVoice(path);
      await _sb.from('messages').insert({
        'conversation_id': widget.roomId,
        'sender_id': _me,
        'body': kVoiceText,
        'audio_url': url,
        'audio_ms': ms,
        if (_replyTo != null) 'reply_to': _replyTo!['id'],
      });
      if (mounted) setState(() => _replyTo = null);
    } catch (_) {
      _toast('Could not send voice message.');
    } finally {
      if (mounted) setState(() => _recording = false);
    }
  }

  Future<void> _toggleReact(String mid, String emoji) async {
    final existing = _reactions
        .where((r) =>
            r['message_id'].toString() == mid &&
            r['user_id'].toString() == _me)
        .toList();
    final same = existing.any((r) => r['emoji'] == emoji);

    setState(() {
      _reactions.removeWhere((r) =>
          r['message_id'].toString() == mid &&
          r['user_id'].toString() == _me);
      if (!same) {
        _reactions.add({
          'message_id': mid,
          'conversation_id': widget.roomId,
          'user_id': _me,
          'emoji': emoji,
        });
      }
    });

    try {
      await _sb
          .from('message_reactions')
          .delete()
          .eq('message_id', mid)
          .eq('user_id', _me);
      if (!same) {
        await _sb.from('message_reactions').insert({
          'message_id': mid,
          'conversation_id': widget.roomId,
          'user_id': _me,
          'emoji': emoji,
        });
      }
    } catch (_) {}
  }

  Future<void> _act(String action, {String? target}) async {
    try {
      await _sb.rpc('tournament_action', params: {
        'p_cid': widget.roomId,
        'p_action': action,
        'p_target': target,
      });
      await _load();
      if (action == 'dissolve' && mounted) Navigator.of(context).pop();
    } on PostgrestException catch (e) {
      _toast(e.message);
    } catch (_) {
      _toast('Could not update room.');
    }
  }

  Future<void> _managePlayers() async {
    if (!_isHost && !_isAdmin) return;

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF14171B),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Players',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 10),
              for (final m in _members)
                if (m['role'] != 'admin')
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: ChatAvatar(
                      url: _people[m['user_id'].toString()]?['avatar_url']
                          ?.toString(),
                      size: 36,
                    ),
                    title: Row(
                      children: [
                        Flexible(
                          child: Text(
                            _nameOf(m['user_id'].toString()),
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 14.5,
                            ),
                          ),
                        ),
                        if (m['is_host'] == true) ...[
                          const SizedBox(width: 6),
                          const Text(
                            'HOST',
                            style: TextStyle(
                              color: _amber,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ],
                    ),
                    trailing: PopupMenuButton<String>(
                      color: const Color(0xFF1A1A1A),
                      onSelected: (v) {
                        Navigator.pop(sheet);
                        if (v == 'host') {
                          _act('set_host', target: m['user_id'].toString());
                        }
                        if (v == 'mute') {
                          _act('mute', target: m['user_id'].toString());
                        }
                        if (v == 'unmute') {
                          _act('unmute', target: m['user_id'].toString());
                        }
                        if (v == 'remove') {
                          _act('remove', target: m['user_id'].toString());
                        }
                      },
                      itemBuilder: (_) => [
                        if (_isAdmin)
                          const PopupMenuItem(
                            value: 'host',
                            child: Text('Make host',
                                style: TextStyle(color: Colors.white)),
                          ),
                        PopupMenuItem(
                          value: m['room_muted'] == true ? 'unmute' : 'mute',
                          child: Text(
                            m['room_muted'] == true ? 'Unmute' : 'Mute',
                            style: const TextStyle(color: Colors.white),
                          ),
                        ),
                        const PopupMenuItem(
                          value: 'remove',
                          child: Text('Remove from room',
                              style: TextStyle(color: _red)),
                        ),
                      ],
                    ),
                  ),
              const SizedBox(height: 8),
              if (_isHost || _isAdmin)
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    onPressed: () async {
                      Navigator.pop(sheet);
                      await _addMorePlayers();
                    },
                    child: Text(
                      _playerCount >= 6
                          ? 'Room full (6/6)'
                          : 'Add player (${_playerCount}/6)',
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<Set<String>> _busyPlayers() async {
    final busy = <String>{};
    try {
      final rooms = await _sb.rpc(
        'active_tournament_rooms',
        params: {'p_group': widget.groupId},
      );
      for (final r in (rooms as List)) {
        final rid = (r as Map)['conversation_id'].toString();
        final rows = await _sb
            .from('conversation_members')
            .select('user_id')
            .eq('conversation_id', rid);
        for (final x in rows) {
          busy.add(x['user_id'].toString());
        }
      }
    } catch (_) {}
    return busy;
  }

  Future<void> _addMorePlayers() async {
    if (_playerCount >= 6) return;

    try {
      final gm = await _sb
          .from('conversation_members')
          .select('user_id')
          .eq('conversation_id', widget.groupId);
      final busy = await _busyPlayers();
      final existing = _members.map((e) => e['user_id'].toString()).toSet();

      final ids = [
        for (final r in gm)
          if (!existing.contains(r['user_id'].toString()) &&
              !busy.contains(r['user_id'].toString()))
            r['user_id'].toString(),
      ];
      if (ids.isEmpty) {
        _toast('No available members to add.');
        return;
      }
      final profs = await _sb
          .from('profiles')
          .select('id, username, display_name, avatar_url')
          .inFilter('id', ids);

      if (!mounted) return;
      final picked = await showModalBottomSheet<String>(
        context: context,
        backgroundColor: const Color(0xFF14171B),
        builder: (sheet) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final p in profs)
                ListTile(
                  leading:
                      ChatAvatar(url: p['avatar_url']?.toString(), size: 38),
                  title: Text(
                    '${p['display_name'] ?? p['username'] ?? 'User'}',
                    style: const TextStyle(color: Colors.white),
                  ),
                  onTap: () => Navigator.of(sheet).pop(p['id'].toString()),
                ),
            ],
          ),
        ),
      );
      if (picked == null) return;
      await _act('add', target: picked);
    } catch (_) {
      _toast('Could not load group members.');
    }
  }

  String _countdown(Duration d) {
    if (d.isNegative) return '0m';
    final h = d.inHours;
    final m = d.inMinutes % 60;
    return h > 0 ? '${h}h ${m}m' : '${m}m';
  }

  String _hm(dynamic iso) {
    final t = DateTime.tryParse('$iso')?.toLocal();
    if (t == null) return '';
    final h = t.hour.toString().padLeft(2, '0');
    final m = t.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  @override
  Widget build(BuildContext context) {
    final hostId = _room?['room_host_id']?.toString() ?? '';
    final hostName = hostId.isEmpty ? '—' : _nameOf(hostId);

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        elevation: 0,
        scrolledUnderElevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              (_room?['room_topic'] ?? 'Tournament Room').toString(),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 15.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            Text(
              'Host: $hostName  •  ${_playerCount}/6  •  ${_countdown(_left)} left',
              style: const TextStyle(color: _grey, fontSize: 11.5),
            ),
          ],
        ),
        actions: [
          if (_isHost || _isAdmin)
            IconButton(
              onPressed: _managePlayers,
              icon: const Icon(Icons.group_add_outlined, color: Colors.white),
              tooltip: 'Manage players',
            ),
          IconButton(
            onPressed: () => showModalBottomSheet<void>(
              context: context,
              backgroundColor: const Color(0xFF14171B),
              builder: (sheet) => SafeArea(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ListTile(
                      leading:
                          const Icon(Icons.exit_to_app, color: Colors.white),
                      title: const Text('Close room view',
                          style: TextStyle(color: Colors.white)),
                      onTap: () {
                        Navigator.pop(sheet);
                        Navigator.of(context).pop();
                      },
                    ),
                    if (_isAdmin)
                      ListTile(
                        leading:
                            const Icon(Icons.delete_outline, color: _red),
                        title: const Text('Dissolve room',
                            style: TextStyle(color: _red)),
                        onTap: () {
                          Navigator.pop(sheet);
                          _act('dissolve');
                        },
                      ),
                  ],
                ),
              ),
            ),
            tooltip: 'Room options',
            icon: const Icon(Icons.more_vert, color: Colors.white),
          ),
        ],
      ),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(
                  strokeWidth: 2, color: Colors.white),
            )
          : Column(
              children: [
                if (_isAdmin)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 8),
                    color: const Color(0xFF12141A),
                    child: const Text(
                      'Admin spectator mode — you can manage players but not chat here.',
                      style: TextStyle(color: _grey, fontSize: 12),
                    ),
                  ),
                Expanded(child: _messages()),
                _composer(),
              ],
            ),
    );
  }

  Widget _messages() {
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: _stream,
      builder: (context, snap) {
        if (!snap.hasData) return const SizedBox.shrink();
        final msgs = snap.data!;
        if (msgs.isEmpty) {
          return const Center(
            child: Text('Tournament room ready. Say hi.',
                style: TextStyle(color: _grey)),
          );
        }
        return ListView.builder(
          reverse: true,
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
          itemCount: msgs.length,
          itemBuilder: (context, i) {
            final m = msgs[i];
            final mine = m['sender_id'].toString() == _me;
            final sender = m['sender_id'].toString();
            final p = _people[sender];
            final name = _nameOf(sender);
            final deleted = m['deleted_at'] != null;

            final quoted = msgs.where((x) => x['id'] == m['reply_to']);
            final reacts = _reactions
                .where((r) => r['message_id'].toString() == m['id'].toString())
                .toList();
            final counts = <String, int>{};
            final myR = <String>{};
            for (final r in reacts) {
              final e = r['emoji'].toString();
              counts[e] = (counts[e] ?? 0) + 1;
              if (r['user_id'].toString() == _me) myR.add(e);
            }
            final hasBadge = counts.isNotEmpty;

            return Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                mainAxisAlignment:
                    mine ? MainAxisAlignment.end : MainAxisAlignment.start,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (!mine) ...[
                    ChatAvatar(url: p?['avatar_url']?.toString(), size: 28),
                    const SizedBox(width: 7),
                  ],
                  VHold(
                    onHold: () => _actions(m),
                    onSwipe: deleted ? null : () => setState(() => _replyTo = m),
                    child: Container(
                      margin: EdgeInsets.only(bottom: hasBadge ? 10 : 0),
                      constraints: BoxConstraints(
                        maxWidth: MediaQuery.of(context).size.width * 0.72,
                      ),
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Container(
                            padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
                            decoration: vBubbleDecoration(mine),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (!mine)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 2),
                                    child: Text(
                                      name,
                                      style: const TextStyle(
                                        color: _nameBlue,
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                if (quoted.isNotEmpty && !deleted)
                                  vQuoteBox(
                                    name: _nameOf(
                                        quoted.first['sender_id'].toString()),
                                    text:
                                        (quoted.first['body'] ?? '').toString(),
                                  ),
                                Text(
                                  deleted
                                      ? 'Message deleted'
                                      : (m['body'] ?? '').toString(),
                                  style: TextStyle(
                                    color: deleted ? _grey : Colors.white,
                                    fontSize: 14.5,
                                    height: 1.3,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: Text(
                                    _hm(m['created_at']),
                                    style: const TextStyle(
                                        color: _grey, fontSize: 9.5),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (hasBadge)
                            Positioned(
                              right: 5,
                              bottom: -9,
                              child: VWhatsAppReactionBadge(
                                counts: counts,
                                mine: myR,
                                onTap: (e) =>
                                    _toggleReact(m['id'].toString(), e),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _actions(Map<String, dynamic> m) {
    final id = m['id'].toString();
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF14171B),
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: vEmojiRow([], (e) {
                Navigator.pop(ctx);
                _toggleReact(id, e);
              }, () async {
                Navigator.pop(ctx);
                final e = await vAskEmoji(context);
                if (e != null) _toggleReact(id, e);
              }),
            ),
            if (!_isAdmin)
              ListTile(
                leading: const Icon(Icons.reply, color: Colors.white),
                title: const Text('Reply',
                    style: TextStyle(color: Colors.white)),
                onTap: () {
                  Navigator.pop(ctx);
                  setState(() => _replyTo = m);
                },
              ),
            const SizedBox(height: 6),
          ],
        ),
      ),
    );
  }

  Widget _composer() {
    if (_isAdmin) {
      return SafeArea(
        top: false,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
          decoration: const BoxDecoration(
            border: Border(top: BorderSide(color: _line)),
          ),
          child: const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.visibility_outlined, color: _grey, size: 16),
              SizedBox(width: 8),
              Text(
                'Only players and host can send messages here.',
                style: TextStyle(color: _grey, fontSize: 13),
              ),
            ],
          ),
        ),
      );
    }

    if (_isMuted) {
      return SafeArea(
        top: false,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
          decoration: const BoxDecoration(
            border: Border(top: BorderSide(color: _line)),
          ),
          child: const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.mic_off_outlined, color: _grey, size: 16),
              SizedBox(width: 8),
              Text(
                'You are muted by the host.',
                style: TextStyle(color: _grey, fontSize: 13),
              ),
            ],
          ),
        ),
      );
    }

    return SafeArea(
      top: false,
      child: Container(
        decoration: const BoxDecoration(
          color: Color(0xFF0F1014),
          border: Border(top: BorderSide(color: _line)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_replyTo != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 6, 0),
                child: vQuoteBox(
                  name: _nameOf(_replyTo!['sender_id'].toString()),
                  text: (_replyTo!['body'] ?? '').toString(),
                ),
              ),
            if (_recording)
              VRecordBar(
                onCancel: () => setState(() => _recording = false),
                onSend: _sendVoice,
              )
            else
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _input,
                        focusNode: _focus,
                        onChanged: (_) => setState(() {}),
                        minLines: 1,
                        maxLines: 4,
                        style: const TextStyle(
                            color: Colors.white, fontSize: 15),
                        decoration: InputDecoration(
                          hintText: 'Message room...',
                          hintStyle: const TextStyle(color: _grey),
                          suffixIcon: _input.text.trim().isNotEmpty
                              ? null
                              : IconButton(
                                  onPressed: () =>
                                      setState(() => _recording = true),
                                  icon: const Icon(Icons.mic_none_rounded,
                                      color: Colors.white70, size: 22),
                                ),
                          filled: true,
                          fillColor: const Color(0xFF16161A),
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 10),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(22),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: _send,
                      icon: const Icon(Icons.send_rounded,
                          color: Colors.white, size: 22),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}