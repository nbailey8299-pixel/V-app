import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../v_links.dart';
import 'chat_screen.dart' show ChatAvatar;
import 'group_edit_screen.dart';
import 'group_settings_screen.dart';
import 'tournament_screen.dart';
import 'verified_badge.dart';

const _grey = Color(0xFF8A8A8A);
const _soft = Color(0xFFD5DAE3);
const _line = Color(0xFF1E1E1E);
const _blue = _soft;
const _redSoft = _soft;
const _amber = _soft;

String _fmtMins(int m) {
  if (m < 60) return '$m min';
  final h = m ~/ 60;
  final r = m % 60;
  return r == 0 ? '$h h' : '$h h $r min';
}

String _in(DateTime t) {
  final m = t.difference(DateTime.now()).inMinutes;
  if (m < 1) return 'under 1m';
  if (m < 60) return '${m}m';
  final h = m ~/ 60;
  final r = m % 60;
  return r == 0 ? '${h}h' : '${h}h ${r}m';
}

String _date(dynamic iso) {
  final t = DateTime.tryParse('$iso')?.toLocal();
  if (t == null) return '-';
  const mo = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  final h = t.hour.toString().padLeft(2, '0');
  final mi = t.minute.toString().padLeft(2, '0');
  return '${t.day} ${mo[t.month - 1]} ${t.year}, $h:$mi';
}

Future<bool> _ask(
  BuildContext context, {
  required String title,
  required String body,
  required String action,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (d) => AlertDialog(
      backgroundColor: const Color(0xFF111111),
      title: Text(title, style: const TextStyle(color: Colors.white)),
      content: Text(body, style: const TextStyle(color: _grey, height: 1.35)),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(d).pop(false),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.of(d).pop(true),
          child: Text(action),
        ),
      ],
    ),
  );
  return ok == true;
}

class GroupInfoScreen extends StatefulWidget {
  const GroupInfoScreen({super.key, required this.conversationId});

  final String conversationId;

  @override
  State<GroupInfoScreen> createState() => _GroupInfoScreenState();
}

class _GroupInfoScreenState extends State<GroupInfoScreen> {
  final _sb = Supabase.instance.client;
  final _query = TextEditingController();

  Map<String, dynamic>? _state;
  Map<String, dynamic> _settings = {};
  List<Map<String, dynamic>> _members = [];
  bool _loading = true;
  bool _searching = false;
  String? _error;

  String get _me => _sb.auth.currentUser?.id ?? '';
  bool get _isAdmin => _state?['my_role'] == 'admin';
  bool get _locked => _state?['locked'] == true;
  bool get _canAddMembers =>
      _isAdmin || _settings['members_can_add'] != false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _query.dispose();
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

  Future<void> _load() async {
    try {
      try {
        await _sb.rpc('process_due_removals');
      } catch (_) {}

      final s = await _sb
          .rpc('group_state', params: {'p_cid': widget.conversationId});
      final stateList = s as List;

      if (stateList.isEmpty) {
        if (!mounted) return;
        _toast('You are no longer in this group.');
        Navigator.of(context).pop();
        return;
      }

      final m = await _sb
          .rpc('group_members', params: {'p_cid': widget.conversationId});

      Map<String, dynamic> settings = {};
      try {
        final st = await _sb.rpc('group_get_settings',
            params: {'p_cid': widget.conversationId});
        if (st is List && st.isNotEmpty) {
          settings = Map<String, dynamic>.from(st.first as Map);
        }
      } catch (_) {}

      if (!mounted) return;

      setState(() {
        _state = Map<String, dynamic>.from(stateList.first as Map);
        _settings = settings;
        _members = [
          for (final r in (m as List)) Map<String, dynamic>.from(r as Map),
        ];
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  Future<bool> _call(String fn, Map<String, dynamic> params) async {
    try {
      await _sb.rpc(fn, params: params);
      await _load();
      return true;
    } on PostgrestException catch (e) {
      _toast(e.message);
    } catch (_) {
      _toast('Something went wrong. Try again.');
    }
    return false;
  }

  Future<void> _shareLink() async {
    final link = vGroupLink(widget.conversationId);
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF14151A),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            ListTile(
              leading: const Icon(Icons.copy_rounded, color: Colors.white),
              title: const Text('Copy group link',
                  style: TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.pop(sheet);
                vCopyLink(context, link);
              },
            ),
            ListTile(
              leading: const Icon(Icons.ios_share_rounded, color: Colors.white),
              title: const Text('Share group link',
                  style: TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.pop(sheet);
                vShareLink(context, link, subject: 'Join this group on V');
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Future<void> _addMembers() async {
    try {
      final rows = await _sb
          .from('connections')
          .select('requester, addressee')
          .eq('status', 'accepted')
          .or('requester.eq.$_me,addressee.eq.$_me');

      final ids = <String>[
        for (final r in rows)
          (r['requester'] == _me ? r['addressee'] : r['requester']).toString(),
      ];

      final existing = {
        for (final m in _members) m['user_id'].toString()
      };

      final candidateIds =
          ids.where((id) => !existing.contains(id)).toList();

      if (candidateIds.isEmpty) {
        _toast('All your connections are already in this group.');
        return;
      }

      final profs = await _sb
          .from('profiles')
          .select('id, username, display_name, avatar_url')
          .inFilter('id', candidateIds);

      if (!mounted) return;

      await showModalBottomSheet<void>(
        context: context,
        backgroundColor: const Color(0xFF14171B),
        isScrollControlled: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
        builder: (sheet) => SafeArea(
          child: SizedBox(
            height: MediaQuery.of(sheet).size.height * 0.6,
            child: Column(
              children: [
                const SizedBox(height: 14),
                const Text(
                  'Add members',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 16.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: ListView.builder(
                    itemCount: profs.length,
                    itemBuilder: (_, i) {
                      final p = profs[i];
                      final id = p['id'].toString();
                      final name = (p['display_name'] ??
                              p['username'] ??
                              'V user')
                          .toString();
                      return ListTile(
                        leading: ChatAvatar(
                            url: p['avatar_url']?.toString(), size: 42),
                        title: Text(name,
                            style: const TextStyle(color: Colors.white)),
                        subtitle: Text('@${p['username'] ?? ''}',
                            style: const TextStyle(color: _grey)),
                        trailing: const Icon(Icons.person_add_alt_1_rounded,
                            color: Colors.white, size: 20),
                        onTap: () async {
                          Navigator.pop(sheet);
                          final ok = await _call('group_add_member', {
                            'p_cid': widget.conversationId,
                            'p_user': id,
                          });
                          if (ok) _toast('$name added');
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    } catch (_) {
      _toast('Could not load connections.');
    }
  }

  List<Map<String, dynamic>> get _shown {
    final q = _query.text.trim().toLowerCase();
    if (q.isEmpty) return _members;
    return _members
        .where((m) => '${m['display_name'] ?? ''} ${m['username'] ?? ''}'
            .toLowerCase()
            .contains(q))
        .toList();
  }

  Future<void> _onMenu(String v) async {
    switch (v) {
      case 'info':
        await _showDetails();
        break;
      case 'edit':
        final changed = await Navigator.of(context).push<bool>(
          MaterialPageRoute(
            builder: (_) => GroupEditScreen(
              conversationId: widget.conversationId,
              name: (_state?['name'] ?? '').toString(),
              avatarUrl: _state?['avatar_url']?.toString(),
              bannerUrl: _state?['banner_url']?.toString(),
            ),
          ),
        );
        if (changed == true) _load();
        break;
      case 'settings':
        await Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) =>
                GroupSettingsScreen(conversationId: widget.conversationId),
          ),
        );
        if (mounted) _load();
        break;
      case 'tournament':
        await Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => TournamentScreen(
              ownerType: 'group',
              ownerId: widget.conversationId,
            ),
          ),
        );
        break;
    }
  }

  Future<void> _showDetails() async {
    try {
      final r = await _sb
          .rpc('group_stats', params: {'p_cid': widget.conversationId});
      final list = r as List;
      if (list.isEmpty || !mounted) return;

      final s = Map<String, dynamic>.from(list.first as Map);

      Widget row(String label, String value, {bool bold = false}) => Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(label,
                      style: const TextStyle(color: _grey, fontSize: 14)),
                ),
                Text(
                  value,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 14.5,
                    fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          );

      await showModalBottomSheet<void>(
        context: context,
        backgroundColor: const Color(0xFF111111),
        builder: (_) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Group details',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 10),
                row('Created', _date(s['created_at'])),
                row('Created by', (s['created_by_name'] ?? '-').toString()),
                Container(
                  height: 1,
                  margin: const EdgeInsets.symmetric(vertical: 6),
                  color: _line,
                ),
                row('Total members added', '${s['total_added'] ?? 0}',
                    bold: true),
                row('Still in the group', '${s['still_in'] ?? 0}'),
                row('Removed', '${s['removed'] ?? 0}'),
              ],
            ),
          ),
        ),
      );
    } on PostgrestException catch (e) {
      _toast(e.message);
    } catch (_) {
      _toast('Could not load the details.');
    }
  }

  Future<void> _removeNow(String id, String name) async {
    final ok = await _ask(
      context,
      title: 'Remove $name?',
      body: '$name will be taken out of the group right away.',
      action: 'Remove',
    );
    if (!ok) return;
    if (await _call('group_remove_member', {
      'p_cid': widget.conversationId,
      'p_user': id,
    })) {
      _toast('$name was removed');
    }
  }

  Future<void> _removeLater(String id, String name) async {
    final mins = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: const Color(0xFF111111),
      isScrollControlled: true,
      builder: (_) => _ScheduleSheet(name: name),
    );
    if (mins == null) return;
    if (await _call('group_schedule_remove', {
      'p_cid': widget.conversationId,
      'p_user': id,
      'p_minutes': mins,
    })) {
      _toast('$name will be removed in ${_fmtMins(mins)}');
    }
  }

  PreferredSizeWidget _appBar() {
    final bottom = PreferredSize(
      preferredSize: const Size.fromHeight(1),
      child: Container(height: 1, color: _line),
    );

    if (_searching) {
      return AppBar(
        backgroundColor: Colors.black,
        elevation: 0,
        scrolledUnderElevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        bottom: bottom,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => setState(() {
            _searching = false;
            _query.clear();
          }),
        ),
        title: TextField(
          controller: _query,
          autofocus: true,
          cursorColor: Colors.white,
          onChanged: (_) => setState(() {}),
          style: const TextStyle(color: Colors.white, fontSize: 16),
          decoration: const InputDecoration(
            hintText: 'Search members',
            hintStyle: TextStyle(color: _grey),
            border: InputBorder.none,
          ),
        ),
      );
    }

    return AppBar(
      backgroundColor: Colors.black,
      elevation: 0,
      scrolledUnderElevation: 0,
      iconTheme: const IconThemeData(color: Colors.white),
      centerTitle: true,
      bottom: bottom,
      leadingWidth: 104,
      leading: Row(
        children: [
          IconButton(
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(Icons.arrow_back),
          ),
          IconButton(
            onPressed: () => setState(() => _searching = true),
            icon: const Icon(Icons.search, size: 23),
          ),
        ],
      ),
      title: const Text(
        'Group info',
        style: TextStyle(color: Colors.white, fontSize: 17),
      ),
      actions: [
        IconButton(
          onPressed: _shareLink,
          icon: const Icon(Icons.link_rounded, color: Colors.white, size: 22),
        ),
        PopupMenuButton<String>(
          color: const Color(0xFF1A1A1A),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          icon: const Icon(Icons.more_vert, color: Colors.white),
          onSelected: _onMenu,
          itemBuilder: (_) => [
            _menuItem('info', Icons.info_outline_rounded, 'Group info'),
            if (_isAdmin)
              _menuItem('edit', Icons.edit_outlined, 'Edit group'),
            _menuItem('tournament', Icons.emoji_events_outlined, 'Tournament'),
            _menuItem('settings', Icons.settings_outlined, 'Settings'),
          ],
        ),
      ],
    );
  }

  PopupMenuItem<String> _menuItem(String v, IconData icon, String text) {
    return PopupMenuItem<String>(
      value: v,
      child: Row(
        children: [
          Icon(icon, color: Colors.white, size: 20),
          const SizedBox(width: 12),
          Text(text, style: const TextStyle(color: Colors.white)),
        ],
      ),
    );
  }

  Widget _defaultBanner() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF1A1D24), Color(0xFF0F1115)],
        ),
      ),
    );
  }

  Widget _header(String name, int count) {
    final banner = _state?['banner_url']?.toString();
    final avatar = _state?['avatar_url']?.toString();
    final hasAvatar = avatar != null && avatar.isNotEmpty;
    final hasBanner = banner != null && banner.isNotEmpty;
    final bio =
        (_settings['bio'] ?? _state?['bio'] ?? '').toString().trim();

    return Column(
      children: [
        Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.bottomCenter,
          children: [
            SizedBox(
              height: 170,
              width: double.infinity,
              child: hasBanner
                  ? Image.network(
                      banner,
                      fit: BoxFit.cover,
                      errorBuilder: (c, e, s) => _defaultBanner(),
                    )
                  : _defaultBanner(),
            ),
            Positioned(
              bottom: -42,
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.black,
                ),
                child: ClipOval(
                  child: Container(
                    width: 84,
                    height: 84,
                    color: const Color(0xFF1C1C1C),
                    child: hasAvatar
                        ? Image.network(
                            avatar,
                            fit: BoxFit.cover,
                            errorBuilder: (c, e, s) => const Icon(
                              Icons.groups_rounded,
                              color: _grey,
                              size: 40,
                            ),
                          )
                        : const Icon(
                            Icons.groups_rounded,
                            color: _grey,
                            size: 40,
                          ),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 52),
        Text(
          name,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 19,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '$count ${count == 1 ? 'member' : 'members'}',
          style: const TextStyle(color: _grey, fontSize: 13),
        ),
        if (bio.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 6, 24, 0),
            child: Text(
              bio,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: _soft,
                fontSize: 13,
                height: 1.3,
              ),
            ),
          ),
        const SizedBox(height: 14),
        if (_canAddMembers)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SizedBox(
              width: double.infinity,
              height: 42,
              child: OutlinedButton.icon(
                onPressed: _addMembers,
                icon: const Icon(Icons.person_add_alt_1_rounded, size: 19),
                label: const Text('Add members'),
                style: OutlinedButton.styleFrom(
                  backgroundColor: const Color(0xFF15171D),
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: Color(0xFF2E3440)),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
          ),
        const SizedBox(height: 16),
      ],
    );
  }

  Widget _memberRow(Map<String, dynamic> m) {
    final id = m['user_id'].toString();
    final name =
        (m['display_name'] ?? m['username'] ?? 'V user').toString();
    final muted = m['muted'] == true;
    final admin = m['role'] == 'admin';
    final canSpeak = m['can_speak'] == true;
    final removeAt = DateTime.tryParse('${m['remove_at']}')?.toLocal();
    final scheduled = _isAdmin && removeAt != null;

    final parts = <String>[
      muted ? 'Muted' : (canSpeak ? 'Can talk when locked' : 'Member'),
      if (scheduled) 'Removal in ${_in(removeAt)}',
    ];

    Widget subtitle;

    if (admin) {
      subtitle = Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
        decoration: BoxDecoration(
          color: const Color(0xFF1B1F27),
          borderRadius: BorderRadius.circular(7),
        ),
        child: const Text(
          'Admin',
          style: TextStyle(color: _blue, fontSize: 12),
        ),
      );
    } else {
      subtitle = Text(
        parts.join('  •  '),
        style: TextStyle(
          color: scheduled
              ? _amber
              : muted
                  ? _redSoft
                  : canSpeak
                      ? _blue
                      : _grey,
          fontSize: 12.5,
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          ChatAvatar(url: m['avatar_url']?.toString(), size: 46),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        id == _me ? '$name (You)' : name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (m['is_verified'] == true) ...[
                      const SizedBox(width: 5),
                      const VerifiedBadge(size: 15),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                subtitle,
              ],
            ),
          ),
          if (_isAdmin && !admin)
            PopupMenuButton<String>(
              color: const Color(0xFF1A1A1A),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              icon: const Icon(Icons.more_vert, color: Colors.white, size: 20),
              onSelected: (v) {
                switch (v) {
                  case 'mute':
                    _call('group_set_muted', {
                      'p_cid': widget.conversationId,
                      'p_user': id,
                      'p_muted': !muted,
                    });
                    break;
                  case 'speak':
                    _call('group_set_can_speak', {
                      'p_cid': widget.conversationId,
                      'p_user': id,
                      'p_can': !canSpeak,
                    });
                    break;
                  case 'remove':
                    _removeNow(id, name);
                    break;
                  case 'later':
                    _removeLater(id, name);
                    break;
                  case 'cancel':
                    _call('group_cancel_remove', {
                      'p_cid': widget.conversationId,
                      'p_user': id,
                    });
                    break;
                }
              },
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'mute',
                  child: Text(
                    muted ? 'Unmute' : 'Mute',
                    style: const TextStyle(color: Colors.white),
                  ),
                ),
                PopupMenuItem(
                  value: 'speak',
                  child: Text(
                    canSpeak
                        ? 'Remove permission to talk'
                        : 'Allow to talk when locked',
                    style: const TextStyle(color: Colors.white),
                  ),
                ),
                const PopupMenuItem(
                  value: 'remove',
                  child: Text('Remove from group',
                      style: TextStyle(color: _redSoft)),
                ),
                if (scheduled)
                  const PopupMenuItem(
                    value: 'cancel',
                    child: Text('Cancel scheduled removal',
                        style: TextStyle(color: Colors.white)),
                  )
                else
                  const PopupMenuItem(
                    value: 'later',
                    child: Text('Remove later...',
                        style: TextStyle(color: Colors.white)),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final name = (_state?['name'] ?? 'Group').toString();
    final count =
        int.tryParse('${_state?['member_count']}') ?? _members.length;
    final shown = _shown;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: _appBar(),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            )
          : _error != null
              ? Padding(
                  padding: const EdgeInsets.all(32),
                  child: Center(
                    child: Text(
                      'Could not load the group.\n\n$_error',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: _grey, fontSize: 12),
                    ),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.only(bottom: 30),
                  children: [
                    _header(name, count),
                    if (!_isAdmin && _locked)
                      Container(
                        margin: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFF111216),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: _line),
                        ),
                        child: const Row(
                          children: [
                            Icon(Icons.lock_outline_rounded,
                                size: 17, color: _grey),
                            SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'This group is locked. Only admins and chosen members can send messages.',
                                style: TextStyle(
                                  color: _grey,
                                  fontSize: 12.5,
                                  height: 1.3,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
                      child: Text(
                        'MEMBERS',
                        style: const TextStyle(
                          color: _grey,
                          fontSize: 12,
                          letterSpacing: 1,
                        ),
                      ),
                    ),
                    if (shown.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(28),
                        child: Center(
                          child: Text('No members found.',
                              style: TextStyle(color: _grey)),
                        ),
                      )
                    else
                      for (final m in shown) _memberRow(m),
                  ],
                ),
    );
  }
}

class _ScheduleSheet extends StatefulWidget {
  const _ScheduleSheet({required this.name});
  final String name;

  @override
  State<_ScheduleSheet> createState() => _ScheduleSheetState();
}

class _ScheduleSheetState extends State<_ScheduleSheet> {
  static const _presets = <int, String>{
    1: '1 min',
    5: '5 min',
    30: '30 min',
    60: '1 hour',
    360: '6 hours',
    720: '12 hours',
    1440: '24 hours',
  };

  final _custom = TextEditingController();
  int? _minutes;

  @override
  void dispose() {
    _custom.dispose();
    super.dispose();
  }

  bool get _valid => _minutes != null && _minutes! >= 1 && _minutes! <= 1440;
  bool get _customBad => _custom.text.isNotEmpty && !_valid;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Remove ${widget.name} later',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Choose between 1 minute and 24 hours.',
                style: TextStyle(color: _grey, fontSize: 13),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final e in _presets.entries)
                    ChoiceChip(
                      label: Text(e.value),
                      selected: _minutes == e.key && _custom.text.isEmpty,
                      selectedColor: Colors.white,
                      backgroundColor: const Color(0xFF1A1A1A),
                      side: BorderSide.none,
                      labelStyle: TextStyle(
                        color: _minutes == e.key && _custom.text.isEmpty
                            ? Colors.black
                            : Colors.white,
                        fontSize: 13,
                      ),
                      onSelected: (_) => setState(() {
                        _custom.clear();
                        _minutes = e.key;
                      }),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _custom,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                onChanged: (v) => setState(() => _minutes = int.tryParse(v)),
                style: const TextStyle(color: Colors.white, fontSize: 15),
                decoration: InputDecoration(
                  hintText: 'Or type your own time in minutes',
                  hintStyle: const TextStyle(color: _grey, fontSize: 14),
                  errorText: _customBad ? 'Use 1 to 1440 minutes' : null,
                  filled: true,
                  fillColor: const Color(0xFF1A1A1A),
                  contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14, vertical: 13),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                height: 46,
                child: ElevatedButton(
                  onPressed:
                      _valid ? () => Navigator.of(context).pop(_minutes) : null,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: Colors.black,
                    disabledBackgroundColor: const Color(0xFF2A2A2A),
                    disabledForegroundColor: _grey,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: Text(
                    _valid ? 'Remove in ${_fmtMins(_minutes!)}' : 'Pick a time',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}