import 'dart:async';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../offline_cache.dart';
import '../v_media_fast.dart';
import '../widgets/v_bubble.dart';
import '../widgets/v_emoji_picker.dart';
import '../widgets/v_sticker_picker.dart';
import '../widgets/v_voice.dart';
import 'chat_screen.dart' show ChatAvatar;
import 'group_info_screen.dart';
import 'spin_board_screen.dart';
import 'tournament_screen.dart';
import 'verified_badge.dart';
import 'video_post_player.dart';

const _grey = Color(0xFF8A8A8A);
const _soft = Color(0xFFD5DAE3);
const _line = Color(0xFF1E1E1E);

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
  final _scroll = ScrollController();

  StreamSubscription<List<Map<String, dynamic>>>? _msgSub;
  StreamSubscription<dynamic>? _reactSub;
  StreamSubscription<int>? _cacheSub;

  List<Map<String, dynamic>> _msgs = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _optimistic = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _pendingMedia = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _reactions = [];
  Map<String, dynamic>? _replyTo;
  Map<String, dynamic> _settings = {};
  Map<String, dynamic> _conv = {};
  Map<String, Map<String, dynamic>> _people = {};
  Map<String, dynamic>? _state;
  List<Map<String, dynamic>> _rooms = [];

  late String _title = widget.name;
  bool _sending = false;
  bool _left = false;
  bool _recording = false;
  bool _messagesLoaded = false;
  bool _offline = false;
  bool _flushing = false;
  Timer? _poll;
  bool _muted = false;

  final Map<String, GlobalKey> _msgKeys = {};
  String? _highlightedId;
  Set<String> _hidden = {};
  List<String> _favs = [];

  String get _me => _sb.auth.currentUser?.id ?? '';
  String get _cid => widget.conversationId;
  bool get _isAdmin => _state?['my_role'] == 'admin';
  bool get _canPin => _isAdmin || _settings['members_can_pin'] == true;

  String _k(String prefix) => 'group_${prefix}_$_cid';

  @override
  void initState() {
    super.initState();
    unawaited(VMediaCache.warm());
    _setActive(true);
    _loadLocal();
    _hydrateCache();
    _loadPendingMedia();
    _loadMute();
    _cacheSub = OfflineCache.changes.listen((_) {
      unawaited(_loadPendingMedia());
    });
    _watchMessages();
    _watchReactions();
    _loadState();
    _loadPeople();
    _loadSettings();
    _loadRooms();
    _markRead();
    _poll = Timer.periodic(const Duration(seconds: 6), (_) {
      _loadState();
      _loadRooms();
      _setActive(true);
      unawaited(_flushOutbox());
    });
  }

  Future<void> _loadMute() async {
    try {
      final r = await _sb
          .from('chat_mutes')
          .select('muted')
          .eq('user_id', _me)
          .eq('conversation_id', _cid)
          .maybeSingle();
      if (mounted) setState(() => _muted = r?['muted'] == true);
    } catch (_) {}
  }

  Future<void> _toggleMute() async {
    final next = !_muted;
    try {
      await _sb.rpc('mute_chat', params: {'p_cid': _cid, 'p_muted': next});
      if (mounted) setState(() => _muted = next);
      _toast(next ? 'Group muted' : 'Group unmuted');
    } catch (_) {
      _toast('Could not update mute.');
    }
  }

  @override
  void dispose() {
    _poll?.cancel();
    _setActive(false);
    _msgSub?.cancel();
    _reactSub?.cancel();
    _cacheSub?.cancel();
    _markRead();
    _scroll.dispose();
    _input.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _hydrateCache() async {
    final cachedMsgs = await OfflineCache.loadList(_k('msgs'));
    final cachedReacts = await OfflineCache.loadList(_k('reacts'));
    final cachedState = await OfflineCache.load(_k('state'));
    final cachedSettings = await OfflineCache.load(_k('settings'));
    final cachedPeople = await OfflineCache.load(_k('people'));
    final pending = await OfflineCache.pending();

    final pendingThis = <Map<String, dynamic>>[
      for (final m in pending)
        if (m['conversation_id']?.toString() == _cid)
          {
            ...m,
            'id': (m['_client_id'] ?? m['_local_id']).toString(),
            '_local_id': (m['_client_id'] ?? m['_local_id']).toString(),
            '_pending': true,
            'created_at': (m['created_at'] ??
                    m['_queued_at'] ??
                    DateTime.now().toUtc().toIso8601String())
                .toString(),
          }
    ];

    if (!mounted) return;
    setState(() {
      _msgs = cachedMsgs;
      _reactions = cachedReacts;
      if (cachedState is Map) {
        _state = Map<String, dynamic>.from(cachedState);
        _title = (_state?['name'] ?? _title).toString();
      }
      if (cachedSettings is Map) {
        _settings = Map<String, dynamic>.from(cachedSettings);
      }
      if (cachedPeople is Map) {
        final out = <String, Map<String, dynamic>>{};
        for (final e in cachedPeople.entries) {
          if (e.value is Map) {
            out[e.key.toString()] = Map<String, dynamic>.from(e.value as Map);
          }
        }
        _people = out;
      }
      _optimistic = pendingThis;
      _messagesLoaded = true;
    });
  }

  Future<void> _loadPendingMedia() async {
    final actions = await OfflineCache.outbox();
    final media = <Map<String, dynamic>>[];
    for (final a in actions.reversed) {
      final type = a['type']?.toString();
      final p = a['payload'];
      if (p is! Map) continue;
      if (p['conversation_id']?.toString() != _cid) continue;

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
      } else if (type == 'group_voice') {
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
    if (mounted) setState(() => _pendingMedia = media);
  }

  void _watchMessages() {
    _msgSub = _sb
        .from('messages')
        .stream(primaryKey: ['id'])
        .eq('conversation_id', _cid)
        .order('created_at', ascending: false)
        .limit(100)
        .listen((rows) {
      if (!mounted) return;
      final list = List<Map<String, dynamic>>.from(rows);
      setState(() {
        _msgs = list;
        _messagesLoaded = true;
        _offline = false;
      });
      OfflineCache.save(_k('msgs'), list);
      unawaited(_flushPending());
      unawaited(_flushOutbox());
      unawaited(_loadPendingMedia());
    }, onError: (_) {
      if (mounted) {
        setState(() {
          _offline = true;
          _messagesLoaded = true;
        });
      }
    });
  }

  Future<void> _flushPending() async {
    if (_flushing || _optimistic.isEmpty) return;
    _flushing = true;
    try {
      final list = await OfflineCache.pending();
      for (final m in list) {
        if (m['conversation_id']?.toString() != _cid) continue;
        final payload = <String, dynamic>{};
        m.forEach((k, v) {
          if (!k.toString().startsWith('_')) payload[k.toString()] = v;
        });
        try {
          final res =
              await _sb.from('messages').insert(payload).select().single();
          await OfflineCache.removePending(m['_local_id'].toString());
          final lid = (m['_client_id'] ?? m['_local_id']).toString();
          if (mounted) {
            setState(() {
              _optimistic
                  .removeWhere((o) => o['_local_id']?.toString() == lid);
              final row = Map<String, dynamic>.from(res as Map);
              if (!_msgs.any((x) => x['id'].toString() == row['id'].toString())) {
                _msgs = [row, ..._msgs];
              }
            });
          }
        } catch (_) {
          break;
        }
      }
    } finally {
      _flushing = false;
    }
  }

  Future<void> _flushOutbox() async {
    if (_offline) return;
    try {
      final actions = await OfflineCache.outbox();
      for (final a in actions) {
        if (a['type'] != 'group_voice') continue;
        final payloadRaw = a['payload'];
        if (payloadRaw is! Map) continue;
        if (payloadRaw['conversation_id']?.toString() != _cid) continue;
        final payload = <String, dynamic>{};
        for (final e in payloadRaw.entries) {
          if (!e.key.toString().startsWith('_')) {
            payload[e.key.toString()] = e.value;
          }
        }
        final lid = a['_local_id']?.toString() ?? '';
        try {
          final path = a['local_media_path']?.toString();
          if (path == null || path.isEmpty || !File(path).existsSync()) {
            await OfflineCache.removeAction(lid);
            continue;
          }
          final url = await vUploadVoice(path);
          await VMediaCache.register(url, path);
          await _sb.from('messages').insert({
            ...payload,
            'audio_url': url,
          });
          await OfflineCache.removeAction(lid);
        } catch (_) {
          break;
        }
      }
    } catch (_) {}
    unawaited(VMediaOutbox.flush());
  }

  void _watchReactions() {
    _reactSub = _sb
        .from('message_reactions')
        .stream(primaryKey: ['message_id', 'user_id', 'emoji'])
        .eq('conversation_id', _cid)
        .listen((rows) {
      final list = List<Map<String, dynamic>>.from(rows);
      if (!mounted) return;
      setState(() => _reactions = list);
      OfflineCache.save(_k('reacts'), list);
    }, onError: (_) {});
  }

  Future<void> _setActive(bool active) async {
    try {
      await _sb.rpc('chat_set_active', params: {
        'p_cid': _cid,
        'p_active': active,
      });
    } catch (_) {}
  }

  Future<void> _loadRooms() async {
    try {
      final rows = await _sb
          .from('tournament_rooms')
          .select()
          .eq('group_id', _cid)
          .neq('status', 'closed')
          .gt('expires_at', DateTime.now().toUtc().toIso8601String())
          .order('created_at', ascending: false);
      if (!mounted) return;
      setState(() {
        _rooms = [for (final r in rows) Map<String, dynamic>.from(r as Map)];
      });
    } catch (_) {}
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
      await _sb.rpc('group_mark_read', params: {'p_cid': _cid});
    } catch (_) {}
  }

  Future<void> _loadSettings() async {
    try {
      final r = await _sb.rpc('group_get_settings', params: {'p_cid': _cid});
      final list = r as List;
      if (list.isNotEmpty && mounted) {
        final s = Map<String, dynamic>.from(list.first as Map);
        setState(() => _settings = s);
        await OfflineCache.save(_k('settings'), s);
      }
    } catch (_) {}
  }

  Future<void> _loadState() async {
    try {
      try {
        await _sb.rpc('process_due_removals');
      } catch (_) {}
      final r = await _sb.rpc('group_state', params: {'p_cid': _cid});
      final list = r as List;
      if (list.isEmpty) {
        if (mounted && !_left && !_offline) {
          _left = true;
          _toast('You are no longer in this group.');
          Navigator.of(context).pop();
        }
        return;
      }
      if (!mounted) return;
      final s = Map<String, dynamic>.from(list.first as Map);

      Map<String, dynamic> conv = _conv;
      try {
        final c = await _sb
            .from('conversations')
            .select('description, is_private')
            .eq('id', _cid)
            .maybeSingle();
        if (c != null) conv = Map<String, dynamic>.from(c);
      } catch (_) {}

      await OfflineCache.save(_k('state'), s);
      if (!mounted) return;
      setState(() {
        _state = s;
        _conv = conv;
        _title = (s['name'] ?? _title).toString();
        _offline = false;
      });
    } catch (_) {
      if (mounted) setState(() => _offline = true);
    }
  }

  Future<void> _loadPeople() async {
    try {
      final r = await _sb.rpc('group_members', params: {'p_cid': _cid});
      final list = [
        for (final x in (r as List)) Map<String, dynamic>.from(x as Map),
      ];
      final ids = [
        for (final m in list)
          if (m['user_id'] != null) m['user_id'].toString(),
      ];
      Map<String, Map<String, dynamic>> profMap = {};
      if (ids.isNotEmpty) {
        try {
          final profs = await _sb
              .from('profiles')
              .select(
                  'id, username, display_name, avatar_url, is_verified, account_type, paid_verified_until')
              .inFilter('id', ids);
          profMap = {
            for (final p in profs)
              p['id'].toString(): Map<String, dynamic>.from(p as Map),
          };
        } catch (_) {}
      }
      if (!mounted) return;
      final merged = <String, Map<String, dynamic>>{
        for (final m in list)
          m['user_id'].toString(): {
            ...m,
            ...?profMap[m['user_id'].toString()],
          },
      };
      setState(() => _people = merged);
      await OfflineCache.save(_k('people'), merged);
    } catch (_) {}
  }

  String _nameOf(String id) {
    final p = _people[id];
    return (p?['display_name'] ?? p?['username'] ?? 'Member').toString();
  }

  bool get _canSend {
    final s = _state;
    if (s == null) return true;
    if (s['my_role'] == 'admin') return true;
    if (s['my_muted'] == true) return false;
    if (s['locked'] == true && s['my_can_speak'] != true) return false;
    return true;
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty || _sending || !_canSend) return;
    final reply = _replyTo;
    _input.clear();
    if (mounted) setState(() => _replyTo = null);
    final localId = 'local_${DateTime.now().microsecondsSinceEpoch}';
    final payload = <String, dynamic>{
      'conversation_id': _cid,
      'sender_id': _me,
      'body': text,
      if (reply != null) 'reply_to': reply['id'],
    };
    final optimistic = <String, dynamic>{
      ...payload,
      'id': localId,
      '_local_id': localId,
      '_pending': true,
      'created_at': DateTime.now().toUtc().toIso8601String(),
    };
    setState(() {
      _sending = true;
      _optimistic = [optimistic, ..._optimistic];
    });
    try {
      final res = await _sb.from('messages').insert(payload).select().single();
      if (mounted) {
        setState(() {
          _optimistic
              .removeWhere((o) => o['_local_id']?.toString() == localId);
          final row = Map<String, dynamic>.from(res as Map);
          if (!_msgs.any((m) => m['id'].toString() == row['id'].toString())) {
            _msgs = [row, ..._msgs];
          }
        });
      }
    } on PostgrestException catch (e) {
      if (mounted) {
        setState(() => _optimistic
            .removeWhere((o) => o['_local_id']?.toString() == localId));
      }
      _toast(e.message);
      _loadState();
    } catch (_) {
      await OfflineCache.queueMessage({
        ...payload,
        '_client_id': localId,
      });
      _toast('No connection. Message will send when online.');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _sendVoice(String path, int ms) async {
    if (mounted) setState(() => _recording = false);
    if (!_canSend) return;
    final reply = _replyTo;
    final payload = <String, dynamic>{
      'conversation_id': _cid,
      'sender_id': _me,
      'body': kVoiceText,
      'audio_ms': ms,
      if (reply != null) 'reply_to': reply['id'],
    };
    if (mounted) setState(() => _replyTo = null);
    await OfflineCache.queueAction(
      type: 'group_voice',
      payload: payload,
      localMediaPath: path,
    );
    await _loadPendingMedia();
    unawaited(_flushOutbox());
  }

  Future<void> _sendMediaOptimistic({
    required String localPath,
    required String attachmentType,
    required String body,
    required String attachmentName,
    required String mime,
  }) async {
    if (!_canSend) return;
    final replyId = _replyTo?['id']?.toString();
    final payload = <String, dynamic>{
      'conversation_id': _cid,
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
    await _loadPendingMedia();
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
    setState(() {
      _reactions.removeWhere((r) =>
          r['message_id'].toString() == mid &&
          r['user_id'].toString() == _me);
      if (!same) {
        _reactions.add({
          'message_id': mid,
          'conversation_id': _cid,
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
          'conversation_id': _cid,
          'user_id': _me,
          'emoji': emoji,
        });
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
        builder: (_) => GroupInfoScreen(conversationId: _cid),
      ),
    );
    if (mounted) {
      _loadState();
      _loadPeople();
      _loadSettings();
    }
  }

  Future<void> _leaveGroup({required bool delete}) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        backgroundColor: const Color(0xFF111111),
        title: Text(
          delete ? 'Delete group?' : 'Leave group?',
          style: const TextStyle(color: Colors.white),
        ),
        content: Text(
          delete
              ? 'This deletes the group and all messages for everyone.'
              : 'You will stop receiving messages from this group.',
          style: const TextStyle(color: _grey),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(d).pop(false),
            child: const Text('Cancel', style: TextStyle(color: Colors.white)),
          ),
          TextButton(
            onPressed: () => Navigator.of(d).pop(true),
            child: Text(delete ? 'Delete' : 'Leave',
                style: const TextStyle(color: Colors.white70)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _sb.rpc('leave_group_or_delete', params: {
        'p_cid': _cid,
        'p_delete': delete,
      });
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      _toast('Could not update group.');
    }
  }

  Future<void> _openTournamentScreen({int tab = 0}) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => TournamentScreen(
          ownerType: 'group',
          ownerId: _cid,
          initialTab: tab,
        ),
      ),
    );
    _loadRooms();
  }

  Future<void> _openSpinBoard() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SpinBoardScreen(
          ownerType: 'group',
          ownerId: _cid,
        ),
      ),
    );
  }

  Widget _floatingRoomBubble() {
    if (_rooms.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: Column(
        children: [
          for (final r in _rooms)
            GestureDetector(
              onTap: () => _openTournamentScreen(tab: 1),
              child: Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                decoration: BoxDecoration(
                  color: const Color(0xFF14171B),
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: const Color(0xFF2E3440)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.bolt_rounded, color: _soft, size: 17),
                    const SizedBox(width: 7),
                    Flexible(
                      child: Text(
                        '${r['title'] ?? 'Tournament Room'}  •  up to ${r['max_players'] ?? 6} players  •  tap to enter',
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12.8,
                          fontWeight: FontWeight.w600,
                        ),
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

  void _actions(Map<String, dynamic> m) {
    if (m['deleted_at'] != null) return;
    if (m['_pending'] == true) {
      _toast('Still sending...');
      return;
    }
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
                _hide(id);
              },
            ),
            if (_canUnsend(m))
              ListTile(
                leading: const Icon(Icons.delete_outline, color: _soft),
                title: const Text('Delete for everyone',
                    style: TextStyle(color: _soft)),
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

  String _hm(dynamic iso) {
    final t = DateTime.tryParse('$iso')?.toLocal();
    if (t == null) return '';
    return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  }

  bool _isVoiceBody(String raw) =>
      raw.trim() == kVoiceText ||
      raw.trim() == '🎤 Voice message' ||
      raw.trim() == '🎤';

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
            _hm(m['created_at']),
            style: const TextStyle(color: Colors.white, fontSize: 9.5),
          ),
        ],
      ),
    );
  }

  Widget _mediaWidget(Map<String, dynamic> m, {bool overlayTime = false}) {
    final url = (m['attachment_url'] ?? '').toString();
    final type = (m['attachment_type'] ?? 'image').toString();
    final pending = m['_pending'] == true;
    final maxW = MediaQuery.of(context).size.width * 0.68;
    final local = VMediaCache.localPath(url);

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
        borderRadius: BorderRadius.circular(18),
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

  Widget _bubble(List<Map<String, dynamic>> msgs, int i) {
    final m = msgs[i];
    final sender = m['sender_id'].toString();
    final mine = sender == _me;
    final deleted = m['deleted_at'] != null;
    final pending = m['_pending'] == true;
    final older = i + 1 < msgs.length ? msgs[i + 1] : null;
    final firstOfRun = older == null || older['sender_id'].toString() != sender;
    final p = _people[sender];
    final name = (p?['display_name'] ?? p?['username'] ?? 'Member').toString();
    final badge = verifiedBadgeFor(p, size: 12);
    final maxW = MediaQuery.of(context).size.width * 0.72;
    final rawBody = (m['body'] ?? '').toString();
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
    final hasBadge = counts.isNotEmpty && !pending;
    final type = (m['attachment_type'] ?? '').toString();
    final isSticker = !deleted && type == 'sticker';
    final hasImage = !deleted &&
        (m['attachment_url'] ?? '').toString().isNotEmpty &&
        type == 'image';
    final hasVideo = !deleted &&
        (m['attachment_url'] ?? '').toString().isNotEmpty &&
        type == 'video';
    final hasMedia = hasImage || hasVideo;
    final hasVoice = !deleted && (m['audio_url'] ?? '').toString().isNotEmpty;
    final isVoiceBody = _isVoiceBody(rawBody);
    final mediaOnly = hasMedia &&
        (rawBody.trim().isEmpty ||
            rawBody.trim() == '📷 Photo' ||
            rawBody.trim() == '🎥 Video' ||
            rawBody.trim() == '🖼️ Image') &&
        quoted.isEmpty;

    final highlight = _highlightedId == m['id'].toString();

    Widget timestampRow({bool light = false}) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (pending) ...[
              const Icon(Icons.schedule_rounded, color: _grey, size: 10),
              const SizedBox(width: 3),
            ],
            Text(
              '${m['pinned_at'] != null ? '\u{1F4CC} ' : ''}${_hm(m['created_at'])}',
              style: TextStyle(
                color: light ? Colors.white70 : _grey,
                fontSize: 9.5,
              ),
            ),
          ],
        );

    Widget senderLine() => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                name,
                style: const TextStyle(
                  color: _soft,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (badge != null) ...[const SizedBox(width: 4), badge],
          ],
        );

    if (isSticker) {
      final url = (m['attachment_url'] ?? '').toString();
      final video = url.contains('.mp4');
      return Padding(
        padding: const EdgeInsets.only(top: 6, bottom: 6),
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
              onSwipe: (_canSend && !pending) ? () => _startReply(m) : null,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (!mine && firstOfRun)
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
                      bottom: -10,
                      child: VWhatsAppReactionBadge(
                        counts: counts,
                        mine: myR,
                        onTap: (e) => _toggleReact(m['id'].toString(), e),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    if (mediaOnly) {
      return Padding(
        padding: const EdgeInsets.only(top: 6, bottom: 4),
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
              onSwipe: (_canSend && !pending) ? () => _startReply(m) : null,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (!mine && firstOfRun)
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
                      bottom: -10,
                      child: VWhatsAppReactionBadge(
                        counts: counts,
                        mine: myR,
                        onTap: (e) => _toggleReact(m['id'].toString(), e),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    if (hasVoice && quoted.isEmpty) {
      return Padding(
        padding: EdgeInsets.only(top: firstOfRun ? 6 : 2, bottom: 6),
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
              onSwipe: (_canSend && !pending) ? () => _startReply(m) : null,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (!mine && firstOfRun)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4, left: 2),
                          child: senderLine(),
                        ),
                      VVoicePlayer(
                        key: ValueKey('voice_${m['id']}'),
                        url: m['audio_url'].toString(),
                        ms: (m['audio_ms'] as num?)?.toInt() ?? 0,
                        trailing: timestampRow(light: true),
                      ),
                    ],
                  ),
                  if (hasBadge)
                    Positioned(
                      right: 6,
                      bottom: -10,
                      child: VWhatsAppReactionBadge(
                        counts: counts,
                        mine: myR,
                        onTap: (e) => _toggleReact(m['id'].toString(), e),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    final showCaption = rawBody.trim().isNotEmpty &&
        !isVoiceBody &&
        rawBody.trim() != '📷 Photo' &&
        rawBody.trim() != '🎥 Video' &&
        rawBody.trim() != '🖼️ Image';

    return Padding(
      padding: EdgeInsets.only(top: firstOfRun ? 6 : 2, bottom: 4),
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
            onSwipe: (_canSend && !deleted && !pending)
                ? () => _startReply(m)
                : null,
            child: Container(
              margin: EdgeInsets.only(bottom: hasBadge ? 10 : 0),
              constraints: BoxConstraints(maxWidth: maxW),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    padding: const EdgeInsets.fromLTRB(12, 8, 10, 7),
                    decoration: deleted
                        ? BoxDecoration(
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                                color: const Color(0xFF2A2A2A)))
                        : vBubbleDecoration(mine).copyWith(
                            border: Border.all(
                              color: highlight
                                  ? Colors.white
                                  : (mine
                                      ? const Color(0xFF323642)
                                      : const Color(0xFF23262E)),
                              width: highlight ? 2 : 0.9,
                            ),
                          ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (!mine && firstOfRun)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 3),
                            child: senderLine(),
                          ),
                        if (quoted.isNotEmpty && !deleted && !pending)
                          vQuoteBox(
                            name: quoted.first['sender_id'].toString() == _me
                                ? 'You'
                                : _nameOf(
                                    quoted.first['sender_id'].toString()),
                            text: (quoted.first['body'] ?? '').toString(),
                          ),
                        if (hasMedia)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: _mediaWidget(m),
                          ),
                        if (hasVoice)
                          VVoicePlayer(
                            key: ValueKey('voice_${m['id']}'),
                            url: m['audio_url'].toString(),
                            ms: (m['audio_ms'] as num?)?.toInt() ?? 0,
                            trailing: timestampRow(light: true),
                          ),
                        if (deleted || showCaption)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Flexible(
                                child: Text(
                                  deleted ? 'Message deleted' : rawBody,
                                  style: TextStyle(
                                    color: deleted ? _grey : Colors.white,
                                    fontSize: 14.5,
                                    height: 1.3,
                                    fontStyle: deleted
                                        ? FontStyle.italic
                                        : FontStyle.normal,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              timestampRow(light: mine && !deleted),
                            ],
                          )
                        else if (!hasVoice) ...[
                          const SizedBox(height: 3),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [timestampRow(light: mine && !deleted)],
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (hasBadge)
                    Positioned(
                      right: 5,
                      bottom: -10,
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
        ],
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

  Widget _pinnedBar(List<Map<String, dynamic>> msgs) {
    final p = msgs.firstWhere(
      (x) =>
          x['pinned_at'] != null &&
          x['deleted_at'] == null &&
          x['_pending'] != true,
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
          color: Color(0xFF0F1014),
          border: Border(bottom: BorderSide(color: _line)),
        ),
        child: Row(children: [
          const Icon(Icons.push_pin, color: _soft, size: 15),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              (p['body'] ?? '').toString().replaceAll('\n', ' '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white70, fontSize: 12.5),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _messages() {
    if (!_messagesLoaded &&
        _msgs.isEmpty &&
        _optimistic.isEmpty &&
        _pendingMedia.isEmpty) {
      return const Center(
        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
      );
    }
    final combined = <Map<String, dynamic>>[
      ..._optimistic,
      ..._pendingMedia,
      ..._msgs,
    ];
    final msgs = combined
        .where((x) => !_hidden.contains(x['id'].toString()))
        .toList()
      ..sort(
        (a, b) => '${b['created_at']}'.compareTo('${a['created_at']}'),
      );
    if (msgs.isEmpty) {
      return const Center(
        child: Text('No messages yet. Say hi.',
            style: TextStyle(color: _grey)),
      );
    }
    return Column(
      children: [
        _pinnedBar(msgs),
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
          child: ListView.builder(
            controller: _scroll,
            reverse: true,
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
            itemCount: msgs.length,
            itemBuilder: (context, i) {
              final id = msgs[i]['id'].toString();
              return KeyedSubtree(
                key: _msgKeys.putIfAbsent(id, () => GlobalKey()),
                child: _bubble(msgs, i),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _replyBar() {
    final r = _replyTo;
    if (r == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 6, 0),
      child: Row(
        children: [
          Expanded(
            child: vQuoteBox(
              name: r['sender_id'].toString() == _me
                  ? 'You'
                  : _nameOf(r['sender_id'].toString()),
              text: (r['body'] ?? '').toString(),
            ),
          ),
          IconButton(
            onPressed: () => setState(() => _replyTo = null),
            icon: const Icon(Icons.close, color: _grey, size: 18),
          ),
        ],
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

  Widget _composer() {
    if (!_canSend) return const SizedBox.shrink();
    return Container(
      decoration: const BoxDecoration(
        color: Color(0xFF0F1014),
        border: Border(top: BorderSide(color: _line)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _replyBar(),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
              child: _recording
                  ? VRecordBar(
                      onCancel: () => setState(() => _recording = false),
                      onSend: _sendVoice,
                    )
                  : Row(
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
                              border: Border.all(
                                  color: const Color(0xFF26262B)),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: _input,
                                    focusNode: _focus,
                                    onChanged: (_) => setState(() {}),
                                    minLines: 1,
                                    maxLines: 4,
                                    cursorColor: Colors.white,
                                    style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 15.5),
                                    decoration: const InputDecoration(
                                      hintText: 'Message...',
                                      hintStyle: TextStyle(color: _grey),
                                      contentPadding: EdgeInsets.fromLTRB(
                                          16, 11, 8, 11),
                                      border: InputBorder.none,
                                    ),
                                  ),
                                ),
                                IconButton(
                                  onPressed: () {
                                    FocusScope.of(context).unfocus();
                                    setState(() => _recording = true);
                                  },
                                  icon: const Icon(
                                      Icons.mic_none_rounded,
                                      color: Colors.white70,
                                      size: 22),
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
                          onTap: _send,
                          child: Container(
                            width: 44,
                            height: 44,
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              color: Colors.white,
                            ),
                            child: const Icon(
                                Icons.arrow_upward_rounded,
                                color: Colors.black,
                                size: 21),
                          ),
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  String _headerSubtitle() {
    final desc = (_settings['bio'] ??
            _conv['description'] ??
            _state?['bio'] ??
            _state?['description'] ??
            '')
        .toString()
        .trim();
    final count = int.tryParse('${_state?['member_count']}') ??
        (_people.isEmpty ? null : _people.length);
    final parts = <String>[];
    if (desc.isNotEmpty) parts.add(desc);
    if (count != null && count > 0) {
      parts.add('$count ${count == 1 ? 'member' : 'members'}');
    }
    return parts.join(' • ');
  }

  Widget _titleAvatar() {
    final url = _state?['avatar_url']?.toString();
    const fallback = Icon(Icons.groups_rounded, color: _grey, size: 19);
    return ClipOval(
      child: (url != null && url.isNotEmpty)
          ? VMediaImage(
              url,
              width: 34,
              height: 34,
              fit: BoxFit.cover,
              backgroundColor: const Color(0xFF1C1C1C),
              errorIcon: Icons.groups_rounded,
            )
          : Container(
              width: 34,
              height: 34,
              color: const Color(0xFF1C1C1C),
              child: fallback,
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final subtitle = _headerSubtitle();

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        elevation: 0,
        scrolledUnderElevation: 0,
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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (subtitle.isNotEmpty)
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: _grey,
                          fontSize: 11.5,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        actions: [
          IconButton(
            onPressed: _openInfo,
            icon: const Icon(Icons.info_outline_rounded, size: 22),
          ),
          PopupMenuButton<String>(
            color: const Color(0xFF14151A),
            icon: const Icon(Icons.more_vert, color: Colors.white),
            onSelected: (v) async {
              if (v == 'mute') _toggleMute();
              if (v == 'info') _openInfo();
              if (v == 'clear') {
                try {
                  await _sb.rpc('delete_chat_for_me', params: {'p_cid': _cid});
                  setState(() {
                    _msgs = [];
                    _optimistic = [];
                    _pendingMedia = [];
                  });
                  _toast('Chat cleared');
                } catch (_) {
                  _toast('Could not clear.');
                }
              }
              if (v == 'tournament') _openTournamentScreen(tab: 0);
              if (v == 'spin_board') _openSpinBoard();
              if (v == 'leave') _leaveGroup(delete: false);
              if (v == 'delete') _leaveGroup(delete: true);
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'mute',
                child: Text(
                  _muted ? 'Unmute notifications' : 'Mute notifications',
                  style: const TextStyle(color: Colors.white),
                ),
              ),
              const PopupMenuItem(
                value: 'info',
                child: Text('Group info',
                    style: TextStyle(color: Colors.white)),
              ),
              const PopupMenuItem(
                value: 'clear',
                child:
                    Text('Clear chat', style: TextStyle(color: Colors.white)),
              ),
              if (_isAdmin)
                const PopupMenuItem(
                  value: 'tournament',
                  child: Text('Tournament',
                      style: TextStyle(color: Colors.white)),
                ),
              const PopupMenuItem(
                value: 'spin_board',
                child:
                    Text('Spin Board', style: TextStyle(color: Colors.white)),
              ),
              const PopupMenuItem(
                value: 'leave',
                child:
                    Text('Leave group', style: TextStyle(color: Colors.white)),
              ),
              if (_isAdmin)
                const PopupMenuItem(
                  value: 'delete',
                  child: Text('Delete group',
                      style: TextStyle(color: Colors.white70)),
                ),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(child: _messages()),
          _floatingRoomBubble(),
          _composer(),
        ],
      ),
    );
  }
}