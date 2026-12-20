import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../v_block.dart';
import '../v_links.dart';
import '../widgets/v_bubble.dart';
import '../widgets/v_voice.dart';
import 'post_engagement.dart';
import 'profile_screen.dart';
import 'verified_badge.dart';

const _grey = Color(0xFF8A8A8A);
const _dark = Color(0xFF111111);
const _bubble = Color(0xFF1A1A1A);
const _line = Color(0xFF252525);

String chatAgo(DateTime t) {
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 1) return 'now';
  if (d.inMinutes < 60) return '${d.inMinutes}m';
  if (d.inHours < 24) return '${d.inHours}h';
  if (d.inDays < 7) return '${d.inDays}d';
  return '${(d.inDays / 7).floor()}w';
}

class ChatAvatar extends StatelessWidget {
  const ChatAvatar({super.key, this.url, this.size = 52});

  final String? url;
  final double size;

  @override
  Widget build(BuildContext context) {
    final u = url ?? '';
    return ClipOval(
      child: SizedBox(
        width: size,
        height: size,
        child: u.isEmpty
            ? ColoredBox(
                color: _bubble,
                child: Icon(Icons.person, color: _grey, size: size * 0.55),
              )
            : Image.network(
                u,
                fit: BoxFit.cover,
                errorBuilder: (c, e, s) => ColoredBox(
                  color: _bubble,
                  child: Icon(Icons.person, color: _grey, size: size * 0.55),
                ),
              ),
      ),
    );
  }
}

class ChatScreen extends StatefulWidget {
  const ChatScreen({
    super.key,
    required this.conversationId,
    required this.otherId,
    required this.name,
    this.avatarUrl,
  });

  final String conversationId;
  final String otherId;
  final String name;
  final String? avatarUrl;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _sb = Supabase.instance.client;
  final _input = TextEditingController();
  StreamSubscription<List<Map<String, dynamic>>>? _sub;

  List<Map<String, dynamic>> _msgs = [];
  Map<String, dynamic>? _otherProfile;
  bool _loading = true;
  bool _sending = false;
  String? _editingId;
  String? _lastRead;
  bool _recording = false;
  bool _blocked = false;

  Map<String, dynamic>? _receipt;
  Timer? _tick;

  String get _me => _sb.auth.currentUser!.id;

  @override
  void initState() {
    super.initState();
    _setActive(true);
    _load();
    _loadLocal();
    _loadBlock();
    _loadReceipt();
    _loadOtherProfile();
    _reactSub = _sb
        .from('message_reactions')
        .stream(primaryKey: ['message_id', 'user_id', 'emoji'])
        .eq('conversation_id', widget.conversationId)
        .listen((rows) {
      if (mounted) setState(() => _reactions = rows);
    }, onError: (_) {});
    _listen();

    _tick = Timer.periodic(const Duration(seconds: 5), (_) {
      _loadReceipt();
      _setActive(true);
    });
  }

  Future<void> _loadOtherProfile() async {
    try {
      final p = await _sb
          .from('profiles')
          .select(
              'display_name, username, avatar_url, is_verified, account_type, paid_verified_until')
          .eq('id', widget.otherId)
          .maybeSingle();
      if (mounted && p != null) {
        setState(() => _otherProfile = Map<String, dynamic>.from(p));
      }
    } catch (_) {}
  }

  Future<void> _setActive(bool active) async {
    try {
      await _sb.rpc('chat_set_active',
          params: {'p_cid': widget.conversationId, 'p_active': active});
    } catch (_) {}
  }

  Future<void> _loadReceipt() async {
    try {
      final r = await _sb
          .rpc('chat_receipts', params: {'p_cid': widget.conversationId});
      for (final x in (r as List)) {
        final m = Map<String, dynamic>.from(x as Map);
        if (m['user_id'].toString() != _me) {
          if (mounted) setState(() => _receipt = m);
          break;
        }
      }
    } catch (_) {}
  }

  Future<void> _loadBlock() async {
    final b = await vIsBlocked(widget.otherId);
    if (mounted) setState(() => _blocked = b);
  }

  @override
  void dispose() {
    _tick?.cancel();
    _setActive(false);
    _reactSub?.cancel();
    _sub?.cancel();
    _input.dispose();
    super.dispose();
  }

  void _toast(String msg) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(msg),
        backgroundColor: _bubble,
        duration: const Duration(seconds: 2),
      ));
  }

  void _notConnected(String feature) {
    _toast('$feature will be available soon.');
  }

  Future<void> _load() async {
    try {
      final rows = await _sb
          .from('messages')
          .select()
          .eq('conversation_id', widget.conversationId)
          .order('created_at', ascending: false)
          .limit(200);
      if (!mounted) return;
      setState(() {
        _msgs = List<Map<String, dynamic>>.from(rows);
        _loading = false;
      });
      _markRead();
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _listen() {
    try {
      _sub = _sb
          .from('messages')
          .stream(primaryKey: ['id'])
          .eq('conversation_id', widget.conversationId)
          .order('created_at', ascending: false)
          .limit(200)
          .listen((rows) {
        if (!mounted) return;
        setState(() {
          _msgs = List<Map<String, dynamic>>.from(rows);
          _loading = false;
        });
        _markRead();
      }, onError: (_) {});
    } catch (_) {}
  }

  Future<void> _markRead() async {
    if (_msgs.isEmpty) return;
    final latest = _msgs.first;
    if (latest['sender_id'] == _me) return;
    final id = latest['id'].toString();
    if (id == _lastRead) return;
    _lastRead = id;
    try {
      await _sb.rpc('mark_read', params: {'cid': widget.conversationId});
    } catch (_) {}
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

  StreamSubscription<dynamic>? _reactSub;
  List<Map<String, dynamic>> _reactions = [];
  Map<String, dynamic>? _replyTo;

  Future<void> _toggleReact(String mid, String emoji) async {
    final existing = _reactions
        .where((r) =>
            r['message_id'].toString() == mid &&
            r['user_id'].toString() == _me)
        .toList();
    final same = existing.any((r) => r['emoji'] == emoji);

    // Optimistic local update: remove all my old reactions, add new one if different
    setState(() {
      _reactions.removeWhere((r) =>
          r['message_id'].toString() == mid &&
          r['user_id'].toString() == _me);
      if (!same) {
        _reactions.add({
          'message_id': mid,
          'conversation_id': widget.conversationId,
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
          'conversation_id': widget.conversationId,
          'user_id': _me,
          'emoji': emoji,
        });
      }
    } catch (_) {
      _toast('Could not react.');
    }
  }

  Future<void> _send() async {
    if (_blocked) {
      _toast('Unblock this user to send messages.');
      return;
    }
    final text = _input.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      if (_editingId != null) {
        await _sb.rpc('edit_message',
            params: {'mid': _editingId, 'new_body': text});
        _editingId = null;
      } else {
        await _sb.from('messages').insert({
          'conversation_id': widget.conversationId,
          'sender_id': _me,
          'body': text,
          if (_replyTo != null) 'reply_to': _replyTo!['id'],
        });
        _replyTo = null;
      }
      _input.clear();
      await _load();
    } on PostgrestException catch (e) {
      _toast(e.message);
    } catch (_) {
      _toast("No internet connection. Your message wasn't sent.");
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _sendVoice(String path, int ms) async {
    if (_blocked) {
      if (mounted) setState(() => _recording = false);
      return;
    }
    try {
      final url = await vUploadVoice(path);
      await _sb.from('messages').insert({
        'conversation_id': widget.conversationId,
        'sender_id': _me,
        'body': kVoiceText,
        'audio_url': url,
        'audio_ms': ms,
        if (_replyTo != null) 'reply_to': _replyTo!['id'],
      });
      _replyTo = null;
      if (mounted) setState(() => _recording = false);
      await _load();
    } on PostgrestException catch (e) {
      _toast(e.message);
      rethrow;
    } catch (_) {
      _toast('Could not send the voice message.');
      rethrow;
    }
  }

  Future<void> _delete(String id) async {
    try {
      await _sb.rpc('delete_message', params: {'mid': id});
      await _load();
    } on PostgrestException catch (e) {
      _toast(e.message);
    } catch (_) {
      _toast('Could not delete. Try again.');
    }
  }

  bool _canEdit(Map<String, dynamic> m) {
    if (m['sender_id'] != _me || m['deleted_at'] != null) return false;
    final t = DateTime.parse(m['created_at'].toString());
    return DateTime.now().toUtc().difference(t.toUtc()).inMinutes < 15;
  }

  Future<void> _options(Map<String, dynamic> m) async {
    final deleted = m['deleted_at'] != null;
    if (deleted) return;

    final canEdit = _canEdit(m);
    final body = (m['body'] ?? '').toString();

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: _dark,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const SizedBox(height: 10),
          vEmojiRow(_favs, (e) {
            Navigator.pop(sheet);
            _toggleReact(m['id'].toString(), e);
          }, () {
            Navigator.pop(sheet);
            _addFav(m['id'].toString());
          }),
          ListTile(
            leading: const Icon(Icons.reply, color: Colors.white),
            title: const Text('Reply', style: TextStyle(color: Colors.white)),
            onTap: () {
              Navigator.pop(sheet);
              setState(() => _replyTo = m);
            },
          ),
          ListTile(
            leading: const Icon(Icons.copy_rounded, color: Colors.white),
            title: const Text('Copy', style: TextStyle(color: Colors.white)),
            onTap: () {
              Navigator.of(sheet).pop();
              Clipboard.setData(ClipboardData(text: body));
              _toast('Copied');
            },
          ),
          if (canEdit)
            ListTile(
              leading: const Icon(Icons.edit_outlined, color: Colors.white),
              title: const Text('Edit', style: TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.of(sheet).pop();
                setState(() {
                  _editingId = m['id'].toString();
                  _input.text = body;
                  _input.selection =
                      TextSelection.collapsed(offset: body.length);
                });
              },
            ),
          ListTile(
            leading: const Icon(Icons.visibility_off_outlined,
                color: Colors.white),
            title: const Text('Delete for me',
                style: TextStyle(color: Colors.white)),
            onTap: () {
              Navigator.pop(sheet);
              _hide(m['id'].toString());
            },
          ),
          if (_canUnsend(m))
            ListTile(
              leading: const Icon(Icons.delete_outline, color: Colors.white),
              title: const Text('Delete for everyone',
                  style: TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.of(sheet).pop();
                _delete(m['id'].toString());
              },
            ),
          const SizedBox(height: 8),
        ]),
      ),
    );
  }

  Widget _menuTile({
    required String title,
    required IconData icon,
    required VoidCallback onTap,
    Color color = Colors.white,
  }) {
    return ListTile(
      dense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
      leading: Icon(icon, color: color, size: 21),
      title: Text(title, style: TextStyle(color: color, fontSize: 15)),
      onTap: onTap,
    );
  }

  Future<void> _showPlusMenu() async {
    await vShowAttachMenu(context, (what) => _notConnected(what));
  }

  Future<void> _showChatMenu() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: _dark,
      builder: (sheet) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          _menuTile(
            title: 'Mute notifications',
            icon: Icons.notifications_off_outlined,
            onTap: () async {
              Navigator.pop(sheet);
              try {
                await _sb.rpc('mute_chat', params: {
                  'p_cid': widget.conversationId,
                  'p_muted': true,
                });
                _toast('Chat muted');
              } catch (_) {}
            },
          ),
          _menuTile(
            title: _blocked ? 'Unblock user' : 'Block user',
            icon: _blocked ? Icons.lock_open_rounded : Icons.block_outlined,
            onTap: () async {
              Navigator.pop(sheet);
              await vToggleBlock(context, widget.otherId, onChanged: () {
                _loadBlock();
              });
            },
          ),
          _menuTile(
            title: 'Delete chat',
            icon: Icons.delete_outline,
            color: const Color(0xFFFF5A67),
            onTap: () async {
              Navigator.pop(sheet);
              try {
                await _sb.rpc('delete_chat_for_me',
                    params: {'p_cid': widget.conversationId});
                if (mounted) Navigator.of(context).pop();
              } catch (_) {}
            },
          ),
          const SizedBox(height: 8),
        ]),
      ),
    );
  }

  Widget _header() {
    final badge = verifiedBadgeFor(_otherProfile, size: 15);
    final avatar = _otherProfile?['avatar_url']?.toString() ?? widget.avatarUrl;

    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 4, 8, 8),
        child: Row(children: [
          IconButton(
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(Icons.arrow_back_ios_new,
                color: Colors.white, size: 20),
          ),
          Expanded(
            child: GestureDetector(
              onTap: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => ProfileScreen(userId: widget.otherId),
              )),
              child: Row(children: [
                ChatAvatar(url: avatar, size: 40),
                const SizedBox(width: 12),
                Expanded(
                  child: Row(
                    children: [
                      Flexible(
                        child: Text(
                          widget.name,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (badge != null) ...[
                        const SizedBox(width: 6),
                        badge,
                      ],
                    ],
                  ),
                ),
              ]),
            ),
          ),
          IconButton(
            onPressed: _showChatMenu,
            icon: const Icon(Icons.more_vert, color: Colors.white, size: 22),
          ),
        ]),
      ),
    );
  }

  Widget _bubbleFor(Map<String, dynamic> m) {
    final mine = m['sender_id'] == _me;
    final deleted = m['deleted_at'] != null;
    final edited = m['edited_at'] != null;

    final time = TimeOfDay.fromDateTime(
      DateTime.parse(m['created_at'].toString()).toLocal(),
    ).format(context);

    final maxW = MediaQuery.of(context).size.width * 0.78;
    final quoted = _msgs.where((x) => x['id'] == m['reply_to']);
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

    final rawBody = (m['body'] ?? '').toString();
    final wholeLink = !deleted ? VLink.parse(vClean(rawBody)) : null;

    final created = DateTime.tryParse(m['created_at'].toString())?.toUtc();
    final read = DateTime.tryParse('${_receipt?['last_read_at']}')?.toUtc();
    final inChat = DateTime.tryParse('${_receipt?['in_chat_at']}')?.toUtc();
    final online = _receipt?['is_online'] == true;
    final viewed = read != null && created != null && !read.isBefore(created);
    final nowInChat = inChat != null &&
        DateTime.now().toUtc().difference(inChat).inSeconds < 35;

    final hasBadge = counts.isNotEmpty;

    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: VHold(
        onHold: () => _options(m),
        onSwipe: deleted ? null : () => setState(() => _replyTo = m),
        child: Container(
          margin: EdgeInsets.only(bottom: hasBadge ? 12 : 6),
          constraints: BoxConstraints(maxWidth: maxW),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
                decoration: deleted
                    ? BoxDecoration(
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: const Color(0xFF2A2A2A)))
                    : vBubbleDecoration(mine),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (!deleted && quoted.isNotEmpty)
                      vQuoteBox(
                        name: 'You',
                        text: (quoted.first['body'] ?? '').toString(),
                      ),
                    if (!deleted &&
                        (m['audio_url'] ?? '').toString().isNotEmpty)
                      VVoicePlayer(
                          url: m['audio_url'].toString(),
                          ms: (m['audio_ms'] as num?)?.toInt() ?? 0)
                    else if (!deleted &&
                        sharedPostId((m['body'] ?? '').toString()) != null)
                      SharedPost(
                          postId: sharedPostId((m['body'] ?? '').toString())!,
                          color: Colors.white)
                    else if (wholeLink != null)
                      VLinkCard(link: wholeLink)
                    else
                      Text(
                        deleted ? 'This message was deleted' : rawBody,
                        style: TextStyle(
                          color: deleted ? _grey : Colors.white,
                          fontSize: 15,
                          height: 1.3,
                          fontStyle:
                              deleted ? FontStyle.italic : FontStyle.normal,
                        ),
                      ),
                    const SizedBox(height: 2),
                    Align(
                      alignment: Alignment.centerRight,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            edited && !deleted ? 'Edited · $time' : time,
                            style: TextStyle(
                              color: mine && !deleted ? Colors.white70 : _grey,
                              fontSize: 9.5,
                            ),
                          ),
                          if (mine && !deleted) ...[
                            const SizedBox(width: 4),
                            VReceipt(
                              online: online,
                              viewed: viewed,
                              inChat: nowInChat,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (hasBadge)
                Positioned(
                  right: 6,
                  bottom: -9,
                  child: VWhatsAppReactionBadge(
                    counts: counts,
                    mine: myR,
                    onTap: (e) => _toggleReact(m['id'].toString(), e),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _inputBar() {
    final has = _input.text.trim().isNotEmpty;
    return SafeArea(
      top: false,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        if (_blocked)
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 10),
            child: Row(
              children: [
                Icon(Icons.block, color: _grey, size: 18),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'You blocked this user. Unblock from menu to message.',
                    style: TextStyle(color: _grey, fontSize: 13),
                  ),
                ),
              ],
            ),
          )
        else ...[
          if (_replyTo != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 6, 0),
              child: Row(
                children: [
                  Expanded(
                    child: vQuoteBox(
                      name: _replyTo!['sender_id'].toString() == _me
                          ? 'You'
                          : widget.name,
                      text: (_replyTo!['body'] ?? '').toString(),
                    ),
                  ),
                  IconButton(
                    onPressed: () => setState(() => _replyTo = null),
                    icon: const Icon(Icons.close, color: _grey, size: 18),
                  ),
                ],
              ),
            ),
          if (_recording)
            VRecordBar(
              onCancel: () => setState(() => _recording = false),
              onSend: _sendVoice,
            )
          else
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 12, 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  IconButton(
                    onPressed: _showPlusMenu,
                    icon: const Icon(Icons.add, color: Colors.white, size: 27),
                  ),
                  Expanded(
                    child: TextField(
                      controller: _input,
                      onChanged: (_) => setState(() {}),
                      minLines: 1,
                      maxLines: 5,
                      cursorColor: Colors.white,
                      style: const TextStyle(color: Colors.white, fontSize: 16),
                      decoration: InputDecoration(
                        hintText: 'Message',
                        hintStyle: const TextStyle(color: _grey),
                        suffixIcon: has
                            ? null
                            : IconButton(
                                onPressed: () {
                                  FocusScope.of(context).unfocus();
                                  setState(() => _recording = true);
                                },
                                icon: const Icon(Icons.mic_none_rounded,
                                    color: Colors.white70, size: 23),
                              ),
                        filled: true,
                        fillColor: const Color(0xFF16161A),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 11),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: has && !_sending ? _send : null,
                    child: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: has ? Colors.white : const Color(0xFF2A2A2E),
                      ),
                      child: _sending
                          ? const Padding(
                              padding: EdgeInsets.all(12),
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: Colors.black),
                            )
                          : Icon(
                              _editingId != null
                                  ? Icons.check
                                  : Icons.arrow_upward,
                              color: has ? Colors.black : Colors.white,
                            ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Column(children: [
        _header(),
        Container(height: 1, color: _line),
        Expanded(
          child: _loading
              ? const Center(
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: Colors.white),
                )
              : _msgs.isEmpty
                  ? const Center(
                      child: Text('Say hi',
                          style: TextStyle(color: _grey, fontSize: 16)),
                    )
                  : ListView.builder(
                      reverse: true,
                      padding: const EdgeInsets.fromLTRB(14, 12, 14, 16),
                      itemCount: _msgs.length,
                      itemBuilder: (context, i) =>
                          _hidden.contains(_msgs[i]['id'].toString())
                              ? const SizedBox.shrink()
                              : _bubbleFor(_msgs[i]),
                    ),
        ),
        _inputBar(),
      ]),
    );
  }
}