import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../widgets/v_bubble.dart';
import '../widgets/v_voice.dart';
import 'community_info_screen.dart';
import 'community_widgets.dart' hide VerifiedBadge;
import 'home_widgets.dart' show VAvatar;
import 'verified_badge.dart';

const _grey = Color(0xFF8A8A8A);
const _ownerGold = Color(0xFFE0A24A);
const _adminBlue = Color(0xFF4F8FE8);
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
  StreamSubscription<dynamic>? _msgSub;
  StreamSubscription<dynamic>? _reactSub;

  Map<String, dynamic>? _community;
  String _role = 'member';
  int _members = 0;
  bool _ready = false;
  bool _announce = false;
  bool _recording = false;

  List<Map<String, dynamic>> _messages = [];
  List<Map<String, dynamic>> _reactions = [];
  final Map<String, Map<String, dynamic>> _profiles = {};
  final Set<String> _admins = {};

  final Set<String> _hidden = {};
  final Set<String> _open = {};
  List<String> _favs = [];

  String get _me => _sb.auth.currentUser?.id ?? '';
  bool get _isAdmin => _role == 'owner' || _role == 'admin';
  bool get _isOwner => _role == 'owner';
  bool get _canReact => _community?['allow_reactions'] != false;

  @override
  void initState() {
    super.initState();
    _boot();
  }

  @override
  void dispose() {
    _msgSub?.cancel();
    _reactSub?.cancel();
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _toast(String msg) {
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
      await _sb.rpc('process_pending_community_deletes');
      final c = await _sb
          .from('communities')
          .select()
          .eq('id', widget.communityId)
          .single();
      final me = await _sb
          .from('community_members')
          .select('role, status')
          .eq('community_id', widget.communityId)
          .eq('user_id', _me)
          .maybeSingle();

      if (me == null || me['status'] != 'active') {
        if (mounted) {
          _toast('You are not a member of this community.');
          Navigator.of(context).pop();
        }
        return;
      }

      final prefs = await SharedPreferences.getInstance();
      _hidden.addAll(prefs.getStringList('hidden_community') ?? []);
      _favs = prefs.getStringList('fav_emojis') ?? [];
      await _loadMeta();

      _msgSub = _sb
          .from('community_messages')
          .stream(primaryKey: ['id'])
          .eq('community_id', widget.communityId)
          .order('created_at', ascending: false)
          .listen((rows) {
        final list = List<Map<String, dynamic>>.from(rows);
        list.sort((a, b) =>
            b['created_at'].toString().compareTo(a['created_at'].toString()));
        if (!mounted) return;
        setState(() => _messages = list);
        _loadProfiles(list.map((e) => e['sender_id'].toString()));
      }, onError: (_) {});

      _reactSub = _sb
          .from('community_reactions')
          .stream(primaryKey: ['message_id', 'user_id', 'emoji'])
          .eq('community_id', widget.communityId)
          .listen((rows) {
        if (!mounted) return;
        setState(() => _reactions = List<Map<String, dynamic>>.from(rows));
      }, onError: (_) {});

      if (!mounted) return;
      setState(() {
        _community = Map<String, dynamic>.from(c as Map);
        _role = me['role'].toString();
        _ready = true;
      });
    } catch (e) {
      if (mounted) {
        _toast('Could not open community.');
        Navigator.of(context).pop();
      }
    }
  }

  Future<void> _loadMeta() async {
    try {
      final stats = await _sb
          .rpc('community_stats', params: {'cid': widget.communityId});
      final admins = await _sb
          .from('community_members')
          .select('user_id')
          .eq('community_id', widget.communityId)
          .eq('status', 'active')
          .or('role.eq.owner,role.eq.admin');
      if (!mounted) return;
      setState(() {
        _members =
            (Map<String, dynamic>.from(stats as Map)['current'] ?? 0) as int;
        _admins
          ..clear()
          ..addAll([for (final r in admins) r['user_id'].toString()]);
      });
    } catch (_) {}
  }

  Future<void> _reloadCommunity() async {
    try {
      final c = await _sb
          .from('communities')
          .select()
          .eq('id', widget.communityId)
          .single();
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
    } catch (_) {}
  }

  String _nameOf(String id) {
    final p = _profiles[id];
    return (p?['display_name'] ?? p?['username'] ?? 'V user').toString();
  }

  String _snip(Map<String, dynamic> m) {
    final t = m['body'].toString().replaceAll('\n', ' ');
    return t.length > 80 ? '${t.substring(0, 80)}...' : t;
  }

  String _hm(String iso) {
    final t = DateTime.tryParse(iso)?.toLocal();
    if (t == null) return '';
    return '${t.hour.toString().padLeft(2, '0')}:'
        '${t.minute.toString().padLeft(2, '0')}';
  }

  Future<void> _send() async {
    if (!_isAdmin) return;
    final text = _ctrl.text.trim();
    if (text.isEmpty) return;
    final isAnn = _announce || text.contains('@everyone');

    _ctrl.clear();
    setState(() => _announce = false);
    try {
      await _sb.from('community_messages').insert({
        'community_id': widget.communityId,
        'sender_id': _me,
        'body': text,
        'is_announcement': isAnn,
      });
    } catch (_) {
      _toast('Could not send.');
    }
  }

  Future<void> _sendVoice(String path, int ms) async {
    if (!_isAdmin) {
      if (mounted) setState(() => _recording = false);
      return;
    }
    try {
      final url = await vUploadVoice(path);
      await _sb.from('community_messages').insert({
        'community_id': widget.communityId,
        'sender_id': _me,
        'body': kVoiceText,
        'audio_url': url,
        'audio_ms': ms,
        'is_announcement': false,
      });
    } catch (_) {
      _toast('Could not send the voice message.');
    } finally {
      if (mounted) setState(() => _recording = false);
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
          'community_id': widget.communityId,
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
          'community_id': widget.communityId,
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

  Map<String, dynamic> _rootOf(Map<String, dynamic> m) {
    var cur = m;
    final seen = <dynamic>{};
    while (cur['reply_to'] != null && seen.add(cur['id'])) {
      final p = _messages.where((x) => x['id'] == cur['reply_to']);
      if (p.isEmpty) break;
      cur = p.first;
    }
    return cur;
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
            child: const Text('Delete',
                style: TextStyle(color: Color(0xFFFF5A67))),
          ),
        ],
      ),
    );
    if (ok != true) return;

    try {
      final res = await _sb
          .rpc('request_delete_community', params: {'p_cid': widget.communityId});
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

  Future<void> _openInfo() async {
    final left = await Navigator.of(context).push<bool>(MaterialPageRoute(
      builder: (_) => CommunityInfoScreen(communityId: widget.communityId),
    ));
    if (!mounted) return;
    if (left == true) {
      Navigator.of(context).pop();
      return;
    }
    _reloadCommunity();
  }

  void _actions(Map<String, dynamic> m) {
    final id = m['id'].toString();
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
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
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
                leading:
                    const Icon(Icons.delete_outline, color: Color(0xFFF43F5E)),
                title: const Text('Delete for everyone',
                    style: TextStyle(color: Color(0xFFF43F5E))),
                onTap: () {
                  Navigator.pop(ctx);
                  _sb.from('community_messages').delete().eq('id', id);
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

  Widget _pinnedBar() {
    final p = _messages.firstWhere(
      (x) => x['is_pinned'] == true,
      orElse: () => <String, dynamic>{},
    );
    if (p.isEmpty) return const SizedBox.shrink();
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 9, 16, 9),
      decoration: const BoxDecoration(
        color: Color(0xFF0E1417),
        border: Border(bottom: BorderSide(color: Color(0xFF1C2127))),
      ),
      child: Row(children: [
        const Icon(Icons.push_pin, color: kCommAccent, size: 15),
        const SizedBox(width: 9),
        Expanded(
          child: Text(_snip(p),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white70, fontSize: 12.5)),
        ),
      ]),
    );
  }

  Widget _roleBadge(String sid) {
    final isOwner = _community?['owner_id']?.toString() == sid;
    if (!isOwner && !_admins.contains(sid)) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(left: 6),
      child: Text(
        isOwner ? 'Owner' : 'Admin',
        style: TextStyle(
          color: isOwner ? _ownerGold : _adminBlue,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Widget _bubble(Map<String, dynamic> m) {
    final sid = m['sender_id'].toString();
    final mine = sid == _me;
    final p = _profiles[sid];
    final badge = verifiedBadgeFor(p, size: 12);
    final maxW = MediaQuery.of(context).size.width * 0.74;

    final quoted = _messages.where((x) => x['id'] == m['reply_to']);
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
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
      child: Row(
        mainAxisAlignment: mine ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!mine) ...[
            VAvatar(url: p?['avatar_url']?.toString(), size: 30),
            const SizedBox(width: 8),
          ],
          VHold(
            onHold: () => _actions(m),
            child: Container(
              margin: EdgeInsets.only(bottom: hasBadge ? 10 : 0),
              constraints: BoxConstraints(maxWidth: maxW),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    padding: const EdgeInsets.fromLTRB(12, 9, 12, 8),
                    decoration: vBubbleDecoration(mine),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (!mine)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 3),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(
                                  child: Text(
                                    _nameOf(sid),
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: kCommAccent,
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                if (badge != null) ...[
                                  const SizedBox(width: 4),
                                  badge,
                                ],
                                _roleBadge(sid),
                              ],
                            ),
                          ),
                        if (m['reply_to'] != null && quoted.isNotEmpty)
                          vQuoteBox(
                            name: _nameOf(
                                quoted.first['sender_id'].toString()),
                            text: (quoted.first['body'] ?? '').toString(),
                            accent: kCommAccent,
                          ),
                        if ((m['audio_url'] ?? '').toString().isNotEmpty)
                          VVoicePlayer(
                              url: m['audio_url'].toString(),
                              ms: (m['audio_ms'] as num?)?.toInt() ?? 0)
                        else
                          Text(
                            (m['body'] ?? '').toString(),
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 14.5,
                                height: 1.3),
                          ),
                        const SizedBox(height: 2),
                        Align(
                          alignment: Alignment.centerRight,
                          child: Text(_hm(m['created_at'].toString()),
                              style: const TextStyle(
                                  color: _grey, fontSize: 9.5)),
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

  Widget _thread(Map<String, dynamic> root) {
    final id = root['id'].toString();
    final replies = _messages.reversed
        .where((x) =>
            x['id'] != root['id'] &&
            !_hidden.contains(x['id'].toString()) &&
            _rootOf(x)['id'] == root['id'])
        .toList();
    final open = _open.contains(id);
    return Column(
      key: ValueKey(id),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _bubble(root),
        if (replies.isNotEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.only(left: 48),
              child: TextButton(
                onPressed: () =>
                    setState(() => open ? _open.remove(id) : _open.add(id)),
                child: Text(
                  open
                      ? 'Hide replies'
                      : '${replies.length} ${replies.length == 1 ? 'reply' : 'replies'}',
                  style: const TextStyle(color: kCommAccent, fontSize: 12.5),
                ),
              ),
            ),
          ),
        if (open)
          for (final r in replies)
            Padding(
              padding: const EdgeInsets.only(left: 26),
              child: _bubble(r),
            ),
      ],
    );
  }

  Widget _composer() {
    if (!_isAdmin) {
      return SafeArea(
        top: false,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
          decoration: const BoxDecoration(
            color: Color(0xFF0B0D10),
            border: Border(top: BorderSide(color: Color(0xFF1C2127))),
          ),
          child: const Row(children: [
            Icon(Icons.lock_outline, color: _grey, size: 16),
            SizedBox(width: 9),
            Expanded(
              child: Text(
                'Only admins can talk in this community.',
                style: TextStyle(color: _grey, fontSize: 13),
              ),
            ),
          ]),
        ),
      );
    }

    return SafeArea(
      top: false,
      child: Container(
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
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 10, 12, 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    IconButton(
                      onPressed: () => vShowAttachMenu(
                        context,
                        (what) => _toast('$what is coming soon.'),
                      ),
                      icon: const Icon(Icons.add,
                          color: Colors.white, size: 27),
                    ),
                    Expanded(
                      child: TextField(
                        controller: _ctrl,
                        focusNode: _focus,
                        onChanged: (_) => setState(() {}),
                        minLines: 1,
                        maxLines: 4,
                        style: const TextStyle(
                            color: Colors.white, fontSize: 15.5),
                        decoration: InputDecoration(
                          filled: true,
                          fillColor: const Color(0xFF16191E),
                          hintText: _announce
                              ? 'Announce to everyone...'
                              : 'Message the community',
                          hintStyle: const TextStyle(color: _grey),
                          suffixIcon: _ctrl.text.trim().isNotEmpty
                              ? null
                              : IconButton(
                                  onPressed: () =>
                                      setState(() => _recording = true),
                                  icon: const Icon(Icons.mic_none_rounded,
                                      color: Colors.white70, size: 22),
                                ),
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 11),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(24),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Announcement',
                      onPressed: () => setState(() => _announce = !_announce),
                      icon: Icon(Icons.campaign,
                          color: _announce ? kCommAccent : _grey),
                    ),
                    GestureDetector(
                      onTap: _send,
                      child: Container(
                        width: 42,
                        height: 42,
                        decoration: const BoxDecoration(
                          color: kCommAccent,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.arrow_upward,
                            color: Colors.black, size: 21),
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

  @override
  Widget build(BuildContext context) {
    final roots = _messages
        .where((m) =>
            _rootOf(m)['id'] == m['id'] &&
            !_hidden.contains(m['id'].toString()))
        .toList();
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
                          style:
                              const TextStyle(color: _grey, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ]),
              ),
        actions: [
          PopupMenuButton<String>(
            color: const Color(0xFF14171B),
            icon: const Icon(Icons.more_vert, color: Colors.white),
            onSelected: (v) async {
              if (v == 'info') _openInfo();
              if (v == 'leave') {
                await _sb.rpc('leave_community',
                    params: {'cid': widget.communityId});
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
              if (!_isOwner)
                const PopupMenuItem(
                  value: 'leave',
                  child: Text('Exit community',
                      style: TextStyle(color: Color(0xFFFF5A67))),
                ),
              if (_isOwner)
                const PopupMenuItem(
                  value: 'delete',
                  child: Text('Delete community',
                      style: TextStyle(color: Color(0xFFFF5A67))),
                ),
            ],
          ),
        ],
      ),
      body: !_ready
          ? const Center(
              child: CircularProgressIndicator(
                  strokeWidth: 2, color: Colors.white),
            )
          : Column(children: [
              _pinnedBar(),
              Expanded(
                child: _messages.isEmpty
                    ? Center(
                        child: Text(
                          _isAdmin
                              ? 'Post the first announcement.'
                              : 'No messages yet.',
                          style: const TextStyle(color: _grey),
                        ),
                      )
                    : ListView.builder(
                        reverse: true,
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        itemCount: roots.length,
                        itemBuilder: (context, i) => _thread(roots[i]),
                      ),
              ),
              _composer(),
            ]),
    );
  }
}