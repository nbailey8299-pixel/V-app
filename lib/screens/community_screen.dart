// community_screen.dart
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../offline_cache.dart';
import '../v_block.dart';
import '../v_media_fast.dart';
import '../widgets/v_bubble.dart';
import '../widgets/v_emoji_picker.dart';
import '../widgets/v_skeleton.dart';
import '../widgets/v_sticker_picker.dart';
import '../widgets/v_voice.dart';
import 'community_create_post_screen.dart';
import 'community_info_screen.dart';
import 'community_message_replies_screen.dart';
import 'community_widgets.dart' hide VerifiedBadge;
import 'home_widgets.dart' show VAvatar;
import 'profile_screen.dart';
import 'spin_board_screen.dart';
import 'tournament_screen.dart';
import 'verified_badge.dart';
import 'video_post_player.dart';

const _grey = Color(0xFF8A8A8A);
const _soft = Color(0xFFD5DAE3);
const _emojis = ['❤️', '🔥', '😂', '👍', '🎮'];

class CommunityScreen extends StatefulWidget {
  const CommunityScreen({super.key, required this.communityId});
  final String communityId;

  @override
  State<CommunityScreen> createState() => _CommunityScreenState();
}

class _CommunityScreenState extends State<CommunityScreen> {
  final _sb = Supabase.instance.client;
  final _ctrl = TextEditingController();
  final _focus = FocusNode();
  final _scroll = ScrollController();

  StreamSubscription<dynamic>? _msgSub;
  StreamSubscription<dynamic>? _reactSub;
  StreamSubscription<dynamic>? _roomSub;
  StreamSubscription<dynamic>? _roomPlayerSub;

  Map<String, dynamic>? _community;
  String _role = 'member';
  bool _muted = false;
  int _members = 0;
  bool _ready = false;
  bool _announce = false;
  bool _recording = false;
  bool _offline = false;

  List<Map<String, dynamic>> _messages = [];
  List<Map<String, dynamic>> _reactions = [];
  List<Map<String, dynamic>> _optimistic = [];
  List<Map<String, dynamic>> _activeRooms = [];
  final Set<String> _myRoomIds = {};
  Offset? _bubbleOffset;

  final Map<String, Map<String, dynamic>> _profiles = {};
  final Set<String> _admins = {};
  final Set<String> _hidden = {};
  List<String> _favs = [];
  bool _flushing = false;

  final Map<String, int> _starCounts = {};
  final Set<String> _myStars = {};

  final Map<String, GlobalKey> _msgKeys = {};
  String? _highlightedId;

  String get _cid => widget.communityId;
  String get _me => _sb.auth.currentUser?.id ?? '';
  bool get _isAdmin => _role == 'owner' || _role == 'admin';
  bool get _isOwner => _role == 'owner';
  bool get _canReact => _community?['allow_reactions'] != false;

  List<Map<String, dynamic>> get _visibleRooms {
    if (_isAdmin) return _activeRooms;
    return _activeRooms
        .where((r) => _myRoomIds.contains(r['id'].toString()))
        .toList();
  }

  String _k(String prefix) => 'comm_${prefix}_$_cid';

  List<Map<String, dynamic>> _dedupe(List<Map<String, dynamic>> raw) {
    final seen = <String>{};
    final out = <Map<String, dynamic>>[];
    for (final m in raw) {
      final id = (m['id'] ?? '').toString();
      if (id.isEmpty) {
        out.add(m);
        continue;
      }
      if (seen.add(id)) out.add(m);
    }
    return out;
  }

  @override
  void initState() {
    super.initState();
    unawaited(VMediaCache.warm());
    _boot();
  }

  @override
  void dispose() {
    _msgSub?.cancel();
    _reactSub?.cancel();
    _roomSub?.cancel();
    _roomPlayerSub?.cancel();
    _scroll.dispose();
    _ctrl.dispose();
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

  Future<void> _hydrateCache() async {
    final cachedMeta = await OfflineCache.load(_k('meta'));
    final cachedRole = await OfflineCache.load(_k('role'));
    final cachedMembers = await OfflineCache.load(_k('members'));
    final cachedAdmins = await OfflineCache.load(_k('admins'));
    final cachedMsgs = await OfflineCache.loadList(_k('msgs'));
    final cachedReacts = await OfflineCache.loadList(_k('reacts'));
    final cachedProfs = await OfflineCache.load(_k('profiles'));
    final pendingOutbox = await OfflineCache.outbox();

    final pendingMsgs = <Map<String, dynamic>>[
      for (final a in pendingOutbox)
        if (a['type'] == 'community_message' && a['payload'] != null)
          {
            ...Map<String, dynamic>.from(a['payload'] as Map),
            'id': a['_local_id'],
            '_local_id': a['_local_id'],
            '_pending': true,
            'created_at':
                (a['_queued_at'] ?? DateTime.now().toIso8601String())
                    .toString(),
          }
    ];
    final pendingVoices = <Map<String, dynamic>>[
      for (final a in pendingOutbox)
        if (a['type'] == 'community_voice' && a['payload'] != null)
          {
            ...Map<String, dynamic>.from(a['payload'] as Map),
            'id': a['_local_id'],
            '_local_id': a['_local_id'],
            '_pending': true,
            'audio_url': a['local_media_path']?.toString() ?? '',
            'created_at':
                (a['_queued_at'] ?? DateTime.now().toIso8601String())
                    .toString(),
          }
    ];

    if (!mounted) return;
    setState(() {
      if (cachedMeta is Map) {
        _community = Map<String, dynamic>.from(cachedMeta);
      }
      if (cachedRole != null) _role = cachedRole.toString();
      if (cachedMembers is int) {
        _members = cachedMembers;
      } else if (cachedMembers != null) {
        _members = int.tryParse('$cachedMembers') ?? _members;
      }
      if (cachedAdmins is List) {
        _admins
          ..clear()
          ..addAll(cachedAdmins.map((e) => e.toString()));
      }
      if (cachedMsgs.isNotEmpty) _messages = _dedupe(cachedMsgs);
      if (cachedReacts.isNotEmpty) _reactions = cachedReacts;
      if (cachedProfs is Map) {
        for (final e in cachedProfs.entries) {
          if (e.value is Map) {
            _profiles[e.key.toString()] =
                Map<String, dynamic>.from(e.value as Map);
          }
        }
      }
      if (pendingVoices.isNotEmpty || pendingMsgs.isNotEmpty) {
        _optimistic = [...pendingVoices, ...pendingMsgs];
      }
      if (_community != null) _ready = true;
    });
    if (cachedMsgs.isNotEmpty) unawaited(_syncStars(_messages));
  }

  Future<void> _boot() async {
    final prefs = await SharedPreferences.getInstance();
    _hidden.addAll(prefs.getStringList('hidden_community') ?? []);
    _favs = prefs.getStringList('fav_emojis') ?? [];
    await _hydrateCache();

    try {
      try {
        await _sb.rpc('process_pending_community_deletes');
      } catch (_) {}

      final c = await _sb.from('communities').select().eq('id', _cid).single();
      final me = await _sb
          .from('community_members')
          .select('role, status, muted')
          .eq('community_id', _cid)
          .eq('user_id', _me)
          .maybeSingle();

      if (me == null || me['status'] != 'active') {
        if (mounted) {
          _toast('You are not a member of this community.');
          Navigator.of(context).pop();
        }
        return;
      }

      await OfflineCache.save(_k('meta'), c);
      await OfflineCache.save(_k('role'), me['role'].toString());
      await _loadMeta();

      _msgSub = _sb
          .from('community_messages')
          .stream(primaryKey: ['id'])
          .eq('community_id', _cid)
          .order('created_at', ascending: false)
          .listen((rows) {
        final list = _dedupe(List<Map<String, dynamic>>.from(rows));
        list.sort((a, b) =>
            b['created_at'].toString().compareTo(a['created_at'].toString()));
        if (!mounted) return;
        setState(() {
          _messages = list;
          _offline = false;
        });
        OfflineCache.save(_k('msgs'), list);
        _loadProfiles(list.map((e) => e['sender_id'].toString()));
        unawaited(_syncStars(list));
        VMediaCache.prefetch([
          for (final m in list.take(20))
            if ((m['attachment_url'] ?? '').toString().startsWith('http'))
              m['attachment_url'].toString(),
        ]);
        unawaited(_flushOutbox());
      }, onError: (_) {});

      _reactSub = _sb
          .from('community_reactions')
          .stream(primaryKey: ['message_id', 'user_id', 'emoji'])
          .eq('community_id', _cid)
          .listen((rows) {
        final list = List<Map<String, dynamic>>.from(rows);
        if (!mounted) return;
        setState(() => _reactions = list);
        OfflineCache.save(_k('reacts'), list);
      }, onError: (_) {});

      try {
        final nowIso = DateTime.now().toUtc().toIso8601String();
        final roomRows = await _sb
            .from('tournament_rooms')
            .select()
            .eq('community_id', _cid)
            .neq('status', 'closed')
            .gt('expires_at', nowIso)
            .order('created_at', ascending: false);
        if (mounted) {
          setState(() => _activeRooms = [
                for (final r in roomRows) Map<String, dynamic>.from(r as Map)
              ]);
        }
      } catch (_) {}

      try {
        final pr = await _sb
            .from('tournament_room_players')
            .select('room_id')
            .eq('user_id', _me);
        _myRoomIds
          ..clear()
          ..addAll(pr.map((e) => e['room_id'].toString()));
      } catch (_) {}

      _roomPlayerSub?.cancel();
      _roomPlayerSub = _sb
          .from('tournament_room_players')
          .stream(primaryKey: ['room_id', 'user_id'])
          .eq('user_id', _me)
          .listen((rows) {
        if (!mounted) return;
        setState(() {
          _myRoomIds
            ..clear()
            ..addAll(rows.map((e) => e['room_id'].toString()));
        });
      }, onError: (_) {});

      _roomSub?.cancel();
      _roomSub = _sb
          .from('tournament_rooms')
          .stream(primaryKey: ['id'])
          .eq('community_id', _cid)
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
        setState(() => _activeRooms = active);
      }, onError: (_) {});

      if (!mounted) return;
      setState(() {
        _community = Map<String, dynamic>.from(c as Map);
        _role = me['role'].toString();
        _muted = me['muted'] == true;
        _ready = true;
        _offline = false;
      });
      unawaited(_flushOutbox());
    } catch (e) {
      if (!mounted) return;
      if (_community != null) {
        setState(() {
          _ready = true;
          _offline = true;
        });
      } else {
        _toast('Could not open community.');
        Navigator.of(context).pop();
      }
    }
  }

  Future<void> _loadMeta() async {
    try {
      final stats = await _sb.rpc('community_stats', params: {'cid': _cid});
      final admins = await _sb
          .from('community_members')
          .select('user_id')
          .eq('community_id', _cid)
          .eq('status', 'active')
          .or('role.eq.owner,role.eq.admin');
      final count =
          (Map<String, dynamic>.from(stats as Map)['current'] ?? 0) as int;
      final adminIds = [for (final r in admins) r['user_id'].toString()];
      await OfflineCache.save(_k('members'), count);
      await OfflineCache.save(_k('admins'), adminIds);
      if (!mounted) return;
      setState(() {
        _members = count;
        _admins
          ..clear()
          ..addAll(adminIds);
      });
    } catch (_) {}
  }

  Future<void> _reloadCommunity() async {
    try {
      final c = await _sb.from('communities').select().eq('id', _cid).single();
      await OfflineCache.save(_k('meta'), c);
      await _loadMeta();
      if (mounted) {
        setState(() => _community = Map<String, dynamic>.from(c as Map));
      }
    } catch (_) {}
  }

  Future<void> _loadProfiles(Iterable<String> ids) async {
    final missing = ids.where((i) => !_profiles.containsKey(i)).toSet();
    if (missing.isEmpty) return;
    try {
      final rows = await _sb
          .from('profiles')
          .select(
              'id, username, display_name, avatar_url, is_verified, account_type, paid_verified_until')
          .or(missing.map((i) => 'id.eq.$i').join(','));
      if (!mounted) return;
      setState(() {
        for (final r in rows) {
          final m = Map<String, dynamic>.from(r as Map);
          _profiles[m['id'].toString()] = m;
        }
      });
      await OfflineCache.save(_k('profiles'), _profiles);
    } catch (_) {}
  }

  Future<void> _syncStars(List<Map<String, dynamic>> list) async {
    final ids = <String>[];
    for (final m in list) {
      final id = m['id']?.toString() ?? '';
      if (id.isEmpty || m['_pending'] == true) continue;
      if (!_starCounts.containsKey(id)) ids.add(id);
      if (ids.length >= 80) break;
    }
    if (ids.isEmpty) return;
    try {
      final rows = await _sb
          .rpc('community_stars_for_messages', params: {'p_ids': ids});
      if (!mounted) return;
      setState(() {
        for (final r in (rows as List)) {
          final map = Map<String, dynamic>.from(r as Map);
          final id = map['message_id'].toString();
          _starCounts[id] = (map['star_count'] as num?)?.toInt() ?? 0;
          if (map['my_star'] == true) {
            _myStars.add(id);
          } else {
            _myStars.remove(id);
          }
        }
      });
    } catch (_) {}
  }

  Future<void> _toggleStar(String mid) async {
    try {
      final res =
          await _sb.rpc('community_toggle_star', params: {'p_message_id': mid});
      final list = res as List;
      if (list.isEmpty) return;
      final row = Map<String, dynamic>.from(list.first as Map);
      if (!mounted) return;
      setState(() {
        _starCounts[mid] = (row['star_count'] as num?)?.toInt() ?? 0;
        if (row['starred'] == true) {
          _myStars.add(mid);
        } else {
          _myStars.remove(mid);
        }
      });
    } catch (_) {
      _toast('Could not update star.');
    }
  }

  Future<void> _copyMessage(Map<String, dynamic> m) async {
    final text = (m['body'] ?? '').toString().trim();
    if (text.isEmpty) {
      _toast('Nothing to copy');
      return;
    }
    await Clipboard.setData(ClipboardData(text: text));
    _toast('Copied');
  }

  Future<void> _shareMessage(Map<String, dynamic> m) async {
    final text = (m['body'] ?? '').toString().trim();
    final title = (_community?['name'] ?? 'Community').toString();
    final shareText = text.isEmpty ? '$title on V' : '$title on V:\n$text';
    try {
      await Share.share(shareText, subject: title);
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: shareText));
      _toast('Copied message');
    }
  }

  Future<void> _openReplies(Map<String, dynamic> m) async {
    final mid = m['id'].toString();
    final senderId = m['sender_id'].toString();
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => CommunityMessageRepliesScreen(
          communityId: _cid,
          messageId: mid,
          message: m,
          communityName: (_community?['name'] ?? 'Community').toString(),
          senderName: _nameOf(senderId),
          senderAvatar: _profiles[senderId]?['avatar_url']?.toString(),
        ),
      ),
    );
  }

  String _nameOf(String id) {
    final p = _profiles[id];
    return (p?['display_name'] ?? p?['username'] ?? 'V user').toString();
  }

  String _snip(Map<String, dynamic> m) {
    final t = (m['body'] ?? '').toString().replaceAll('\n', ' ');
    return t.length > 80 ? '${t.substring(0, 80)}...' : t;
  }

  String _hm(String iso) {
    final t = DateTime.tryParse(iso)?.toLocal();
    if (t == null) return '';
    return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  }

  Future<void> _clearChat() async {
    final ids = <String>{
      ..._messages.map((m) => m['id'].toString()),
      ..._optimistic.map((m) => m['id'].toString()),
    };
    setState(() {
      _hidden.addAll(ids);
      _messages = [];
      _optimistic = [];
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('hidden_community', _hidden.toList());
    _toast('Chat cleared');
  }

  Future<void> _flushOutbox() async {
    if (_flushing || _offline) return;
    _flushing = true;
    try {
      final actions = await OfflineCache.outbox();
      for (final a in actions) {
        final type = a['type']?.toString();
        if (type != 'community_message' && type != 'community_voice') continue;
        final payloadRaw = a['payload'];
        if (payloadRaw is! Map) continue;
        final payload = <String, dynamic>{};
        for (final e in payloadRaw.entries) {
          if (!e.key.toString().startsWith('_')) {
            payload[e.key.toString()] = e.value;
          }
        }
        final lid = a['_local_id']?.toString() ?? '';
        try {
          if (type == 'community_voice') {
            final path = a['local_media_path']?.toString();
            if (path == null || path.isEmpty || !File(path).existsSync()) {
              await OfflineCache.removeAction(lid);
              if (mounted) {
                setState(() => _optimistic
                    .removeWhere((o) => o['_local_id']?.toString() == lid));
              }
              continue;
            }
            final url = await vUploadVoice(path);
            await VMediaCache.register(url, path);
            await _sb.from('community_messages').insert({
              ...payload,
              'audio_url': url,
            });
          } else {
            await _sb.from('community_messages').insert(payload);
          }
          await OfflineCache.removeAction(lid);
          if (mounted) {
            setState(() => _optimistic
                .removeWhere((o) => o['_local_id']?.toString() == lid));
          }
        } catch (_) {
          break;
        }
      }
    } finally {
      _flushing = false;
    }
  }

  Future<void> _send() async {
    if (!_isAdmin) return;
    final text = _ctrl.text.trim();
    if (text.isEmpty) return;
    final isAnn = _announce || text.contains('@everyone');
    _ctrl.clear();
    setState(() => _announce = false);
    final payload = {
      'community_id': _cid,
      'sender_id': _me,
      'body': text,
      'is_announcement': isAnn,
    };
    try {
      await _sb.from('community_messages').insert(payload);
    } catch (_) {
      final lid = await OfflineCache.queueAction(
        type: 'community_message',
        payload: payload,
      );
      final local = {
        ...payload,
        'id': lid,
        '_local_id': lid,
        '_pending': true,
        'created_at': DateTime.now().toUtc().toIso8601String(),
      };
      if (mounted) setState(() => _optimistic = [local, ..._optimistic]);
      _toast('No connection. Message will send when online.');
    }
  }

  Future<void> _sendVoice(String path, int ms) async {
    if (mounted) setState(() => _recording = false);
    if (!_isAdmin) return;
    final payload = <String, dynamic>{
      'community_id': _cid,
      'sender_id': _me,
      'body': kVoiceText,
      'audio_ms': ms,
      'is_announcement': false,
    };
    final lid = await OfflineCache.queueAction(
      type: 'community_voice',
      payload: payload,
      localMediaPath: path,
    );
    final local = <String, dynamic>{
      ...payload,
      'id': lid,
      '_local_id': lid,
      '_pending': true,
      'audio_url': path,
      'created_at': DateTime.now().toUtc().toIso8601String(),
    };
    if (mounted) setState(() => _optimistic = [local, ..._optimistic]);
    unawaited(_flushOutbox());
  }

  Future<void> _sendSticker() async {
    if (!_isAdmin) return;
    final res = await showStickerPicker(context);
    if (res == null) return;
    try {
      final path =
          'community/$_cid/${DateTime.now().millisecondsSinceEpoch}_${res.name}';
      await _sb.storage.from('chat-media').upload(
            path,
            File(res.localPath),
            fileOptions: FileOptions(contentType: res.mime, upsert: true),
          );
      final url = _sb.storage.from('chat-media').getPublicUrl(path);
      await _sb.from('community_messages').insert({
        'community_id': _cid,
        'sender_id': _me,
        'body': '',
        'attachment_url': url,
        'attachment_type': 'sticker',
        'is_announcement': false,
      });
    } catch (_) {
      _toast('Could not send sticker.');
    }
  }

  Future<void> _toggleReact(String messageId, String emoji) async {
    final existing = _reactions
        .where((r) =>
            r['message_id'].toString() == messageId &&
            r['user_id'].toString() == _me)
        .toList();
    final same = existing.any((r) => r['emoji'] == emoji);
    setState(() {
      _reactions.removeWhere((r) =>
          r['message_id'].toString() == messageId &&
          r['user_id'].toString() == _me);
      if (!same) {
        _reactions.add({
          'message_id': messageId,
          'community_id': _cid,
          'user_id': _me,
          'emoji': emoji,
        });
      }
    });
    try {
      await _sb
          .from('community_reactions')
          .delete()
          .eq('message_id', messageId)
          .eq('user_id', _me);
      if (!same) {
        await _sb.from('community_reactions').insert({
          'message_id': messageId,
          'community_id': _cid,
          'user_id': _me,
          'emoji': emoji,
        });
      }
    } catch (_) {
      _toast('Reactions are turned off.');
    }
  }

  Future<void> _addFav(String id) async {
    final e = await vAskEmoji(context);
    if (e == null) return;
    _favs = [e, ..._favs.where((x) => x != e)].take(4).toList();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('fav_emojis', _favs);
    await _toggleReact(id, e);
  }

  Future<void> _hide(Map<String, dynamic> m) async {
    setState(() => _hidden.add(m['id'].toString()));
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('hidden_community', _hidden.toList());
  }

  bool _canUnsend(Map<String, dynamic> m) {
    final t = DateTime.tryParse(m['created_at'].toString());
    return m['sender_id'].toString() == _me &&
        t != null &&
        DateTime.now().difference(t) < const Duration(minutes: 10);
  }

  Future<void> _pin(Map<String, dynamic> m) async {
    try {
      await _sb.rpc('pin_community_message', params: {
        'mid': m['id'],
        'p_pin': m['is_pinned'] != true,
      });
    } catch (_) {
      _toast('Could not pin.');
    }
  }

  Future<void> _deleteMessage(String id) async {
    final backup = List<Map<String, dynamic>>.from(_messages);
    setState(() {
      if (_highlightedId == id) _highlightedId = null;
      _messages = _messages.where((m) => m['id'].toString() != id).toList();
    });
    try {
      await _sb.from('community_messages').delete().eq('id', id);
    } catch (_) {
      if (mounted) setState(() => _messages = backup);
      _toast('Could not delete.');
    }
  }

  Future<void> _toggleMute() async {
    final next = !_muted;
    try {
      await _sb.rpc('set_community_muted', params: {
        'cid': _cid,
        'p_muted': next,
      });
      if (mounted) setState(() => _muted = next);
      _toast(next ? 'Community muted' : 'Community unmuted');
    } catch (_) {
      _toast('Could not update mute.');
    }
  }

  Future<void> _deleteCommunity() async {
    if (!_isOwner) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        backgroundColor: const Color(0xFF111111),
        title: const Text('Delete community?',
            style: TextStyle(color: Colors.white)),
        content: const Text(
          'If this community has more than 50 members, deletion waits 24 hours so the owner can cancel it.',
          style: TextStyle(color: _grey),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(d).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(d).pop(true),
            child: const Text('Delete', style: TextStyle(color: _soft)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final res =
          await _sb.rpc('request_delete_community', params: {'p_cid': _cid});
      if (!mounted) return;
      if (res == 'scheduled') {
        _toast('Community will delete in 24h (>50 members).');
        _reloadCommunity();
      } else {
        Navigator.of(context).pop();
      }
    } on PostgrestException catch (e) {
      _toast(e.message);
    } catch (_) {
      _toast('Could not delete community.');
    }
  }

  Future<void> _openCreatePost() async {
    await Navigator.of(context).push<bool>(MaterialPageRoute(
      builder: (_) => CommunityCreatePostScreen(
        communityId: _cid,
        communityName: _community?['name']?.toString(),
        communityVerified: _community?['is_verified'] == true,
      ),
    ));
  }

  Future<void> _openInfo() async {
    final left = await Navigator.of(context).push<bool>(MaterialPageRoute(
      builder: (_) => CommunityInfoScreen(communityId: _cid),
    ));
    if (!mounted) return;
    if (left == true) {
      Navigator.of(context).pop();
      return;
    }
    _reloadCommunity();
  }

  Future<void> _openTournament({int tab = 0}) async {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => TournamentScreen(
        ownerType: 'community',
        ownerId: _cid,
        initialTab: tab,
      ),
    ));
  }

  Future<void> _openSpinBoard() async {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => SpinBoardScreen(
        ownerType: 'community',
        ownerId: _cid,
      ),
    ));
  }

  void _actions(Map<String, dynamic> m) {
    if (m['_pending'] == true) {
      _toast('Still sending...');
      return;
    }
    final id = m['id'].toString();
    final sender = m['sender_id'].toString();
    final mine = sender == _me;

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF14171B),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            if (_canReact)
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    for (final e in <String>{..._favs, ..._emojis}.take(5))
                      InkWell(
                        borderRadius: BorderRadius.circular(24),
                        onTap: () {
                          Navigator.pop(ctx);
                          _toggleReact(id, e);
                        },
                        child: Padding(
                          padding: const EdgeInsets.all(6),
                          child: Text(e, style: const TextStyle(fontSize: 26)),
                        ),
                      ),
                    IconButton(
                      icon: const Icon(Icons.add, color: Colors.white),
                      onPressed: () {
                        Navigator.pop(ctx);
                        _addFav(id);
                      },
                    ),
                  ],
                ),
              ),
            if (_isAdmin)
              ListTile(
                leading: Icon(
                  m['is_pinned'] == true
                      ? Icons.push_pin
                      : Icons.push_pin_outlined,
                  color: Colors.white,
                ),
                title: Text(m['is_pinned'] == true ? 'Unpin' : 'Pin message',
                    style: const TextStyle(color: Colors.white)),
                onTap: () {
                  Navigator.pop(ctx);
                  _pin(m);
                },
              ),
            if (_canUnsend(m))
              ListTile(
                leading: const Icon(Icons.delete_outline, color: _soft),
                title: const Text('Delete for everyone',
                    style: TextStyle(color: _soft)),
                onTap: () {
                  Navigator.pop(ctx);
                  _deleteMessage(id);
                },
              ),
            if (!mine)
              ListTile(
                leading: const Icon(Icons.block_outlined, color: Colors.white),
                title: const Text('Block user',
                    style: TextStyle(color: Colors.white)),
                onTap: () async {
                  Navigator.pop(ctx);
                  await vToggleBlock(context, sender);
                },
              ),
            if (!mine)
              ListTile(
                leading: const Icon(Icons.flag_outlined, color: Colors.white),
                title: const Text('Report',
                    style: TextStyle(color: Colors.white)),
                onTap: () {
                  Navigator.pop(ctx);
                  _toast('Reported');
                },
              ),
            ListTile(
              leading: const Icon(Icons.visibility_off_outlined,
                  color: Colors.white),
              title: const Text('Delete for me',
                  style: TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.pop(ctx);
                _hide(m);
              },
            ),
            const SizedBox(height: 6),
          ],
        ),
      ),
    );
  }

  void _scrollToPinned(String id) {
    final key = _msgKeys[id];
    if (key?.currentContext != null) {
      Scrollable.ensureVisible(
        key!.currentContext!,
        duration: const Duration(milliseconds: 300),
        alignment: 0.2,
      );
      setState(() => _highlightedId = id);
      Future.delayed(const Duration(seconds: 2), () {
        if (mounted) setState(() => _highlightedId = null);
      });
    }
  }

  Widget _pinnedBar() {
    final all = [..._optimistic, ..._messages];
    final p = all.firstWhere(
      (x) =>
          x['is_pinned'] == true &&
          x['deleted_at'] == null &&
          x['_pending'] != true &&
          !_hidden.contains(x['id'].toString()),
      orElse: () => <String, dynamic>{},
    );
    if (p.isEmpty) return const SizedBox.shrink();
    final pid = p['id'].toString();
    return GestureDetector(
      onTap: () => _scrollToPinned(pid),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(16, 9, 16, 9),
        decoration: const BoxDecoration(
          color: Color(0xFF0E1417),
          border: Border(bottom: BorderSide(color: Color(0xFF1C2127))),
        ),
        child: Row(children: [
          const Icon(Icons.push_pin, color: _soft, size: 15),
          const SizedBox(width: 9),
          Expanded(
            child: Text(_snip(p),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white70, fontSize: 12.5)),
          ),
        ]),
      ),
    );
  }

  Widget _roleBadge(String sid) {
    final isOwner = _community?['owner_id']?.toString() == sid;
    if (!isOwner && !_admins.contains(sid)) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(left: 5),
      child: Text(
        isOwner ? 'OWNER' : 'ADMIN',
        style: const TextStyle(
          color: _grey,
          fontSize: 8,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.4,
        ),
      ),
    );
  }

  Widget _timePill(Map<String, dynamic> m) {
    final pending = m['_pending'] == true;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: const Color(0xAA000000),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (pending) ...[
            const Icon(Icons.schedule_rounded, color: Colors.white70, size: 10),
            const SizedBox(width: 3),
          ],
          Text(
            _hm(m['created_at'].toString()),
            style: const TextStyle(color: Colors.white, fontSize: 9.5),
          ),
        ],
      ),
    );
  }

  bool _isVoiceBody(String raw) =>
      raw.trim() == kVoiceText ||
      raw.trim() == '🎤 Voice message' ||
      raw.trim() == '🎤';

  Widget _mediaWidget(Map<String, dynamic> m, {bool overlayTime = false}) {
    final url = (m['attachment_url'] ?? '').toString();
    final type = (m['attachment_type'] ?? 'image').toString();
    final pending = m['_pending'] == true;
    final maxW = MediaQuery.of(context).size.width * 0.68;
    final local = VMediaCache.localPath(url);

    if (type == 'video') {
      return ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: SizedBox(
          width: maxW,
          child: Stack(
            children: [
              local != null
                  ? VLocalVideoPreview(path: local, pending: pending)
                  : VideoPostPlayer(url: url),
              if (overlayTime)
                Positioned(right: 8, bottom: 8, child: _timePill(m)),
            ],
          ),
        ),
      );
    }

    return GestureDetector(
      onTap: () {
        if (url.isEmpty) return;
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
        borderRadius: BorderRadius.circular(6),
        child: Stack(
          children: [
            VMediaImage(
              url,
              width: maxW,
              height: maxW * 1.05,
              fit: BoxFit.cover,
              backgroundColor: const Color(0xFF14171B),
            ),
            if (overlayTime)
              Positioned(right: 8, bottom: 8, child: _timePill(m)),
          ],
        ),
      ),
    );
  }

  BoxDecoration _squareBubble(bool mine) => BoxDecoration(
        color: mine ? const Color(0xFF2A2A2A) : const Color(0xFF1E1E1E),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(
          color: mine ? const Color(0xFF3A3A3A) : const Color(0xFF2A2A2A),
          width: 0.9,
        ),
      );

  Widget _messageActions(Map<String, dynamic> m, bool mine) {
    final mid = m['id'].toString();
    final starred = _myStars.contains(mid);
    final count = _starCounts[mid] ?? (m['star_count'] as num?)?.toInt() ?? 0;

    Widget action(IconData icon, VoidCallback onTap,
        {Color? color, String? label}) {
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: color ?? _grey),
              if (label != null && label.isNotEmpty) ...[
                const SizedBox(width: 2),
                Text(
                  label,
                  style: TextStyle(
                      color: color ?? _grey,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600),
                ),
              ],
            ],
          ),
        ),
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment:
          mine ? MainAxisAlignment.end : MainAxisAlignment.start,
      children: [
        action(Icons.share_outlined, () => _shareMessage(m)),
        action(Icons.copy_rounded, () => _copyMessage(m)),
        action(Icons.reply_rounded, () => _openReplies(m)),
        action(
          starred ? Icons.star_rounded : Icons.star_border_rounded,
          () => _toggleStar(mid),
          color: starred ? Colors.white : _grey,
          label: count > 0 ? '$count' : null,
        ),
      ],
    );
  }

  Widget _withActions(Widget bubble, Map<String, dynamic> m, bool mine) {
    final show = m['_pending'] != true && m['deleted_at'] == null;
    return Column(
      crossAxisAlignment:
          mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        bubble,
        if (show) _messageActions(m, mine),
      ],
    );
  }

  Widget _bubble(Map<String, dynamic> m) {
    final sid = m['sender_id'].toString();
    final mine = sid == _me;
    final p = _profiles[sid];
    final badge = verifiedBadgeFor(p, size: 12);
    final maxW = MediaQuery.of(context).size.width * 0.72;
    final pending = m['_pending'] == true;
    final mid = m['id'].toString();

    final rawBody = (m['body'] ?? '').toString().trim();
    final type = (m['attachment_type'] ?? '').toString();
    final isSticker = type == 'sticker';
    final hasImage = (m['attachment_url'] ?? '').toString().isNotEmpty &&
        type == 'image';
    final hasVideo = (m['attachment_url'] ?? '').toString().isNotEmpty &&
        type == 'video';
    final hasMedia = hasImage || hasVideo;
    final hasVoice = (m['audio_url'] ?? '').toString().isNotEmpty;
    final isVoiceBody = _isVoiceBody(rawBody);

    final mediaOnly = hasMedia &&
        (rawBody.isEmpty ||
            rawBody == '📷 Photo' ||
            rawBody == '🎥 Video' ||
            rawBody == '🖼️ Image');
    final showCaption = rawBody.isNotEmpty && !isVoiceBody && !mediaOnly;

    final reacts =
        _reactions.where((r) => r['message_id'].toString() == mid).toList();
    final counts = <String, int>{};
    final myR = <String>{};
    for (final r in reacts) {
      final e = r['emoji'].toString();
      counts[e] = (counts[e] ?? 0) + 1;
      if (r['user_id'].toString() == _me) myR.add(e);
    }
    final hasBadge = counts.isNotEmpty && !pending;
    final highlight = _highlightedId == mid;

    Widget? avatarWidget;
    if (!mine) {
      avatarWidget = GestureDetector(
        onTap: () => Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => ProfileScreen(userId: sid),
        )),
        child: VAvatar(url: p?['avatar_url']?.toString(), size: 28),
      );
    }

    Widget senderLine() => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                _nameOf(sid),
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: _soft,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (badge != null) ...[const SizedBox(width: 4), badge],
            _roleBadge(sid),
          ],
        );

    Widget timestampRow() => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (pending) ...[
              const Icon(Icons.schedule_rounded, color: _grey, size: 10),
              const SizedBox(width: 3),
            ],
            Text(_hm(m['created_at'].toString()),
                style: const TextStyle(color: _grey, fontSize: 9.5)),
          ],
        );

    Widget rowWrap(Widget inner, {bool showActions = true}) {
      final hasActions =
          showActions && m['_pending'] != true && m['deleted_at'] == null;
      return VHold(
        fullWidth: true,
        onHold: () => _actions(m),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 5, 12, 5),
          child: Row(
            mainAxisAlignment:
                mine ? MainAxisAlignment.end : MainAxisAlignment.start,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (!mine) ...[
                Padding(
                  padding: EdgeInsets.only(bottom: hasActions ? 20 : 0),
                  child: avatarWidget!,
                ),
                const SizedBox(width: 7),
              ],
              inner,
            ],
          ),
        ),
      );
    }

    if (isSticker) {
      final url = (m['attachment_url'] ?? '').toString();
      final video = url.contains('.mp4');
      return rowWrap(_withActions(
        Stack(
          clipBehavior: Clip.none,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!mine)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4, left: 2),
                    child: senderLine(),
                  ),
                VStickerView(url: url, video: video, size: 132),
              ],
            ),
            if (hasBadge)
              Positioned(
                right: 6,
                bottom: -9,
                child: VWhatsAppReactionBadge(
                  counts: counts,
                  mine: myR,
                  onTap: (e) => _toggleReact(mid, e),
                ),
              ),
          ],
        ),
        m,
        mine,
      ));
    }

    if (mediaOnly) {
      return rowWrap(_withActions(
        Stack(
          clipBehavior: Clip.none,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!mine)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4, left: 2),
                    child: senderLine(),
                  ),
                _mediaWidget(m, overlayTime: true),
              ],
            ),
            if (hasBadge)
              Positioned(
                right: 6,
                bottom: -9,
                child: VWhatsAppReactionBadge(
                  counts: counts,
                  mine: myR,
                  onTap: (e) => _toggleReact(mid, e),
                ),
              ),
          ],
        ),
        m,
        mine,
      ));
    }

    if (hasVoice && !showCaption) {
      return rowWrap(_withActions(
        Stack(
          clipBehavior: Clip.none,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!mine)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4, left: 2),
                    child: senderLine(),
                  ),
                VVoicePlayer(
                  key: ValueKey('voice_$mid'),
                  url: m['audio_url'].toString(),
                  ms: (m['audio_ms'] as num?)?.toInt() ?? 0,
                  trailing: timestampRow(),
                ),
              ],
            ),
            if (hasBadge)
              Positioned(
                right: 6,
                bottom: -9,
                child: VWhatsAppReactionBadge(
                  counts: counts,
                  mine: myR,
                  onTap: (e) => _toggleReact(mid, e),
                ),
              ),
          ],
        ),
        m,
        mine,
      ));
    }

    return rowWrap(_withActions(
      Container(
        margin: EdgeInsets.only(bottom: hasBadge ? 10 : 0),
        constraints: BoxConstraints(maxWidth: maxW),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 10, 7),
              decoration: _squareBubble(mine).copyWith(
                border: Border.all(
                  color: highlight
                      ? Colors.white
                      : (mine
                          ? const Color(0xFF3A3A3A)
                          : const Color(0xFF2A2A2A)),
                  width: highlight ? 2 : 0.9,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!mine)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 3),
                      child: senderLine(),
                    ),
                  if (hasMedia)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: _mediaWidget(m),
                    ),
                  if (showCaption || !hasMedia)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Flexible(
                          child: Text(
                            rawBody,
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 14.5,
                                height: 1.3),
                          ),
                        ),
                        const SizedBox(width: 8),
                        timestampRow(),
                      ],
                    )
                  else ...[
                    const SizedBox(height: 3),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [timestampRow()],
                    ),
                  ],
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
                  onTap: (e) => _toggleReact(mid, e),
                ),
              ),
          ],
        ),
      ),
      m,
      mine,
    ));
  }

  Future<void> _showAttachMenu() async {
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
    if (picked != null) {
      _toast('$picked is coming soon.');
    }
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

  Widget _composer() {
    if (!_isAdmin) return const SizedBox.shrink();
    final has = _ctrl.text.trim().isNotEmpty;
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
        decoration: const BoxDecoration(
          color: Color(0xFF0B0D10),
          border: Border(top: BorderSide(color: Color(0xFF1C2127))),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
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
                    onTap: _showAttachMenu,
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
                              controller: _ctrl,
                              focusNode: _focus,
                              onChanged: (_) => setState(() {}),
                              minLines: 1,
                              maxLines: 4,
                              cursorColor: Colors.white,
                              style: const TextStyle(
                                  color: Colors.white, fontSize: 15.5),
                              decoration: InputDecoration(
                                hintText: _announce
                                    ? 'Announce to everyone...'
                                    : 'Message the community',
                                hintStyle: const TextStyle(color: _grey),
                                contentPadding: const EdgeInsets.fromLTRB(
                                    16, 11, 8, 11),
                                border: InputBorder.none,
                              ),
                            ),
                          ),
                          IconButton(
                            onPressed: _sendSticker,
                            icon: const Icon(Icons.emoji_emotions_outlined,
                                color: Colors.white70, size: 21),
                          ),
                          IconButton(
                            tooltip: 'Announcement',
                            onPressed: () =>
                                setState(() => _announce = !_announce),
                            icon: Icon(Icons.campaign,
                                color:
                                    _announce ? Colors.white : Colors.white70,
                                size: 21),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: has
                        ? _send
                        : () {
                            FocusScope.of(context).unfocus();
                            setState(() => _recording = true);
                          },
                    child: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: has ? Colors.white : const Color(0xFF1A1D28),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        has
                            ? Icons.arrow_upward_rounded
                            : Icons.mic_none_rounded,
                        color: has ? Colors.black : Colors.white70,
                        size: 21,
                      ),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _floatingRoomSquare(List<Map<String, dynamic>> rooms) {
    final locked = rooms.every((r) => r['status'] == 'locked');
    return Container(
      width: 50,
      height: 50,
      decoration: BoxDecoration(
        color: const Color(0xFF12151C),
        borderRadius: BorderRadius.circular(14),
        boxShadow: const [
          BoxShadow(
              color: Colors.black54, blurRadius: 10, offset: Offset(0, 4)),
        ],
      ),
      child: Stack(
        children: [
          const Center(
            child: Icon(Icons.emoji_events_rounded, color: _soft, size: 22),
          ),
          Positioned(
            top: 8,
            right: 8,
            child: Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: locked ? _soft : Colors.white,
                shape: BoxShape.circle,
              ),
            ),
          ),
          if (rooms.length > 1)
            Positioned(
              right: 5,
              bottom: 5,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                decoration: BoxDecoration(
                  color: _soft,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '${rooms.length}',
                  style: const TextStyle(
                      color: Colors.black,
                      fontSize: 9,
                      fontWeight: FontWeight.w800),
                ),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final combined = [..._optimistic, ..._messages];
    final roots = _dedupe(combined
        .where((m) => !_hidden.contains(m['id'].toString()))
        .toList())
      ..sort((a, b) => '${b['created_at']}'.compareTo('${a['created_at']}'));
    final c = _community;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        elevation: 0,
        scrolledUnderElevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        titleSpacing: 0,
        title: c == null
            ? null
            : GestureDetector(
                onTap: _openInfo,
                behavior: HitTestBehavior.opaque,
                child: Row(children: [
                  CommunityAvatar(url: c['avatar_url']?.toString(), size: 36),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          Flexible(
                            child: Text(c['name'].toString(),
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600)),
                          ),
                          if (c['is_verified'] == true) ...[
                            const SizedBox(width: 5),
                            const VerifiedBadge(size: 15),
                          ],
                        ]),
                        Text(
                          _members == 1 ? '1 member' : '$_members members',
                          style: const TextStyle(color: _grey, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ]),
              ),
        actions: [
          if (_isAdmin)
            IconButton(
              tooltip: 'New post',
              onPressed: _openCreatePost,
              icon: const Icon(Icons.add_circle_outline, color: Colors.white),
            ),
          PopupMenuButton<String>(
            color: const Color(0xFF14171B),
            icon: const Icon(Icons.more_vert, color: Colors.white),
            onSelected: (v) async {
              if (v == 'info') _openInfo();
              if (v == 'mute') _toggleMute();
              if (v == 'clear') _clearChat();
              if (v == 'tournament') _openTournament(tab: 0);
              if (v == 'spin_board') _openSpinBoard();
              if (v == 'leave') {
                await _sb.rpc('leave_community', params: {'cid': _cid});
                if (mounted) Navigator.of(context).pop();
              }
              if (v == 'delete') _deleteCommunity();
            },
            itemBuilder: (_) => [
              const PopupMenuItem(
                value: 'info',
                child: Text('Community info',
                    style: TextStyle(color: Colors.white)),
              ),
              PopupMenuItem(
                value: 'mute',
                child: Text(
                  _muted ? 'Unmute notifications' : 'Mute notifications',
                  style: const TextStyle(color: Colors.white),
                ),
              ),
              const PopupMenuItem(
                value: 'clear',
                child: Text('Clear chat',
                    style: TextStyle(color: Colors.white)),
              ),
              const PopupMenuItem(
                value: 'tournament',
                child:
                    Text('Tournament', style: TextStyle(color: Colors.white)),
              ),
              const PopupMenuItem(
                value: 'spin_board',
                child:
                    Text('Spin Board', style: TextStyle(color: Colors.white)),
              ),
              if (!_isOwner)
                const PopupMenuItem(
                  value: 'leave',
                  child: Text('Exit community',
                      style: TextStyle(color: _soft)),
                ),
              if (_isOwner)
                const PopupMenuItem(
                  value: 'delete',
                  child: Text('Delete community',
                      style: TextStyle(color: _soft)),
                ),
            ],
          ),
        ],
      ),
      body: !_ready
          ? const Column(
              children: [VSkeletonRow(), VSkeletonRow(), VSkeletonRow()],
            )
          : Column(children: [
              _pinnedBar(),
              if (_offline)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(16, 7, 16, 7),
                  color: const Color(0xFF101216),
                  child: const Row(children: [
                    Icon(Icons.cloud_off_rounded, size: 14, color: _grey),
                    SizedBox(width: 8),
                    Text("You're offline. Showing saved messages.",
                        style: TextStyle(color: _grey, fontSize: 12)),
                  ]),
                ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final visible = _visibleRooms;
                    final chat = roots.isEmpty
                        ? const Center(
                            child: Text('No messages yet.',
                                style: TextStyle(color: _grey)),
                          )
                        : ListView.builder(
                            controller: _scroll,
                            reverse: true,
                            padding: const EdgeInsets.only(top: 10, bottom: 56),
                            itemCount: roots.length,
                            itemBuilder: (context, i) {
                              final id = roots[i]['id'].toString();
                              return KeyedSubtree(
                                key: _msgKeys.putIfAbsent(id, () => GlobalKey()),
                                child: _bubble(roots[i]),
                              );
                            },
                          );
                    if (visible.isEmpty) return chat;
                    final maxX =
                        (constraints.maxWidth - 58).clamp(8.0, double.infinity);
                    final maxY =
                        (constraints.maxHeight - 58).clamp(8.0, double.infinity);
                    final defPos = Offset(maxX, maxY);
                    final rawPos = _bubbleOffset ?? defPos;
                    final pos = Offset(
                      rawPos.dx.clamp(8.0, maxX),
                      rawPos.dy.clamp(8.0, maxY),
                    );
                    return Stack(
                      children: [
                        chat,
                        Positioned(
                          left: pos.dx,
                          top: pos.dy,
                          child: GestureDetector(
                            onPanUpdate: (d) {
                              final base = _bubbleOffset ?? defPos;
                              setState(() {
                                _bubbleOffset = Offset(
                                  (base.dx + d.delta.dx).clamp(8.0, maxX),
                                  (base.dy + d.delta.dy).clamp(8.0, maxY),
                                );
                              });
                            },
                            onTap: () => _openTournament(tab: 1),
                            child: _floatingRoomSquare(visible),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
              _composer(),
            ]),
    );
  }
}