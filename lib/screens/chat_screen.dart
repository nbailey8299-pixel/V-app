
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'profile_screen.dart';

import 'post_engagement.dart';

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
  bool _loading = true;
  bool _sending = false;
  String? _editingId;
  String? _lastRead;

  String get _me => _sb.auth.currentUser!.id;

  @override
  void initState() {
    super.initState();
    _load();
    _listen();
  }

  @override
  void dispose() {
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

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty || _sending) return;

    setState(() => _sending = true);

    try {
      if (_editingId != null) {
        await _sb.rpc('edit_message', params: {
          'mid': _editingId,
          'new_body': text,
        });
        _editingId = null;
      } else {
        await _sb.from('messages').insert({
          'conversation_id': widget.conversationId,
          'sender_id': _me,
          'body': text,
        });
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
    final mine = m['sender_id'] == _me;

    if (deleted) return;

    final canEdit = _canEdit(m);
    final body = (m['body'] ?? '').toString();

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: _dark,
      builder: (sheet) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          _sheetHandle(),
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
              subtitle: const Text(
                'Only in the first 15 minutes',
                style: TextStyle(color: _grey, fontSize: 12),
              ),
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
          if (mine)
            ListTile(
              leading: const Icon(Icons.delete_outline, color: Colors.white),
              title: const Text(
                'Delete for everyone',
                style: TextStyle(color: Colors.white),
              ),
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

  Widget _sheetHandle() {
    return Padding(
      padding: const EdgeInsets.only(top: 10, bottom: 6),
      child: Container(
        width: 34,
        height: 4,
        decoration: BoxDecoration(
          color: const Color(0xFF444444),
          borderRadius: BorderRadius.circular(4),
        ),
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
      title: Text(
        title,
        style: TextStyle(color: color, fontSize: 15),
      ),
      onTap: onTap,
    );
  }

  // The plus menu contains only the requested attachment options.
  Future<void> _showPlusMenu() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: _dark,
      builder: (sheet) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          _sheetHandle(),
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Add to message',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          _menuTile(
            title: 'Gallery',
            icon: Icons.photo_outlined,
            onTap: () {
              Navigator.pop(sheet);
              _notConnected('Gallery');
            },
          ),
          _menuTile(
            title: 'Files',
            icon: Icons.insert_drive_file_outlined,
            onTap: () {
              Navigator.pop(sheet);
              _notConnected('File attachments');
            },
          ),
          _menuTile(
            title: 'Stickers',
            icon: Icons.sticky_note_2_outlined,
            onTap: () {
              Navigator.pop(sheet);
              _notConnected('Stickers');
            },
          ),
          _menuTile(
            title: 'Schedule send',
            icon: Icons.schedule_outlined,
            onTap: () {
              Navigator.pop(sheet);
              _notConnected('Scheduled messages');
            },
          ),
          const SizedBox(height: 8),
        ]),
      ),
    );
  }

  Future<void> _showMoreMenu() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: _dark,
      builder: (sheet) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          _sheetHandle(),
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'More',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          _menuTile(
            title: 'Block user',
            icon: Icons.block_outlined,
            color: const Color(0xFFE0E0E0),
            onTap: () {
              Navigator.pop(sheet);
              _notConnected('Blocking');
            },
          ),
          const SizedBox(height: 8),
        ]),
      ),
    );
  }

  Future<void> _showAutoClearOptions() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: _dark,
      builder: (sheet) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          _sheetHandle(),
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 8, 20, 14),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Auto-clear messages',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          for (final option in [
            'Off',
            'After 24 hours',
            'After 7 days',
            'After 30 days',
          ])
            ListTile(
              title: Text(option, style: const TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.pop(sheet);
                _notConnected('Auto-clear settings');
              },
            ),
          const SizedBox(height: 8),
        ]),
      ),
    );
  }

  Future<void> _showChatMenu() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: _dark,
      builder: (sheet) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          _sheetHandle(),
          _menuTile(
            title: 'Mute notifications',
            icon: Icons.notifications_off_outlined,
            onTap: () {
              Navigator.pop(sheet);
              _notConnected('Mute notifications');
            },
          ),
          _menuTile(
            title: 'Clear chat',
            icon: Icons.cleaning_services_outlined,
            onTap: () {
              Navigator.pop(sheet);
              _notConnected('Clear chat');
            },
          ),
          _menuTile(
            title: 'Auto-clear messages',
            icon: Icons.timer_outlined,
            onTap: () {
              Navigator.pop(sheet);
              _showAutoClearOptions();
            },
          ),
          _menuTile(
            title: 'More',
            icon: Icons.more_horiz,
            onTap: () {
              Navigator.pop(sheet);
              _showMoreMenu();
            },
          ),
          _menuTile(
            title: 'Share',
            icon: Icons.share_outlined,
            onTap: () {
              Navigator.pop(sheet);
              _notConnected('Sharing with V friends');
            },
          ),
          const SizedBox(height: 8),
        ]),
      ),
    );
  }

  Widget _header() {
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 4, 8, 8),
        child: Row(children: [
          IconButton(
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(
              Icons.arrow_back_ios_new,
              color: Colors.white,
              size: 20,
            ),
          ),
          Expanded(
            child: GestureDetector(
              onTap: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => ProfileScreen(userId: widget.otherId),
              )),
              child: Row(children: [
                ChatAvatar(url: widget.avatarUrl, size: 40),
                const SizedBox(width: 12),
                Expanded(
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
              ]),
            ),
          ),
          IconButton(
            onPressed: _showChatMenu,
            tooltip: 'Chat options',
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

    final Color bg =
        deleted ? Colors.transparent : (mine ? Colors.white : _bubble);
    final Color fg = deleted ? _grey : (mine ? Colors.black : Colors.white);

    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: GestureDetector(
        onLongPress: () => _options(m),
        child: Container(
          constraints: BoxConstraints(maxWidth: maxW),
          margin: const EdgeInsets.only(bottom: 6),
          padding: const EdgeInsets.fromLTRB(14, 9, 14, 7),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(18),
            border: deleted ? Border.all(color: const Color(0xFF2A2A2A)) : null,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: !deleted &&
                        sharedPostId((m['body'] ?? '').toString()) != null
                    ? SharedPost(
                        postId: sharedPostId((m['body'] ?? '').toString())!,
                        color: fg)
                    : Text(
                  deleted
                      ? 'This message was deleted'
                      : (m['body'] ?? '').toString(),
                  style: TextStyle(
                    color: fg,
                    fontSize: 15.5,
                    height: 1.3,
                    fontStyle: deleted ? FontStyle.italic : FontStyle.normal,
                  ),
                ),
              ),
              const SizedBox(height: 3),
              Text(
                edited && !deleted ? 'Edited · $time' : time,
                style: TextStyle(
                  color: mine && !deleted ? Colors.black54 : _grey,
                  fontSize: 11,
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
        if (_editingId != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 8, 0),
            child: Row(children: [
              const Icon(Icons.edit_outlined, size: 15, color: _grey),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Editing message',
                  style: TextStyle(color: _grey, fontSize: 13),
                ),
              ),
              IconButton(
                onPressed: () => setState(() {
                  _editingId = null;
                  _input.clear();
                }),
                icon: const Icon(Icons.close, size: 18, color: _grey),
              ),
            ]),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 6, 12, 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (_editingId == null)
                Padding(
                  padding: const EdgeInsets.only(right: 5, bottom: 2),
                  child: IconButton(
                    onPressed: _showPlusMenu,
                    tooltip: 'Add attachment',
                    icon: const Icon(
                      Icons.add,
                      color: Colors.white,
                      size: 27,
                    ),
                  ),
                ),
              Expanded(
                child: TextField(
                  controller: _input,
                  onChanged: (_) => setState(() {}),
                  minLines: 1,
                  maxLines: 5,
                  cursorColor: Colors.white,
                  inputFormatters: [
                    LengthLimitingTextInputFormatter(4000),
                  ],
                  style: const TextStyle(color: Colors.white, fontSize: 16),
                  decoration: InputDecoration(
                    hintText: 'Message',
                    hintStyle: const TextStyle(color: _grey),
                    filled: true,
                    fillColor: _dark,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 11,
                    ),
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
                    color: has ? Colors.white : _bubble,
                  ),
                  child: _sending
                      ? const Padding(
                          padding: EdgeInsets.all(12),
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.black,
                          ),
                        )
                      : Icon(
                          _editingId != null
                              ? Icons.check
                              : Icons.arrow_upward,
                          color: has ? Colors.black : _grey,
                        ),
                ),
              ),
            ],
          ),
        ),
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
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : _msgs.isEmpty
                  ? const Center(
                      child: Text(
                        'Say hi',
                        style: TextStyle(color: _grey, fontSize: 16),
                      ),
                    )
                  : ListView.builder(
                      reverse: true,
                      padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
                      itemCount: _msgs.length,
                      itemBuilder: (context, i) => _bubbleFor(_msgs[i]),
                    ),
        ),
        _inputBar(),
      ]),
    );
  }
}
