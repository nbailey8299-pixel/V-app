import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:video_player/video_player.dart';

import '../widgets/v_rich_text.dart';
import 'profile_screen.dart';

const _grey = Color(0xFF8A8A8A);
const _dark = Color(0xFF111111);
const _soft = Color(0xFFD5DAE3);
const _quickEmoji = ['❤️', '🔥', '😂', '👍', '🎮', '😮'];

class StatusViewerScreen extends StatefulWidget {
  const StatusViewerScreen({
    super.key,
    required this.authorId,
    required this.name,
    required this.avatarUrl,
    required this.mine,
  });

  final String authorId;
  final String name;
  final String? avatarUrl;
  final bool mine;

  @override
  State<StatusViewerScreen> createState() => _StatusViewerScreenState();
}

class _StatusViewerScreenState extends State<StatusViewerScreen>
    with SingleTickerProviderStateMixin {
  final _sb = Supabase.instance.client;
  late final AnimationController _anim;
  final _reply = TextEditingController();
  final _focus = FocusNode();

  List<Map<String, dynamic>> _items = [];
  bool _loading = true;
  bool _ready = false;
  bool _sending = false;
  bool _away = false;
  int _index = 0;
  int _token = 0;
  VideoPlayerController? _video;
  int _views = 0;

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(vsync: this)
      ..addStatusListener((s) {
        if (s == AnimationStatus.completed) _next();
      });
    _focus.addListener(() => _hold(_focus.hasFocus));
    _load();
  }

  @override
  void dispose() {
    _token++;
    _anim.dispose();
    _video?.dispose();
    _reply.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final rows = await _sb
          .from('statuses')
          .select('id, media_url, media_type, caption, created_at')
          .eq('author_id', widget.authorId)
          .gt('expires_at', DateTime.now().toUtc().toIso8601String())
          .order('created_at', ascending: true);
      _items = List<Map<String, dynamic>>.from(rows);
    } catch (_) {
      _items = [];
    }
    if (!mounted) return;
    setState(() => _loading = false);
    if (_items.isNotEmpty) _start(0);
  }

  Future<void> _markViewed(String statusId) async {
    if (widget.mine) return;
    try {
      await _sb.from('status_views').upsert({
        'status_id': statusId,
        'viewer_id': _sb.auth.currentUser!.id,
        'viewed_at': DateTime.now().toUtc().toIso8601String(),
      });
    } catch (_) {}
  }

  Future<void> _loadViewCount(String statusId) async {
    if (!widget.mine) return;
    try {
      final rows = await _sb
          .from('status_views')
          .select('viewer_id')
          .eq('status_id', statusId);
      if (mounted) setState(() => _views = (rows as List).length);
    } catch (_) {}
  }

  Future<void> _showViewers(String statusId) async {
    _hold(true);
    try {
      final rows = await _sb
          .from('status_views')
          .select('viewer_id, viewed_at')
          .eq('status_id', statusId)
          .order('viewed_at', ascending: false);
      final ids = [for (final r in rows) r['viewer_id'].toString()];
      if (ids.isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(const SnackBar(
              content: Text('No views yet'),
              backgroundColor: Color(0xFF1A1A1A),
              duration: Duration(seconds: 2),
            ));
        }
        _hold(false);
        return;
      }
      final profs = await _sb
          .from('profiles')
          .select('id, username, display_name, avatar_url')
          .inFilter('id', ids);
      final Map<String, dynamic> map = {
        for (final p in profs) p['id'].toString(): p,
      };
      if (!mounted) return;
      await showModalBottomSheet<void>(
        context: context,
        backgroundColor: const Color(0xFF14171B),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
        builder: (_) => SafeArea(
          child: SizedBox(
            height: MediaQuery.of(context).size.height * 0.4,
            child: Column(
              children: [
                const SizedBox(height: 12),
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFF3A4150),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 12),
                Text('Viewed by ${ids.length}',
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                Expanded(
                  child: ListView(
                    children: [
                      for (final id in ids)
                        ListTile(
                          dense: true,
                          leading: CircleAvatar(
                            backgroundColor: const Color(0xFF1C1C1C),
                            backgroundImage:
                                (map[id]?['avatar_url'] ?? '').toString().isEmpty
                                    ? null
                                    : NetworkImage(
                                        map[id]['avatar_url'].toString()),
                          ),
                          title: Text(
                            '${map[id]?['display_name'] ?? map[id]?['username'] ?? 'V user'}',
                            style: const TextStyle(
                                color: Colors.white, fontSize: 14),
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
    } catch (_) {
    } finally {
      _hold(false);
    }
  }

  Future<void> _start(int i) async {
    final token = ++_token;
    _anim.stop();
    _anim.value = 0;
    final old = _video;
    _video = null;
    if (mounted) {
      setState(() {
        _index = i;
        _ready = false;
      });
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => old?.dispose());

    final item = _items[i];
    final id = item['id'].toString();
    _markViewed(id);
    _loadViewCount(id);

    var d = const Duration(seconds: 5);
    if (item['media_type'] == 'video') {
      final c = VideoPlayerController.networkUrl(
          Uri.parse(item['media_url'].toString()));
      try {
        await c.initialize();
        if (token != _token || !mounted) {
          await c.dispose();
          return;
        }
        d = c.value.duration;
        if (d == Duration.zero || d.inSeconds > 30) {
          d = const Duration(seconds: 30);
        }
        _video = c;
      } catch (_) {
        await c.dispose();
        if (token != _token || !mounted) return;
      }
    }
    _anim.duration = d;
    setState(() => _ready = true);
    if (!_focus.hasFocus && !_away) {
      _video?.play();
      _anim.forward(from: 0);
    }
  }

  void _next() {
    if (_index < _items.length - 1) {
      _start(_index + 1);
    } else {
      _close();
    }
  }

  void _prev() => _start(_index > 0 ? _index - 1 : 0);

  void _tap(VoidCallback go) {
    if (_focus.hasFocus) {
      _focus.unfocus();
    } else {
      go();
    }
  }

  void _close() {
    if (mounted) Navigator.of(context).pop();
  }

  void _hold(bool on) {
    if (on) {
      _anim.stop();
      _video?.pause();
    } else if (_ready && !_away && !_focus.hasFocus) {
      _video?.play();
      _anim.forward();
    }
  }

  Future<void> _openProfile() async {
    _focus.unfocus();
    _away = true;
    _hold(true);
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => ProfileScreen(userId: widget.authorId),
    ));
    if (!mounted) return;
    _away = false;
    _hold(false);
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _sendReplyText(String text) async {
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      final cid =
          await _sb.rpc('start_chat', params: {'other': widget.authorId});
      final statusId =
          _items.isNotEmpty ? _items[_index]['id'].toString() : '';
      await _sb.from('messages').insert({
        'conversation_id': cid.toString(),
        'sender_id': _sb.auth.currentUser!.id,
        'body': '[[status_reply:${widget.authorId}|$statusId]] $text',
      });
      _reply.clear();
      _focus.unfocus();
      _snack('Reply sent');
    } on PostgrestException catch (e) {
      _snack(e.message);
    } catch (_) {
      _snack('Could not send your reply.');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _send() async {
    await _sendReplyText(_reply.text.trim());
  }

  Future<void> _sendEmoji(String emoji) async {
    await _sendReplyText(emoji);
  }

  Future<void> _delete() async {
    _hold(true);
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        backgroundColor: _dark,
        title: const Text('Delete this status?',
            style: TextStyle(color: Colors.white)),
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
    if (ok != true) {
      _hold(false);
      return;
    }
    final item = _items[_index];
    try {
      await _sb.from('statuses').delete().eq('id', item['id']);
      try {
        final url = item['media_url'].toString();
        const marker = '/status-media/';
        final at = url.indexOf(marker);
        if (at != -1) {
          await _sb.storage
              .from('status-media')
              .remove([url.substring(at + marker.length)]);
        }
      } catch (_) {}
    } catch (_) {
      _snack('Could not delete the status.');
      _hold(false);
      return;
    }
    _items.removeAt(_index);
    if (_items.isEmpty) {
      _close();
    } else {
      _start(_index >= _items.length ? _items.length - 1 : _index);
    }
  }

  String _ago(String? iso) {
    final t = DateTime.tryParse(iso ?? '')?.toLocal();
    if (t == null) return '';
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return 'now';
    if (d.inMinutes < 60) return '${d.inMinutes}m ago';
    return '${d.inHours}h ago';
  }

  Widget _avatar() {
    final url = widget.avatarUrl;
    const empty = ColoredBox(
      color: Color(0xFF1C1C1C),
      child: Icon(Icons.person, color: _grey, size: 20),
    );
    return ClipOval(
      child: SizedBox(
        width: 36,
        height: 36,
        child: (url == null || url.isEmpty)
            ? empty
            : Image.network(url,
                fit: BoxFit.cover, errorBuilder: (c, e, s) => empty),
      ),
    );
  }

  Widget _media() {
    const spinner = Center(
      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
    );
    if (!_ready) return spinner;

    final item = _items[_index];
    final size = MediaQuery.of(context).size;

    if (item['media_type'] == 'video') {
      final v = _video;
      if (v == null || !v.value.isInitialized) {
        return const Center(
          child: Icon(Icons.videocam_off_outlined, color: _grey, size: 40),
        );
      }
      final ar = v.value.aspectRatio;
      if (ar <= 0.85) {
        return SizedBox.expand(
          child: FittedBox(
            fit: BoxFit.cover,
            child: SizedBox(
              width: v.value.size.width,
              height: v.value.size.height,
              child: VideoPlayer(v),
            ),
          ),
        );
      }
      final w = size.width;
      final h = w / ar;
      return Center(
        child: SizedBox(
          width: w,
          height: h,
          child: VideoPlayer(v),
        ),
      );
    }

    return Image.network(
      item['media_url'].toString(),
      width: double.infinity,
      height: double.infinity,
      fit: BoxFit.contain,
      loadingBuilder: (c, child, p) => p == null ? child : spinner,
      errorBuilder: (c, e, s) => const Center(
        child: Icon(Icons.broken_image_outlined, color: _grey, size: 40),
      ),
    );
  }

  Widget _bars() {
    return AnimatedBuilder(
      animation: _anim,
      builder: (context, _) => Row(children: [
        for (var i = 0; i < _items.length; i++)
          Expanded(
            child: Container(
              height: 3,
              margin: const EdgeInsets.symmetric(horizontal: 2),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(2),
                child: LinearProgressIndicator(
                  value: i < _index ? 1 : (i == _index ? _anim.value : 0),
                  backgroundColor: Colors.white24,
                  valueColor: const AlwaysStoppedAnimation(Colors.white),
                ),
              ),
            ),
          ),
      ]),
    );
  }

  Widget _tapArea(VoidCallback go, int flex) => Expanded(
        flex: flex,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _tap(go),
          onLongPressStart: (_) => _hold(true),
          onLongPressEnd: (_) => _hold(false),
        ),
      );

  Widget _emojiRow() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          for (final e in _quickEmoji)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _sending ? null : () => _sendEmoji(e),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                    horizontal: 8, vertical: 4),
                child: Text(e, style: const TextStyle(fontSize: 24)),
              ),
            ),
        ],
      ),
    );
  }

  Widget _replyBar() {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(24),
      borderSide: const BorderSide(color: Colors.white38),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _emojiRow(),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 8, 8),
          child: Row(children: [
            Expanded(
              child: TextField(
                controller: _reply,
                focusNode: _focus,
                maxLength: 500,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _send(),
                cursorColor: Colors.white,
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  hintText: 'Reply (swipe up)',
                  hintStyle: const TextStyle(color: Colors.white70),
                  counterText: '',
                  filled: true,
                  fillColor: Colors.black54,
                  contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16, vertical: 12),
                  enabledBorder: border,
                  focusedBorder: border,
                ),
              ),
            ),
            IconButton(
              onPressed: _sending ? null : _send,
              icon: const Icon(Icons.send_outlined, color: Colors.white),
            ),
          ]),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        backgroundColor: Colors.black,
        body: Center(
          child:
              CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
        ),
      );
    }
    if (_items.isEmpty) {
      return Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          iconTheme: const IconThemeData(color: Colors.white),
        ),
        body: const Center(
          child: Text('No status to show.', style: TextStyle(color: _grey)),
        ),
      );
    }
    final item = _items[_index];
    final caption = (item['caption'] ?? '').toString();
    final media = MediaQuery.of(context);
    final statusId = item['id'].toString();

    return Scaffold(
      backgroundColor: Colors.black,
      resizeToAvoidBottomInset: false,
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onVerticalDragEnd: (d) {
          if (widget.mine) return;
          final v = d.primaryVelocity ?? 0;
          if (v < -250) {
            _focus.requestFocus();
            _hold(true);
          } else if (v > 250) {
            _focus.unfocus();
          }
        },
        child: SizedBox.expand(
          child: Stack(children: [
            Positioned.fill(child: _media()),
            Positioned.fill(
              child: Row(children: [_tapArea(_prev, 1), _tapArea(_next, 2)]),
            ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  _bars(),
                  const SizedBox(height: 10),
                  Row(children: [
                    const SizedBox(width: 6),
                    GestureDetector(onTap: _openProfile, child: _avatar()),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Row(children: [
                        Flexible(
                          child: GestureDetector(
                            onTap: _openProfile,
                            child: Text(widget.name,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600)),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(_ago(item['created_at']?.toString()),
                            style: const TextStyle(
                                color: Colors.white70, fontSize: 12)),
                      ]),
                    ),
                    if (widget.mine)
                      IconButton(
                        onPressed: _delete,
                        icon: const Icon(Icons.delete_outline,
                            color: Colors.white),
                      ),
                    IconButton(
                      onPressed: _close,
                      icon: const Icon(Icons.close, color: Colors.white),
                    ),
                  ]),
                ]),
              ),
            ),
            if (widget.mine)
              Positioned(
                left: 16,
                bottom: media.viewInsets.bottom > 0
                    ? media.viewInsets.bottom + 12
                    : media.padding.bottom + 76,
                child: GestureDetector(
                  onTap: () => _showViewers(statusId),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.black54,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.visibility_outlined,
                            color: Colors.white, size: 15),
                        const SizedBox(width: 5),
                        Text('$_views',
                            style: const TextStyle(
                                color: Colors.white, fontSize: 12.5)),
                      ],
                    ),
                  ),
                ),
              ),
            Positioned(
              left: 0,
              right: 0,
              bottom: media.viewInsets.bottom > 0
                  ? media.viewInsets.bottom
                  : media.padding.bottom,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                if (caption.isNotEmpty)
                  Container(
                    width: double.infinity,
                    color: Colors.black45,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 20, vertical: 12),
                    child: VRichText(
                      caption,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          color: Colors.white, fontSize: 16, height: 1.35),
                    ),
                  ),
                if (!widget.mine) _replyBar(),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}