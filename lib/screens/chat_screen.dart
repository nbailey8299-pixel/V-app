// chat_screen.dart
import 'dart:async';
import 'dart:io';

import 'package:characters/characters.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../offline_cache.dart';
import '../v_block.dart';
import '../v_links.dart';
import '../v_media_fast.dart';
import '../widgets/v_bubble.dart';
import '../widgets/v_emoji_picker.dart';
import '../widgets/v_skeleton.dart';
import '../widgets/v_sticker_picker.dart';
import '../widgets/v_voice.dart';
import 'post_engagement.dart';
import 'profile_screen.dart';
import 'verified_badge.dart';
import 'video_post_player.dart';

const _grey = Color(0xFF8A8A8A);
const _dark = Color(0xFF111111);
const _bubble = Color(0xFF1A1A1A);
const _line = Color(0xFF252525);
const _soft = Color(0xFFD5DAE3);

String chatAgo(DateTime t) {
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 1) return 'now';
  if (d.inMinutes < 60) return '${d.inMinutes}m';
  if (d.inHours < 24) return '${d.inHours}h';
  if (d.inDays < 7) return '${d.inDays}d';
  return '${(d.inDays / 7).floor()}w';
}

bool _isEmojiRune(int r) {
  return (r >= 0x1F000 && r <= 0x1FAFF) ||
      (r >= 0x2600 && r <= 0x27BF) ||
      (r >= 0x2B00 && r <= 0x2BFF) ||
      (r >= 0x1F1E6 && r <= 0x1F1FF) ||
      (r >= 0x2190 && r <= 0x21FF) ||
      (r >= 0x2300 && r <= 0x23FF) ||
      (r >= 0x25A0 && r <= 0x25FF) ||
      (r >= 0x2934 && r <= 0x2935) ||
      (r >= 0x3030 && r <= 0x303D) ||
      (r >= 0x3297 && r <= 0x3299);
}

bool _isEmojiCluster(String c) {
  final runes = c.runes.toList();
  if (runes.isEmpty) return false;
  var hasEmoji = false;
  for (final r in runes) {
    if (r == 0xFE0F ||
        r == 0xFE0E ||
        r == 0x200D ||
        (r >= 0x1F3FB && r <= 0x1F3FF) ||
        r == 0x20E3) {
      continue;
    }
    if (_isEmojiRune(r)) {
      hasEmoji = true;
    } else {
      return false;
    }
  }
  return hasEmoji;
}

class _ThemePreset {
  const _ThemePreset(
    this.name,
    this.bubble,
    this.bg,
    this.primary,
    this.secondary,
    this.stars,
  );
  final String name;
  final Color bubble;
  final Color bg;
  final Color primary;
  final Color secondary;
  final bool stars;
}

const _presets = <_ThemePreset>[
  _ThemePreset('Graphite', Color(0xFF2C2C2E), Color(0xFF070708),
      Color(0xFF242426), Color(0xFF141416), true),
  _ThemePreset('Ember', Color(0xFF4A2E1F), Color(0xFF100906),
      Color(0xFF3B2114), Color(0xFF26140B), false),
  _ThemePreset('Moss', Color(0xFF2A3A2B), Color(0xFF060B07),
      Color(0xFF203022), Color(0xFF152017), true),
  _ThemePreset('Dusk', Color(0xFF3A2F3C), Color(0xFF0B080C),
      Color(0xFF2E2230), Color(0xFF1E1620), true),
  _ThemePreset('Sand', Color(0xFF3D3830), Color(0xFF0C0A07),
      Color(0xFF2F2A22), Color(0xFF1F1B15), false),
];

class _PresetBackground extends StatelessWidget {
  const _PresetBackground({required this.preset, required this.opacity});
  final _ThemePreset preset;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: opacity.clamp(0.0, 1.0),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(-0.4, -0.5),
            radius: 1.4,
            colors: [
              preset.primary,
              preset.bg,
              Colors.black,
            ],
            stops: const [0.0, 0.55, 1.0],
          ),
        ),
        child:
            preset.stars ? const CustomPaint(painter: _StarsPainter()) : null,
      ),
    );
  }
}

class _StarsPainter extends CustomPainter {
  const _StarsPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = Colors.white.withOpacity(0.55);
    final rnd = [
      const Offset(0.12, 0.15), const Offset(0.32, 0.08),
      const Offset(0.55, 0.22), const Offset(0.78, 0.12),
      const Offset(0.9, 0.35), const Offset(0.18, 0.42),
      const Offset(0.48, 0.48), const Offset(0.72, 0.55),
      const Offset(0.08, 0.68), const Offset(0.36, 0.74),
      const Offset(0.62, 0.82), const Offset(0.86, 0.72),
      const Offset(0.25, 0.92), const Offset(0.52, 0.95),
    ];
    for (var i = 0; i < rnd.length; i++) {
      final o = rnd[i];
      final radius = i % 3 == 0 ? 1.6 : 1.0;
      canvas.drawCircle(
          Offset(o.dx * size.width, o.dy * size.height), radius, paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class ChatAvatar extends StatelessWidget {
  const ChatAvatar({super.key, this.url, this.size = 52, this.opacity = 1});

  final String? url;
  final double size;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    final u = url ?? '';
    if (u.isEmpty) {
      return ClipOval(
        child: Container(
          width: size,
          height: size,
          color: _bubble,
          child: Icon(Icons.person, color: _grey, size: size * 0.55),
        ),
      );
    }
    return ClipOval(
      child: Opacity(
        opacity: opacity.clamp(0.0, 1.0),
        child: VMediaImage(
          u,
          width: size,
          height: size,
          fit: BoxFit.cover,
          backgroundColor: _bubble,
          errorIcon: Icons.person,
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
  final _scroll = ScrollController();
  final _searchCtrl = TextEditingController();

  StreamSubscription<List<Map<String, dynamic>>>? _sub;
  StreamSubscription<int>? _cacheSub;
  StreamSubscription<dynamic>? _reactSub;

  List<Map<String, dynamic>> _msgs = [];
  List<Map<String, dynamic>> _pendingLocal = [];
  List<Map<String, dynamic>> _pendingMedia = [];
  List<Map<String, dynamic>> _reactions = [];
  Map<String, dynamic>? _otherProfile;
  Map<String, dynamic>? _replyTo;

  bool _loading = true;
  bool _sending = false;
  bool _flushingPending = false;
  bool _loadingOlder = false;
  bool _hasMore = true;
  String? _editingId;
  String? _lastRead;
  bool _recording = false;
  bool _blocked = false;
  bool _otherTyping = false;
  bool _offline = false;
  Timer? _typingDebounce;
  Map<String, dynamic>? _receipt;
  Timer? _tick;
  RealtimeChannel? _typingChannel;

  String? _lastSentKey;
  DateTime? _lastSentAt;

  Color? _bubbleColor;
  Color? _bgColor;
  String? _bgImageUrl;
  double _bubbleOpacity = 1.0;
  double _bgOpacity = 1.0;
  double _avatarOpacity = 1.0;

  int _presetIndex = -1;

  bool _searching = false;
  String _searchQuery = '';

  Set<String> _hidden = {};
  List<String> _favs = [];

  final Map<String, GlobalKey> _msgKeys = {};
  String? _highlightedId;
  Timer? _highlightTimer;

  String get _me => _sb.auth.currentUser!.id;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    unawaited(VMediaCache.warm());
    _cacheSub = OfflineCache.changes.listen((_) {
      unawaited(_loadPending());
    });
    _setActive(true);
    _loadLocal();
    _loadPending();
    _loadBlock();
    _loadReceipt();
    _loadOtherProfile();
    _loadChatPrefs();
    _initTypingChannel();
    _load(initial: true);
    _flushPending();

    _reactSub = _sb
        .from('message_reactions')
        .stream(primaryKey: ['message_id', 'user_id'])
        .eq('conversation_id', widget.conversationId)
        .listen((rows) {
      if (mounted) {
        final seen = <String>{};
        final list = <Map<String, dynamic>>[];
        for (final r in rows) {
          final map = Map<String, dynamic>.from(r);
          final key = '${map['message_id']}|${map['user_id']}';
          if (seen.add(key)) list.add(map);
        }
        setState(() => _reactions = list);
      }
    }, onError: (_) {});

    _listen();

    _tick = Timer.periodic(const Duration(seconds: 5), (_) {
      _loadReceipt();
      _setActive(true);
      _flushPending();
    });
  }

  List<Map<String, dynamic>> _dedupeMsgs(List<Map<String, dynamic>> raw) {
    final seen = <String>{};
    final out = <Map<String, dynamic>>[];
    for (final m in raw) {
      final key = (m['id'] ?? '').toString();
      if (key.isEmpty) {
        out.add(m);
        continue;
      }
      if (seen.add(key)) out.add(m);
    }
    return out;
  }

  String? _statusReplyAuthor(String raw) {
    final m = RegExp(r'^\[\[status_reply:([^\]]+)\]\]\s*').firstMatch(raw);
    if (m != null) return m.group(1)!.split('|').first;
    if (raw.startsWith('Replied to your status: ')) return 'legacy';
    return null;
  }

  String _stripStatusReply(String raw) {
    var s = raw.replaceFirst(RegExp(r'^\[\[status_reply:[^\]]+\]\]\s*'), '');
    s = s.replaceFirst(RegExp(r'^Replied to your status:\s*'), '');
    return s;
  }

  String _statusReplyLabel(String author, bool mine) {
    if (author == 'legacy') {
      return mine
          ? "You replied to ${widget.name}'s status"
          : "${widget.name} replied to your status";
    }
    if (mine) {
      if (author == _me) return 'You replied to your status';
      return "You replied to ${widget.name}'s status";
    }
    if (author == _me) return "${widget.name} replied to your status";
    if (author == widget.otherId) return "${widget.name} replied to their status";
    return "${widget.name} replied to a status";
  }

  Future<void> _loadChatPrefs() async {
    try {
      final r = await _sb
          .from('chat_prefs')
          .select(
              'bubble_color, bg_color, bg_image_url, bubble_opacity, bg_opacity, avatar_opacity')
          .eq('user_id', _me)
          .eq('conversation_id', widget.conversationId)
          .maybeSingle();
      if (r != null && mounted) {
        setState(() {
          _bubbleColor = _parseColor(r['bubble_color']?.toString());
          _bgColor = _parseColor(r['bg_color']?.toString());
          _bgImageUrl = r['bg_image_url']?.toString();
          _bubbleOpacity = (r['bubble_opacity'] as num?)?.toDouble() ?? 1.0;
          _bgOpacity = (r['bg_opacity'] as num?)?.toDouble() ?? 1.0;
          _avatarOpacity = (r['avatar_opacity'] as num?)?.toDouble() ?? 1.0;
          _presetIndex = -1;
        });
      }
    } catch (_) {}
  }

  Color? _parseColor(String? s) {
    if (s == null || s.isEmpty) return null;
    try {
      return Color(int.parse(s.replaceFirst('#', '0xFF')));
    } catch (_) {
      return null;
    }
  }

  String _colorHex(Color c) =>
      '#${c.value.toRadixString(16).padLeft(8, '0').substring(2)}';

  Future<void> _saveChatPrefs() async {
    final base = <String, dynamic>{
      'user_id': _me,
      'conversation_id': widget.conversationId,
      'bubble_color': _bubbleColor != null ? _colorHex(_bubbleColor!) : null,
      'bg_color': _bgColor != null ? _colorHex(_bgColor!) : null,
      'bg_image_url': _bgImageUrl,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };
    try {
      await _sb.from('chat_prefs').upsert({
        ...base,
        'bubble_opacity': _bubbleOpacity,
        'bg_opacity': _bgOpacity,
        'avatar_opacity': _avatarOpacity,
      }, onConflict: 'user_id,conversation_id');
    } catch (_) {
      try {
        await _sb.from('chat_prefs').upsert(
              base,
              onConflict: 'user_id,conversation_id',
            );
      } catch (_) {}
    }
  }

  void _initTypingChannel() {
    try {
      _typingChannel = _sb.channel('typing:${widget.conversationId}');
      _typingChannel!
          .onBroadcast(event: 'typing', callback: (payload) {
            final uid = payload['user_id']?.toString();
            if (uid == null || uid == _me) return;
            final on = payload['typing'] == true;
            if (mounted) setState(() => _otherTyping = on);
            if (on) {
              Future.delayed(const Duration(seconds: 4), () {
                if (mounted) setState(() => _otherTyping = false);
              });
            }
          })
          .subscribe();
    } catch (_) {}
  }

  void _sendTyping(bool typing) {
    try {
      _typingChannel?.sendBroadcastMessage(
        event: 'typing',
        payload: {'user_id': _me, 'typing': typing},
      );
    } catch (_) {}
  }

  void _onInputChanged(String _) {
    setState(() {});
    _sendTyping(true);
    _typingDebounce?.cancel();
    _typingDebounce = Timer(const Duration(seconds: 2), () {
      _sendTyping(false);
    });
  }

  void _onScroll() {
    if (_loadingOlder || !_hasMore || _loading) return;
    if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 120) {
      _loadOlder();
    }
  }

  Future<void> _loadOlder() async {
    if (_msgs.isEmpty || !_hasMore) return;
    setState(() => _loadingOlder = true);
    try {
      final oldest = _msgs.last['created_at'].toString();
      final rows = await _sb
          .from('messages')
          .select()
          .eq('conversation_id', widget.conversationId)
          .lt('created_at', oldest)
          .order('created_at', ascending: false)
          .limit(50);
      if (!mounted) return;
      final more = List<Map<String, dynamic>>.from(rows);
      setState(() {
        _msgs = _dedupeMsgs([..._msgs, ...more]);
        _hasMore = more.length == 50;
        _loadingOlder = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingOlder = false);
    }
  }

  Future<void> _loadPending() async {
    final list = await OfflineCache.pending();
    final mine = list
        .where((m) => m['conversation_id'].toString() == widget.conversationId)
        .toList();
    final actions = await OfflineCache.outbox();
    final media = <Map<String, dynamic>>[];
    for (final a in actions.reversed) {
      final type = a['type']?.toString();
      final p = a['payload'];
      if (p is! Map) continue;
      if (p['conversation_id']?.toString() != widget.conversationId) continue;

      if (type == 'chat_media') {
        final localPath = a['local_media_path']?.toString() ??
            p['local_path']?.toString() ??
            '';
        if (localPath.isEmpty) continue;
        media.add({
          'id': a['_local_id']?.toString() ?? '',
          '_local_id': a['_local_id']?.toString() ?? '',
          '_pending': true,
          'sender_id': p['sender_id']?.toString() ?? _me,
          'body': p['body']?.toString() ?? '',
          'attachment_url': localPath,
          'attachment_type': p['attachment_type']?.toString() ?? 'file',
          'attachment_name': p['attachment_name']?.toString() ?? '',
          if (p['reply_to'] != null) 'reply_to': p['reply_to'],
          'created_at': a['_queued_at']?.toString() ??
              DateTime.now().toUtc().toIso8601String(),
        });
      } else if (type == 'chat_voice') {
        final localPath = a['local_media_path']?.toString() ?? '';
        if (localPath.isEmpty) continue;
        media.add({
          'id': a['_local_id']?.toString() ?? '',
          '_local_id': a['_local_id']?.toString() ?? '',
          '_pending': true,
          'sender_id': p['sender_id']?.toString() ?? _me,
          'body': p['body']?.toString() ?? kVoiceText,
          'audio_url': localPath,
          'audio_ms': p['audio_ms'],
          if (p['reply_to'] != null) 'reply_to': p['reply_to'],
          'created_at': a['_queued_at']?.toString() ??
              DateTime.now().toUtc().toIso8601String(),
        });
      }
    }
    if (mounted) {
      setState(() {
        _pendingLocal = mine;
        _pendingMedia = media;
      });
    }
  }

  Future<void> _flushPending() async {
    if (_flushingPending) return;
    _flushingPending = true;
    try {
      final list = await OfflineCache.pending();
      final mine = list
          .where((m) => m['conversation_id'].toString() == widget.conversationId)
          .toList();
      for (final p in mine) {
        final body = (p['body'] ?? '').toString();
        final replyTo = p['reply_to']?.toString();
        bool already = false;
        try {
          final q = _sb
              .from('messages')
              .select('id')
              .eq('conversation_id', widget.conversationId)
              .eq('sender_id', _me)
              .eq('body', body);
          final recent = await (replyTo != null && replyTo.isNotEmpty
                  ? q.eq('reply_to', replyTo)
                  : q)
              .gte(
                  'created_at',
                  DateTime.now()
                      .toUtc()
                      .subtract(const Duration(seconds: 90))
                      .toIso8601String())
              .limit(1);
          already = (recent as List).isNotEmpty;
        } catch (_) {}

        if (!already) {
          try {
            await _sb.from('messages').insert({
              'conversation_id': widget.conversationId,
              'sender_id': _me,
              'body': body,
              if (p['reply_to'] != null) 'reply_to': p['reply_to'],
              if (p['audio_url'] != null) 'audio_url': p['audio_url'],
              if (p['audio_ms'] != null) 'audio_ms': p['audio_ms'],
              if (p['attachment_url'] != null)
                'attachment_url': p['attachment_url'],
              if (p['attachment_type'] != null)
                'attachment_type': p['attachment_type'],
              if (p['attachment_name'] != null)
                'attachment_name': p['attachment_name'],
            });
          } catch (_) {
            continue;
          }
        }
        await OfflineCache.removePending(p['_local_id'].toString());
      }
    } finally {
      _flushingPending = false;
    }
    unawaited(VMediaOutbox.flush());
    await _loadPending();
    if (mounted) _load(initial: false);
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
        VMediaCache.downloadAndCache(p['avatar_url']?.toString());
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
    try {
      final b = await vIsBlocked(widget.otherId);
      if (mounted) setState(() => _blocked = b);
    } catch (_) {}
  }

  @override
  void dispose() {
    _tick?.cancel();
    _typingDebounce?.cancel();
    _highlightTimer?.cancel();
    _sendTyping(false);
    _typingChannel?.unsubscribe();
    _scroll.dispose();
    _setActive(false);
    _cacheSub?.cancel();
    _reactSub?.cancel();
    _sub?.cancel();
    _input.dispose();
    _searchCtrl.dispose();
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

  Future<void> _load({bool initial = false}) async {
    if (initial && mounted) setState(() => _loading = true);
    try {
      final rows = await _sb
          .from('messages')
          .select()
          .eq('conversation_id', widget.conversationId)
          .order('created_at', ascending: false)
          .limit(50);
      if (!mounted) return;
      final list = _dedupeMsgs(List<Map<String, dynamic>>.from(rows));
      OfflineCache.save('chat_${widget.conversationId}', list);
      setState(() {
        _msgs = list;
        _loading = false;
        _hasMore = list.length == 50;
        _offline = false;
      });
      _markRead();
    } catch (e) {
      final saved = await OfflineCache.load('chat_${widget.conversationId}');
      if (!mounted) return;
      if (saved is List) {
        setState(() {
          _msgs = _dedupeMsgs([
            for (final x in saved) Map<String, dynamic>.from(x as Map),
          ]);
          _loading = false;
          _offline = vIsNetworkError(e);
        });
      } else {
        setState(() {
          _loading = false;
          _offline = vIsNetworkError(e);
        });
      }
    }
  }

  void _listen() {
    try {
      _sub = _sb
          .from('messages')
          .stream(primaryKey: ['id'])
          .eq('conversation_id', widget.conversationId)
          .order('created_at', ascending: false)
          .limit(100)
          .listen((rows) {
        if (!mounted) return;
        final list = _dedupeMsgs(List<Map<String, dynamic>>.from(rows));
        OfflineCache.save('chat_${widget.conversationId}', list);
        setState(() {
          _msgs = list;
          _loading = false;
          _offline = false;
        });
        _markRead();
        unawaited(_loadPending());
      }, onError: (_) {
        if (mounted) setState(() => _offline = true);
      });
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
    _favs = [e, ..._favs.where((x) => x != e)].take(5).toList();
    await vSaveList('fav_emojis', _favs.toSet());
    await _toggleReact(id, e);
  }

  bool _canUnsend(Map<String, dynamic> m) =>
      m['_pending'] != true &&
      m['sender_id'].toString() == _me &&
      DateTime.now().difference(DateTime.parse(m['created_at'].toString())) <
          const Duration(minutes: 10);

  Future<void> _toggleReact(String mid, String emoji) async {
    final existing = _reactions
        .where((r) =>
            r['message_id'].toString() == mid &&
            r['user_id'].toString() == _me)
        .toList();
    final same = existing.any((r) => r['emoji'] == emoji);

    final previous = List<Map<String, dynamic>>.from(_reactions);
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
      if (same) {
        await _sb
            .from('message_reactions')
            .delete()
            .eq('message_id', mid)
            .eq('user_id', _me);
      } else {
        await _sb.from('message_reactions').upsert({
          'message_id': mid,
          'conversation_id': widget.conversationId,
          'user_id': _me,
          'emoji': emoji,
        }, onConflict: 'message_id,user_id');
      }
    } catch (_) {
      if (mounted) setState(() => _reactions = previous);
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

    final editing = _editingId;
    final replyId = _replyTo?['id'];
    final key = '${editing ?? ''}|$text|${replyId ?? ''}';
    final now = DateTime.now();
    if (editing == null &&
        _lastSentKey == key &&
        _lastSentAt != null &&
        now.difference(_lastSentAt!).inMilliseconds < 1200) {
      return;
    }
    _lastSentKey = key;
    _lastSentAt = now;

    _sendTyping(false);
    _input.clear();
    setState(() {
      _sending = true;
      if (editing == null) _replyTo = null;
    });

    final payload = {
      'conversation_id': widget.conversationId,
      'sender_id': _me,
      'body': text,
      if (replyId != null) 'reply_to': replyId,
    };

    try {
      if (editing != null) {
        await _sb
            .rpc('edit_message', params: {'mid': editing, 'new_body': text});
        _editingId = null;
      } else {
        await _sb.from('messages').insert(payload);
      }
      await _load(initial: false);
    } on PostgrestException catch (e) {
      _toast(e.message);
    } catch (_) {
      bool already = false;
      try {
        final q = _sb
            .from('messages')
            .select('id')
            .eq('conversation_id', widget.conversationId)
            .eq('sender_id', _me)
            .eq('body', text);
        final recent = await (replyId != null
                ? q.eq('reply_to', replyId)
                : q)
            .gte(
                'created_at',
                DateTime.now()
                    .toUtc()
                    .subtract(const Duration(seconds: 90))
                    .toIso8601String())
            .limit(1);
        already = (recent as List).isNotEmpty;
      } catch (_) {}

      if (!already) {
        await OfflineCache.queueMessage({
          ...payload,
          '_client_id': 'c_${DateTime.now().microsecondsSinceEpoch}',
        });
        await _loadPending();
        _toast('No connection. Message queued & will send automatically.');
      } else {
        await _load(initial: false);
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _sendVoice(String path, int ms) async {
    if (mounted) setState(() => _recording = false);
    if (_blocked) {
      _toast('Unblock this user to send voice.');
      return;
    }

    final replyId = _replyTo?['id']?.toString();
    final payload = <String, dynamic>{
      'conversation_id': widget.conversationId,
      'sender_id': _me,
      'body': kVoiceText,
      'audio_ms': ms,
      'mime': 'audio/mp4',
      if (replyId != null) 'reply_to': replyId,
    };

    if (mounted) setState(() => _replyTo = null);

    await OfflineCache.queueAction(
      type: 'chat_voice',
      payload: payload,
      localMediaPath: path,
    );
    await _loadPending();
    unawaited(VMediaOutbox.flush());
  }

  Future<void> _sendMediaOptimistic({
    required String localPath,
    required String attachmentType,
    required String body,
    required String attachmentName,
    required String mime,
  }) async {
    if (_blocked) {
      _toast('Unblock this user to send media.');
      return;
    }
    final replyId = _replyTo?['id']?.toString();
    final payload = <String, dynamic>{
      'conversation_id': widget.conversationId,
      'sender_id': _me,
      'body': body,
      'attachment_type': attachmentType,
      'attachment_name': attachmentName,
      'mime': mime,
      if (replyId != null) 'reply_to': replyId,
    };
    if (mounted) setState(() => _replyTo = null);
    await OfflineCache.queueAction(
      type: 'chat_media',
      payload: payload,
      localMediaPath: localPath,
    );
    await _loadPending();
    unawaited(VMediaOutbox.flush());
  }

  Future<void> _pickPhoto(bool camera) async {
    try {
      final x = await ImagePicker().pickImage(
        source: camera ? ImageSource.camera : ImageSource.gallery,
        maxWidth: 1080,
        imageQuality: 70,
      );
      if (x == null) return;
      String localPath;
      if (x.path.isNotEmpty && File(x.path).existsSync()) {
        localPath = await VMediaCache.saveFile(File(x.path), ext: 'jpg');
      } else {
        final bytes = await x.readAsBytes();
        localPath = await VMediaCache.saveBytes(bytes, ext: 'jpg');
      }
      await _sendMediaOptimistic(
        localPath: localPath,
        attachmentType: 'image',
        body: '📷 Photo',
        attachmentName: x.name.isEmpty ? 'photo.jpg' : x.name,
        mime: 'image/jpeg',
      );
    } catch (e) {
      _toast('Could not send photo: $e');
    }
  }

  Future<void> _pickVideo(bool camera) async {
    try {
      final x = await ImagePicker().pickVideo(
        source: camera ? ImageSource.camera : ImageSource.gallery,
        maxDuration: const Duration(seconds: 60),
      );
      if (x == null) return;
      final f = File(x.path);
      if (!f.existsSync()) return;
      if (await f.length() > 25 * 1024 * 1024) {
        _toast('Video is over 25 MB. Pick a shorter clip.');
        return;
      }
      final name = x.name.isNotEmpty ? x.name : x.path.split('/').last;
      var ext = VMediaCache.extFromName(name);
      if (ext == 'bin') ext = 'mp4';
      final localPath = await VMediaCache.saveFile(f, ext: ext);
      await _sendMediaOptimistic(
        localPath: localPath,
        attachmentType: 'video',
        body: '🎥 Video',
        attachmentName: name,
        mime: VMediaCache.mimeFromName(localPath),
      );
    } catch (e) {
      _toast('Could not send video: $e');
    }
  }

  Future<void> _pickFile() async {
    try {
      final f = await openFile();
      if (f == null) return;
      String localPath;
      final ext = VMediaCache.extFromName(f.name);
      if (f.path.isNotEmpty && File(f.path).existsSync()) {
        localPath = await VMediaCache.saveFile(
          File(f.path),
          ext: ext.isEmpty ? 'bin' : ext,
        );
      } else {
        final bytes = await f.readAsBytes();
        localPath =
            await VMediaCache.saveBytes(bytes, ext: ext.isEmpty ? 'bin' : ext);
      }
      final mime = (f.mimeType != null && f.mimeType!.isNotEmpty)
          ? f.mimeType!
          : VMediaCache.mimeFromName(f.name);
      final isImg = mime.startsWith('image/');
      final isVid = mime.startsWith('video/');
      final type = isImg ? 'image' : (isVid ? 'video' : 'file');
      final body = isImg ? '🖼️ Image' : (isVid ? '🎥 Video' : '📎 ${f.name}');
      await _sendMediaOptimistic(
        localPath: localPath,
        attachmentType: type,
        body: body,
        attachmentName: f.name,
        mime: mime,
      );
    } catch (e) {
      _toast('Could not send file: $e');
    }
  }

  Future<void> _pickSticker() async {
    final res = await showStickerPicker(context);
    if (res == null) return;
    await _sendMediaOptimistic(
      localPath: res.localPath,
      attachmentType: 'sticker',
      body: '',
      attachmentName: res.name,
      mime: res.mime,
    );
  }

  Future<void> _delete(String id) async {
    final backup = List<Map<String, dynamic>>.from(_msgs);
    setState(() {
      _msgs = _msgs.where((m) => m['id'].toString() != id).toList();
    });
    try {
      await _sb.rpc('delete_message', params: {'mid': id});
    } on PostgrestException catch (e) {
      if (mounted) setState(() => _msgs = backup);
      _toast(e.message);
    } catch (_) {
      if (mounted) setState(() => _msgs = backup);
      _toast('Could not delete. Try again.');
    }
  }

  bool _canEdit(Map<String, dynamic> m) {
    if (m['_pending'] == true) return false;
    if (m['sender_id'] != _me || m['deleted_at'] != null) return false;
    final t = DateTime.parse(m['created_at'].toString());
    return DateTime.now().toUtc().difference(t.toUtc()).inMinutes < 15;
  }

  Future<void> _options(Map<String, dynamic> m) async {
    if (m['_pending'] == true) {
      _toast('Still sending...');
      return;
    }
    final deleted = m['deleted_at'] != null;
    if (deleted) return;

    final canEdit = _canEdit(m);
    final body = _stripStatusReply((m['body'] ?? '').toString());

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

  Future<void> _showPlusMenu() async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: const Color(0xFF14151A),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFF3A4050),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(height: 14),
              const Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Share',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: _attachTile(
                      icon: Icons.photo_outlined,
                      label: 'Photos',
                      onTap: () => Navigator.pop(sheet, 'photos'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _attachTile(
                      icon: Icons.camera_alt_outlined,
                      label: 'Camera',
                      onTap: () => Navigator.pop(sheet, 'camera'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _attachTile(
                      icon: Icons.videocam_outlined,
                      label: 'Video',
                      onTap: () => Navigator.pop(sheet, 'video'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _attachTile(
                      icon: Icons.attach_file_rounded,
                      label: 'Files',
                      onTap: () => Navigator.pop(sheet, 'files'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (picked == 'photos') _pickPhoto(false);
    if (picked == 'camera') _pickPhoto(true);
    if (picked == 'video') _pickVideo(false);
    if (picked == 'files') _pickFile();
  }

  Widget _attachTile({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 86,
        decoration: BoxDecoration(
          color: const Color(0xFF14151A),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFF262A33)),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: const Color(0xFF1E2128),
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFF2F343E)),
              ),
              child: Icon(icon, color: Colors.white, size: 19),
            ),
            const SizedBox(height: 8),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showChatMenu() async {
    final items = <List<dynamic>>[
      [
        'Chat theme & background',
        Icons.palette_outlined,
        Colors.white,
        () => _showThemeSheet(),
      ],
      [
        'Search in chat',
        Icons.search_rounded,
        Colors.white,
        () => setState(() => _searching = true),
      ],
      [
        'Mute notifications',
        Icons.notifications_off_outlined,
        Colors.white,
        () async {
          try {
            await _sb.rpc('mute_chat', params: {
              'p_cid': widget.conversationId,
              'p_muted': true,
            });
            _toast('Chat muted');
          } catch (_) {}
        },
      ],
      [
        _blocked ? 'Unblock user' : 'Block user',
        _blocked ? Icons.lock_open_rounded : Icons.block_outlined,
        Colors.white,
        () async {
          await vToggleBlock(context, widget.otherId, onChanged: () {
            _loadBlock();
          });
        },
      ],
      [
        'Clear chat',
        Icons.delete_outline_rounded,
        const Color(0xFFE5484D),
        () async {
          final backup = List<Map<String, dynamic>>.from(_msgs);
          setState(() => _msgs = []);
          try {
            await _sb.rpc('delete_chat_for_me',
                params: {'p_cid': widget.conversationId});
            if (mounted) Navigator.of(context).pop();
          } catch (_) {
            if (mounted) setState(() => _msgs = backup);
          }
        },
      ],
    ];

    final selected = await showGeneralDialog<int>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Close menu',
      barrierColor: Colors.black26,
      transitionDuration: const Duration(milliseconds: 140),
      pageBuilder: (ctx, _, __) {
        final top = MediaQuery.of(ctx).padding.top;
        return Stack(
          children: [
            Positioned(
              top: top + 46,
              right: 14,
              child: Material(
                color: Colors.transparent,
                child: Container(
                  width: 232,
                  decoration: BoxDecoration(
                    color: const Color(0xFF1B1B1E),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFF2E2E33)),
                    boxShadow: const [
                      BoxShadow(
                        color: Colors.black87,
                        blurRadius: 18,
                        offset: Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var i = 0; i < items.length; i++) ...[
                        if (i > 0)
                          const Divider(
                            color: Color(0xFF2A2A2E),
                            height: 1,
                            indent: 12,
                            endIndent: 12,
                          ),
                        InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: () => Navigator.of(ctx).pop(i),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 13),
                            child: Row(
                              children: [
                                Icon(
                                  items[i][1] as IconData,
                                  color: items[i][2] as Color,
                                  size: 20,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    items[i][0] as String,
                                    style: TextStyle(
                                      color: items[i][2] as Color,
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
      transitionBuilder: (_, anim, __, child) => FadeTransition(
        opacity: anim,
        child: ScaleTransition(
          scale: Tween(begin: 0.96, end: 1.0).animate(anim),
          alignment: Alignment.topRight,
          child: child,
        ),
      ),
    );
    if (selected != null) {
      final fn = items[selected][3] as Future<void> Function();
      await fn();
    }
  }

  Future<void> _showThemeSheet() async {
    const bubbleSwatches = [
      Color(0xFF2C2C2E),
      Color(0xFF3A3A3D),
      Color(0xFF46464A),
      Color(0xFF3B3530),
      Color(0xFF443830),
      Color(0xFF364037),
      Color(0xFF403538),
      Color(0xFF353B42),
      Color(0xFF1E1E20),
    ];
    const bgSwatches = [
      Color(0xFF000000),
      Color(0xFF0B0B0D),
      Color(0xFF141416),
      Color(0xFF1B1A19),
      Color(0xFF101418),
      Color(0xFF121A14),
      Color(0xFF1A1214),
      Color(0xFF15121C),
      Color(0xFF222222),
    ];

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF101014),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheet) => StatefulBuilder(
        builder: (ctx, set) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: const Color(0xFF333333),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                const Text(
                  'Chat theme',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 14),
                const Text('Background themes',
                    style: TextStyle(color: _grey, fontSize: 12)),
                const SizedBox(height: 8),
                SizedBox(
                  height: 76,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _presets.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 10),
                    itemBuilder: (_, i) {
                      final p = _presets[i];
                      final active = _presetIndex == i;
                      return GestureDetector(
                        onTap: () {
                          setState(() {
                            _presetIndex = i;
                            _bgColor = p.bg;
                            _bgImageUrl = null;
                          });
                          set(() {});
                          _saveChatPrefs();
                        },
                        child: Container(
                          width: 74,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: active
                                  ? Colors.white
                                  : const Color(0xFF2A2A30),
                              width: active ? 1.6 : 1,
                            ),
                          ),
                          child: Column(
                            children: [
                              Expanded(
                                child: ClipRRect(
                                  borderRadius: const BorderRadius.vertical(
                                      top: Radius.circular(13)),
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      _PresetBackground(
                                        preset: p,
                                        opacity: 1,
                                      ),
                                      Positioned(
                                        left: 8,
                                        right: 8,
                                        bottom: 8,
                                        child: Container(
                                          height: 14,
                                          decoration: BoxDecoration(
                                            color: _bubbleColor ??
                                                const Color(0xFF2C2C2E),
                                            borderRadius:
                                                BorderRadius.circular(7),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 4),
                                child: Text(
                                  p.name,
                                  style: TextStyle(
                                    color: active ? Colors.white : _grey,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 16),
                const Text('Background color',
                    style: TextStyle(color: _grey, fontSize: 12)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final c in bgSwatches)
                      GestureDetector(
                        onTap: () {
                          setState(() {
                            _bgColor = c;
                            _presetIndex = -1;
                            _bgImageUrl = null;
                          });
                          set(() {});
                          _saveChatPrefs();
                        },
                        child: Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: c,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: _bgColor == c && _presetIndex == -1
                                  ? Colors.white
                                  : const Color(0xFF2A2A30),
                              width: _bgColor == c && _presetIndex == -1
                                  ? 2
                                  : 1,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                const Text('Bubble color',
                    style: TextStyle(color: _grey, fontSize: 12)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final c in bubbleSwatches)
                      GestureDetector(
                        onTap: () {
                          setState(() {
                            _bubbleColor = c;
                          });
                          set(() {});
                          _saveChatPrefs();
                        },
                        child: Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [
                                c.withOpacity(0.95),
                                Color.lerp(c, Colors.black, 0.35)!,
                              ],
                            ),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: _bubbleColor == c
                                  ? Colors.white
                                  : Colors.transparent,
                              width: 2,
                            ),
                          ),
                        ),
                      ),
                    GestureDetector(
                      onTap: () {
                        setState(() => _bubbleColor = null);
                        set(() {});
                        _saveChatPrefs();
                      },
                      child: Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: Colors.transparent,
                          shape: BoxShape.circle,
                          border: Border.all(color: _grey),
                        ),
                        child: const Icon(Icons.close, color: _grey, size: 16),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    const Text('Bubble opacity',
                        style: TextStyle(color: _grey, fontSize: 12)),
                    const Spacer(),
                    Text('${(_bubbleOpacity * 100).round()}%',
                        style: const TextStyle(
                            color: Colors.white70, fontSize: 12)),
                  ],
                ),
                Slider(
                  value: _bubbleOpacity,
                  min: 0.25,
                  max: 1.0,
                  activeColor: Colors.white,
                  inactiveColor: const Color(0xFF2A2A30),
                  onChanged: (v) {
                    setState(() => _bubbleOpacity = v);
                    set(() {});
                  },
                  onChangeEnd: (_) => _saveChatPrefs(),
                ),
                if (_bgImageUrl != null && _bgImageUrl!.isNotEmpty) ...[
                  Row(
                    children: [
                      const Text('Background opacity',
                          style: TextStyle(color: _grey, fontSize: 12)),
                      const Spacer(),
                      Text('${(_bgOpacity * 100).round()}%',
                          style: const TextStyle(
                              color: Colors.white70, fontSize: 12)),
                    ],
                  ),
                  Slider(
                    value: _bgOpacity,
                    min: 0.1,
                    max: 1.0,
                    activeColor: Colors.white,
                    inactiveColor: const Color(0xFF2A2A30),
                    onChanged: (v) {
                      setState(() => _bgOpacity = v);
                      set(() {});
                    },
                    onChangeEnd: (_) => _saveChatPrefs(),
                  ),
                  const SizedBox(height: 4),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () {
                        setState(() {
                          _bgImageUrl = null;
                          _bgColor = null;
                          _presetIndex = -1;
                          _bgOpacity = 1.0;
                        });
                        set(() {});
                        _saveChatPrefs();
                      },
                      icon: const Icon(Icons.close,
                          color: Colors.white, size: 16),
                      label: const Text('Remove background image',
                          style: TextStyle(color: Colors.white)),
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: Color(0xFF2A2F3D)),
                        padding: const EdgeInsets.symmetric(vertical: 11),
                      ),
                    ),
                  ),
                ],
                Row(
                  children: [
                    const Text('Profile picture opacity',
                        style: TextStyle(color: _grey, fontSize: 12)),
                    const Spacer(),
                    Text('${(_avatarOpacity * 100).round()}%',
                        style: const TextStyle(
                            color: Colors.white70, fontSize: 12)),
                  ],
                ),
                Slider(
                  value: _avatarOpacity,
                  min: 0.2,
                  max: 1.0,
                  activeColor: Colors.white,
                  inactiveColor: const Color(0xFF2A2A30),
                  onChanged: (v) {
                    setState(() => _avatarOpacity = v);
                    set(() {});
                  },
                  onChangeEnd: (_) => _saveChatPrefs(),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      final x = await ImagePicker().pickImage(
                        source: ImageSource.gallery,
                        maxWidth: 1080,
                        imageQuality: 70,
                      );
                      if (x == null) return;
                      try {
                        final bytes = await x.readAsBytes();
                        final path =
                            'bg/$_me/${DateTime.now().millisecondsSinceEpoch}.jpg';
                        await _sb.storage.from('chat-media').uploadBinary(
                              path,
                              bytes,
                              fileOptions: const FileOptions(
                                  contentType: 'image/jpeg'),
                            );
                        final url =
                            _sb.storage.from('chat-media').getPublicUrl(path);
                        setState(() {
                          _bgImageUrl = url;
                          _presetIndex = -1;
                          _bgOpacity = 1.0;
                        });
                        set(() {});
                        _saveChatPrefs();
                      } catch (_) {
                        _toast('Could not upload background.');
                      }
                    },
                    icon: const Icon(Icons.image_outlined,
                        color: Colors.white, size: 18),
                    label: const Text('Pick background image',
                        style: TextStyle(color: Colors.white)),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: Color(0xFF2A2F3D)),
                      padding: const EdgeInsets.symmetric(vertical: 13),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _header() {
    final badge = verifiedBadgeFor(_otherProfile, size: 15);
    final avatar = _otherProfile?['avatar_url']?.toString() ?? widget.avatarUrl;
    final online = _receipt?['is_online'] == true;

    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(6, 4, 6, 8),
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
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    ChatAvatar(
                      url: avatar,
                      size: 40,
                      opacity: _avatarOpacity,
                    ),
                    if (online)
                      Positioned(
                        right: -1,
                        bottom: -1,
                        child: Container(
                          width: 11,
                          height: 11,
                          decoration: BoxDecoration(
                            color: _soft,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.black, width: 1.6),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              widget.name,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 16.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          if (badge != null) ...[
                            const SizedBox(width: 5),
                            badge,
                          ],
                        ],
                      ),
                      Text(
                        _otherTyping
                            ? 'typing...'
                            : (online
                                ? 'Active now • In game 🎮'
                                : 'Tap for profile'),
                        style: TextStyle(
                          color: _otherTyping ? _soft : _grey,
                          fontSize: 11.5,
                          fontStyle:
                              _otherTyping ? FontStyle.italic : FontStyle.normal,
                        ),
                      ),
                    ],
                  ),
                ),
              ]),
            ),
          ),
          IconButton(
            onPressed: () => _toast('Voice calls are coming soon'),
            icon: const Icon(Icons.phone_outlined, color: Colors.white, size: 21),
          ),
          IconButton(
            onPressed: () => _toast('Video calls are coming soon'),
            icon: const Icon(Icons.videocam_outlined,
                color: Colors.white, size: 22),
          ),
          IconButton(
            onPressed: _showChatMenu,
            icon: const Icon(Icons.more_vert, color: Colors.white, size: 21),
          ),
        ]),
      ),
    );
  }

  Widget _timestampRow(Map<String, dynamic> m, {bool light = false}) {
    final pending = m['_pending'] == true;
    final edited = m['edited_at'] != null;
    final createdDt =
        DateTime.tryParse(m['created_at'].toString())?.toLocal() ??
            DateTime.now();
    final time = TimeOfDay.fromDateTime(createdDt).format(context);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (pending) ...[
          const Icon(Icons.schedule, size: 9, color: _grey),
          const SizedBox(width: 2.5),
          const Text('Sending...',
              style: TextStyle(color: _grey, fontSize: 8.8)),
        ] else ...[
          Text(
            edited ? 'Edited · $time' : time,
            style: TextStyle(
              color: light ? Colors.white70 : _grey,
              fontSize: 8.8,
            ),
          ),
        ],
      ],
    );
  }

  bool _isVoiceBody(String raw) =>
      raw.trim() == kVoiceText ||
      raw.trim() == '🎤 Voice message' ||
      raw.trim() == '🎤';

  String _quoteText(Map<String, dynamic> q) {
    final raw = (q['body'] ?? '').toString();
    final cleaned = _stripStatusReply(raw);
    if (sharedPostId(cleaned) != null) return 'Shared a post';
    final audio = (q['audio_url'] ?? '').toString();
    if (audio.isNotEmpty || _isVoiceBody(cleaned)) return 'Voice message';
    final type = (q['attachment_type'] ?? '').toString();
    if (type == 'image') return 'Photo';
    if (type == 'video') return 'Video';
    if (type == 'sticker') return 'Sticker';
    if (cleaned.trim().isEmpty) return 'Message';
    return cleaned;
  }

  void _jumpToMessage(String id) {
    final key = _msgKeys[id];
    final ctx = key?.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOut,
        alignment: 0.5,
      );
    } else {
      final idx = _msgs.indexWhere((m) => m['id'].toString() == id);
      if (idx >= 0 && _scroll.hasClients) {
        final pendingCount = _pendingMedia.length + _pendingLocal.length;
        final est = ((pendingCount + idx) * 72.0)
            .clamp(0.0, _scroll.position.maxScrollExtent);
        _scroll
            .animateTo(est,
                duration: const Duration(milliseconds: 280),
                curve: Curves.easeOut)
            .then((_) {
          Future.delayed(const Duration(milliseconds: 140), () {
            final c2 = _msgKeys[id]?.currentContext;
            if (c2 != null) {
              Scrollable.ensureVisible(c2,
                  duration: const Duration(milliseconds: 200),
                  alignment: 0.5);
            }
          });
        });
      }
    }
    setState(() => _highlightedId = id);
    _highlightTimer?.cancel();
    _highlightTimer = Timer(const Duration(milliseconds: 1600), () {
      if (mounted) setState(() => _highlightedId = null);
    });
  }

  Widget _bezellessMedia(Map<String, dynamic> m) {
    final url = (m['attachment_url'] ?? '').toString();
    final type = (m['attachment_type'] ?? '').toString();
    final name = (m['attachment_name'] ?? 'File').toString();
    final pending = m['_pending'] == true;
    if (url.isEmpty) return const SizedBox.shrink();
    final local = VMediaCache.localPath(url);
    final maxW = MediaQuery.of(context).size.width * 0.68;

    if (type == 'image') {
      return GestureDetector(
        onTap: () {
          Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => Scaffold(
              backgroundColor: Colors.black,
              appBar: AppBar(backgroundColor: Colors.black),
              body: Center(
                child: InteractiveViewer(
                  child: local != null
                      ? Image.file(File(local), fit: BoxFit.contain)
                      : Image.network(url, fit: BoxFit.contain),
                ),
              ),
            ),
          ));
        },
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: Stack(
            children: [
              local != null
                  ? Image.file(
                      File(local),
                      width: maxW,
                      height: maxW * 1.05,
                      fit: BoxFit.cover,
                    )
                  : VMediaImage(
                      url,
                      width: maxW,
                      height: maxW * 1.05,
                      fit: BoxFit.cover,
                      backgroundColor: const Color(0xFF14171B),
                    ),
              Positioned(
                right: 8,
                bottom: 8,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xAA000000),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: _timestampRow(m, light: true),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (type == 'video') {
      return ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: SizedBox(
          width: maxW,
          child: Stack(
            children: [
              local != null
                  ? VLocalVideoPreview(path: local, pending: pending)
                  : VideoPostPlayer(url: url),
              Positioned(
                right: 8,
                bottom: 8,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xAA000000),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: _timestampRow(m, light: true),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        color: const Color(0xFF181B22),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.insert_drive_file_outlined,
              color: Colors.white70, size: 18),
          const SizedBox(width: 8),
          Flexible(
            child: Text(name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, fontSize: 13)),
          ),
        ],
      ),
    );
  }

  Widget _statusReplyBox(String author, bool mine) {
    return Container(
      margin: const EdgeInsets.only(bottom: 5),
      padding: const EdgeInsets.fromLTRB(8, 5, 8, 5),
      decoration: BoxDecoration(
        color: const Color(0xFF101114),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.circle_outlined, size: 13, color: _soft),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              _statusReplyLabel(author, mine),
              style: const TextStyle(
                color: _soft,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _bubbleFor(Map<String, dynamic> m) {
    final mine = m['sender_id'] == _me;
    final deleted = m['deleted_at'] != null;
    final pending = m['_pending'] == true;
    final type = (m['attachment_type'] ?? '').toString();
    final isSticker = !deleted && type == 'sticker';
    final hasMedia = !deleted &&
        (type == 'image' || type == 'video') &&
        (m['attachment_url'] ?? '').toString().isNotEmpty;
    final hasVoice = !deleted && (m['audio_url'] ?? '').toString().isNotEmpty;

    final maxW = MediaQuery.of(context).size.width * 0.74;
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
    final hasBadge = counts.isNotEmpty && !pending;
    final rawBody = (m['body'] ?? '').toString();
    final statusAuthor = !deleted ? _statusReplyAuthor(rawBody) : null;
    final isStatusReply = statusAuthor != null;
    final displayBody =
        isStatusReply ? _stripStatusReply(rawBody) : rawBody;
    final wholeLink =
        !deleted && !isStatusReply ? VLink.parse(vClean(displayBody)) : null;
    final partialLink = !deleted && !isStatusReply && wholeLink == null
        ? VLink.fromText(displayBody)
        : null;

    final isVoiceBody = _isVoiceBody(displayBody);
    final showCaption = displayBody.trim().isNotEmpty &&
        !isVoiceBody &&
        displayBody.trim() != '📷 Photo' &&
        displayBody.trim() != '🖥️ Image' &&
        displayBody.trim() != '🖼️ Image' &&
        displayBody.trim() != '🎥 Video';

    final sharedId =
        (!deleted && !hasVoice && !hasMedia && !isStatusReply)
            ? sharedPostId(displayBody)
            : null;

    final canSwipe = !pending && !deleted;

    Widget rowWrap(Widget inner) {
      final hl = _highlightedId == m['id'].toString();
      return VHold(
        fullWidth: true,
        onHold: () => _options(m),
        onSwipe: canSwipe ? () => setState(() => _replyTo = m) : null,
        child: Padding(
          padding: const EdgeInsets.only(bottom: 26),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            decoration: hl
                ? BoxDecoration(
                    color: const Color(0x26FFFFFF),
                    borderRadius: BorderRadius.circular(20),
                  )
                : null,
            padding: hl ? const EdgeInsets.all(4) : EdgeInsets.zero,
            child: Align(
              alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
              child: inner,
            ),
          ),
        ),
      );
    }

    Widget reactionBadge() {
      return VWhatsAppReactionBadge(
        counts: counts,
        mine: myR,
        onTap: (e) => _toggleReact(m['id'].toString(), e),
      );
    }

    if (isSticker) {
      final url = (m['attachment_url'] ?? '').toString();
      final video = url.contains('.mp4');
      return rowWrap(Stack(
        clipBehavior: Clip.none,
        children: [
          VStickerView(url: url, video: video, size: 132),
          if (hasBadge)
            Positioned(
              right: mine ? 6 : null,
              left: mine ? null : 6,
              bottom: -22,
              child: reactionBadge(),
            ),
          Positioned(
            right: 4,
            bottom: 4,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: const Color(0x99000000),
                borderRadius: BorderRadius.circular(8),
              ),
              child: _timestampRow(m, light: true),
            ),
          ),
        ],
      ));
    }

    if (hasMedia && !showCaption && quoted.isEmpty) {
      return rowWrap(Stack(
        clipBehavior: Clip.none,
        children: [
          _bezellessMedia(m),
          if (hasBadge)
            Positioned(
              right: mine ? 8 : null,
              left: mine ? null : 8,
              bottom: -22,
              child: reactionBadge(),
            ),
        ],
      ));
    }

    if (hasVoice && !showCaption && quoted.isEmpty) {
      return rowWrap(Stack(
        clipBehavior: Clip.none,
        children: [
          VVoicePlayer(
            key: ValueKey('voice_${m['id']}'),
            url: m['audio_url'].toString(),
            ms: (m['audio_ms'] as num?)?.toInt() ?? 0,
            trailing: _timestampRow(m, light: true),
          ),
          if (hasBadge)
            Positioned(
              right: mine ? 6 : null,
              left: mine ? null : 6,
              bottom: -22,
              child: reactionBadge(),
            ),
        ],
      ));
    }

    if (sharedId != null && quoted.isEmpty) {
      return rowWrap(Stack(
        clipBehavior: Clip.none,
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxW),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment:
                  mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: SharedPost(postId: sharedId, color: Colors.white),
                ),
                const SizedBox(height: 3),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: _timestampRow(m, light: false),
                ),
              ],
            ),
          ),
          if (hasBadge)
            Positioned(
              right: mine ? 6 : null,
              left: mine ? null : 6,
              bottom: -22,
              child: reactionBadge(),
            ),
        ],
      ));
    }

    final trimmed = displayBody.trim();
    var emojiOnly = false;
    var emojiCount = 0;
    if (!deleted &&
        trimmed.isNotEmpty &&
        quoted.isEmpty &&
        !isStatusReply &&
        !hasMedia &&
        !hasVoice &&
        wholeLink == null &&
        partialLink == null &&
        sharedId == null) {
      final clusters = trimmed.characters.toList();
      if (clusters.length >= 1 &&
          clusters.length <= 3 &&
          clusters.every(_isEmojiCluster)) {
        emojiOnly = true;
        emojiCount = clusters.length;
      }
    }

    if (emojiOnly) {
      final double fontSize =
          emojiCount == 1 ? 44.0 : (emojiCount == 2 ? 34.0 : 26.0);
      return rowWrap(Stack(
        clipBehavior: Clip.none,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment:
                  mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
              children: [
                Text(
                  displayBody,
                  style: TextStyle(fontSize: fontSize, height: 1.05),
                ),
                const SizedBox(height: 2),
                _timestampRow(m, light: false),
              ],
            ),
          ),
          if (hasBadge)
            Positioned(
              right: mine ? 6 : null,
              left: mine ? null : 6,
              bottom: -22,
              child: reactionBadge(),
            ),
        ],
      ));
    }

    return rowWrap(Container(
      constraints: BoxConstraints(maxWidth: maxW),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(12, 8, 10, 7),
            decoration: deleted
                ? BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: const Color(0xFF2A2A2A)))
                : vBubbleDecoration(
                    mine,
                    customMine: _bubbleColor,
                    customOther: _bubbleColor,
                    opacity: _bubbleOpacity,
                  ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (isStatusReply)
                  _statusReplyBox(statusAuthor, mine),
                if (!deleted && quoted.isNotEmpty)
                  vQuoteBox(
                    name: quoted.first['sender_id'].toString() == _me
                        ? 'You'
                        : widget.name,
                    text: _quoteText(quoted.first),
                    onTap: () {
                      final qid = quoted.first['id']?.toString();
                      if (qid != null) _jumpToMessage(qid);
                    },
                  ),
                if (hasMedia)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: _bezellessMedia(m),
                  ),
                if (sharedId != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: SharedPost(postId: sharedId, color: Colors.white),
                    ),
                  ),
                if (hasVoice)
                  VVoicePlayer(
                    key: ValueKey('voice_${m['id']}'),
                    url: m['audio_url'].toString(),
                    ms: (m['audio_ms'] as num?)?.toInt() ?? 0,
                    trailing: _timestampRow(m, light: true),
                  )
                else if (wholeLink != null)
                  VLinkCard(link: wholeLink)
                else if (sharedId == null)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Flexible(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              deleted
                                  ? 'This message was deleted'
                                  : displayBody,
                              style: TextStyle(
                                color: deleted ? _grey : Colors.white,
                                fontSize: 15,
                                height: 1.3,
                                fontStyle: deleted
                                    ? FontStyle.italic
                                    : FontStyle.normal,
                              ),
                            ),
                            if (partialLink != null) ...[
                              const SizedBox(height: 6),
                              VLinkCard(link: partialLink),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      _timestampRow(m, light: mine && !deleted),
                    ],
                  ),
                if (hasMedia ||
                    hasVoice ||
                    wholeLink != null ||
                    sharedId != null) ...[
                  const SizedBox(height: 3),
                  if (!hasVoice)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [_timestampRow(m, light: mine && !deleted)],
                    ),
                ],
              ],
            ),
          ),
          if (hasBadge)
            Positioned(
              right: mine ? 6 : null,
              left: mine ? null : 6,
              bottom: -22,
              child: reactionBadge(),
            ),
        ],
      ),
    ));
  }

  Widget _pendingBubble(Map<String, dynamic> p) {
    return Align(
      alignment: Alignment.centerRight,
      child: Container(
        constraints: BoxConstraints(
            maxWidth: MediaQuery.of(context).size.width * 0.74),
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 7),
        decoration: vBubbleDecoration(
          true,
          customMine: _bubbleColor,
          customOther: _bubbleColor,
          opacity: _bubbleOpacity,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Flexible(
              child: Text(
                (p['body'] ?? '').toString(),
                style: const TextStyle(color: Colors.white, fontSize: 15),
              ),
            ),
            const SizedBox(width: 6),
            const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.schedule, size: 9, color: Colors.white70),
                SizedBox(width: 2.5),
                Text('Sending...',
                    style: TextStyle(color: Colors.white70, fontSize: 8.8)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _inputBar() {
    final has = _input.text.trim().isNotEmpty;
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
        color: Colors.black,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (_blocked)
            const Padding(
              padding: EdgeInsets.fromLTRB(6, 4, 6, 8),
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
                padding: const EdgeInsets.fromLTRB(6, 4, 4, 6),
                child: Row(
                  children: [
                    Expanded(
                      child: vQuoteBox(
                        name: _replyTo!['sender_id'].toString() == _me
                            ? 'You'
                            : widget.name,
                        text: _quoteText(_replyTo!),
                        onTap: () {
                          final id = _replyTo?['id']?.toString();
                          if (id != null) _jumpToMessage(id);
                        },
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
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  GestureDetector(
                    onTap: _showPlusMenu,
                    child: Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: const Color(0xFF15171D),
                        border: Border.all(
                          color: const Color(0xFF3A4150),
                          width: 1.2,
                        ),
                      ),
                      child: const Icon(Icons.add_rounded,
                          color: Colors.white, size: 24),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(
                        color: const Color(0xFF121215),
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: const Color(0xFF26262B)),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _input,
                              onChanged: _onInputChanged,
                              minLines: 1,
                              maxLines: 5,
                              cursorColor: Colors.white,
                              style: const TextStyle(
                                  color: Colors.white, fontSize: 15.5),
                              decoration: InputDecoration(
                                hintText: _offline
                                    ? 'Offline — message will queue'
                                    : 'Message...',
                                hintStyle: const TextStyle(color: _grey),
                                contentPadding: const EdgeInsets.fromLTRB(
                                    16, 11, 8, 11),
                                border: InputBorder.none,
                              ),
                            ),
                          ),
                          IconButton(
                            onPressed: _pickSticker,
                            icon: const Icon(
                                Icons.sentiment_satisfied_alt_rounded,
                                color: Colors.white70,
                                size: 21),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: has
                        ? (_sending ? null : _send)
                        : () {
                            FocusScope.of(context).unfocus();
                            setState(() => _recording = true);
                          },
                    child: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: has ? Colors.white : const Color(0xFF1A1D28),
                      ),
                      child: _sending
                          ? const Padding(
                              padding: EdgeInsets.all(12),
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: Colors.black),
                            )
                          : Icon(
                              has
                                  ? (_editingId != null
                                      ? Icons.check_rounded
                                      : Icons.arrow_upward_rounded)
                                  : Icons.mic_none_rounded,
                              color: has ? Colors.black : Colors.white70,
                            ),
                    ),
                  ),
                ],
              ),
          ],
        ]),
      ),
    );
  }

  Widget _backgroundLayer() {
    if (_bgImageUrl != null && _bgImageUrl!.isNotEmpty) {
      return Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(color: _bgColor ?? Colors.black),
          Opacity(
            opacity: _bgOpacity.clamp(0.0, 1.0),
            child: Image.network(
              _bgImageUrl!,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => const SizedBox.shrink(),
            ),
          ),
          const ColoredBox(color: Color(0x55000000)),
        ],
      );
    }
    if (_presetIndex >= 0 && _presetIndex < _presets.length) {
      return _PresetBackground(
        preset: _presets[_presetIndex],
        opacity: 1.0,
      );
    }
    final base = _bgColor ?? Colors.black;
    if (base == Colors.black) return const ColoredBox(color: Colors.black);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: const Alignment(-0.4, -0.6),
          radius: 1.5,
          colors: [
            Color.lerp(base, Colors.white, 0.12)!,
            base,
            Colors.black,
          ],
          stops: const [0.0, 0.55, 1.0],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pendingAll = [..._pendingMedia, ..._pendingLocal];
    var visibleMsgs = _msgs;
    if (_searchQuery.trim().isNotEmpty) {
      final q = _searchQuery.toLowerCase();
      visibleMsgs = _msgs
          .where((m) => (m['body'] ?? '').toString().toLowerCase().contains(q))
          .toList();
    }
    final total =
        pendingAll.length + visibleMsgs.length + (_loadingOlder ? 1 : 0);

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(child: _backgroundLayer()),
          Column(children: [
            _header(),
            if (_searching)
              Container(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                child: Row(children: [
                  Expanded(
                    child: TextField(
                      controller: _searchCtrl,
                      onChanged: (v) => setState(() => _searchQuery = v),
                      style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        hintText: 'Search messages',
                        hintStyle: const TextStyle(color: _grey),
                        filled: true,
                        fillColor: const Color(0xFF121215),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide.none,
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 10),
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () {
                      setState(() {
                        _searching = false;
                        _searchQuery = '';
                        _searchCtrl.clear();
                      });
                    },
                    icon: const Icon(Icons.close, color: Colors.white),
                  ),
                ]),
              ),
            Container(height: 1, color: const Color(0xFF161923)),
            if (_offline && (_msgs.isNotEmpty || pendingAll.isNotEmpty))
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
                color: const Color(0xFF101216),
                child: const Row(children: [
                  Icon(Icons.cloud_off_rounded, size: 14, color: _grey),
                  SizedBox(width: 8),
                  Text("You're offline. Showing saved messages.",
                      style: TextStyle(color: _grey, fontSize: 12)),
                ]),
              ),
            Expanded(
              child: _loading
                  ? const SingleChildScrollView(
                      child: Column(
                        children: [
                          VSkeletonRow(),
                          VSkeletonRow(),
                          VSkeletonRow()
                        ],
                      ),
                    )
                  : (visibleMsgs.isEmpty && pendingAll.isEmpty)
                      ? Center(
                          child: Text(
                            _offline
                                ? "You're offline.\nNo saved messages yet."
                                : 'Say hi',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                                color: _grey, fontSize: 16, height: 1.4),
                          ),
                        )
                      : ListView.builder(
                          controller: _scroll,
                          reverse: true,
                          padding: const EdgeInsets.fromLTRB(14, 12, 14, 16),
                          itemCount: total,
                          itemBuilder: (context, i) {
                            if (i < pendingAll.length) {
                              final p = pendingAll[i];
                              final keyId =
                                  (p['id'] ?? p['_local_id'] ?? 'p_$i')
                                      .toString();
                              if (p.containsKey('attachment_url') ||
                                  p.containsKey('audio_url')) {
                                return KeyedSubtree(
                                  key: ValueKey('p_$keyId'),
                                  child: _bubbleFor(p),
                                );
                              }
                              return KeyedSubtree(
                                key: ValueKey('p_$keyId'),
                                child: _pendingBubble(p),
                              );
                            }
                            final mi = i - pendingAll.length;
                            if (mi < visibleMsgs.length) {
                              final m = visibleMsgs[mi];
                              final msgId = m['id'].toString();
                              if (_hidden.contains(msgId)) {
                                return const SizedBox.shrink();
                              }
                              final gKey = _msgKeys.putIfAbsent(
                                  msgId, () => GlobalKey());
                              return KeyedSubtree(
                                key: gKey,
                                child: _bubbleFor(m),
                              );
                            }
                            return const Padding(
                              padding: EdgeInsets.all(12),
                              child: Center(
                                child: SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2, color: Colors.white70),
                                ),
                              ),
                            );
                          },
                        ),
            ),
            _inputBar(),
          ]),
        ],
      ),
    );
  }
}