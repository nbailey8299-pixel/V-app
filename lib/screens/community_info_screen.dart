// community_info_screen.dart
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'community_create_post_screen.dart';
import 'community_posts_screen.dart';
import 'community_widgets.dart';
import 'home_widgets.dart' show VAvatar;
import 'profile_screen.dart';

const _grey = Color(0xFF8A8A8A);
const _red = Color(0xFFF43F5E);
const _gold = Color(0xFFE0A24A);

const _minMembers = 5000;
const _minDays = 90;

String _date(String iso) {
  final t = DateTime.tryParse(iso)?.toLocal();
  if (t == null) return '-';
  const m = [
    'Jan','Feb','Mar','Apr','May','Jun',
    'Jul','Aug','Sep','Oct','Nov','Dec',
  ];
  final hh = t.hour.toString().padLeft(2, '0');
  final mm = t.minute.toString().padLeft(2, '0');
  return '${t.day} ${m[t.month - 1]} ${t.year}, $hh:$mm';
}

class CommunityInfoScreen extends StatefulWidget {
  const CommunityInfoScreen({super.key, required this.communityId});
  final String communityId;

  @override
  State<CommunityInfoScreen> createState() => _CommunityInfoScreenState();
}

class _CommunityInfoScreenState extends State<CommunityInfoScreen> {
  final _sb = Supabase.instance.client;

  bool _loading = true;
  Map<String, dynamic> _c = {};
  List<Map<String, dynamic>> _members = [];
  Map<String, dynamic> _stats = {};
  String _role = 'member';
  bool _muted = false;

  List<Map<String, dynamic>> _joinRequests = [];
  List<Map<String, dynamic>> _postNotifications = [];
  Set<String> _pinnedNotificationIds = {};
  Set<String> _hiddenNotificationIds = {};

  String get _me => _sb.auth.currentUser?.id ?? '';
  bool get _isAdmin => _role == 'owner' || _role == 'admin';
  bool get _isOwner => _role == 'owner';

  @override
  void initState() {
    super.initState();
    _load();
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

  int _rank(String r) => r == 'owner' ? 0 : (r == 'admin' ? 1 : 2);

  Future<void> _load() async {
    try {
      final c = await _sb
          .from('communities')
          .select()
          .eq('id', widget.communityId)
          .single();
      final rows = await _sb
          .from('community_members')
          .select('user_id, role, muted, joined_at, '
              'profiles!user_id(username, display_name, avatar_url, is_verified)')
          .eq('community_id', widget.communityId)
          .eq('status', 'active')
          .order('joined_at');
      final stats = await _sb
          .rpc('community_stats', params: {'cid': widget.communityId});

      final list = [for (final r in rows) Map<String, dynamic>.from(r as Map)];
      list.sort((a, b) {
        final byRank =
            _rank(a['role'].toString()).compareTo(_rank(b['role'].toString()));
        return byRank != 0
            ? byRank
            : a['joined_at'].toString().compareTo(b['joined_at'].toString());
      });
      final me = list.firstWhere(
        (m) => m['user_id'].toString() == _me,
        orElse: () => <String, dynamic>{},
      );

      if (!mounted) return;
      setState(() {
        _c = Map<String, dynamic>.from(c as Map);
        _members = list;
        _stats = Map<String, dynamic>.from(stats as Map);
        _role = (me['role'] ?? 'member').toString();
        _muted = me['muted'] == true;
        _loading = false;
      });

      if (_isAdmin) {
        await _loadJoinRequests();
        if (mounted) setState(() {});
      }
    } catch (_) {
      if (mounted) {
        setState(() => _loading = false);
        _toast('Could not load community.');
      }
    }
  }

  Future<void> _loadJoinRequests() async {
    if (!_isAdmin) return;
    try {
      final rows = await _sb
          .from('community_join_requests')
          .select(
              'id, user_id, created_at, profiles!user_id(username, display_name, avatar_url)')
          .eq('community_id', widget.communityId)
          .eq('status', 'pending')
          .order('created_at', ascending: false);
      _joinRequests = [
        for (final r in rows) Map<String, dynamic>.from(r as Map)
      ];
    } catch (_) {}
  }

  Future<void> _approveRequest(Map<String, dynamic> r) async {
    try {
      await _sb.rpc('approve_community_request',
          params: {'p_req_id': r['id']});
      await _load();
      _toast('Approved');
    } catch (_) {
      _toast('Could not approve.');
    }
  }

  Future<void> _rejectRequest(Map<String, dynamic> r) async {
    try {
      await _sb.rpc('reject_community_request',
          params: {'p_req_id': r['id']});
      await _load();
      _toast('Rejected');
    } catch (_) {
      _toast('Could not reject.');
    }
  }

  Future<Map<String, Map<String, dynamic>>> _profilesFor(
      Iterable<String> ids) async {
    final list = ids.where((e) => e.isNotEmpty).toSet().toList();
    if (list.isEmpty) return {};
    try {
      final profs = await _sb
          .from('profiles')
          .select('id, username, display_name, avatar_url')
          .inFilter('id', list);
      return {
        for (final p in profs)
          p['id'].toString(): Map<String, dynamic>.from(p as Map),
      };
    } catch (_) {
      return {};
    }
  }

  String? _uidOf(Map<String, dynamic> row) {
    for (final k in ['user_id', 'author_id', 'reposter_id', 'sender_id']) {
      final v = row[k];
      if (v != null && v.toString().isNotEmpty) return v.toString();
    }
    return null;
  }

  Future<void> _loadNotifications() async {
    _postNotifications = [];
    try {
      final posts = await _sb
          .from('posts')
          .select('id, body, created_at')
          .eq('community_id', widget.communityId)
          .order('created_at', ascending: false)
          .limit(30);
      final postIds = [for (final p in posts) p['id'].toString()];
      final postMap = {
        for (final p in posts)
          p['id'].toString(): (p['body'] ?? '').toString(),
      };
      if (postIds.isEmpty) return;

      // Likes
      try {
        final likes = await _sb
            .from('post_likes')
            .select('*')
            .inFilter('post_id', postIds)
            .order('created_at', ascending: false)
            .limit(30);
        final rows = [
          for (final l in likes) Map<String, dynamic>.from(l as Map)
        ];
        final profMap = await _profilesFor(
            rows.map((l) => _uidOf(l) ?? ''));
        for (final l in rows) {
          final uid = _uidOf(l) ?? '';
          final u = profMap[uid];
          _postNotifications.add({
            'id': 'like_${l['post_id']}_$uid',
            'kind': 'like',
            'name': (u?['display_name'] ?? u?['username'] ?? 'Someone')
                .toString(),
            'avatar_url': u?['avatar_url'],
            'text': 'liked a post',
            'post_body': postMap[l['post_id'].toString()] ?? '',
            'created_at': l['created_at'],
          });
        }
      } catch (_) {}

      // Comments
      try {
        final comments = await _sb
            .from('comments')
            .select('*')
            .inFilter('post_id', postIds)
            .order('created_at', ascending: false)
            .limit(30);
        final rows = [
          for (final c in comments) Map<String, dynamic>.from(c as Map)
        ];
        final profMap = await _profilesFor(
            rows.map((c) => _uidOf(c) ?? ''));
        for (final c in rows) {
          final uid = _uidOf(c) ?? '';
          final u = profMap[uid];
          final body = (c['body'] ?? '').toString().trim();
          _postNotifications.add({
            'id': 'comment_${c['id']}',
            'kind': 'comment',
            'name': (u?['display_name'] ?? u?['username'] ?? 'Someone')
                .toString(),
            'avatar_url': u?['avatar_url'],
            'text': body.isEmpty ? 'commented' : 'commented: $body',
            'post_body': postMap[c['post_id'].toString()] ?? '',
            'created_at': c['created_at'],
          });
        }
      } catch (_) {}

      // Reposts / shares
      try {
        final reposts = await _sb
            .from('reposts')
            .select('*')
            .inFilter('post_id', postIds)
            .order('created_at', ascending: false)
            .limit(30);
        final rows = [
          for (final r in reposts) Map<String, dynamic>.from(r as Map)
        ];
        final profMap = await _profilesFor(
            rows.map((r) => _uidOf(r) ?? ''));
        for (final r in rows) {
          final uid = _uidOf(r) ?? '';
          final u = profMap[uid];
          _postNotifications.add({
            'id': 'repost_${r['post_id']}_$uid',
            'kind': 'repost',
            'name': (u?['display_name'] ?? u?['username'] ?? 'Someone')
                .toString(),
            'avatar_url': u?['avatar_url'],
            'text': 'reposted / shared a post',
            'post_body': postMap[r['post_id'].toString()] ?? '',
            'created_at': r['created_at'],
          });
        }
      } catch (_) {}
    } catch (_) {}

    _postNotifications.sort((a, b) =>
        b['created_at'].toString().compareTo(a['created_at'].toString()));
  }

  Future<void> _showNotifications() async {
    await _loadNotifications();
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF14171B),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheet) => StatefulBuilder(
        builder: (sheetCtx, setSheet) => SafeArea(
          child: SizedBox(
            height: MediaQuery.of(sheetCtx).size.height * 0.75,
            child: Column(children: [
              const SizedBox(height: 12),
              const Text('Community notifications',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 17,
                      fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              Expanded(
                child: _postNotifications
                        .where((n) =>
                            !_hiddenNotificationIds.contains(n['id']))
                        .toList()
                        .isEmpty
                    ? const Center(
                        child: Text('No notifications yet.',
                            style: TextStyle(color: _grey)),
                      )
                    : ListView(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        children: [
                          for (final n in _postNotifications)
                            if (!_hiddenNotificationIds.contains(n['id']))
                              _notificationTile(
                                n['kind'].toString(),
                                Map<String, dynamic>.from(n),
                                n['id'].toString(),
                                () => setSheet(() {}),
                              ),
                        ],
                      ),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _notificationTile(String kind, Map<String, dynamic> raw, String id,
      VoidCallback refresh) {
    final pinned = _pinnedNotificationIds.contains(id);

    Future<void> onHold() async {
      final act = await showModalBottomSheet<String>(
        context: context,
        backgroundColor: const Color(0xFF14171B),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        builder: (s) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.push_pin, color: Colors.white),
                title: Text(pinned ? 'Unpin notification' : 'Pin notification',
                    style: const TextStyle(color: Colors.white)),
                onTap: () => Navigator.pop(s, 'pin'),
              ),
              ListTile(
                leading: const Icon(Icons.delete_outline, color: Colors.white),
                title: const Text('Delete',
                    style: TextStyle(color: Colors.white)),
                onTap: () => Navigator.pop(s, 'delete'),
              ),
            ],
          ),
        ),
      );
      if (act == 'pin') {
        if (pinned) {
          _pinnedNotificationIds.remove(id);
        } else {
          _pinnedNotificationIds.add(id);
        }
      } else if (act == 'delete') {
        _hiddenNotificationIds.add(id);
      }
      refresh();
    }

    final name = raw['name']?.toString() ?? 'Someone';
    final text = raw['text']?.toString() ?? '';
    final avatar = raw['avatar_url']?.toString();
    final body = (raw['post_body'] ?? '').toString().replaceAll('\n', ' ');

    return HoldDetector(
      onHold: onHold,
      child: ListTile(
        leading: Stack(
          clipBehavior: Clip.none,
          children: [
            VAvatar(url: avatar, size: 38),
            if (pinned)
              const Positioned(
                right: -4,
                top: -4,
                child: Icon(Icons.push_pin, color: Colors.white, size: 13),
              ),
          ],
        ),
        title: Text('$name $text',
            style: const TextStyle(
                color: Colors.white,
                fontSize: 13.5,
                fontWeight: FontWeight.w600)),
        subtitle: body.isEmpty
            ? null
            : Text(body,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: _grey, fontSize: 12)),
        dense: true,
      ),
    );
  }

  Widget _reqBtn({
    required IconData icon,
    required Color bg,
    required Color fg,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(
          color: bg,
          shape: BoxShape.circle,
          border: Border.all(color: const Color(0xFF2E2E33)),
        ),
        child: Icon(icon, color: fg, size: 16),
      ),
    );
  }

  Future<void> _openJoinRequests() async {
    await _loadJoinRequests();
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF14171B),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheet) => StatefulBuilder(
        builder: (sheetCtx, setSheet) => SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(sheetCtx).size.height * 0.7,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 12),
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFF3A3A3A),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      _joinRequests.isEmpty
                          ? 'Join requests'
                          : 'Join requests (${_joinRequests.length})',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                if (_joinRequests.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('No pending requests',
                        style: TextStyle(color: _grey, fontSize: 13)),
                  )
                else
                  Flexible(
                    child: ListView.builder(
                      shrinkWrap: true,
                      padding: const EdgeInsets.only(bottom: 12),
                      itemCount: _joinRequests.length,
                      itemBuilder: (_, i) {
                        final r = _joinRequests[i];
                        final p = r['profiles'] as Map?;
                        final name =
                            (p?['display_name'] ?? p?['username'] ?? 'V user')
                                .toString();
                        return ListTile(
                          dense: true,
                          leading: VAvatar(
                              url: p?['avatar_url']?.toString(), size: 38),
                          title: Text(
                            name,
                            style: const TextStyle(
                                color: Colors.white, fontSize: 14),
                          ),
                          subtitle: const Text('wants to join',
                              style:
                                  TextStyle(color: _grey, fontSize: 11.5)),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _reqBtn(
                                icon: Icons.check_rounded,
                                bg: Colors.white,
                                fg: Colors.black,
                                onTap: () async {
                                  await _approveRequest(r);
                                  setSheet(() {});
                                },
                              ),
                              const SizedBox(width: 8),
                              _reqBtn(
                                icon: Icons.close_rounded,
                                bg: const Color(0xFF23232A),
                                fg: Colors.white,
                                onTap: () async {
                                  await _rejectRequest(r);
                                  setSheet(() {});
                                },
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _setRole(String uid, String role) async {
    try {
      await _sb.rpc('set_community_role', params: {
        'cid': widget.communityId,
        'target_user': uid,
        'p_role': role,
      });
      _load();
    } catch (_) {
      _toast('Not allowed.');
    }
  }

  Future<bool> _confirm(String title, String body, String action) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A1A),
        title:
            Text(title, style: const TextStyle(color: Colors.white, fontSize: 18)),
        content: Text(body, style: const TextStyle(color: _grey)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel', style: TextStyle(color: Colors.white)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(action, style: const TextStyle(color: _red)),
          ),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _remove(String uid, String name) async {
    if (uid == _c['owner_id']?.toString()) {
      _toast('Owner cannot be removed.');
      return;
    }
    if (!await _confirm('Remove $name?',
        'They will be removed and can\'t rejoin.', 'Remove')) return;
    try {
      await _sb.rpc('remove_community_member', params: {
        'cid': widget.communityId,
        'target_user': uid,
      });
      _load();
    } catch (_) {
      _toast('Not allowed.');
    }
  }

  Future<void> _leave() async {
    if (!await _confirm('Leave community?',
        'You will stop receiving messages from ${_c['name']}.', 'Leave')) return;
    try {
      await _sb.rpc('leave_community', params: {'cid': widget.communityId});
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      _toast('Could not leave.');
    }
  }

  Future<void> _addMembers() async {
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF14171B),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => _AddMembersSheet(
        communityId: widget.communityId,
        existing: {for (final m in _members) m['user_id'].toString()},
      ),
    );
    if (mounted) _load();
  }

  Future<void> _edit() async {
    final saved = await Navigator.of(context).push<bool>(MaterialPageRoute(
      builder: (_) => CommunityEditScreen(community: _c),
    ));
    if (saved == true) _load();
  }

  void _openAllPosts() {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => CommunityPostsScreen(
        communityId: widget.communityId,
        communityName: _c['name']?.toString(),
        communityVerified: _c['is_verified'] == true,
      ),
    ));
  }

  Widget _sheetRow(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 11),
        child: Row(children: [
          Expanded(
              child: Text(label,
                  style: const TextStyle(color: _grey, fontSize: 15.5))),
          Text(value,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15.5,
                  fontWeight: FontWeight.w600)),
        ]),
      );

  void _sheet(Widget child) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF14171B),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 14),
          child: child,
        ),
      ),
    );
  }

  void _details() {
    _sheet(Column(mainAxisSize: MainAxisSize.min, children: [
      const Align(
        alignment: Alignment.centerLeft,
        child: Text('Community details',
            style: TextStyle(
                color: Colors.white,
                fontSize: 19,
                fontWeight: FontWeight.w600)),
      ),
      const SizedBox(height: 8),
      _sheetRow('Created', _date((_stats['created_at'] ?? '').toString())),
      _sheetRow('Current members', '${_stats['current'] ?? 0}'),
      _sheetRow('Removed members', '${_stats['removed'] ?? 0}'),
      _sheetRow('Left on their own', '${_stats['left'] ?? 0}'),
      const Divider(color: Color(0xFF242A30)),
      _sheetRow('Total members (all time)', '${_stats['total'] ?? 0}'),
    ]));
  }

  Widget _reqRow(String label, String value, bool done) {
    return Row(
      children: [
        Icon(done ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
            color: done ? Colors.white : _grey, size: 19),
        const SizedBox(width: 10),
        Expanded(
          child: Text(label,
              style: const TextStyle(color: Colors.white, fontSize: 13)),
        ),
        Text(value,
            style: TextStyle(
              color: done ? Colors.white : Colors.white70,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            )),
      ],
    );
  }

  Future<void> _verification() async {
    bool isPlatformAdmin = false;
    try {
      final r = await _sb.rpc('community_verification_status',
          params: {'p_cid': widget.communityId});
      final m = Map<String, dynamic>.from(r as Map);
      isPlatformAdmin = m['is_platform_admin'] == true;
    } catch (_) {}

    final members = (int.tryParse('${_stats['current'] ?? _members.length}') ??
        _members.length);
    int played = 0;
    try {
      final t = await _sb
          .from('tournaments')
          .select('id')
          .eq('community_id', widget.communityId);
      played = (t as List).length;
    } catch (_) {}

    final createdIso =
        (_c['created_at'] ?? _stats['created_at'] ?? '').toString();
    final created = DateTime.tryParse(createdIso);
    final ageDays = created == null
        ? 0
        : DateTime.now().difference(created.toLocal()).inDays;

    final hasAvatar = (_c['avatar_url'] ?? '').toString().trim().isNotEmpty;
    final hasDesc = (_c['description'] ?? '').toString().trim().isNotEmpty;

    final okMembers = members >= _minMembers;
    final okPlayed = played >= 1;
    final okAge = ageDays >= _minDays;
    final okProfile = hasAvatar && hasDesc;
    final eligible = okMembers && okPlayed && okAge && okProfile;
    final verified = _c['is_verified'] == true;

    if (!mounted) return;
    _sheet(Column(mainAxisSize: MainAxisSize.min, children: [
      const Icon(Icons.verified, color: Color(0xFF3B9BFF), size: 44),
      const SizedBox(height: 12),
      Text(
        verified ? 'This community is verified' : 'Get your community verified',
        style: const TextStyle(
            color: Colors.white, fontSize: 18, fontWeight: FontWeight.w600),
      ),
      const SizedBox(height: 8),
      const Text(
        'Verified communities get a badge so members know they are official.',
        textAlign: TextAlign.center,
        style: TextStyle(color: _grey, fontSize: 14.5),
      ),
      const SizedBox(height: 16),
      if (!verified) ...[
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFF101216),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFF262B3A)),
          ),
          child: Column(
            children: [
              _reqRow('Members', '$members / $_minMembers', okMembers),
              const SizedBox(height: 10),
              _reqRow('Play tournaments', 'Played: $played', okPlayed),
              const SizedBox(height: 10),
              _reqRow('Community age', '$ageDays / $_minDays days', okAge),
              const SizedBox(height: 10),
              _reqRow(
                  'Profile setup',
                  hasAvatar && hasDesc ? 'Done' : 'Set avatar & description',
                  okProfile),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (eligible)
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              style: FilledButton.styleFrom(
                  backgroundColor: Colors.white, foregroundColor: Colors.black),
              onPressed: () {
                Navigator.pop(context);
                _requestVerification();
              },
              child: const Text('Request verification',
                  style: TextStyle(fontWeight: FontWeight.w700)),
            ),
          )
        else
          const Text(
            'Meet all requirements to request verification.',
            textAlign: TextAlign.center,
            style: TextStyle(color: _grey, fontSize: 12.5),
          ),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: _gold,
              side: const BorderSide(color: _gold),
              padding: const EdgeInsets.symmetric(vertical: 12),
            ),
            onPressed: () {
              Navigator.pop(context);
              _toast('Paystack is not available yet.');
            },
            icon: const Icon(Icons.lock_outline, size: 16),
            label: const Text('Pay with Paystack'),
          ),
        ),
        if (isPlatformAdmin) ...[
          const SizedBox(height: 14),
          const Divider(color: Color(0xFF242A30)),
          const SizedBox(height: 6),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: _gold,
                side: const BorderSide(color: _gold),
              ),
              onPressed: () {
                Navigator.pop(context);
                _adminForceVerify();
              },
              icon: const Icon(Icons.bolt_rounded, size: 18),
              label: const Text('Force verify (admin)'),
            ),
          ),
        ],
      ],
    ]));
  }

  Future<void> _requestVerification() async {
    try {
      await _sb.rpc('mark_community_verified_paid',
          params: {'p_cid': widget.communityId});
      _toast('Verification requested!');
      _load();
    } catch (e) {
      _toast(e.toString().replaceFirst('PostgrestException: ', ''));
    }
  }

  Future<void> _adminForceVerify() async {
    try {
      await _sb.rpc('admin_force_verify_community',
          params: {'p_cid': widget.communityId});
      _toast('Community force-verified');
      _load();
    } catch (e) {
      _toast(e.toString().replaceFirst('PostgrestException: ', ''));
    }
  }

  void _settings() {
    var muted = _muted;
    var react = _c['allow_reactions'] != false;
    var priv = _c['is_private'] == true;
    var canAdd = _c['members_can_add'] != false;
    var bannerOpacity =
        ((_c['banner_opacity'] as num?)?.toDouble() ?? 0.6).clamp(0.0, 1.0);
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF14171B),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 18, 8, 10),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Padding(
                padding: EdgeInsets.only(left: 12, bottom: 6),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text('Settings',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 19,
                          fontWeight: FontWeight.w600)),
                ),
              ),
              SwitchListTile(
                activeColor: kCommAccent,
                title: const Text('Mute notifications',
                    style: TextStyle(color: Colors.white)),
                value: muted,
                onChanged: (v) async {
                  set(() => muted = v);
                  _muted = v;
                  try {
                    await _sb.rpc('set_community_muted', params: {
                      'cid': widget.communityId,
                      'p_muted': v,
                    });
                  } catch (_) {
                    _toast('Could not update.');
                  }
                },
              ),
              if (_isAdmin)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        const Expanded(
                          child: Text(
                            'Banner opacity',
                            style:
                                TextStyle(color: Colors.white, fontSize: 15),
                          ),
                        ),
                        Text(
                          '${(bannerOpacity * 100).round()}%',
                          style: const TextStyle(
                              color: Color(0xFFD5DAE3), fontSize: 12.5),
                        ),
                      ]),
                      const Text(
                        'Controls how strongly the community banner shows in lists.',
                        style: TextStyle(
                            color: _grey, fontSize: 12, height: 1.3),
                      ),
                      Slider(
                        value: bannerOpacity,
                        min: 0,
                        max: 1,
                        divisions: 10,
                        activeColor: Colors.white,
                        inactiveColor: const Color(0xFF2A2F3A),
                        onChanged: (v) {
                          set(() => bannerOpacity = v);
                          _c['banner_opacity'] = v;
                        },
                        onChangeEnd: (v) async {
                          try {
                            await _sb
                                .from('communities')
                                .update({'banner_opacity': v})
                                .eq('id', widget.communityId);
                          } catch (_) {
                            _toast('Could not update banner opacity.');
                          }
                        },
                      ),
                    ],
                  ),
                ),
              if (_isAdmin)
                SwitchListTile(
                  activeColor: kCommAccent,
                  title: const Text('Private community',
                      style: TextStyle(color: Colors.white)),
                  subtitle: const Text(
                      'Private. People must request and be approved to join.',
                      style: TextStyle(color: _grey)),
                  value: priv,
                  onChanged: (v) async {
                    set(() => priv = v);
                    _c['is_private'] = v;
                    try {
                      await _sb
                          .from('communities')
                          .update({'is_private': v}).eq('id', widget.communityId);
                    } catch (_) {
                      _toast('Could not update.');
                    }
                  },
                ),
              if (_isAdmin)
                SwitchListTile(
                  activeColor: kCommAccent,
                  title: const Text('Members can add members',
                      style: TextStyle(color: Colors.white)),
                  subtitle: const Text('Turn off so only admins can add people',
                      style: TextStyle(color: _grey)),
                  value: canAdd,
                  onChanged: (v) async {
                    set(() => canAdd = v);
                    _c['members_can_add'] = v;
                    try {
                      await _sb
                          .from('communities')
                          .update({'members_can_add': v})
                          .eq('id', widget.communityId);
                    } catch (_) {
                      _toast('Could not update.');
                    }
                  },
                ),
              if (_isAdmin)
                SwitchListTile(
                  activeColor: kCommAccent,
                  title: const Text('Allow reactions',
                      style: TextStyle(color: Colors.white)),
                  subtitle: const Text('Members can react to messages',
                      style: TextStyle(color: _grey)),
                  value: react,
                  onChanged: (v) async {
                    set(() => react = v);
                    _c['allow_reactions'] = v;
                    try {
                      await _sb
                          .from('communities')
                          .update({'allow_reactions': v})
                          .eq('id', widget.communityId);
                    } catch (_) {
                      _toast('Could not update.');
                    }
                  },
                ),
            ]),
          ),
        ),
      ),
    );
  }

  Future<void> _post() async {
    final posted = await Navigator.of(context).push<bool>(MaterialPageRoute(
      builder: (_) => CommunityCreatePostScreen(
        communityId: widget.communityId,
        communityName: _c['name']?.toString(),
        communityVerified: _c['is_verified'] == true,
      ),
    ));
    if (posted == true && mounted) _load();
  }

  PopupMenuItem<String> _item(String v, IconData icon, String label,
          {Color color = Colors.white}) =>
      PopupMenuItem<String>(
        value: v,
        child: Row(children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(width: 14),
          Text(label, style: TextStyle(color: color, fontSize: 16)),
        ]),
      );

  Widget _menu() => PopupMenuButton<String>(
        icon: const Icon(Icons.more_vert, color: Colors.white),
        color: const Color(0xFF1C1C1E),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        onSelected: (v) {
          switch (v) {
            case 'details':
              _details();
              break;
            case 'posts':
              _openAllPosts();
              break;
            case 'edit':
              _edit();
              break;
            case 'verify':
              _verification();
              break;
            case 'requests':
              _openJoinRequests();
              break;
            case 'leave':
              _leave();
              break;
            case 'settings':
              _settings();
              break;
          }
        },
        itemBuilder: (_) => [
          _item('details', Icons.info_outline, 'Community details'),
          _item('posts', Icons.dynamic_feed_outlined, 'Community Posts'),
          if (_isAdmin)
            _item(
              'requests',
              Icons.person_add_alt_1_rounded,
              _joinRequests.isEmpty
                  ? 'Join requests'
                  : 'Join requests (${_joinRequests.length})',
            ),
          if (_isAdmin) _item('edit', Icons.edit_outlined, 'Edit community'),
          _item('verify', Icons.verified_outlined, 'Verification'),
          if (_role != 'owner')
            _item('leave', Icons.logout, 'Leave community', color: _red),
          _item('settings', Icons.settings_outlined, 'Settings'),
        ],
      );

  Widget _roleChip(String role) {
    final owner = role == 'owner';
    final color = owner ? const Color(0xFFF5B942) : const Color(0xFF4F8FE8);
    return Container(
      margin: const EdgeInsets.only(top: 4),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withAlpha(36),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(owner ? 'Owner' : 'Admin',
          style: TextStyle(color: color, fontSize: 12.5)),
    );
  }

  Widget _member(Map<String, dynamic> m) {
    final p = m['profiles'] as Map?;
    final uid = m['user_id'].toString();
    final role = m['role'].toString();
    final isMe = uid == _me;
    final name = (p?['display_name'] ?? p?['username'] ?? 'V user').toString();

    final isOwnerTarget = role == 'owner';
    final canManage = !isMe &&
        !isOwnerTarget &&
        _isAdmin &&
        !(role == 'admin' && !_isOwner);

    return InkWell(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => ProfileScreen(userId: uid)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 8, 8),
        child: Row(children: [
          VAvatar(url: p?['avatar_url']?.toString(), size: 46),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Flexible(
                    child: Text(isMe ? '$name (You)' : name,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16.5,
                            fontWeight: FontWeight.w600)),
                  ),
                  if (p?['is_verified'] == true) ...[
                    const SizedBox(width: 5),
                    const VerifiedBadge(size: 15),
                  ],
                ]),
                if (role != 'member')
                  _roleChip(role)
                else
                  const Text('Member',
                      style: TextStyle(color: _grey, fontSize: 13.5)),
              ],
            ),
          ),
          if (canManage)
            PopupMenuButton<String>(
              icon: const Icon(Icons.more_vert, color: Colors.white70),
              color: const Color(0xFF1C1C1E),
              onSelected: (v) {
                if (v == 'admin') _setRole(uid, 'admin');
                if (v == 'member') _setRole(uid, 'member');
                if (v == 'remove') _remove(uid, name);
              },
              itemBuilder: (_) => [
                if (role == 'member')
                  const PopupMenuItem(
                    value: 'admin',
                    child: Text('Make admin',
                        style: TextStyle(color: Colors.white)),
                  ),
                if (role == 'admin')
                  const PopupMenuItem(
                    value: 'member',
                    child: Text('Remove as admin',
                        style: TextStyle(color: Colors.white)),
                  ),
                const PopupMenuItem(
                  value: 'remove',
                  child: Text('Remove from community',
                      style: TextStyle(color: _red)),
                ),
              ],
            )
          else
            const SizedBox(width: 48),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final count = (_stats['current'] ?? _members.length) as int;

    return Scaffold(
      backgroundColor: Colors.black,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text('Community info',
            style: TextStyle(color: Colors.white, fontSize: 17)),
        actions: [
          if (!_loading)
            IconButton(
              onPressed: _showNotifications,
              icon: const Icon(Icons.notifications_none, color: Colors.white),
            ),
          if (!_loading) _menu(),
        ],
      ),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(
                  strokeWidth: 2, color: Colors.white),
            )
          : ListView(
              padding: EdgeInsets.zero,
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    CommunityBanner(
                        url: _c['banner_url']?.toString(), height: 230),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: -52,
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.all(5),
                          decoration: BoxDecoration(
                            color: Colors.black,
                            borderRadius: BorderRadius.circular(36),
                          ),
                          child: CommunityAvatar(
                              url: _c['avatar_url']?.toString(), size: 98),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 64),
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Flexible(
                    child: Text(_c['name'].toString(),
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.w600)),
                  ),
                  if (_c['is_verified'] == true) ...[
                    const SizedBox(width: 7),
                    const VerifiedBadge(size: 21),
                  ],
                ]),
                const SizedBox(height: 4),
                Center(
                  child: Text(count == 1 ? '1 member' : '$count members',
                      style: const TextStyle(color: _grey, fontSize: 15)),
                ),
                if ((_c['description'] ?? '').toString().isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(28, 12, 28, 0),
                    child: Text(_c['description'].toString(),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 14.5,
                            height: 1.35)),
                  ),
                if (_isAdmin || _c['members_can_add'] != false)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
                    child: GestureDetector(
                      onTap: _addMembers,
                      child: Container(
                        height: 38,
                        decoration: BoxDecoration(
                          color: const Color(0xFF14161C),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFF262A33)),
                        ),
                        child: const Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.person_add_alt_1_outlined,
                                color: Colors.white, size: 16),
                            SizedBox(width: 6),
                            Text('Add members',
                                style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600)),
                          ],
                        ),
                      ),
                    ),
                  ),
                const Padding(
                  padding: EdgeInsets.fromLTRB(20, 28, 20, 8),
                  child: Text('MEMBERS',
                      style: TextStyle(
                          color: _grey, fontSize: 13.5, letterSpacing: 0.6)),
                ),
                for (final m in _members) _member(m),
                const SizedBox(height: 40),
              ],
            ),
    );
  }
}

class CommunityEditScreen extends StatefulWidget {
  const CommunityEditScreen({super.key, required this.community});
  final Map<String, dynamic> community;

  @override
  State<CommunityEditScreen> createState() => _CommunityEditScreenState();
}

class _CommunityEditScreenState extends State<CommunityEditScreen> {
  final _sb = Supabase.instance.client;
  late final _name =
      TextEditingController(text: widget.community['name']?.toString() ?? '');
  late final _desc = TextEditingController(
      text: widget.community['description']?.toString() ?? '');
  late final _tags = TextEditingController(
      text: ((widget.community['tags'] as List?) ?? const []).join(', '));

  XFile? _avatarFile;
  XFile? _bannerFile;
  Uint8List? _avatarBytes;
  Uint8List? _bannerBytes;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _desc.dispose();
    _tags.dispose();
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

  Future<void> _pick(bool avatar) async {
    final x = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: avatar ? 800 : 1600,
      imageQuality: 85,
    );
    if (x == null) return;
    final bytes = await x.readAsBytes();
    if (!mounted) return;
    setState(() {
      if (avatar) {
        _avatarFile = x;
        _avatarBytes = bytes;
      } else {
        _bannerFile = x;
        _bannerBytes = bytes;
      }
    });
  }

  Future<String> _upload(String kind, XFile f, Uint8List bytes) async {
    final id = widget.community['id'];
    final ext = f.name.toLowerCase().endsWith('.png') ? 'png' : 'jpg';
    final path = '$id/${kind}_${DateTime.now().millisecondsSinceEpoch}.$ext';
    await _sb.storage.from('community-media').uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(
            contentType: ext == 'png' ? 'image/png' : 'image/jpeg',
          ),
        );
    return _sb.storage.from('community-media').getPublicUrl(path);
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      _toast('Name can\'t be empty.');
      return;
    }
    setState(() => _saving = true);
    try {
      final update = <String, dynamic>{
        'name': name,
        'description': _desc.text.trim(),
        'tags': [
          for (final t in _tags.text.split(','))
            if (t.trim().isNotEmpty)
              t.trim().length > 14 ? t.trim().substring(0, 14) : t.trim(),
        ].take(3).toList(),
      };
      if (_avatarFile != null && _avatarBytes != null) {
        update['avatar_url'] =
            await _upload('avatar', _avatarFile!, _avatarBytes!);
      }
      if (_bannerFile != null && _bannerBytes != null) {
        update['banner_url'] =
            await _upload('banner', _bannerFile!, _bannerBytes!);
      }
      await _sb
          .from('communities')
          .update(update)
          .eq('id', widget.community['id']);
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) {
        setState(() => _saving = false);
        _toast('Could not save. Try again.');
      }
    }
  }

  InputDecoration _dec(String label) => InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: _grey),
        filled: true,
        fillColor: const Color(0xFF14171B),
        counterStyle: const TextStyle(color: _grey),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide.none,
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text('Edit community',
            style: TextStyle(color: Colors.white, fontSize: 17)),
        actions: [
          TextButton(
            onPressed: _saving ? null : _save,
            child: _saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white),
                  )
                : const Text('Save',
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w600)),
          ),
        ],
      ),
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              CommunityBanner(
                url: widget.community['banner_url']?.toString(),
                bytes: _bannerBytes,
                height: 230,
              ),
              Positioned(
                right: 16,
                bottom: 18,
                child: GestureDetector(
                  onTap: () => _pick(false),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                    decoration: BoxDecoration(
                      color: Colors.black54,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: Colors.white24),
                    ),
                    child: const Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.image_outlined, color: Colors.white, size: 18),
                      SizedBox(width: 8),
                      Text('Banner', style: TextStyle(color: Colors.white)),
                    ]),
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: -52,
                child: Center(
                  child: GestureDetector(
                    onTap: () => _pick(true),
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(5),
                          decoration: BoxDecoration(
                            color: Colors.black,
                            borderRadius: BorderRadius.circular(36),
                          ),
                          child: CommunityAvatar(
                            url: widget.community['avatar_url']?.toString(),
                            bytes: _avatarBytes,
                            size: 98,
                          ),
                        ),
                        Positioned(
                          right: -2,
                          bottom: -2,
                          child: Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: const Color(0xFF1C1C1C),
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.black, width: 3),
                            ),
                            child: const Icon(Icons.camera_alt,
                                color: Colors.white, size: 16),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 76),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(children: [
              TextField(
                controller: _name,
                maxLength: 40,
                style: const TextStyle(color: Colors.white, fontSize: 16),
                decoration: _dec('Community name'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _desc,
                maxLength: 160,
                minLines: 3,
                maxLines: 4,
                style: const TextStyle(color: Colors.white, fontSize: 15),
                decoration: _dec('Description'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _tags,
                style: const TextStyle(color: Colors.white, fontSize: 15),
                decoration:
                    _dec('Tags (up to 3, separated by commas)'),
              ),
              const SizedBox(height: 14),
              const Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Tap the picture or the Banner button to change them.',
                  style: TextStyle(color: _grey, fontSize: 13.5),
                ),
              ),
            ]),
          ),
          const SizedBox(height: 40),
        ],
      ),
    );
  }
}

class _AddMembersSheet extends StatefulWidget {
  const _AddMembersSheet({
    required this.communityId,
    required this.existing,
  });
  final String communityId;
  final Set<String> existing;

  @override
  State<_AddMembersSheet> createState() => _AddMembersSheetState();
}

class _AddMembersSheetState extends State<_AddMembersSheet> {
  final _sb = Supabase.instance.client;
  List<Map<String, dynamic>> _results = [];
  final Set<String> _added = {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadConnected();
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

  Future<void> _loadConnected() async {
    setState(() => _loading = true);
    try {
      final me = _sb.auth.currentUser!.id;
      final rows = await _sb
          .from('connections')
          .select('requester, addressee')
          .eq('status', 'accepted')
          .or('requester.eq.$me,addressee.eq.$me');
      final ids = [
        for (final r in rows)
          (r['requester'] == me ? r['addressee'] : r['requester']).toString()
      ];
      if (ids.isEmpty) {
        setState(() {
          _results = [];
          _loading = false;
        });
        return;
      }
      final profs = await _sb
          .from('profiles')
          .select('id, username, display_name, avatar_url')
          .inFilter('id', ids);
      if (!mounted) return;
      setState(() {
        _results = [
          for (final p in profs)
            if (p['id'] != me &&
                !widget.existing.contains(p['id'].toString()))
              Map<String, dynamic>.from(p as Map),
        ];
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _add(String uid) async {
    try {
      await _sb.rpc('add_community_member', params: {
        'cid': widget.communityId,
        'target_user': uid,
      });
      if (mounted) setState(() => _added.add(uid));
    } catch (e) {
      final t = e.toString();
      _toast(t.contains('turned off')
          ? 'Adding members is turned off.'
          : t.contains('removed')
              ? 'This person was removed.'
              : 'Could not add.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.of(context).size.height * 0.8;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: h,
        child: Column(children: [
          const SizedBox(height: 16),
          const Text('Add members',
              style: TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          Expanded(
            child: _loading
                ? const Center(
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white),
                  )
                : _results.isEmpty
                    ? const Center(
                        child: Text('No connected friends to add.',
                            style: TextStyle(color: _grey)),
                      )
                    : ListView(children: [
                        for (final p in _results)
                          Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 6),
                            child: Row(children: [
                              VAvatar(
                                  url: p['avatar_url']?.toString(), size: 42),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                        (p['display_name'] ??
                                                p['username'] ??
                                                'V user')
                                            .toString(),
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 15,
                                            fontWeight: FontWeight.w600)),
                                    Text('@${p['username'] ?? ''}',
                                        style: const TextStyle(
                                            color: _grey, fontSize: 12.5)),
                                  ],
                                ),
                              ),
                              _added.contains(p['id'].toString())
                                  ? const Text('Added',
                                      style: TextStyle(
                                          color: _grey, fontSize: 13))
                                  : GestureDetector(
                                      onTap: () => _add(p['id'].toString()),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 16, vertical: 7),
                                        decoration: BoxDecoration(
                                          color: Colors.white,
                                          borderRadius:
                                              BorderRadius.circular(12),
                                        ),
                                        child: const Text('Add',
                                            style: TextStyle(
                                                color: Colors.black,
                                                fontSize: 13,
                                                fontWeight: FontWeight.w600)),
                                      ),
                                    ),
                            ]),
                          ),
                      ]),
          ),
        ]),
      ),
    );
  }
}