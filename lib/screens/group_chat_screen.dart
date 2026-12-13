import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'chat_screen.dart' show ChatAvatar;
import 'group_info_screen.dart';

const _grey = Color(0xFF8A8A8A);
const _line = Color(0xFF1E1E1E);
const _mine = Color(0xFF243056);
const _theirs = Color(0xFF17181D);
const _nameBlue = Color(0xFF7FA6F0);

/// A group conversation. Who can send is decided by the database:
/// admins always can, muted members never can, and when the group is locked
/// only members an admin allowed can. This screen just shows it nicely.
class GroupChatScreen extends StatefulWidget {
  const GroupChatScreen({
    super.key,
    required this.conversationId,
    required this.name,
  });

  final String conversationId;
  final String name;

  @override
  State<GroupChatScreen> createState() => _GroupChatScreenState();
}

class _GroupChatScreenState extends State<GroupChatScreen> {
  final _sb = Supabase.instance.client;
  final _input = TextEditingController();

  late final Stream<List<Map<String, dynamic>>> _stream = _sb
      .from('messages')
      .stream(primaryKey: ['id'])
      .eq('conversation_id', widget.conversationId)
      .order('created_at', ascending: false)
      .limit(100);

  Map<String, Map<String, dynamic>> _people = {};
  Map<String, dynamic>? _state;
  late String _title = widget.name;
  bool _sending = false;
  bool _left = false;
  Timer? _poll;

  String get _me => _sb.auth.currentUser?.id ?? '';

  @override
  void initState() {
    super.initState();
    _loadState();
    _loadPeople();
    _markRead();

    // Picks up a lock or mute an admin just made.
    _poll = Timer.periodic(
      const Duration(seconds: 15),
      (_) => _loadState(),
    );
  }

  @override
  void dispose() {
    _poll?.cancel();
    _markRead();
    _input.dispose();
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

  Future<void> _markRead() async {
    try {
      await _sb.rpc('group_mark_read', params: {'p_cid': widget.conversationId});
    } catch (_) {}
  }

  Future<void> _loadState() async {
    try {
      // carries out any removal an admin scheduled that is now due
      try {
        await _sb.rpc('process_due_removals');
      } catch (_) {}

      final r = await _sb
          .rpc('group_state', params: {'p_cid': widget.conversationId});
      final list = r as List;

      // empty = you were removed from this group
      if (list.isEmpty) {
        if (mounted && !_left) {
          _left = true;
          _toast('You are no longer in this group.');
          Navigator.of(context).pop();
        }
        return;
      }

      if (!mounted) return;

      final s = Map<String, dynamic>.from(list.first as Map);
      setState(() {
        _state = s;
        _title = (s['name'] ?? _title).toString();
      });
    } catch (_) {}
  }

  Future<void> _loadPeople() async {
    try {
      final r = await _sb
          .rpc('group_members', params: {'p_cid': widget.conversationId});
      if (!mounted) return;

      setState(() {
        _people = {
          for (final x in (r as List))
            (x as Map)['user_id'].toString(): Map<String, dynamic>.from(x),
        };
      });
    } catch (_) {}
  }

  Widget _titleAvatar() {
    final url = _state?['avatar_url']?.toString();
    const fallback = Icon(Icons.groups_rounded, color: _grey, size: 19);

    return ClipOval(
      child: Container(
        width: 34,
        height: 34,
        color: const Color(0xFF1C1C1C),
        child: (url != null && url.isNotEmpty)
            ? Image.network(
                url,
                fit: BoxFit.cover,
                errorBuilder: (c, e, s) => fallback,
              )
            : fallback,
      ),
    );
  }

  bool get _canSend {
    final s = _state;
    if (s == null) return true; // the database still checks every message
    if (s['my_role'] == 'admin') return true;
    if (s['my_muted'] == true) return false;
    if (s['locked'] == true && s['my_can_speak'] != true) return false;
    return true;
  }

  String get _blockedText => _state?['my_muted'] == true
      ? 'An admin muted you. You can read, but not send.'
      : 'Only admins and chosen members can send messages.';

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty || _sending) return;

    setState(() => _sending = true);

    try {
      await _sb.from('messages').insert({
        'conversation_id': widget.conversationId,
        'sender_id': _me,
        'body': text,
      });
      _input.clear();
    } on PostgrestException catch (e) {
      _toast(e.message);
      _loadState();
    } catch (_) {
      _toast('Could not send. Try again.');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _openInfo() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => GroupInfoScreen(conversationId: widget.conversationId),
      ),
    );

    if (mounted) {
      _loadState();
      _loadPeople();
    }
  }

  String _hm(dynamic iso) {
    final t = DateTime.tryParse('$iso')?.toLocal();
    if (t == null) return '';
    final h = t.hour.toString().padLeft(2, '0');
    final m = t.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  Widget _bubble(List<Map<String, dynamic>> msgs, int i) {
    final m = msgs[i];
    final sender = m['sender_id'].toString();
    final mine = sender == _me;
    final deleted = m['deleted_at'] != null;

    // The list is newest first, so "older" is the next index.
    final older = i + 1 < msgs.length ? msgs[i + 1] : null;
    final newer = i > 0 ? msgs[i - 1] : null;
    final firstOfRun = older == null || older['sender_id'].toString() != sender;
    final lastOfRun = newer == null || newer['sender_id'].toString() != sender;

    final p = _people[sender];
    final name = (p?['display_name'] ?? p?['username'] ?? 'Member').toString();
    final maxW = MediaQuery.of(context).size.width * 0.72;

    return Padding(
      padding: EdgeInsets.only(top: firstOfRun ? 10 : 2),
      child: Row(
        mainAxisAlignment:
            mine ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!mine)
            SizedBox(
              width: 32,
              child: lastOfRun
                  ? ChatAvatar(url: p?['avatar_url']?.toString(), size: 26)
                  : null,
            ),
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxW),
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
              decoration: BoxDecoration(
                color: mine ? _mine : _theirs,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!mine && firstOfRun)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 3),
                      child: Text(
                        name,
                        style: const TextStyle(
                          color: _nameBlue,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  Text(
                    deleted ? 'Message deleted' : (m['body'] ?? '').toString(),
                    style: TextStyle(
                      color: deleted ? _grey : Colors.white,
                      fontSize: 14.5,
                      height: 1.3,
                      fontStyle: deleted ? FontStyle.italic : FontStyle.normal,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Align(
                    alignment: Alignment.centerRight,
                    child: Text(
                      _hm(m['created_at']),
                      style: const TextStyle(color: _grey, fontSize: 10),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _messages() {
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: _stream,
      builder: (context, snap) {
        if (snap.hasError) {
          return Padding(
            padding: const EdgeInsets.all(32),
            child: Center(
              child: Text(
                'Could not load messages.\n\n${snap.error}',
                textAlign: TextAlign.center,
                style: const TextStyle(color: _grey, fontSize: 12),
              ),
            ),
          );
        }

        if (!snap.hasData) return const SizedBox.shrink();

        final msgs = [...snap.data!]..sort(
            (a, b) => '${b['created_at']}'.compareTo('${a['created_at']}'),
          );

        if (msgs.isEmpty) {
          return const Center(
            child: Text(
              'No messages yet. Say hi.',
              style: TextStyle(color: _grey),
            ),
          );
        }

        return ListView.builder(
          reverse: true,
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          itemCount: msgs.length,
          itemBuilder: (context, i) => _bubble(msgs, i),
        );
      },
    );
  }

  Widget _composer() {
    return Container(
      decoration: const BoxDecoration(
        color: Color(0xFF0F1014),
        border: Border(top: BorderSide(color: _line)),
      ),
      child: SafeArea(
        top: false,
        child: _canSend
            ? Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _input,
                        minLines: 1,
                        maxLines: 4,
                        textCapitalization: TextCapitalization.sentences,
                        style: const TextStyle(color: Colors.white, fontSize: 15),
                        decoration: InputDecoration(
                          hintText: 'Message',
                          hintStyle: const TextStyle(color: _grey),
                          filled: true,
                          fillColor: const Color(0xFF1A1A1A),
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 11,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(22),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: _send,
                      icon: const Icon(
                        Icons.send_rounded,
                        color: Colors.white,
                        size: 22,
                      ),
                    ),
                  ],
                ),
              )
            : Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 16,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.lock_outline_rounded,
                      size: 15,
                      color: _grey,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        _blockedText,
                        style: const TextStyle(color: _grey, fontSize: 13),
                      ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        titleSpacing: 0,
        title: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _openInfo,
          child: Row(
            children: [
              _titleAvatar(),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  _title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          IconButton(
            onPressed: _openInfo,
            tooltip: 'Group info',
            icon: const Icon(Icons.info_outline_rounded, size: 22),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(child: _messages()),
          _composer(),
        ],
      ),
    );
  }
}
