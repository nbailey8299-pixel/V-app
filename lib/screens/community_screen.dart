import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../v_links.dart';
import '../widgets/v_bubble.dart';
import '../widgets/v_voice.dart';
import 'community_info_screen.dart';
import 'community_widgets.dart';
import 'home_widgets.dart' show VAvatar;

const _grey = Color(0xFF8A8A8A);
const _emojis = ['❤️', '🔥', '😂', '👍', '🎮'];

/// The community room. Only admins can post. Members can react and reply
/// to one message at a time.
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
  Map<String, dynamic>? _replyingTo;

  List<Map<String, dynamic>> _messages = [];
  List<Map<String, dynamic>> _reactions = [];
  final Map<String, Map<String, dynamic>> _profiles = {};
  final Set<String> _admins = {};

  final Set<String> _hidden = {};
  final Set<String> _open = {};
  List<String> _favs = [];

  String get _me => _sb.auth.currentUser?.id ?? '';
  bool get _isAdmin => _role == 'owner' || _role == 'admin';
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

  // ---------------------------------------------------------------- data

  Future<void> _boot() async {
    try {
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
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Could not open community: $e'),
          backgroundColor: const Color(0xFF1A1A1A),
          duration: const Duration(seconds: 10),
        ));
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
        _members = (Map<String, dynamic>.from(stats as Map)['current'] ?? 0)
            as int;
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
      if (mounted) setState(() => _community = Map<String, dynamic>.from(c as Map));
    } catch (_) {}
  }

  Future<void> _loadProfiles(Iterable<String> ids) async {
    final missing = ids.where((i) => !_profiles.containsKey(i)).toSet();
    if (missing.isEmpty) return;
    try {
      final rows = await _sb
          .from('profiles')
          .select('id, username, display_name, avatar_url')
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

  // ------------------------------------------------------------- actions

  Future<void> _send() async {
    final text = _ctrl.text.trim();
    if (text.isEmpty) return;
    final isAnn = _isAdmin && (_announce || text.contains('@everyone'));
    final reply = _replyingTo;

    if (!_isAdmin && reply == null) return;

    _ctrl.clear();
    if (reply != null) _open.add(_rootOf(reply)['id'].toString());
    setState(() {
      _replyingTo = null;
      _announce = false;
    });
    try {
      await _sb.from('community_messages').insert({
        'community_id': widget.communityId,
        'sender_id': _me,
        'body': text,
        'reply_to': reply?['id'],
        'is_announcement': isAnn,
      });
    } catch (_) {
      _toast('Could not send.');
    }
  }

  Future<void> _sendVoice(String path, int ms) async {
    final reply = _replyingTo;
    if (!_isAdmin && reply == null) {
      if (mounted) setState(() => _recording = false);
      return;
    }
    try {
      final url = await vUploadVoice(path);
      if (reply != null) _open.add(_rootOf(reply)['id'].toString());
      await _sb.from('community_messages').insert({
        'community_id': widget.communityId,
        'sender_id': _me,
        'body': kVoiceText,
        'audio_url': url,
        'audio_ms': ms,
        'reply_to': reply?['id'],
        'is_announcement': false,
      });
      if (mounted) setState(() => _replyingTo = null);
    } catch (_) {
      _toast('Could not send the voice message.');
    } finally {
      if (mounted) setState(() => _recording = false);
    }
  }

  Future<void> _toggleReact(String messageId, String emoji) async {
    final mine = _reactions.any((r) =>
        r['message_id'].toString() == messageId &&
        r['user_id'].toString() == _me &&
        r['emoji'] == emoji);
    try {
      // one reaction per person
      await _sb
          .from('community_reactions')
          .delete()
          .eq('message_id', messageId)
          .eq('user_id', _me);
      if (!mine) {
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
    final c = TextEditingController();
    final e = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF14171B),
        content: TextField(
          controller: c,
          autofocus: true,
          style: const TextStyle(color: Colors.white, fontSize: 28),
          decoration: const InputDecoration(hintText: 'Emoji'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, c.text.trim()),
              child: const Text('Add')),
        ],
      ),
    );
    if (e == null || e.isEmpty) return;
    final emoji = e.characters.first;
    _favs = [emoji, ..._favs.where((x) => x != emoji)].take(4).toList();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('fav_emojis', _favs);
    await _toggleReact(id, emoji);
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
        const Icon(Icons.push_pin, color: kCommAccent, size: 16),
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

  Future<void> _delete(Map<String, dynamic> m) async {
    setState(() => _messages.removeWhere((x) => x['id'] == m['id']));
    try {
      await _sb.from('community_messages').delete().eq('id', m['id']);
    } catch (_) {
      _toast('Could not delete.');
    }
  }

  void _startReply(Map<String, dynamic> m) {
    setState(() => _replyingTo = m);
    WidgetsBinding.instance.addPostFrameCallback((_) => _focus.requestFocus());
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
                    for (final e in <String>{..._favs, ..._emojis}.take(6))
                      InkWell(
                        borderRadius: BorderRadius.circular(24),
                        onTap: () {
                          Navigator.pop(ctx);
                          _toggleReact(id, e);
                        },
                        child: Padding(
                          padding: const EdgeInsets.all(5),
                          child: Text(e, style: const TextStyle(fontSize: 28)),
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
            ListTile(
              leading: const Icon(Icons.reply, color: Colors.white),
              title: const Text('Reply', style: TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.pop(ctx);
                _startReply(m);
              },
            ),
            if (_isAdmin)
              ListTile(
                leading: Icon(
                    m['is_pinned'] == true
                        ? Icons.push_pin
                        : Icons.push_pin_outlined,
                    color: Colors.white),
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
                  _delete(m);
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

  // ------------------------------------------------------------- pieces

  List<TextSpan> _spans(String t) {
    final out = <TextSpan>[];
    final pattern = RegExp(
        r'(@everyone|v://(?:post|profile|community|group|status)/[A-Za-z0-9_\-]+)');
    var i = 0;
    for (final m in pattern.allMatches(t)) {
      if (m.start > i) out.add(TextSpan(text: t.substring(i, m.start)));
      final token = m.group(0)!;
      if (token == '@everyone') {
        out.add(const TextSpan(
          text: '@everyone',
          style: TextStyle(color: kCommAccent, fontWeight: FontWeight.w700),
        ));
      } else {
        final link = VLink.parse(token);
        out.add(TextSpan(
          text: token,
          style: const TextStyle(
            color: kCommAccent,
            decoration: TextDecoration.underline,
            decorationColor: kCommAccent,
          ),
          recognizer: TapGestureRecognizer()
            ..onTap = () {
              if (link != null) openVLink(context, link.scheme);
            },
        ));
      }
      i = m.end;
    }
    if (i < t.length) out.add(TextSpan(text: t.substring(i)));
    return out;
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
      padding: const EdgeInsets.only(top: 8),
      child: Wrap(spacing: 6, runSpacing: 6, children: [
        for (final e in counts.entries)
          GestureDetector(
            onTap: () => _who(id, e.key),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              decoration: BoxDecoration(
                color: mine.contains(e.key)
                    ? kCommAccentSoft
                    : const Color(0xFF1E2227),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: mine.contains(e.key)
                      ? kCommAccent
                      : const Color(0xFF2A3036),
                ),
              ),
              child: Text('${e.key} ${e.value}',
                  style: const TextStyle(color: Colors.white, fontSize: 13)),
            ),
          ),
      ]),
    );
  }

  void _who(String id, String emoji) {
    final ids = [
      for (final r in _reactions)
        if (r['message_id'].toString() == id && r['emoji'] == emoji)
          r['user_id'].toString()
    ];
    final load = _loadProfiles(ids);
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF14171B),
      builder: (_) => FutureBuilder<void>(
        future: load,
        builder: (_, __) => SafeArea(
          child: ListView(shrinkWrap: true, children: [
            for (final u in ids)
              ListTile(
                leading: VAvatar(
                    url: _profiles[u]?['avatar_url']?.toString(), size: 36),
                title: Text(_nameOf(u),
                    style: const TextStyle(color: Colors.white)),
                trailing: Text(emoji, style: const TextStyle(fontSize: 22)),
              ),
          ]),
        ),
      ),
    );
  }

  Widget _quote(Map<String, dynamic> m) {
    final q = _messages.firstWhere(
      (x) => x['id'] == m['reply_to'],
      orElse: () => <String, dynamic>{},
    );
    if (q.isEmpty) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
      decoration: const BoxDecoration(
        color: Color(0x1AFFFFFF),
        border: Border(left: BorderSide(color: kCommAccent, width: 3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(_nameOf(q['sender_id'].toString()),
              style: const TextStyle(
                  color: kCommAccent, fontSize: 12.5, fontWeight: FontWeight.w600)),
          Text(_snip(q),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white70, fontSize: 13)),
        ],
      ),
    );
  }

  Widget _announcement(Map<String, dynamic> m) {
    final sid = m['sender_id'].toString();
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
      child: VHold(
        onHold: () => _actions(m),
        onSwipe: () => _startReply(m),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0x662DD4BF)),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF0E2A2A), Color(0xFF0F1418)],
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                const Icon(Icons.campaign, color: kCommAccent, size: 20),
                const SizedBox(width: 8),
                const Text('ANNOUNCEMENT',
                    style: TextStyle(
                        color: kCommAccent,
                        fontSize: 12,
                        letterSpacing: 1,
                        fontWeight: FontWeight.w700)),
                const Spacer(),
                Text(_hm(m['created_at'].toString()),
                    style: const TextStyle(color: _grey, fontSize: 12)),
              ]),
              const SizedBox(height: 10),
              if (m['reply_to'] != null) _quote(m),
              Text.rich(
                TextSpan(children: _spans(m['body'].toString())),
                style: const TextStyle(
                    color: Colors.white, fontSize: 15.5, height: 1.35),
              ),
              const SizedBox(height: 8),
              Text('- ${_nameOf(sid)}',
                  style: const TextStyle(color: _grey, fontSize: 12.5)),
              _chips(m['id'].toString()),
            ],
          ),
        ),
      ),
    );
  }

  Widget _bubble(Map<String, dynamic> m) {
    final sid = m['sender_id'].toString();
    final mine = sid == _me;
    final p = _profiles[sid];
    final maxW = MediaQuery.of(context).size.width * 0.74;

    final bubble = Container(
      constraints: BoxConstraints(maxWidth: maxW),
      padding: const EdgeInsets.fromLTRB(12, 9, 12, 8),
      decoration: vBubbleDecoration(mine),
      child: IntrinsicWidth(
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!mine)
            Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Flexible(
                  child: Text(_nameOf(sid),
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: kCommAccent,
                          fontSize: 13,
                          fontWeight: FontWeight.w600)),
                ),
                if (_admins.contains(sid)) ...[
                  const SizedBox(width: 6),
                  const Text('Admin',
                      style: TextStyle(color: Color(0xFF5B9DFF), fontSize: 11)),
                ],
              ]),
            ),
          if (m['reply_to'] != null && m['reply_to'] != _rootOf(m)['id'])
            _quote(m),
          if ((m['audio_url'] ?? '').toString().isNotEmpty)
            VVoicePlayer(
                url: m['audio_url'].toString(),
                ms: (m['audio_ms'] as num?)?.toInt() ?? 0)
          else
            Text.rich(
              TextSpan(children: _spans(m['body'].toString())),
              style: const TextStyle(
                  color: Colors.white, fontSize: 15, height: 1.3),
            ),
          const SizedBox(height: 3),
          Align(
            alignment: Alignment.centerRight,
            child: Text(_hm(m['created_at'].toString()),
                style: const TextStyle(color: _grey, fontSize: 11)),
          ),
          _chips(m['id'].toString()),
        ],
      ),
      ),
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
      child: Row(
        mainAxisAlignment: mine ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!mine) ...[
            VAvatar(url: p?['avatar_url']?.toString(), size: 32),
            const SizedBox(width: 8),
          ],
          VHold(
            onHold: () => _actions(m),
            onSwipe: () => _startReply(m),
            child: bubble,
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
        root['is_announcement'] == true ? _announcement(root) : _bubble(root),
        if (replies.isNotEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () =>
                  setState(() => open ? _open.remove(id) : _open.add(id)),
              child: Text(
                  open
                      ? 'Hide replies'
                      : '${replies.length} ${replies.length == 1 ? 'reply' : 'replies'}',
                  style: const TextStyle(color: kCommAccent)),
            ),
          ),
        if (open)
          for (final r in replies)
            Padding(
              padding: const EdgeInsets.only(left: 28),
              child: _bubble(r),
            ),
      ],
    );
  }

  Widget _composer() {
    final replying = _replyingTo != null;

    if (!_isAdmin && !replying) {
      return SafeArea(
        top: false,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
          decoration: const BoxDecoration(
            color: Color(0xFF0B0D10),
            border: Border(top: BorderSide(color: Color(0xFF1C2127))),
          ),
          child: const Row(children: [
            Icon(Icons.lock_outline, color: _grey, size: 18),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'Only admins can post. Hold a message to react or reply.',
                style: TextStyle(color: _grey, fontSize: 13.5),
              ),
            ),
          ]),
        ),
      );
    }

    final r = _replyingTo;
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
            if (r != null)
              Container(
                margin: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
                decoration: BoxDecoration(
                  color: const Color(0xFF14171B),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(children: [
                  const Icon(Icons.reply, color: kCommAccent, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Replying to ${_nameOf(r['sender_id'].toString())}',
                            style: const TextStyle(
                                color: kCommAccent,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600)),
                        Text(_snip(r),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: _grey, fontSize: 13)),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => setState(() => _replyingTo = null),
                    icon: const Icon(Icons.close, color: _grey, size: 20),
                  ),
                ]),
              ),
            if (_recording)
              VRecordBar(
                onCancel: () {
                  if (mounted) setState(() => _recording = false);
                },
                onSend: _sendVoice,
              )
            else
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 10, 12, 10),
              child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                if (_isAdmin)
                  IconButton(
                    onPressed: () => vShowAttachMenu(
                      context,
                      (what) => _toast('$what is coming soon.'),
                    ),
                    tooltip: 'Add',
                    icon: const Icon(Icons.add, color: Colors.white, size: 27),
                  )
                else
                  const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _ctrl,
                    focusNode: _focus,
                    onChanged: (_) => setState(() {}),
                    minLines: 1,
                    maxLines: 4,
                    cursorColor: Colors.white,
                    style: const TextStyle(color: Colors.white, fontSize: 15.5),
                    decoration: InputDecoration(
                      filled: true,
                      fillColor: const Color(0xFF16191E),
                      hintText: _isAdmin
                          ? (_announce
                              ? 'Announce to everyone...'
                              : 'Message the community')
                          : 'Write your reply...',
                      hintStyle: const TextStyle(color: _grey),
                      suffixIcon: _ctrl.text.trim().isNotEmpty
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
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 11),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
                if (_isAdmin)
                  IconButton(
                    tooltip: 'Announcement',
                    onPressed: () => setState(() => _announce = !_announce),
                    icon: Icon(Icons.campaign,
                        color: _announce ? kCommAccent : _grey),
                  ),
                const SizedBox(width: 2),
                GestureDetector(
                  onTap: _send,
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: const BoxDecoration(
                      color: kCommAccent,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.arrow_upward,
                        color: Colors.black, size: 22),
                  ),
                ),
              ]),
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
                  CommunityAvatar(url: c['avatar_url']?.toString(), size: 38),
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
                                    fontSize: 17,
                                    fontWeight: FontWeight.w600)),
                          ),
                          if (c['is_verified'] == true) ...[
                            const SizedBox(width: 5),
                            const VerifiedBadge(size: 16),
                          ],
                        ]),
                        Text(_members == 1 ? '1 member' : '$_members members',
                            style: const TextStyle(color: _grey, fontSize: 12.5)),
                      ],
                    ),
                  ),
                ]),
              ),
        actions: [
          IconButton(
            tooltip: 'Copy community link',
            onPressed: () =>
                vCopyLink(context, vCommunityLink(widget.communityId)),
            icon: const Icon(Icons.link, color: Colors.white),
          ),
          IconButton(
            onPressed: _openInfo,
            icon: const Icon(Icons.info_outline, color: Colors.white),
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
                        itemBuilder: (context, i) {
                          return _thread(roots[i]);
                        },
                      ),
              ),
              _composer(),
            ]),
    );
  }
}