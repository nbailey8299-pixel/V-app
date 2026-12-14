import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'chat_screen.dart' show ChatAvatar;
import 'group_info_screen.dart';
import '../widgets/v_bubble.dart';
import '../widgets/v_voice.dart';

const _grey = Color(0xFF8A8A8A);
const _line = Color(0xFF1E1E1E);
const _mine = Color(0xFF243056);
const _theirs = Color(0xFF17181D);
const _nameBlue = Color(0xFF7FA6F0);
const _emojis = ['❤️', '😂', '👍', '🔥', '😮', '😢'];

/// A group conversation. Who can send is decided by the database:
/// admins always can, muted members never can, and when the group is locked
/// only members an admin allowed can. This screen just shows it nicely.
///
/// Everyone can react. Swipe a message to the right to reply. Admins (and
/// members, when an admin allows it) can pin one message.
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
  final _focus = FocusNode();

  late final Stream<List<Map<String, dynamic>>> _stream = _sb
      .from('messages')
      .stream(primaryKey: ['id'])
      .eq('conversation_id', widget.conversationId)
      .order('created_at', ascending: false)
      .limit(100);

  StreamSubscription<dynamic>? _reactSub;
  List<Map<String, dynamic>> _reactions = [];
  Map<String, dynamic>? _replyTo;
  Map<String, dynamic> _settings = {};

  Map<String, Map<String, dynamic>> _people = {};
  Map<String, dynamic>? _state;
  late String _title = widget.name;
  bool _sending = false;
  bool _left = false;
  bool _recording = false;
  Timer? _poll;

  String get _me => _sb.auth.currentUser?.id ?? '';
  bool get _isAdmin => _state?['my_role'] == 'admin';
  bool get _canPin => _isAdmin || _settings['members_can_pin'] == true;

  @override
  void initState() {
    super.initState();
    _loadState();
    _loadPeople();
    _loadSettings();
    _watchReactions();
    _markRead();
    _loadLocal();

    // Picks up a lock, mute or setting an admin just changed.
    _poll = Timer.periodic(const Duration(seconds: 15), (_) {
      _loadState();
      _loadSettings();
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    _reactSub?.cancel();
    _markRead();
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
        duration: const Duration(seconds: 2),
      ));
  }

  Future<void> _markRead() async {
    try {
      await _sb.rpc('group_mark_read', params: {'p_cid': widget.conversationId});
    } catch (_) {}
  }

  void _watchReactions() {
    _reactSub = _sb
        .from('message_reactions')
        .stream(primaryKey: ['message_id', 'user_id', 'emoji'])
        .eq('conversation_id', widget.conversationId)
        .listen((rows) {
      if (!mounted) return;
      setState(() => _reactions = List<Map<String, dynamic>>.from(rows));
    }, onError: (_) {});
  }

  Future<void> _loadSettings() async {
    try {
      final r = await _sb
          .rpc('group_get_settings', params: {'p_cid': widget.conversationId});
      final list = r as List;
      if (list.isNotEmpty && mounted) {
        setState(() => _settings = Map<String, dynamic>.from(list.first as Map));
      }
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

  String _nameOf(String id) {
    final p = _people[id];
    return (p?['display_name'] ?? p?['username'] ?? 'Member').toString();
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

  // ------------------------------------------------------------- actions

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty || _sending) return;

    final reply = _replyTo;
    setState(() => _sending = true);

    try {
      await _sb.from('messages').insert({
        'conversation_id': widget.conversationId,
        'sender_id': _me,
        'body': text,
        if (reply != null) 'reply_to': reply['id'],
      });
      _input.clear();
      if (mounted) setState(() => _replyTo = null);
    } on PostgrestException catch (e) {
      _toast(e.message);
      _loadState();
    } catch (_) {
      _toast('Could not send. Try again.');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _sendVoice(String path, int ms) async {
    final reply = _replyTo;
    try {
      final url = await vUploadVoice(path);
      await _sb.from('messages').insert({
        'conversation_id': widget.conversationId,
        'sender_id': _me,
        'body': kVoiceText,
        'audio_url': url,
        'audio_ms': ms,
        if (reply != null) 'reply_to': reply['id'],
      });
      if (mounted) setState(() => _replyTo = null);
    } on PostgrestException catch (e) {
      _toast(e.message);
      _loadState();
    } catch (_) {
      _toast('Could not send the voice message.');
    } finally {
      if (mounted) setState(() => _recording = false);
    }
  }

  Set<String> _hidden = {};
  List<String> _favs = [];

  Future<void> _loadLocal() async {
    final h = await vPrefList('hidden_messages');
    final f = await vPrefList('fav_emojis');
    if (mounted) {
      setState(() {
        _hidden = h.toSet();
        _favs = f;
      });
    }
  }

  Future<void> _hide(String id) async {
    setState(() => _hidden.add(id));
    await vSaveList('hidden_messages', _hidden);
  }

  Future<void> _addFav(String id) async {
    final e = await vAskEmoji(context);
    if (e == null) return;
    await _loadLocal();
    await _toggleReact(id, e);
  }

  bool _canUnsend(Map<String, dynamic> m) =>
      m['sender_id'].toString() == _me &&
      DateTime.now().difference(DateTime.parse(m['created_at'].toString())) <
          const Duration(minutes: 10);

  Future<void> _toggleReact(String mid, String emoji) async {
    final mine = _reactions.any((r) =>
        r['message_id'].toString() == mid &&
        r['user_id'].toString() == _me &&
        r['emoji'] == emoji);
    try {
      await _sb
          .from('message_reactions')
          .delete()
          .eq('message_id', mid)
          .eq('user_id', _me);
      if (!mine) {
        await _sb.from('message_reactions').insert(
            {'message_id': mid, 'user_id': _me, 'emoji': emoji});
      }
    } catch (_) {
      _toast('Could not react.');
    }
  }

  Future<void> _delete(String id) async {
    try {
      await _sb.rpc('delete_message', params: {'mid': id});
    } on PostgrestException catch (e) {
      _toast(e.message);
    } catch (_) {
      _toast('Could not delete.');
    }
  }

  Future<void> _pin(Map<String, dynamic> m) async {
    try {
      await _sb.rpc('group_pin_message', params: {
        'p_mid': m['id'],
        'p_pin': m['pinned_at'] == null,
      });
    } on PostgrestException catch (e) {
      _toast(e.message);
    } catch (_) {
      _toast('Could not pin.');
    }
  }

  void _startReply(Map<String, dynamic> m) {
    setState(() => _replyTo = m);
    WidgetsBinding.instance.addPostFrameCallback((_) => _focus.requestFocus());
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
      _loadSettings();
    }
  }

  void _actions(Map<String, dynamic> m) {
    if (m['deleted_at'] != null) return;
    final id = m['id'].toString();

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF14151A),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: vEmojiRow(_favs, (e) {
                Navigator.pop(ctx);
                _toggleReact(id, e);
              }, () {
                Navigator.pop(ctx);
                _addFav(id);
              }),
            ),
            if (_canSend)
              ListTile(
                leading: const Icon(Icons.reply, color: Colors.white),
                title: const Text('Reply',
                    style: TextStyle(color: Colors.white)),
                onTap: () {
                  Navigator.pop(ctx);
                  _startReply(m);
                },
              ),
            if (_canPin)
              ListTile(
                leading: Icon(
                  m['pinned_at'] != null
                      ? Icons.push_pin
                      : Icons.push_pin_outlined,
                  color: Colors.white,
                ),
                title: Text(m['pinned_at'] != null ? 'Unpin' : 'Pin message',
                    style: const TextStyle(color: Colors.white)),
                onTap: () {
                  Navigator.pop(ctx);
                  _pin(m);
                },
              ),
            ListTile(
              leading: const Icon(Icons.visibility_off_outlined,
                  color: Colors.white),
              title: const Text('Delete for me',
                  style: TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.pop(ctx);
                _hide(m['id'].toString());
              },
            ),
            if (_canUnsend(m))
              ListTile(
                leading:
                    const Icon(Icons.delete_outline, color: Color(0xFFF43F5E)),
                title: const Text('Delete for everyone',
                    style: TextStyle(color: Color(0xFFF43F5E))),
                onTap: () {
                  Navigator.pop(ctx);
                  _delete(id);
                },
              ),
            const SizedBox(height: 6),
          ],
        ),
      ),
    );
  }

  /// Who reacted, with a filter per emoji.
  void _who(String mid, String start) {
    var sel = start;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF14151A),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) {
          final all = _reactions
              .where((r) => r['message_id'].toString() == mid)
              .toList();
          final counts = <String, int>{};
          for (final r in all) {
            final e = r['emoji'].toString();
            counts[e] = (counts[e] ?? 0) + 1;
          }
          final shown =
              sel == 'all' ? all : all.where((r) => r['emoji'] == sel).toList();

          Widget chip(String key, String label) {
            final on = sel == key;
            return GestureDetector(
              onTap: () => set(() => sel = key),
              child: Container(
                margin: const EdgeInsets.only(right: 8),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: on ? const Color(0xFF2A2F3A) : const Color(0xFF1B1D23),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Text(label,
                    style: const TextStyle(color: Colors.white, fontSize: 13.5)),
              ),
            );
          }

          return SafeArea(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(context).size.height * 0.6,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(height: 14),
                  const Text('Reactions',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w600)),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 36,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      children: [
                        chip('all', 'All ${all.length}'),
                        for (final e in counts.entries)
                          chip(e.key, '${e.key} ${e.value}'),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  Flexible(
                    child: shown.isEmpty
                        ? const Padding(
                            padding: EdgeInsets.all(28),
                            child: Text('No reactions.',
                                style: TextStyle(color: _grey)),
                          )
                        : ListView(
                            shrinkWrap: true,
                            children: [
                              for (final r in shown)
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 16, vertical: 7),
                                  child: Row(children: [
                                    ChatAvatar(
                                      url: _people[r['user_id'].toString()]
                                              ?['avatar_url']
                                          ?.toString(),
                                      size: 36,
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Text(
                                        r['user_id'].toString() == _me
                                            ? 'You'
                                            : _nameOf(r['user_id'].toString()),
                                        style: const TextStyle(
                                            color: Colors.white, fontSize: 15),
                                      ),
                                    ),
                                    Text(r['emoji'].toString(),
                                        style: const TextStyle(fontSize: 20)),
                                  ]),
                                ),
                            ],
                          ),
                  ),
                  const SizedBox(height: 10),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // -------------------------------------------------------------- pieces

  String _hm(dynamic iso) {
    final t = DateTime.tryParse('$iso')?.toLocal();
    if (t == null) return '';
    final h = t.hour.toString().padLeft(2, '0');
    final m = t.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  String _snip(Map<String, dynamic> m) {
    if (m['deleted_at'] != null) return 'Message deleted';
    final t = (m['body'] ?? '').toString().replaceAll('\n', ' ');
    return t.length > 70 ? '${t.substring(0, 70)}...' : t;
  }

  Widget _quote(Map<String, dynamic> m, List<Map<String, dynamic>> msgs) {
    final q = msgs.firstWhere(
      (x) => x['id'] == m['reply_to'],
      orElse: () => <String, dynamic>{},
    );
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.fromLTRB(9, 5, 9, 5),
      decoration: const BoxDecoration(
        color: Color(0x1AFFFFFF),
        border: Border(left: BorderSide(color: _nameBlue, width: 3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            q.isEmpty
                ? 'Message'
                : (q['sender_id'].toString() == _me
                    ? 'You'
                    : _nameOf(q['sender_id'].toString())),
            style: const TextStyle(
                color: _nameBlue, fontSize: 11.5, fontWeight: FontWeight.w600),
          ),
          Text(
            q.isEmpty ? 'Original message' : _snip(q),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white70, fontSize: 12.5),
          ),
        ],
      ),
    );
  }

  Widget _chips(String id) {
    final counts = <String, int>{};
    final mine = <String>{};
    for (final r in _reactions) {
      if (r['message_id'].toString() != id) continue;
      final e = r['emoji'].toString();
      counts[e] = (counts[e] ?? 0) + 1;
      if (r['user_id'].toString() == _me) mine.add(e);
    }
    if (counts.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Wrap(spacing: 6, runSpacing: 6, children: [
        for (final e in counts.entries)
          GestureDetector(
            onTap: () => _who(id, e.key),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: mine.contains(e.key)
                    ? const Color(0x334F8FE8)
                    : const Color(0xFF22242B),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: mine.contains(e.key)
                      ? const Color(0xFF4F8FE8)
                      : const Color(0xFF2E313A),
                ),
              ),
              child: Text('${e.key} ${e.value}',
                  style: const TextStyle(color: Colors.white, fontSize: 12.5)),
            ),
          ),
      ]),
    );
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

    final row = Padding(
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
          VHold(
            onHold: () => _actions(m),
            onSwipe: (_canSend && !deleted) ? () => _startReply(m) : null,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxW),
              child: Container(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
                decoration: vBubbleDecoration(mine),
                child: IntrinsicWidth(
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
                    if (m['reply_to'] != null && !deleted) _quote(m, msgs),
                    if (!deleted &&
                        (m['audio_url'] ?? '').toString().isNotEmpty)
                      VVoicePlayer(
                          url: m['audio_url'].toString(),
                          ms: (m['audio_ms'] as num?)?.toInt() ?? 0)
                    else
                    Text(
                      deleted
                          ? 'Message deleted'
                          : (m['body'] ?? '').toString(),
                      style: TextStyle(
                        color: deleted ? _grey : Colors.white,
                        fontSize: 14.5,
                        height: 1.3,
                        fontStyle:
                            deleted ? FontStyle.italic : FontStyle.normal,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Align(
                      alignment: Alignment.centerRight,
                      child: Text(
                        '${m['pinned_at'] != null ? '\u{1F4CC} ' : ''}${_hm(m['created_at'])}',
                        style: const TextStyle(color: _grey, fontSize: 10),
                      ),
                    ),
                    if (!deleted) _chips(m['id'].toString()),
                  ],
                ),
                ),
              ),
            ),
          ),
        ],
      ),
    );

    return KeyedSubtree(key: ValueKey('msg_${m['id']}'), child: row);
  }

  Widget _pinnedBar(List<Map<String, dynamic>> msgs) {
    final p = msgs.firstWhere(
      (x) => x['pinned_at'] != null && x['deleted_at'] == null,
      orElse: () => <String, dynamic>{},
    );
    if (p.isEmpty) return const SizedBox.shrink();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 9, 16, 9),
      decoration: const BoxDecoration(
        color: Color(0xFF0F1014),
        border: Border(bottom: BorderSide(color: _line)),
      ),
      child: Row(children: [
        const Icon(Icons.push_pin, color: _nameBlue, size: 16),
        const SizedBox(width: 10),
        Expanded(
          child: Text(_snip(p),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white70, fontSize: 13)),
        ),
      ]),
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

        final msgs = snap.data!
            .where((x) => !_hidden.contains(x['id'].toString()))
            .toList()
          ..sort(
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

        return Column(
          children: [
            _pinnedBar(msgs),
            Expanded(
              child: ListView.builder(
                reverse: true,
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                itemCount: msgs.length,
                itemBuilder: (context, i) => _bubble(msgs, i),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _replyBar() {
    final r = _replyTo;
    if (r == null) return const SizedBox.shrink();

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
      decoration: BoxDecoration(
        color: const Color(0xFF17181D),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(children: [
        const Icon(Icons.reply, color: _nameBlue, size: 18),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Replying to ${r['sender_id'].toString() == _me ? 'yourself' : _nameOf(r['sender_id'].toString())}',
                style: const TextStyle(
                    color: _nameBlue,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600),
              ),
              Text(_snip(r),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: _grey, fontSize: 12.5)),
            ],
          ),
        ),
        IconButton(
          onPressed: () => setState(() => _replyTo = null),
          icon: const Icon(Icons.close, color: _grey, size: 19),
        ),
      ]),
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
            ? Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _replyBar(),
                  if (_recording)
                    VRecordBar(
                      onCancel: () {
                        if (mounted) setState(() => _recording = false);
                      },
                      onSend: _sendVoice,
                    )
                  else
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 8, 6, 8),
                    child: Row(
                      children: [
                        IconButton(
                          onPressed: () => vShowAttachMenu(
                            context,
                            (what) => _toast('$what is coming soon.'),
                            tally: true,
                          ),
                          tooltip: 'Add',
                          icon: const Icon(Icons.add,
                              color: Colors.white, size: 27),
                        ),
                        Expanded(
                          child: TextField(
                            controller: _input,
                            focusNode: _focus,
                            onChanged: (_) => setState(() {}),
                            minLines: 1,
                            maxLines: 4,
                            textCapitalization: TextCapitalization.sentences,
                            style: const TextStyle(
                                color: Colors.white, fontSize: 15),
                            decoration: InputDecoration(
                              hintText: 'Message',
                              hintStyle: const TextStyle(color: _grey),
                              suffixIcon: _input.text.trim().isNotEmpty
                                  ? null
                                  : IconButton(
                                      padding: EdgeInsets.zero,
                                      constraints: const BoxConstraints(
                                          minWidth: 44, minHeight: 40),
                                      onPressed: () =>
                                          setState(() => _recording = true),
                                      icon: const Icon(Icons.mic_none_rounded,
                                          color: Colors.white70, size: 23),
                                    ),
                              filled: true,
                              fillColor: const Color(0xFF16161A),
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
                  ),
                ],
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
